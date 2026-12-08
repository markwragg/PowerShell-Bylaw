#Requires -Version 7.2
<#
.SYNOPSIS
    Measures the Agent Skill: how many built-in policies an agent writes correctly from their
    descriptions, with the skill and without it.

.DESCRIPTION
    For each built-in in build/eval/sample, an agent (claude -p, headless) is given the built-in's
    display name and description as a request, in an empty folder, with the packaged module on
    PSModulePath. The .bylaw.ps1 file it writes is compiled, and its rule is compared with the
    built-in's by meaning (build/eval/SkillEvaluation.ps1). Each built-in is asked once with the skill,
    loaded with --plugin-dir from this repository, and once without it.

    This calls a model for every case and arm: 40 built-ins, two arms, 80 runs. It runs by hand, or at
    a release, never on a pull request. Use -Case to try a few first, and -MaxBudgetUsd to bound each
    run. Results go to out/eval/<timestamp>: results.json, summary.md, and each run's folder, with
    what the agent wrote and its final message.

.PARAMETER Arm
    WithSkill, WithoutSkill, or Both (the default).

.PARAMETER Case
    Only the built-ins whose name or display name matches one of these wildcards.

.PARAMETER Model
    The model the agent uses. Default: Claude Code's default.

.PARAMETER MaxTurns
    The most turns an agent run may take. Default: 40.

.PARAMETER MaxBudgetUsd
    The most one agent run may spend, in US dollars. Default: no limit beyond -MaxTurns.

.PARAMETER ThrottleLimit
    How many agent runs at once. They share one rate limit. Default: 2.

.PARAMETER Resume
    An earlier run's folder in out/eval, to finish: the runs that stopped before answering, such
    as at a usage limit, and those that never ran, start again; the rest are kept. Give the same
    -Case and -Arm as before.

.PARAMETER SkipPackage
    Use out/Bylaw as it is, rather than packaging the module first.

.EXAMPLE
    ./build/eval/Invoke-SkillEvaluation.ps1 -Case '*public network access*' -MaxBudgetUsd 1

    Tries the evaluation on a few built-ins first.
#>
[CmdletBinding()]
param(
    [ValidateSet('WithSkill', 'WithoutSkill', 'Both')]
    [string] $Arm = 'Both',
    [string[]] $Case,
    [string] $Model,
    [int] $MaxTurns = 40,
    [double] $MaxBudgetUsd,
    [ValidateRange(1, 8)]
    [int] $ThrottleLimit = 2,
    [string] $Resume,
    [switch] $SkipPackage
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'SkillEvaluation.ps1')

$repositoryRoot = $script:EvaluationRepositoryRoot
if (-not (Get-Command -Name claude -CommandType Application -ErrorAction SilentlyContinue)) {
    throw 'The evaluation runs Claude Code headless: install it, so claude is on PATH, and sign in.'
}
if (-not $SkipPackage) {
    & (Join-Path $repositoryRoot 'build/build.ps1') -Task Package
}
$packaged = Join-Path $repositoryRoot 'out'
if (-not (Test-Path -LiteralPath (Join-Path $packaged 'Bylaw/Bylaw.psd1'))) {
    throw 'out/Bylaw has no packaged module. Run without -SkipPackage.'
}
$module = Import-Module -Name (Join-Path $packaged 'Bylaw/Bylaw.psd1') -Force -PassThru

$cases = @(Get-EvaluationCase)
if ($Case) {
    $cases = @($cases | Where-Object { $entry = $_; @($Case | Where-Object { $entry.Name -like $_ -or $entry.DisplayName -like $_ }).Count -gt 0 })
}
if ($cases.Count -eq 0) {
    throw 'No built-in in the sample matches -Case.'
}
# @() around the if: an if returns its output unrolled, so one arm would be a string.
$arms = @(if ($Arm -eq 'Both') { 'WithSkill', 'WithoutSkill' } else { $Arm })
if ($Resume) {
    if (-not (Test-Path -LiteralPath $Resume -PathType Container)) {
        throw "-Resume '$Resume' is not a folder an earlier run wrote."
    }
    $outputRoot = (Resolve-Path -LiteralPath $Resume).ProviderPath
}
else {
    $outputRoot = Join-Path $repositoryRoot "out/eval/$(Get-Date -Format 'yyyyMMdd-HHmmss')"
    $null = New-Item -ItemType Directory -Path $outputRoot -Force
}

# The agent runs, each in its own empty folder. The packaged module goes first on PSModulePath, so
# the agent's pwsh imports this repository's Bylaw.
$runs = foreach ($entry in $cases) {
    foreach ($armName in $arms) {
        [pscustomobject]@{ Case = $entry; Arm = $armName; Folder = Join-Path $outputRoot "$armName/$($entry.Name)" }
    }
}
# With -Resume, a run that finished is kept, and one that stopped or never ran starts again in an
# empty folder.
$pending = @(foreach ($run in $runs) {
        $transcript = "$($run.Folder).agent.json"
        if ($Resume -and (Test-Path -LiteralPath $transcript)) {
            if (-not (Get-EvaluationStop -Output (Get-Content -LiteralPath $transcript -Raw))) {
                continue
            }
            Remove-Item -LiteralPath $transcript
            if (Test-Path -LiteralPath $run.Folder) {
                Remove-Item -LiteralPath $run.Folder -Recurse -Force
            }
        }
        $run
    })
