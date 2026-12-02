# Runs Microsoft's azure-policy-linter over what Bylaw builds, for build.ps1 -Task Lint (#76).
# Dot-source it. Advisory: the linter is never a dependency of the module, which stays pure
# PowerShell. It fails only on what Bylaw is responsible for:
#   - a finding from a structural rule, about how a condition is written, which Bylaw writes;
#   - an Error-severity finding that isn't in build/lint/baseline.json.
# Everything else is reported, in out/lint/lint-report.md and the GitHub job summary.

# The pinned linter. Its exit code doesn't reflect findings, so results are read from -o.
$script:PolicyLinterPackage = 'Microsoft.Azure.Policy.PolicyLinter.Cli'
$script:PolicyLinterVersion = '0.11.1'

# Rules about how conditions are written. Bylaw writes the conditions, so its output should never
# trigger them: a finding is a Bylaw bug, not a choice in the policy.
$script:PolicyLintStructuralRules = @(
    'implicit-array-enumeration'
    'unnecessary-quantifier-wrapper'
    'nested-same-type-quantifiers-should-be-flattened'
    'type-condition-first-in-allof'
)

function Get-PolicyLinterPath {
    # The linter executable: policylinter on the PATH, or the pinned version installed into
    # out/tools/policylinter with dotnet tool install.
    param([Parameter(Mandatory)] [string] $ToolPath)

    $onPath = Get-Command -Name 'policylinter' -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($onPath) {
        return $onPath.Source
    }
    $installed = Get-ChildItem -Path $ToolPath -Filter 'policylinter*' -File -ErrorAction SilentlyContinue | Where-Object { $_.Name -in 'policylinter', 'policylinter.exe' } | Select-Object -First 1
    if (-not $installed) {
        if (-not (Get-Command -Name 'dotnet' -ErrorAction SilentlyContinue)) {
            throw 'The Lint task needs the .NET SDK, to install azure-policy-linter. Install .NET 8 or later.'
        }
        & dotnet tool install $script:PolicyLinterPackage --version $script:PolicyLinterVersion --tool-path $ToolPath | Out-Null
        if ($LASTEXITCODE -ne 0) {
            throw "dotnet tool install $script:PolicyLinterPackage $script:PolicyLinterVersion failed."
        }
        $installed = Get-ChildItem -Path $ToolPath -File | Where-Object { $_.Name -in 'policylinter', 'policylinter.exe' } | Select-Object -First 1
    }
    $installed.FullName
}

