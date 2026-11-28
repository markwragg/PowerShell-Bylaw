# Round trips (ADR-0039, ADR-0041): every golden file and example converted back to Bylaw, with the
# converted file compiled and proven equivalent to the original. Initiatives, which ConvertTo-Bylaw
# can't convert yet (BYL6002), are skipped until it can.

BeforeDiscovery {
    $root = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
    $script:Files = @(Get-ChildItem -Path (Join-Path $root 'tests/Golden'), (Join-Path $root 'tests/GoldenPlainJson'), (Join-Path $root 'examples') -Recurse -Filter '*.json' |
            Where-Object { $_.Directory.Name -ne 'templates' } | Sort-Object FullName |
            ForEach-Object { @{ Name = [System.IO.Path]::GetRelativePath($root, $_.FullName).Replace('\', '/'); Path = $_.FullName } })
}

BeforeAll {
    Import-Module -Name (Join-Path $PSScriptRoot '../../src/Bylaw.psd1') -Force
    $root = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
    $paths = @(Get-ChildItem -Path (Join-Path $root 'tests/Golden'), (Join-Path $root 'tests/GoldenPlainJson'), (Join-Path $root 'examples') -Recurse -Filter '*.json' |
            Where-Object { $_.Directory.Name -ne 'templates' } | ForEach-Object FullName)
    # One call, so every file is proven in one parallel batch.
    $script:Results = @{}
    # Definitions it can't convert yet are reported as errors (BYL6002), and skipped below.
    foreach ($result in @(ConvertTo-Bylaw -Path $paths -WarningAction SilentlyContinue -ErrorAction SilentlyContinue)) {
        $script:Results[$result.Source] = $result
    }
    # Goldens that use Condition on purpose convert with it too.
    $script:EscapeHatchExpected = @('golden-condition-arrays', 'golden-condition-forms')
}

AfterAll {
    Remove-Module -Name Bylaw -Force -ErrorAction SilentlyContinue
}

Describe 'Round trip of <Name>' -ForEach $Files {
    It 'converts and proves equivalent' {
        $result = $Results[$Path]
        if ($result.Status -eq 'Failed' -and $result.Diagnostics.Code -contains 'BYL6002') {
            Set-ItResult -Skipped -Because (($result.Diagnostics | Where-Object Code -EQ 'BYL6002').Message)
            return
        }
        $expected = if ($result.Name -in $EscapeHatchExpected) { 'EscapeHatch' } else { 'Converted' }
        $result.Status | Should -Be $expected -Because (($result.Diagnostics | ForEach-Object { "$_" }) -join '; ')
    }
}
