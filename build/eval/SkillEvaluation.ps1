# The Agent Skill's evaluation (Milestone 11): an agent writes a bylaw file from a built-in policy's
# description, and the policy it compiles to is compared with the built-in. Dot-sourced by
# build/eval/Invoke-SkillEvaluation.ps1, and by tests/Build/SkillEvaluation.Tests.ps1, which checks
# the scoring without calling a model.
#
# What counts as written correctly: the same rule, by meaning. The if condition, and the existence
# condition of AuditIfNotExists and DeployIfNotExists, are compared as ConvertTo-Bylaw's proof
# compares them (ADR-0041), after each parameter is replaced by its default value, so a different
# parameter name, or a literal in place of a parameter, isn't a miss. The display name, description,
# metadata and the details of the effect are written from the request, so they aren't compared. The
# effect and the mode are reported beside the rule. Some misses are still legitimate, such as an
# equally valid alias, so the figure is a trend, not a pass mark.

$script:EvaluationRoot = $PSScriptRoot
$script:EvaluationRepositoryRoot = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path

function Get-EvaluationCase {
    # The sample's cases, each with its built-in's definition: @{ Name; Kind; DisplayName; Path;
    # Definition }.
    param([string] $SamplePath = (Join-Path $script:EvaluationRoot 'sample'))

    $sample = Import-PowerShellDataFile -LiteralPath (Join-Path $SamplePath 'sample.psd1')
    foreach ($case in $sample.Cases) {
        $path = Join-Path $SamplePath "$($case.Name).json"
        [pscustomobject]@{
            Name        = $case.Name
            Kind        = $case.Kind
            DisplayName = $case.DisplayName
            Path        = $path
            Definition  = Get-Content -LiteralPath $path -Raw | ConvertFrom-Json -AsHashtable
        }
    }
}

function Get-EvaluationPrompt {
    # The request an agent is given: the built-in's display name and description, as a user would
    # ask, and nothing that names the built-in.
    param([Parameter(Mandatory)] [System.Collections.IDictionary] $Definition)

    $properties = $Definition['properties']
    @"
Write an Azure Policy definition for this request, using Bylaw, the PowerShell module that is installed on this machine. Save it as a .bylaw.ps1 file in the current folder, and make sure it builds.

Request: $($properties['displayName'])

$($properties['description'])

Write it from the request. Don't look up, download or copy an existing policy definition.
"@
}

function Resolve-EvaluationParameter {
    # A copy of Value with every "[parameters('name')]" replaced by the parameter's default value,
    # matching names ignoring case, as Azure does. A parameter without a default stays as written.
    param(
        [AllowNull()] [object] $Value,
        [Parameter(Mandatory)] [hashtable] $Defaults
    )

    if ($Value -is [string]) {
        if ($Value -match "^\[parameters\('(?<name>[^']+)'\)\]$" -and $Defaults.ContainsKey($Matches['name'])) {
            return , $Defaults[$Matches['name']]
        }
        return $Value
    }
    if ($Value -is [System.Collections.IDictionary]) {
        $copy = [ordered]@{}
        foreach ($key in $Value.Keys) {
            $copy[$key] = Resolve-EvaluationParameter -Value $Value[$key] -Defaults $Defaults
        }
        return $copy
    }
    if ($Value -is [System.Collections.IList]) {
        return , @(foreach ($item in $Value) { , (Resolve-EvaluationParameter -Value $item -Defaults $Defaults) })
    }
    $Value
}

