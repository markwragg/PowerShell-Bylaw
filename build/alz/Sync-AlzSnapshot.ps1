#Requires -Version 7.2
<#
.SYNOPSIS
    Pins the Azure Landing Zones Library's latest commit, when it has moved, and records what
    changes (ADR-0042).

.DESCRIPTION
    Compares the library's latest commit with the one pinned in tests/Alz/snapshot.json. When they
    differ, it pins the latest with Update-AlzSnapshot.ps1 (which stops unless the licence is
    still MIT), records the new results and converted files with Get-AlzCoverage.ps1
    -UpdateBaseline, updates the coverage totals in README.md, and writes a pull request
    description to out/alz-sync.md: the definitions added, removed and changed, and every status
    that changed, worse ones first.

    The scheduled workflow .github/workflows/alz-sync.yml runs it and opens a pull request for a
    person to review. It can also be run locally.

    Returns an object with Changed, Commit, ShortCommit, Date and BodyPath. In GitHub Actions it
    also writes them to GITHUB_OUTPUT.

.PARAMETER Commit
    The commit, branch or tag to compare with the pinned one. Defaults to main.

.EXAMPLE
    ./build/alz/Sync-AlzSnapshot.ps1
#>
[CmdletBinding()]
param(
    [string] $Commit = 'main'
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$root = (Resolve-Path (Join-Path $PSScriptRoot '../..')).ProviderPath
$alz = Join-Path $root 'tests/Alz'
$out = Join-Path $root 'out'
$utf8 = [System.Text.UTF8Encoding]::new($false)

function Write-ActionOutput {
    param([Parameter(Mandatory)] [System.Collections.IDictionary] $Values)
    if ($env:GITHUB_OUTPUT) {
        foreach ($entry in $Values.GetEnumerator()) {
            Add-Content -LiteralPath $env:GITHUB_OUTPUT -Value "$($entry.Key)=$($entry.Value)"
        }
    }
}

function Get-FileHashSet {
    # Definition file -> SHA-256 of its content, to tell changed definitions from unchanged ones.
    param([Parameter(Mandatory)] [string] $Path)
    $hashes = @{}
    foreach ($folder in 'policy_definitions', 'policy_set_definitions') {
        foreach ($file in Get-ChildItem -LiteralPath (Join-Path $Path $folder) -File -Filter '*.json') {
            $hashes["$folder/$($file.Name)"] = (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash
        }
    }
    $hashes
}

# A generic client name: GitHub asks API clients for one. GITHUB_TOKEN, if set, raises the rate limit.
$snapshot = Get-Content -Raw -LiteralPath (Join-Path $alz 'snapshot.json') | ConvertFrom-Json
$headers = @{ 'User-Agent' = 'bylaw-alz-sync'; Accept = 'application/vnd.github+json' }
if ($env:GITHUB_TOKEN) {
    $headers['Authorization'] = "Bearer $env:GITHUB_TOKEN"
}
$latest = (Invoke-RestMethod -Headers $headers -Uri "https://api.github.com/repos/$($snapshot.repository)/commits/$Commit").sha

if ($latest -eq $snapshot.commit) {
    Write-Information -InformationAction Continue "The pinned copy is already at $($snapshot.repository)'s latest commit, $($latest.Substring(0, 7))."
    Write-ActionOutput -Values ([ordered]@{ changed = 'false' })
    return [pscustomobject]@{ Changed = $false; Commit = $latest; ShortCommit = $latest.Substring(0, 7); Date = $snapshot.date; BodyPath = $null }
}

# What the pinned copy has now, to compare with after the update.
$oldBaseline = (Get-Content -Raw -LiteralPath (Join-Path $alz 'baseline.json') | ConvertFrom-Json -AsHashtable).definitions
$oldHashes = Get-FileHashSet -Path $alz
$oldCommit = $snapshot.commit

& (Join-Path $PSScriptRoot 'Update-AlzSnapshot.ps1') -Commit $latest -Destination $alz -Confirm:$false
$results = @(& (Join-Path $PSScriptRoot 'Get-AlzCoverage.ps1') -UpdateBaseline -PassThru -InformationAction SilentlyContinue)
$snapshot = Get-Content -Raw -LiteralPath (Join-Path $alz 'snapshot.json') | ConvertFrom-Json
$newHashes = Get-FileHashSet -Path $alz
$short = $latest.Substring(0, 7)

# The README's coverage section: the pinned commit, and the totals.
$counts = @{}
foreach ($kind in 'Policy', 'Initiative') {
    $rows = @($results | Where-Object Kind -EQ $kind)
    $counts[$kind] = [pscustomobject]@{
        Total       = $rows.Count
        Converted   = @($rows | Where-Object Status -NE 'Failed').Count
        EscapeHatch = @($rows | Where-Object Status -EQ 'EscapeHatch').Count
        Failed      = @($rows | Where-Object Status -EQ 'Failed').Count
    }
}
$totalLine = {
    param($Count, [string] $Noun)
    $line = "- $($Count.Converted) of $($Count.Total) $Noun converted"
    if ($Count.EscapeHatch -gt 0) {
        $line += " ($($Count.EscapeHatch) with ``Condition``)"
    }
    if ($Count.Failed -gt 0) {
        $line += ", $($Count.Failed) not converted"
    }
    $line
}
$readmePath = Join-Path $root 'README.md'
$readme = [System.IO.File]::ReadAllText($readmePath)
$readme = [regex]::Replace($readme, '(?m)^- \d+ of \d+ policy definitions converted.*$', (& $totalLine $counts['Policy'] 'policy definitions'))
$readme = [regex]::Replace($readme, '(?m)^- \d+ of \d+ initiatives converted.*$', (& $totalLine $counts['Initiative'] 'initiatives'))
$readme = [regex]::Replace($readme, '(Azure-Landing-Zones-Library\)), at `[0-9a-f]{7}` \(\d{4}-\d{2}-\d{2}\)', "`$1, at ``$short`` ($($snapshot.date))")
[System.IO.File]::WriteAllText($readmePath, $readme, $utf8)

# What changed, for the pull request description.
$added = @($newHashes.Keys | Where-Object { -not $oldHashes.ContainsKey($_) } | Sort-Object)
$removed = @($oldHashes.Keys | Where-Object { -not $newHashes.ContainsKey($_) } | Sort-Object)
$changed = @($newHashes.Keys | Where-Object { $oldHashes.ContainsKey($_) -and $oldHashes[$_] -ne $newHashes[$_] } | Sort-Object)
$rank = @{ Failed = 0; EscapeHatch = 1; Converted = 2 }
$statusChanges = @(foreach ($row in $results) {
        $before = if ($oldBaseline.Contains($row.File)) { $oldBaseline[$row.File] } else { $null }
        if ($before -and $before -ne $row.Status) {
            [pscustomobject]@{ File = $row.File; Before = $before; After = $row.Status; Worse = $rank[$row.Status] -lt $rank[$before] }
        }
    })
$newFailures = @($results | Where-Object { $_.Status -eq 'Failed' -and ($_.File -in $added -or @($statusChanges | Where-Object File -EQ $_.File).Count -gt 0) })

$repoUrl = "https://github.com/$($snapshot.repository)"
$lines = [System.Collections.Generic.List[string]]::new()
$lines.Add("Pins the [Azure Landing Zones Library]($repoUrl) at [``$short``]($repoUrl/tree/$latest) ($($snapshot.date)), up from ``$($oldCommit.Substring(0, 7))``: [what changed upstream]($repoUrl/compare/$oldCommit...$latest). Opened by the weekly ALZ sync (ADR-0042).")
$lines.Add('')
$lines.Add('## Coverage')
$lines.Add('')
$lines.Add((& $totalLine $counts['Policy'] 'policy definitions'))
$lines.Add((& $totalLine $counts['Initiative'] 'initiatives'))
$lines.Add('')
$lines.Add('## Definitions')
$lines.Add('')
$lines.Add("- Added: $($added.Count)")
$lines.Add("- Removed: $($removed.Count)")
$lines.Add("- Changed: $($changed.Count)")
foreach ($group in @(@('Added', $added), @('Removed', $removed))) {
    if ($group[1].Count -gt 0) {
        $lines.Add('')
        $lines.Add("$($group[0]):")
        $lines.Add('')
        foreach ($file in $group[1]) {
            $lines.Add("- ``$file``")
        }
    }
}
if ($statusChanges.Count -gt 0) {
    $lines.Add('')
    $lines.Add('## Status changes')
    $lines.Add('')
    $lines.Add('| Definition | Before | After |')
    $lines.Add('|---|---|---|')
    foreach ($change in $statusChanges | Sort-Object @{ Expression = 'Worse'; Descending = $true }, File) {
        $after = if ($change.Worse) { "**$($change.After)** (worse)" } else { $change.After }
        $lines.Add("| ``$($change.File)`` | $($change.Before) | $after |")
    }
}
if ($newFailures.Count -gt 0) {
    $lines.Add('')
    $lines.Add('## Not converted')
    $lines.Add('')
    foreach ($row in $newFailures) {
        $why = ($row.Problems | ForEach-Object { "$($_.Code): $($_.Message)" }) -join ' '
        $lines.Add("- ``$($row.File)``: $why")
    }
}
$lines.Add('')
$lines.Add('## Before merging')
$lines.Add('')
$lines.Add('- [ ] The licence is still MIT, with the same copyright line (`tests/Alz/THIRD-PARTY-NOTICES.md`). The sync stops if GitHub reports another licence, but a person should read the diff.')
$lines.Add('- [ ] Review the converted files in `tests/Alz/converted`, and any status that got worse.')
$lines.Add('- [ ] Check the README coverage section reads right for these totals.')
$lines.Add('- [ ] CI passed. Pull requests opened by the workflow token don''t start CI themselves, so the workflow starts it on the branch; the results show here.')

$null = New-Item -ItemType Directory -Path $out -Force
$bodyPath = Join-Path $out 'alz-sync.md'
[System.IO.File]::WriteAllText($bodyPath, ($lines -join "`n") + "`n", $utf8)
Write-Information -InformationAction Continue "Pinned $short. Added $($added.Count), removed $($removed.Count), changed $($changed.Count); $($statusChanges.Count) status change(s). Description: $bodyPath"

Write-ActionOutput -Values ([ordered]@{ changed = 'true'; commit = $latest; short = $short; date = $snapshot.date; body = $bodyPath })
[pscustomobject]@{ Changed = $true; Commit = $latest; ShortCommit = $short; Date = $snapshot.date; BodyPath = $bodyPath }
