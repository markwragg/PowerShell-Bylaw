#Requires -Version 7.2
<#
.SYNOPSIS
    Converts the pinned Azure Landing Zones Library copy with ConvertTo-Bylaw and reports the
    results (ADR-0042).

.DESCRIPTION
    Converts every policy definition and policy set definition in tests/Alz, and reports each one's
    status: Converted, EscapeHatch (with the conditions written with Condition) or Failed (with its
    diagnostics). Every Converted and EscapeHatch result has been proven equivalent to its input.

    Writes out/alz-coverage.md and out/alz-coverage.json, and prints the totals for the README.
    With -UpdateBaseline, it also records the statuses in tests/Alz/baseline.json, and writes each
    converted file, with its templates, under tests/Alz/converted, which tests/Alz/Alz.Tests.ps1
    checks.

.PARAMETER Path
    The copy to convert. Defaults to tests/Alz.

.PARAMETER Latest
    Converts the library's latest commit instead, fetched into out/alz-latest with
    Update-AlzSnapshot.ps1, to see what an update would change before pinning it.

.PARAMETER OutputPath
    Where to write the report. Defaults to out.

.PARAMETER UpdateBaseline
    Records the statuses in the copy's baseline.json, and replaces its converted folder.

.PARAMETER NoReport
    Writes no report; with -PassThru, only returns the results. The baseline test uses this.

.PARAMETER PassThru
    Returns one result per definition.

.EXAMPLE
    ./build/alz/Get-AlzCoverage.ps1 -UpdateBaseline