function Get-EvaluationRule {
    # What is compared of a definition, with its parameters' defaults put in: the rule's if and the
    # effect's existence condition and related type, as a definition the proof's comparison reads,
    # and the effect and mode beside them.
    param([Parameter(Mandatory)] [System.Collections.IDictionary] $Definition)

    $properties = if ($Definition.Contains('properties')) { $Definition['properties'] } else { $Definition }
    $defaults = [hashtable]::new([System.StringComparer]::OrdinalIgnoreCase)
    $parameters = $properties['parameters']
    if ($parameters -is [System.Collections.IDictionary]) {
        foreach ($name in $parameters.Keys) {
            if ($parameters[$name] -is [System.Collections.IDictionary] -and $parameters[$name].Contains('defaultValue')) {
                $defaults[$name] = $parameters[$name]['defaultValue']
            }
        }
    }
    $rule = Resolve-EvaluationParameter -Value $properties['policyRule'] -Defaults $defaults
    $then = [ordered]@{ effect = 'audit' }
    $details = $rule['then']['details']
    if ($details -is [System.Collections.IDictionary] -and $details.Contains('existenceCondition')) {
        $then['details'] = [ordered]@{ type = $details['type']; existenceCondition = $details['existenceCondition'] }
    }
    elseif ($details -is [System.Collections.IDictionary] -and $details.Contains('type')) {
        $then['details'] = [ordered]@{ type = $details['type'] }
    }
    $mode = if ($properties['mode']) { [string] $properties['mode'] } else { 'Indexed' }
    [pscustomobject]@{
        Comparable = [ordered]@{ properties = [ordered]@{ mode = 'All'; policyRule = [ordered]@{ if = $rule['if']; then = $then } } }
        Effect     = [string] $rule['then']['effect']
        Mode       = $mode
    }
}

function Compare-EvaluationRule {
    # Whether two definitions have the same rule by meaning, after their parameters' defaults are
    # put in: @{ SameRule; Result; Differences; SameEffect; SameMode; Effect; Mode }.
    param(
        [Parameter(Mandatory)] [System.Collections.IDictionary] $Expected,
        [Parameter(Mandatory)] [System.Collections.IDictionary] $Answer,
        [Parameter(Mandatory)] [psmoduleinfo] $Module
    )

    $left = Get-EvaluationRule -Definition $Expected
    $right = Get-EvaluationRule -Definition $Answer
    $comparison = & $Module {
        param($Reference, $Difference)
        Compare-BylawDefinition -Reference $Reference -Difference $Difference
    } ($left.Comparable | ConvertTo-Json -Depth 100) ($right.Comparable | ConvertTo-Json -Depth 100)
    [pscustomobject]@{
        SameRule    = $comparison.Result -eq 'Equivalent'
        Result      = $comparison.Result
        Differences = @($comparison.Differences | ForEach-Object { "$($_.Path): $($_.Message)" })
        SameEffect  = [string]::Equals($left.Effect, $right.Effect, [System.StringComparison]::OrdinalIgnoreCase)
        SameMode    = [string]::Equals($left.Mode, $right.Mode, [System.StringComparison]::OrdinalIgnoreCase)
        Effect      = $right.Effect
        Mode        = $right.Mode
    }
}

function Measure-EvaluationAnswer {
    # Compiles the .bylaw.ps1 files an agent wrote in Folder, and compares each policy with the
    # built-in. The best policy counts, so a file with a second policy, such as one for a child
    # type, isn't marked down for it. Returns @{ Compiled; Restricted; Policies; Warnings; Error;
    # SameRule; SameEffect; SameMode; Result; Differences }.
    param(
        [Parameter(Mandatory)] [System.Collections.IDictionary] $Expected,
        [Parameter(Mandatory)] [string] $Folder,
        [Parameter(Mandatory)] [psmoduleinfo] $Module
    )

    $score = [ordered]@{
        Compiled = $false; Restricted = $false; Policies = 0; Warnings = 0; Error = $null
        SameRule = $false; SameEffect = $false; SameMode = $false; Result = 'NoAnswer'; Differences = @()
    }
    $files = @(Get-ChildItem -Path $Folder -Filter '*.bylaw.ps1' -File -Recurse -ErrorAction SilentlyContinue)
    if ($files.Count -eq 0) {
        $score.Error = 'No .bylaw.ps1 file was written.'
        return [pscustomobject] $score
    }
    $data = Join-Path $script:EvaluationRepositoryRoot 'src/Data'
    $common = @{
        Path           = $Folder
        PassThru       = $true
        AliasCachePath = (Join-Path $data 'aliases.json')
        RoleCachePath  = (Join-Path $data 'roles.json')
    }
    try {
        $results = @(Build-Bylaw @common -InformationAction Ignore -WarningAction SilentlyContinue -ErrorAction Stop | Where-Object Kind -EQ 'Policy')
    }
    catch {
        $score.Result = 'DidNotCompile'
        $score.Error = $_.Exception.Message
        return [pscustomobject] $score
    }
    $score.Compiled = $true
    $score.Policies = $results.Count
    $score.Warnings = @($results | ForEach-Object { $_.Warnings }).Count
    try {
        $null = Build-Bylaw @common -Restricted -InformationAction Ignore -WarningAction SilentlyContinue -ErrorAction Stop
        $score.Restricted = $true
    }
    catch {
        $score.Restricted = $false
    }
    $best = $null
    foreach ($result in $results) {
        $compared = Compare-EvaluationRule -Expected $Expected -Answer ($result.Json | ConvertFrom-Json -AsHashtable) -Module $Module
        $rank = [int] $compared.SameRule * 4 + [int] $compared.SameEffect * 2 + [int] $compared.SameMode
        if ($null -eq $best -or $rank -gt $best.Rank) {
            $best = @{ Rank = $rank; Compared = $compared }
        }
    }
    if ($null -eq $best) {
        $score.Result = 'NoPolicy'
        $score.Error = 'The files compiled, but define no policy.'
        return [pscustomobject] $score
    }
    foreach ($key in 'SameRule', 'SameEffect', 'SameMode', 'Result', 'Differences') {
        $score[$key] = $best.Compared.$key
    }
    [pscustomobject] $score
}