function Get-PolicyLintExampleFile {
    # The examples' compiled policy definitions: not initiatives, deployment templates or bylaw.json,
    # which the linter doesn't read.
    param([Parameter(Mandatory)] [string] $RepositoryRoot)

    $examples = Join-Path $RepositoryRoot 'examples'
    Get-ChildItem -Path $examples -Filter '*.json' -Recurse -File | Where-Object {
        $relative = [System.IO.Path]::GetRelativePath($examples, $_.FullName).Replace('\', '/')
        if ($relative -match '(^|/)templates/' -or $_.Name -eq 'bylaw.json') {
            return $false
        }
        $json = Get-Content -Path $_.FullName -Raw | ConvertFrom-Json -AsHashtable
        $properties = if ($json.ContainsKey('properties')) { $json['properties'] } else { $json }
        $properties -is [System.Collections.IDictionary] -and $properties.ContainsKey('policyRule')
    } | Sort-Object FullName
}

function Invoke-PolicyLinter {
    # The linter's findings for some files, one object per finding, with Set and File relative to
    # -Root so they compare across machines.
    param(
        [Parameter(Mandatory)] [string] $Linter,
        [Parameter(Mandatory)] [string] $Set,
        [Parameter(Mandatory)] [string] $Root,
        [Parameter(Mandatory)] [string[]] $Path,
        [Parameter(Mandatory)] [string] $ResultPath
    )

    Remove-Item -LiteralPath $ResultPath -ErrorAction SilentlyContinue
    $previous = $env:DOTNET_ROLL_FORWARD
    # It targets .NET 8; this lets it run where only a newer runtime is installed.
    $env:DOTNET_ROLL_FORWARD = 'Major'
    try {
        & $Linter @Path -o $ResultPath | Out-Null
    }
    finally {
        $env:DOTNET_ROLL_FORWARD = $previous
    }
    if (-not (Test-Path -LiteralPath $ResultPath)) {
        throw "azure-policy-linter wrote no results for $Set."
    }
    $results = Get-Content -Path $ResultPath -Raw | ConvertFrom-Json -AsHashtable
    foreach ($file in $results.Keys) {
        $relative = [System.IO.Path]::GetRelativePath($Root, [System.IO.Path]::GetFullPath($file)).Replace('\', '/')
        foreach ($finding in @($results[$file])) {
            [pscustomobject]@{
                Set      = $Set
                File     = $relative
                Rule     = [string] $finding['ruleIdentifier']
                Severity = [string] $finding['severity']
                Path     = [string] $finding['path']
                Line     = $finding['lineNumber']
                Message  = [string] $finding['description']
            }
        }
    }
}

function Get-PolicyLintKey {
    # What identifies a finding in the baseline: its set, file, rule and JSON path, not its line,
    # which moves when unrelated lines do.
    param([Parameter(Mandatory)] [object] $Finding)
    "$($Finding.Set)|$($Finding.File)|$($Finding.Rule)|$($Finding.Path)"
}

function Get-PolicyLintFailure {
    # The findings that fail the check, each with Reason and Finding: any structural rule, and an
    # Error whose key isn't in -Accepted, the baseline.
    param(
        [Parameter(Mandatory)] [AllowEmptyCollection()] [object[]] $Findings,
        [AllowEmptyCollection()] [string[]] $Accepted = @()
    )

    foreach ($finding in $Findings) {
        if ($finding.Rule -in $script:PolicyLintStructuralRules) {
            [pscustomobject]@{ Reason = 'Structural rule'; Finding = $finding }
        }
        elseif ($finding.Severity -eq 'Error' -and (Get-PolicyLintKey -Finding $finding) -notin $Accepted) {
            [pscustomobject]@{ Reason = 'New Error'; Finding = $finding }
        }
    }
}

function Format-PolicyLintReport {
    # The Markdown report: what failed, then findings per rule for each set.
    param(
        [Parameter(Mandatory)] [AllowEmptyCollection()] [object[]] $Findings,
        [Parameter(Mandatory)] [AllowEmptyCollection()] [object[]] $Failures,
        [AllowEmptyCollection()] [object[]] $Original = @(),
        [Parameter(Mandatory)] [hashtable] $FileCounts
    )

    $lines = [System.Collections.Generic.List[string]]::new()
    $lines.Add("# azure-policy-linter $script:PolicyLinterVersion")
    $lines.Add('')
    $lines.Add('Advisory (#76): it fails only on a structural rule, which Bylaw is responsible for, or on an Error not in `build/lint/baseline.json`.')
    $lines.Add('')
    if ($Failures.Count) {
        $lines.Add("## Failures ($($Failures.Count))")
        $lines.Add('')
        foreach ($failure in $Failures) {
            $lines.Add("- **$($failure.Reason):** ``$($failure.Finding.File)`` line $($failure.Finding.Line), ``$($failure.Finding.Rule)`` at ``$($failure.Finding.Path)``: $($failure.Finding.Message)")
        }
    }
    else {
        $lines.Add('No failures.')
    }
    foreach ($set in $FileCounts.Keys | Sort-Object) {
        $inSet = @($Findings | Where-Object Set -EQ $set)
        $lines.Add('')
        $lines.Add("## $set ($($FileCounts[$set]) files, $($inSet.Count) findings)")
        $lines.Add('')
        $compare = $set -eq 'ALZ built' -and $Original.Count
        if ($compare) {
            $lines.Add('Beside the ALZ originals, so the rules where Bylaw adds or removes findings show.')
            $lines.Add('')
            $lines.Add('| Rule | Severity | Built | Originals |')
            $lines.Add('|---|---|---:|---:|')
        }
        else {
            $lines.Add('| Rule | Severity | Findings |')
            $lines.Add('|---|---|---:|')
        }
        $rules = @($inSet + @(if ($compare) { $Original }) | Group-Object Rule | Sort-Object Name)
        foreach ($rule in $rules) {
            $severity = ($rule.Group | Select-Object -First 1).Severity
            $built = @($inSet | Where-Object Rule -EQ $rule.Name).Count
            if ($compare) {
                $before = @($Original | Where-Object Rule -EQ $rule.Name).Count
                $lines.Add("| $($rule.Name) | $severity | $built | $before |")
            }
            else {
                $lines.Add("| $($rule.Name) | $severity | $built |")
            }
        }
    }
    ($lines -join "`n") + "`n"
}

function Invoke-BylawPolicyLint {
    # Lints the examples and the Azure Landing Zones round trip; writes out/lint. Returns the
    # failures. -UpdateBaseline accepts the current Error findings instead of failing on them.
    param(
        [Parameter(Mandatory)] [string] $RepositoryRoot,
        [Parameter(Mandatory)] [string] $OutputPath,
        [switch] $UpdateBaseline
    )

    $null = New-Item -ItemType Directory -Path $OutputPath -Force
    $linter = Get-PolicyLinterPath -ToolPath (Join-Path (Split-Path $OutputPath -Parent) 'tools/policylinter')

    # The ALZ round trip: what Bylaw builds from the converted Library, beside the originals.
    $built = Join-Path $OutputPath 'alz-built'
    Remove-Item -LiteralPath $built -Recurse -Force -ErrorAction SilentlyContinue
    Import-Module -Name (Join-Path $RepositoryRoot 'src/Bylaw.psd1') -Force
    $null = Build-Bylaw -Path (Join-Path $RepositoryRoot 'tests/Alz/converted/policy_definitions') -OutputPath $built -Format PlainJson -AllowUnknownAlias -WarningAction SilentlyContinue
    $builtFiles = @(Get-ChildItem -Path $built -Filter '*.json' -File | Sort-Object Name)
    $originalFiles = @(Get-ChildItem -Path (Join-Path $RepositoryRoot 'tests/Alz/policy_definitions') -Filter '*.json' -File | Sort-Object Name)
    $exampleFiles = @(Get-PolicyLintExampleFile -RepositoryRoot $RepositoryRoot)

    $findings = @(
        Invoke-PolicyLinter -Linter $linter -Set 'Examples' -Root $RepositoryRoot -Path $exampleFiles.FullName -ResultPath (Join-Path $OutputPath 'examples.json')
        Invoke-PolicyLinter -Linter $linter -Set 'ALZ built' -Root $built -Path $builtFiles.FullName -ResultPath (Join-Path $OutputPath 'alz-built.json')
    )
    $original = @(Invoke-PolicyLinter -Linter $linter -Set 'ALZ originals' -Root $RepositoryRoot -Path $originalFiles.FullName -ResultPath (Join-Path $OutputPath 'alz-originals.json'))

    $baselinePath = Join-Path $RepositoryRoot 'build/lint/baseline.json'
    $errors = @($findings | Where-Object Severity -EQ 'Error')
    if ($UpdateBaseline) {
        $keys = @($errors | ForEach-Object { Get-PolicyLintKey -Finding $_ } | Sort-Object -Unique)
        $document = [ordered]@{ linter = $script:PolicyLinterVersion; errors = $keys }
        # LF, as the repository requires: ConvertTo-Json writes CRLF on Windows.
        (($document | ConvertTo-Json -Depth 5) -replace "`r`n", "`n") + "`n" | Set-Content -Path $baselinePath -Encoding utf8NoBOM -NoNewline
        Write-Information "Wrote $($keys.Count) accepted Error finding(s) to build/lint/baseline.json." -InformationAction Continue
    }
    $accepted = if (Test-Path -LiteralPath $baselinePath) { @((Get-Content -Path $baselinePath -Raw | ConvertFrom-Json).errors) } else { @() }

    $failures = @(Get-PolicyLintFailure -Findings $findings -Accepted $accepted)

    $counts = @{ 'Examples' = $exampleFiles.Count; 'ALZ built' = $builtFiles.Count }
    $report = Format-PolicyLintReport -Findings $findings -Failures $failures -Original $original -FileCounts $counts
    Set-Content -Path (Join-Path $OutputPath 'lint-report.md') -Value $report -Encoding utf8NoBOM -NoNewline
    if ($env:GITHUB_STEP_SUMMARY) {
        Add-Content -Path $env:GITHUB_STEP_SUMMARY -Value $report -Encoding utf8NoBOM
    }
    Write-Information ("Lint: {0} example and {1} ALZ files, {2} findings, {3} failure(s). Report: {4}" -f $exampleFiles.Count, $builtFiles.Count, $findings.Count, $failures.Count, (Join-Path $OutputPath 'lint-report.md')) -InformationAction Continue
    $failures
}