#>
[CmdletBinding()]
param(
    [string] $Path = (Join-Path $PSScriptRoot '../../tests/Alz'),

    [switch] $Latest,

    [string] $OutputPath = (Join-Path $PSScriptRoot '../../out'),

    [switch] $UpdateBaseline,

    [switch] $NoReport,

    [switch] $PassThru
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

if ($Latest) {
    if ($UpdateBaseline) {
        throw '-UpdateBaseline records the pinned copy. Pin the latest commit with Update-AlzSnapshot.ps1 first.'
    }
    $Path = Join-Path $OutputPath 'alz-latest'
    & (Join-Path $PSScriptRoot 'Update-AlzSnapshot.ps1') -Commit main -Destination $Path
}
$Path = (Resolve-Path -LiteralPath $Path).ProviderPath

function ConvertTo-AlzFileText {
    # Text as committed: LF line endings and one final newline.
    param([Parameter(Mandatory)] [AllowEmptyString()] [string] $Text)

    $Text.Replace("`r`n", "`n").TrimEnd("`n") + "`n"
}

Import-Module -Name (Join-Path $PSScriptRoot '../../src/Bylaw.psd1') -Force
$folders = @('policy_definitions', 'policy_set_definitions' | ForEach-Object { Join-Path $Path $_ })
# Failures are in the results; as errors and warnings they would only repeat them.
$converted = @(ConvertTo-Bylaw -Path $folders -WarningAction SilentlyContinue -ErrorAction SilentlyContinue)

$results = foreach ($item in $converted | Sort-Object Source) {
    $relative = [System.IO.Path]::GetRelativePath($Path, $item.Source).Replace('\', '/')
    $kind = if ($relative.StartsWith('policy_set_definitions/')) { 'Initiative' } else { 'Policy' }
    $conditions = @(if ($item.Status -eq 'EscapeHatch') {
            $item.Script -split "`n" | Where-Object { $_ -match '^\s*Condition ' } | ForEach-Object { $_.Trim() }
        })
    $problems = @($item.Diagnostics | Where-Object { [string] $_.Severity -eq 'Error' } | ForEach-Object { [pscustomobject]@{ Code = $_.Code; Message = $_.Message } })
    # What Build-Bylaw would warn about in the converted file (BYL6009).
    $warnings = @($item.Diagnostics | Where-Object Code -EQ 'BYL6009' | ForEach-Object { $_.Message })
    # The converted file and its DeployIfNotExists templates, by their path in the copy, as committed
    # under converted/ (ADR-0042). Nothing for a definition that didn't convert.
    $files = [ordered]@{}
    if ($item.Script) {
        $folder = "converted/$(Split-Path -Parent $relative)"
        $files["$folder/$($item.Name).bylaw.ps1"] = ConvertTo-AlzFileText -Text $item.Script
        foreach ($template in $item.Templates.GetEnumerator()) {
            $files["$folder/$($template.Key)"] = ConvertTo-AlzFileText -Text $template.Value
        }
    }
    [pscustomobject]@{
        File       = $relative
        Name       = $item.Name
        Kind       = $kind
        Status     = $item.Status
        Conditions = $conditions
        Problems   = $problems
        Warnings   = $warnings
        Files      = $files
    }
}
$results = @($results)

$snapshotFile = Join-Path $Path 'snapshot.json'
$snapshot = if (Test-Path -LiteralPath $snapshotFile) { Get-Content -Raw -LiteralPath $snapshotFile | ConvertFrom-Json } else { $null }
$count = { param($Kind, $Status) @($results | Where-Object { $_.Kind -eq $Kind -and (-not $Status -or $_.Status -eq $Status) }).Count }
$totals = [ordered]@{}
foreach ($kind in 'Policy', 'Initiative') {
    $totals[$kind] = [ordered]@{
        Total       = & $count $kind $null
        Converted   = & $count $kind 'Converted'
        EscapeHatch = & $count $kind 'EscapeHatch'
        Failed      = & $count $kind 'Failed'
    }
}
$summary = foreach ($kind in 'Policy', 'Initiative') {
    $t = $totals[$kind]
    $noun = if ($kind -eq 'Policy') { 'policy definitions' } else { 'initiatives' }
    "$($t.Converted + $t.EscapeHatch) of $($t.Total) $noun converted ($($t.EscapeHatch) with Condition), $($t.Failed) not converted"
}
$commitText = if ($snapshot) { "$($snapshot.repository) at $($snapshot.commit.Substring(0, 7)) ($($snapshot.date))" } else { $Path }

if (-not $NoReport) {
    $null = New-Item -ItemType Directory -Path $OutputPath -Force
    $report = [ordered]@{ source = $commitText; totals = $totals; definitions = @($results | Select-Object -ExcludeProperty Files) }
    [System.IO.File]::WriteAllText((Join-Path $OutputPath 'alz-coverage.json'), (($report | ConvertTo-Json -Depth 8) -replace "`r`n", "`n") + "`n", [System.Text.UTF8Encoding]::new($false))

    $lines = [System.Collections.Generic.List[string]]::new()
    $lines.Add('# ALZ coverage')
    $lines.Add('')
    $lines.Add("ConvertTo-Bylaw on the Azure Landing Zones Library, $commitText (ADR-0042). Every converted definition is proven equivalent to its input.")
    $lines.Add('')
    foreach ($line in $summary) {
        $lines.Add("- $line")
    }
    foreach ($status in 'Failed', 'EscapeHatch') {
        $rows = @($results | Where-Object Status -EQ $status)
        if ($rows.Count -eq 0) {
            continue
        }
        $lines.Add('')
        $lines.Add($(if ($status -eq 'Failed') { '## Not converted' } else { '## Converted with Condition' }))
        $lines.Add('')
        $lines.Add('| Definition | Kind | Why |')
        $lines.Add('|---|---|---|')
        foreach ($row in $rows) {
            $why = if ($status -eq 'Failed') { ($row.Problems | ForEach-Object { "$($_.Code): $($_.Message)" }) -join '<br>' } else { "$($row.Conditions.Count) condition(s)" }
            $lines.Add("| ``$($row.File)`` | $($row.Kind) | $($why.Replace('|', '\|')) |")
        }
    }
    $warned = @($results | Where-Object { $_.Warnings.Count -gt 0 })
    if ($warned.Count -gt 0) {
        $lines.Add('')
        $lines.Add('## Converted with build warnings')
        $lines.Add('')
        $lines.Add('| Definition | Warnings |')
        $lines.Add('|---|---|')
        foreach ($row in $warned) {
            $text = ($row.Warnings | ForEach-Object { $_ -replace '^The converted file compiles with a warning ', '' }) -join '<br>'
            $lines.Add("| ``$($row.File)`` | $($text.Replace('|', '\|')) |")
        }
    }
    [System.IO.File]::WriteAllText((Join-Path $OutputPath 'alz-coverage.md'), ($lines -join "`n") + "`n", [System.Text.UTF8Encoding]::new($false))
    Write-Information -InformationAction Continue "Wrote $(Join-Path $OutputPath 'alz-coverage.md') and alz-coverage.json."
}

if ($UpdateBaseline) {
    $statuses = [ordered]@{}
    foreach ($row in $results) {
        $statuses[$row.File] = $row.Status
    }
    $baseline = [ordered]@{ commit = $(if ($snapshot) { $snapshot.commit } else { $null }); totals = $totals; definitions = $statuses }
    [System.IO.File]::WriteAllText((Join-Path $Path 'baseline.json'), (($baseline | ConvertTo-Json -Depth 5) -replace "`r`n", "`n") + "`n", [System.Text.UTF8Encoding]::new($false))

    # The converted files, replaced as a whole so that none is left from an earlier run.
    $convertedRoot = Join-Path $Path 'converted'
    if (Test-Path -LiteralPath $convertedRoot) {
        Remove-Item -LiteralPath $convertedRoot -Recurse -Force
    }
    $fileCount = 0
    foreach ($row in $results) {
        foreach ($file in $row.Files.GetEnumerator()) {
            $target = Join-Path $Path $file.Key
            $null = New-Item -ItemType Directory -Path (Split-Path -Parent $target) -Force
            [System.IO.File]::WriteAllText($target, $file.Value, [System.Text.UTF8Encoding]::new($false))
            $fileCount++
        }
    }
    Write-Information -InformationAction Continue "Updated $(Join-Path $Path 'baseline.json') and the $fileCount files in $convertedRoot. Copy the totals into the README:"
}
if (-not $NoReport -or $UpdateBaseline) {
    foreach ($line in $summary) {
        Write-Information -InformationAction Continue "  $line"
    }
}
if ($PassThru) {
    $results
}
