# Shared by the scheduled syncs that re-convert the pinned Azure Landing Zones Library copy: the
# ALZ sync (Sync-AlzSnapshot.ps1, ADR-0042) and the data refresh (build/data/Sync-BylawData.ps1,
# ADR-0046). Dot-source it.

function Write-ActionOutput {
    # Step outputs for GitHub Actions; nothing outside Actions.
    param([Parameter(Mandatory)] [System.Collections.IDictionary] $Values)
    if ($env:GITHUB_OUTPUT) {
        foreach ($entry in $Values.GetEnumerator()) {
            Add-Content -LiteralPath $env:GITHUB_OUTPUT -Value "$($entry.Key)=$($entry.Value)"
        }
    }
}

function Get-AlzCoverageCount {
    # Kind (Policy, Initiative) -> Total, Converted, EscapeHatch and Failed, from Get-AlzCoverage.ps1 -PassThru.
    param([Parameter(Mandatory)] [AllowEmptyCollection()] [object[]] $Results)
    $counts = @{}
    foreach ($kind in 'Policy', 'Initiative') {
        $rows = @($Results | Where-Object Kind -EQ $kind)
        $counts[$kind] = [pscustomobject]@{
            Total       = $rows.Count
            Converted   = @($rows | Where-Object Status -NE 'Failed').Count
            EscapeHatch = @($rows | Where-Object Status -EQ 'EscapeHatch').Count
            Failed      = @($rows | Where-Object Status -EQ 'Failed').Count
        }
    }
    $counts
}

function Format-AlzTotalLine {
    # '- 149 of 149 policy definitions converted (1 with `Condition`)', as the README writes it.
    param([Parameter(Mandatory)] [object] $Count, [Parameter(Mandatory)] [string] $Noun)
    $line = "- $($Count.Converted) of $($Count.Total) $Noun converted"
    if ($Count.EscapeHatch -gt 0) {
        $line += " ($($Count.EscapeHatch) with ``Condition``)"
    }
    if ($Count.Failed -gt 0) {
        $line += ", $($Count.Failed) not converted"
    }
    $line
}

function Update-AlzReadmeTotal {
    # Sets the README's coverage totals, and with -ShortCommit and -Date the pinned commit.
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Called by the sync scripts, which are the confirmation.')]
    param(
        [Parameter(Mandatory)] [string] $ReadmePath,
        [Parameter(Mandatory)] [hashtable] $Counts,
        [string] $ShortCommit,
        [string] $Date
    )
    $readme = [System.IO.File]::ReadAllText($ReadmePath)
    $readme = [regex]::Replace($readme, '(?m)^- \d+ of \d+ policy definitions converted.*$', (Format-AlzTotalLine -Count $Counts['Policy'] -Noun 'policy definitions'))
    $readme = [regex]::Replace($readme, '(?m)^- \d+ of \d+ initiatives converted.*$', (Format-AlzTotalLine -Count $Counts['Initiative'] -Noun 'initiatives'))
    if ($ShortCommit) {
        $readme = [regex]::Replace($readme, '(Azure-Landing-Zones-Library\)), at `[0-9a-f]{7}` \(\d{4}-\d{2}-\d{2}\)', "`$1, at ``$ShortCommit`` ($Date)")
    }
    [System.IO.File]::WriteAllText($ReadmePath, $readme, [System.Text.UTF8Encoding]::new($false))
}

function Get-AlzStatusChange {
    # Each definition whose status differs from the recorded baseline's, with Worse when it fell
    # (Converted > EscapeHatch > Failed).
    param([Parameter(Mandatory)] [AllowEmptyCollection()] [object[]] $Results, [Parameter(Mandatory)] [System.Collections.IDictionary] $Baseline)
    $rank = @{ Failed = 0; EscapeHatch = 1; Converted = 2 }
    foreach ($row in $Results) {
        $before = if ($Baseline.Contains($row.File)) { $Baseline[$row.File] } else { $null }
        if ($before -and $before -ne $row.Status) {
            [pscustomobject]@{ File = $row.File; Before = $before; After = $row.Status; Worse = $rank[$row.Status] -lt $rank[$before] }
        }
    }
}

function Add-AlzStatusChangeSection {
    # The '## Status changes' table for a pull request description, worse ones first; nothing when
    # there are none.
    param([Parameter(Mandatory)] [AllowEmptyString()] [AllowEmptyCollection()] [System.Collections.Generic.List[string]] $Lines, [AllowEmptyCollection()] [object[]] $Changes = @())
    if (@($Changes).Count -eq 0) {
        return
    }
    $Lines.Add('')
    $Lines.Add('## Status changes')
    $Lines.Add('')
    $Lines.Add('| Definition | Before | After |')
    $Lines.Add('|---|---|---|')
    foreach ($change in $Changes | Sort-Object @{ Expression = 'Worse'; Descending = $true }, File) {
        $after = if ($change.Worse) { "**$($change.After)** (worse)" } else { $change.After }
        $Lines.Add("| ``$($change.File)`` | $($change.Before) | $after |")
    }
}