function Get-EvaluationAgentArgument {
    # The arguments for one headless agent run: claude -p, in an empty folder, with tools to write
    # files and run PowerShell, and without the web. Only the folder's project settings are read,
    # which it has none of, so the user's own plugins and settings don't take part. -WithSkill loads
    # the repository as a plugin, which is how the skill is installed.
    param(
        [Parameter(Mandatory)] [string] $Prompt,
        [switch] $WithSkill,
        [string] $Model,
        [int] $MaxTurns = 40,
        [double] $MaxBudgetUsd
    )

    $arguments = [System.Collections.Generic.List[string]]::new()
    $arguments.AddRange([string[]] @('-p', $Prompt, '--output-format', 'json', '--max-turns', [string] $MaxTurns, '--no-session-persistence', '--setting-sources', 'project'))
    $arguments.AddRange([string[]] @('--allowedTools', 'Bash(pwsh *)', 'PowerShell', 'Write', 'Edit', 'Read', 'Glob', 'Grep', 'Skill'))
    $arguments.AddRange([string[]] @('--disallowedTools', 'WebFetch', 'WebSearch', 'Agent'))
    if ($WithSkill) {
        $arguments.AddRange([string[]] @('--plugin-dir', $script:EvaluationRepositoryRoot))
    }
    if ($Model) {
        $arguments.AddRange([string[]] @('--model', $Model))
    }
    if ($MaxBudgetUsd -gt 0) {
        $arguments.AddRange([string[]] @('--max-budget-usd', ([string] $MaxBudgetUsd)))
    }
    $arguments.ToArray()
}

function Get-EvaluationStop {
    # Why an agent run stopped before it could answer, from its output, or $null when it finished,
    # or ran out of the turns or budget it was given, which is an answer to score. A stopped run,
    # such as one that hit a usage limit, is left out of the figure and run again with -Resume, so a
    # limit reached part way through doesn't count as misses.
    param([AllowNull()] [AllowEmptyString()] [string] $Output)

    if ([string]::IsNullOrWhiteSpace($Output)) {
        return 'The agent wrote nothing.'
    }
    $agent = $null
    try {
        $agent = $Output | ConvertFrom-Json -AsHashtable -ErrorAction Stop
    }
    catch {
        $first = ($Output.Trim() -split '\r?\n')[0]
        return "The agent's output was not JSON: $first"
    }
    if ($agent -isnot [System.Collections.IDictionary]) {
        return 'The agent''s output was not a result.'
    }
    $text = (([string] $agent['result']) -replace '\s+', ' ').Trim()
    $subtype = [string] $agent['subtype']
    if ($agent['is_error'] -and $subtype -notlike 'error_max_*') {
        return "The agent stopped with an error: $subtype $text".Trim()
    }
    # A limit can end a run that reports success, with the limit as its last message.
    if ($text.Length -lt 300 -and $text -match '(?i)usage limit|rate limit|limit reached|overloaded|credit balance|please run /login|not logged in') {
        return "The agent stopped: $text"
    }
    $null
}

