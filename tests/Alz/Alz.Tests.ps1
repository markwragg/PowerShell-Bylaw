# The Azure Landing Zones Library baseline (ADR-0042): every definition in the pinned copy converts
# at least as well as baseline.json records, and every conversion is proven equivalent to its input.
# After an intended change, run ./build/alz/Get-AlzCoverage.ps1 -UpdateBaseline and review the diff.

BeforeDiscovery {
    $baseline = Get-Content -Raw -Path (Join-Path $PSScriptRoot 'baseline.json') | ConvertFrom-Json -AsHashtable
    $script:Definitions = @($baseline.definitions.GetEnumerator() | ForEach-Object { @{ File = $_.Key; Expected = $_.Value } })
}

BeforeAll {
    # One call converts and proves every definition, in parallel batches.
    $script:Results = @{}
    foreach ($result in & (Join-Path $PSScriptRoot '../../build/alz/Get-AlzCoverage.ps1') -NoReport -PassThru) {
        $script:Results[$result.File] = $result
    }
    $script:Rank = @{ Failed = 0; EscapeHatch = 1; Converted = 2 }
    $script:Baseline = Get-Content -Raw -Path (Join-Path $PSScriptRoot 'baseline.json') | ConvertFrom-Json -AsHashtable
}

AfterAll {
    Remove-Module -Name Bylaw -Force -ErrorAction SilentlyContinue
}

Describe 'ALZ baseline' {
    It 'records every definition in the copy, and nothing else' {
        @($Results.Keys | Sort-Object) | Should -Be @($Baseline.definitions.Keys | Sort-Object) -Because 'the baseline must match the pinned copy; run ./build/alz/Get-AlzCoverage.ps1 -UpdateBaseline'
    }

    It 'records the pinned commit' {
        $snapshot = Get-Content -Raw -Path (Join-Path $PSScriptRoot 'snapshot.json') | ConvertFrom-Json
        $Baseline.commit | Should -Be $snapshot.commit
    }

    It '<File> is <Expected>' -ForEach $Definitions {
        $result = $Results[$File]
        $result | Should -Not -BeNullOrEmpty -Because "$File is in the baseline"
        $why = if ($result.Status -eq 'Failed') { ($result.Problems | ForEach-Object { "$($_.Code): $($_.Message)" }) -join '; ' } else { '' }
        if ($Rank[$result.Status] -gt $Rank[$Expected]) {
            throw "$File is now $($result.Status), better than its baseline, $Expected. Record it: ./build/alz/Get-AlzCoverage.ps1 -UpdateBaseline."
        }
        $result.Status | Should -Be $Expected -Because "a definition must not convert worse than its baseline. $why"
    }
}