Write-Information "Running $($pending.Count) of $(@($runs).Count) run(s), $($cases.Count) built-in(s) x $($arms.Count) arm(s), into $outputRoot." -InformationAction Continue
$helpers = Join-Path $PSScriptRoot 'SkillEvaluation.ps1'
# Each agent works in a folder under the system's temporary folder, outside this repository: the arm
# with the skill loads the repository as a plugin, and Claude Code refuses to write inside a
# plugin's own folder. What the agent wrote is copied to the run's folder in out/eval afterwards.
$workRoot = Join-Path ([System.IO.Path]::GetTempPath()) "bylaw-eval/$(Split-Path -Leaf $outputRoot)"
$modulePath = $packaged + [System.IO.Path]::PathSeparator + $env:PSModulePath
$pending | ForEach-Object -ThrottleLimit $ThrottleLimit -Parallel {
    . $using:helpers
    $run = $_
    $work = Join-Path $using:workRoot "$($run.Arm)/$($run.Case.Name)"
    if (Test-Path -LiteralPath $work) {
        Remove-Item -LiteralPath $work -Recurse -Force
    }
    $null = New-Item -ItemType Directory -Path $work -Force
    $null = New-Item -ItemType Directory -Path $run.Folder -Force
    $prompt = Get-EvaluationPrompt -Definition $run.Case.Definition
    $arguments = Get-EvaluationAgentArgument -Prompt $prompt -WithSkill:($run.Arm -eq 'WithSkill') -Model $using:Model -MaxTurns $using:MaxTurns -MaxBudgetUsd $using:MaxBudgetUsd
    $env:PSModulePath = $using:modulePath
    Push-Location -LiteralPath $work
    try {
        $output = & claude @arguments 2>&1 | Out-String
    }
    finally {
        Pop-Location
    }
    Copy-Item -Path (Join-Path $work '*') -Destination $run.Folder -Recurse -Force
    Remove-Item -LiteralPath $work -Recurse -Force
    # Kept beside the run's folder, so the agent's files are only what it wrote.
    Set-Content -LiteralPath "$($run.Folder).agent.json" -Value $output -Encoding utf8NoBOM
    Write-Information "$($run.Arm) $($run.Case.Name): done." -InformationAction Continue
}

# Scoring, one run at a time, in this session's module.
$results = foreach ($run in $runs) {
    $output = Get-Content -LiteralPath "$($run.Folder).agent.json" -Raw -ErrorAction SilentlyContinue
    $stopped = Get-EvaluationStop -Output $output
    $agent = if (-not $stopped -or $stopped -like 'The agent stopped*') { try { $output | ConvertFrom-Json -AsHashtable } catch { $null } }
    $score = Measure-EvaluationAnswer -Expected $run.Case.Definition -Folder $run.Folder -Module $module
    [pscustomobject]@{
        Name        = $run.Case.Name
        DisplayName = $run.Case.DisplayName
        Kind        = $run.Case.Kind
        Arm         = $run.Arm
        Stopped     = $stopped
        SameRule    = $score.SameRule
        SameEffect  = $score.SameEffect
        SameMode    = $score.SameMode
        Compiled    = $score.Compiled
        Restricted  = $score.Restricted
        Warnings    = $score.Warnings
        Result      = $score.Result
        Differences = $score.Differences
        Error       = $score.Error
        Turns       = if ($agent) { $agent['num_turns'] } else { $null }
        CostUsd     = if ($agent -and $agent['total_cost_usd']) { [double] $agent['total_cost_usd'] } else { 0 }
    }
}

$manifest = Import-PowerShellDataFile -LiteralPath (Join-Path $packaged 'Bylaw/Bylaw.psd1')
$run = @{
    Date         = (Get-Date -Format 'yyyy-MM-dd')
    BylawVersion = $manifest.ModuleVersion
    Commit       = (git -C $repositoryRoot rev-parse --short HEAD)
    Model        = if ($Model) { $Model } else { 'Claude Code''s default' }
}
@{ Run = $run; Results = @($results) } | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath (Join-Path $outputRoot 'results.json') -Encoding utf8NoBOM
$summary = Format-EvaluationSummary -Results @($results) -Run $run
Set-Content -LiteralPath (Join-Path $outputRoot 'summary.md') -Value $summary -Encoding utf8NoBOM -NoNewline
Write-Information "Wrote $(Join-Path $outputRoot 'summary.md')." -InformationAction Continue
foreach ($group in @($results | Group-Object Arm)) {
    $answered = @($group.Group | Where-Object { -not $_.Stopped })
    Write-Information "$($group.Name): $(@($answered | Where-Object SameRule).Count) of $($answered.Count) built-ins written with the same rule." -InformationAction Continue
}
$stoppedCount = @($results | Where-Object Stopped).Count
if ($stoppedCount -gt 0) {
    Write-Warning "$stoppedCount run(s) stopped before answering, such as at a usage limit, and are left out. Finish them later with: -Resume '$outputRoot', and the same -Case and -Arm."
}