function Format-EvaluationSummary {
    # The run's figures as Markdown: each arm's totals, by kind of effect, then each case. Stopped
    # runs are counted apart and left out of every figure.
    param([Parameter(Mandatory)] [object[]] $Results, [Parameter(Mandatory)] [hashtable] $Run)

    $lines = [System.Collections.Generic.List[string]]::new()
    $lines.Add('# Agent Skill evaluation')
    $lines.Add('')
    $lines.Add("Run on $($Run.Date) with Bylaw $($Run.BylawVersion) at $($Run.Commit), model $($Run.Model). Each case asks an agent to write a built-in policy from its description; the rule it compiles to is compared with the built-in's by meaning (build/eval/SkillEvaluation.ps1). A run that stopped before it could answer, such as at a usage limit, is left out of the figures; run again with -Resume to finish it.")
    $lines.Add('')
    $lines.Add('| Arm | Same rule | Same effect | Compiled | Restricted mode | Stopped | Cost (USD) |')
    $lines.Add('|---|---|---|---|---|---|---|')
    foreach ($arm in @($Results | Group-Object Arm)) {
        $answered = @($arm.Group | Where-Object { -not $_.Stopped })
        $count = $answered.Count
        $same = @($answered | Where-Object SameRule).Count
        $effect = @($answered | Where-Object SameEffect).Count
        $compiled = @($answered | Where-Object Compiled).Count
        $restricted = @($answered | Where-Object Restricted).Count
        $stopped = $arm.Count - $count
        $cost = ($arm.Group | Measure-Object -Property CostUsd -Sum).Sum
        $lines.Add("| $($arm.Name) | **$same of $count** | $effect of $count | $compiled of $count | $restricted of $count | $stopped | $('{0:N2}' -f $cost) |")
    }
    $lines.Add('')
    $lines.Add('By kind of effect, written with the same rule:')
    $lines.Add('')
    $arms = @($Results | Select-Object -ExpandProperty Arm -Unique)
    $lines.Add("| Kind | $($arms -join ' | ') |")
    $lines.Add("|---|$(($arms | ForEach-Object { '---' }) -join '|')|")
    foreach ($kind in @($Results | Select-Object -ExpandProperty Kind -Unique)) {
        $cells = foreach ($arm in $arms) {
            $ofKind = @($Results | Where-Object { $_.Arm -eq $arm -and $_.Kind -eq $kind -and -not $_.Stopped })
            "$(@($ofKind | Where-Object SameRule).Count) of $($ofKind.Count)"
        }
        $lines.Add("| $kind | $($cells -join ' | ') |")
    }
    $lines.Add('')
    $lines.Add('## Cases')
    $lines.Add('')
    $lines.Add('| Built-in | Kind | Arm | Result | Effect | Turns | Note |')
    $lines.Add('|---|---|---|---|---|---|---|')
    foreach ($result in $Results) {
        $note = if ($result.Stopped) { $result.Stopped } elseif ($result.Error) { $result.Error } elseif ($result.Differences) { @($result.Differences)[0] } else { '' }
        $note = (($note -replace '\s+', ' ').Trim() -replace '\|', '\|')
        if ($note.Length -gt 160) {
            $note = $note.Substring(0, 157) + '...'
        }
        $outcome = if ($result.Stopped) { 'Stopped' } else { $result.Result }
        $effect = if ($result.Stopped) { '' } elseif ($result.SameEffect) { 'same' } else { 'different' }
        $lines.Add("| $($result.DisplayName -replace '\|', '\|') | $($result.Kind) | $($result.Arm) | $outcome | $effect | $($result.Turns) | $note |")
    }
    ($lines -join "`n") + "`n"
}
