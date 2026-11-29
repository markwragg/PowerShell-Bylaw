# The helpers the ALZ sync and the data refresh share: build/alz/AlzCoverage.Common.ps1 (ADR-0042, ADR-0046).

BeforeAll {
    Set-StrictMode -Version Latest
    . (Join-Path $PSScriptRoot '../../build/alz/AlzCoverage.Common.ps1')
    $script:Results = @(
        [pscustomobject]@{ Kind = 'Policy'; File = 'a.json'; Status = 'Converted' }
        [pscustomobject]@{ Kind = 'Policy'; File = 'b.json'; Status = 'EscapeHatch' }
        [pscustomobject]@{ Kind = 'Policy'; File = 'c.json'; Status = 'Failed' }
        [pscustomobject]@{ Kind = 'Initiative'; File = 'd.json'; Status = 'Converted' }
    )
}

Describe 'Coverage totals' {
    It 'counts each kind, and writes the line the README uses' {
        $counts = Get-AlzCoverageCount -Results $Results
        Format-AlzTotalLine -Count $counts['Policy'] -Noun 'policy definitions' | Should -Be '- 2 of 3 policy definitions converted (1 with `Condition`), 1 not converted'
        Format-AlzTotalLine -Count $counts['Initiative'] -Noun 'initiatives' | Should -Be '- 1 of 1 initiatives converted'
    }

    It 'sets the README''s totals, and the pinned commit only when given' {
        $readme = Join-Path $TestDrive 'README.md'
        Set-Content -Path $readme -NoNewline -Value "[Azure Landing Zones Library](https://github.com/Azure/Azure-Landing-Zones-Library), at ``1234567`` (2026-01-01). Every conversion:`n`n- 1 of 1 policy definitions converted`n- 9 of 9 initiatives converted`n"
        $counts = Get-AlzCoverageCount -Results $Results
        Update-AlzReadmeTotal -ReadmePath $readme -Counts $counts
        $text = [System.IO.File]::ReadAllText($readme)
        # Contains, since -BeLike reads a backtick as an escape.
        $text.Contains("- 2 of 3 policy definitions converted (1 with ``Condition``), 1 not converted`n- 1 of 1 initiatives converted") | Should -BeTrue -Because $text
        $text.Contains('at `1234567` (2026-01-01)') | Should -BeTrue -Because $text
        Update-AlzReadmeTotal -ReadmePath $readme -Counts $counts -ShortCommit 'abcdef0' -Date '2026-11-29'
        [System.IO.File]::ReadAllText($readme).Contains('at `abcdef0` (2026-11-29)') | Should -BeTrue
    }
}

Describe 'Status changes' {
    It 'lists each status that differs from the baseline, worse ones first in the table' {
        $baseline = @{ 'a.json' = 'Converted'; 'b.json' = 'Converted'; 'c.json' = 'EscapeHatch'; 'd.json' = 'Failed' }
        $changes = @(Get-AlzStatusChange -Results $Results -Baseline $baseline)
        $changes | ForEach-Object { "$($_.File) $($_.Before)->$($_.After) worse=$($_.Worse)" } | Should -Be @(
            'b.json Converted->EscapeHatch worse=True'
            'c.json EscapeHatch->Failed worse=True'
            'd.json Failed->Converted worse=False'
        )
        $lines = [System.Collections.Generic.List[string]]::new()
        Add-AlzStatusChangeSection -Lines $lines -Changes $changes
        $lines | Where-Object { $_.StartsWith('| `') } | Should -Be @(
            '| `b.json` | Converted | **EscapeHatch** (worse) |'
            '| `c.json` | EscapeHatch | **Failed** (worse) |'
            '| `d.json` | Failed | Converted |'
        )
    }

    It 'adds nothing when no status changed' {
        $lines = [System.Collections.Generic.List[string]]::new()
        Add-AlzStatusChangeSection -Lines $lines -Changes @()
        $lines.Count | Should -Be 0
    }
}
