# The Azure Landing Zones Library baseline (ADR-0042): every definition in the pinned copy converts
# at least as well as baseline.json records, every conversion is proven equivalent to its input, and
# each converts to exactly the files committed under converted/.
# After an intended change, run ./build/alz/Get-AlzCoverage.ps1 -UpdateBaseline and review the diff.

BeforeDiscovery {
    $baseline = Get-Content -Raw -Path (Join-Path $PSScriptRoot 'baseline.json') | ConvertFrom-Json -AsHashtable
    $script:Definitions = @($baseline.definitions.GetEnumerator() | ForEach-Object { @{ File = $_.Key; Expected = $_.Value } })
}

BeforeAll {
    # ConvertTo-Bylaw's console summary isn't what this test reads (ADR-0037).
    $PSDefaultParameterValues['ConvertTo-Bylaw:InformationAction'] = 'Ignore'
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

Describe 'ALZ baseline' -Tag 'Alz' {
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

Describe 'ALZ converted files' -Tag 'Alz' {
    # The converted files are committed, so a change to what ConvertTo-Bylaw writes shows up in review
    # even when every definition keeps its status (ADR-0042).
    It '<File> converts to its committed files' -ForEach $Definitions {
        $result = $Results[$File]
        foreach ($entry in $result.Files.GetEnumerator()) {
            $path = Join-Path $PSScriptRoot $entry.Key
            Test-Path -LiteralPath $path | Should -BeTrue -Because "$($entry.Key) is what $File converts to; run ./build/alz/Get-AlzCoverage.ps1 -UpdateBaseline"
            [System.IO.File]::ReadAllText($path) | Should -BeExactly $entry.Value -Because "$($entry.Key) must be what $File converts to now; run ./build/alz/Get-AlzCoverage.ps1 -UpdateBaseline and review the diff"
        }
    }

    It 'build, as plain JSON, to files valid against Bylaw''s output schemas (ADR-0059)' {
        # The converted files came from JSON written by hand, in any casing Azure accepts. The build
        # writes Learn's casing, which the schemas require.
        Import-Module -Name (Join-Path $PSScriptRoot '../../src/Bylaw.psd1') -Force
        $out = Join-Path $TestDrive 'alz-plain'
        $null = Build-Bylaw -Path (Join-Path $PSScriptRoot 'converted') -OutputPath $out -Format PlainJson -AllowUnknownAlias -DefinitionScope '/providers/Microsoft.Management/managementGroups/alz' -WarningAction SilentlyContinue -InformationAction Ignore
        $schemas = Join-Path $PSScriptRoot '../../docs/site/schemas'
        $files = @(Get-ChildItem -LiteralPath $out -Recurse -File -Filter '*.json')
        $files.Count | Should -BeGreaterThan 100
        $invalid = @(foreach ($file in $files) {
                $text = [System.IO.File]::ReadAllText($file.FullName)
                $schema = if (($text | ConvertFrom-Json -AsHashtable)['properties'].Contains('policyDefinitions')) { 'initiative.json' } else { 'policy.json' }
                if (-not (Test-Json -Json $text -SchemaFile (Join-Path $schemas $schema) -ErrorAction SilentlyContinue)) {
                    $file.Name
                }
            })
        $invalid | Should -BeNullOrEmpty
    }

    It 'build, as Bicep, to files the Bicep CLI compiles to the plain JSON properties (ADR-0064)' -Skip:($null -eq (Get-Command -Name bicep -CommandType Application -ErrorAction SilentlyContinue)) {
        # About 200 real definitions, with every kind of string Bicep must escape. The CLI is on CI's
        # runners; locally, the test is skipped without it.
        . (Join-Path $PSScriptRoot '../Helpers/BylawTestHelpers.ps1')
        Import-Module -Name (Join-Path $PSScriptRoot '../../src/Bylaw.psd1') -Force
        $source = Join-Path $PSScriptRoot 'converted'
        $scope = '/providers/Microsoft.Management/managementGroups/alz'
        $out = Join-Path $TestDrive 'alz-bicep'
        $common = @{ Path = $source; AllowUnknownAlias = $true; PassThru = $true; WarningAction = 'SilentlyContinue'; InformationAction = 'Ignore' }
        $bicep = @(Build-Bylaw @common -OutputPath $out -Format Bicep)
        $plain = @{}
        foreach ($result in Build-Bylaw @common -Format PlainJson -DefinitionScope $scope) {
            $plain[$result.Name] = $result.Json
        }
        $bicep.Count | Should -BeGreaterThan 100
        Compare-BylawTestBicepBuild -Bicep $bicep -PlainJson $plain -OutputPath $out -DefinitionScope $scope | Should -BeNullOrEmpty
    }

    It 'has no committed files that the conversion no longer writes' {
        $root = Join-Path $PSScriptRoot 'converted'
        $expected = @($Results.Values | ForEach-Object { $_.Files.Keys }) | Sort-Object
        $committed = @(if (Test-Path -LiteralPath $root) {
                Get-ChildItem -LiteralPath $root -Recurse -File | ForEach-Object { [System.IO.Path]::GetRelativePath($PSScriptRoot, $_.FullName).Replace('\', '/') }
            }) | Sort-Object
        $committed | Should -Be $expected -Because 'tests/Alz/converted must hold exactly what the copy converts to; run ./build/alz/Get-AlzCoverage.ps1 -UpdateBaseline'
    }
}
