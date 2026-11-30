# Round trips (ADR-0039, ADR-0041): every golden file and example, policy or initiative, converted
# back to Bylaw, with the converted file compiled and proven equivalent to the original.

BeforeDiscovery {
    $root = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
    $script:Files = @(Get-ChildItem -Path (Join-Path $root 'tests/Golden'), (Join-Path $root 'tests/GoldenPlainJson'), (Join-Path $root 'examples') -Recurse -Filter '*.json' |
            Where-Object { $_.Directory.Name -ne 'templates' -and $_.Name -ne 'bylaw.json' } | Sort-Object FullName |
            ForEach-Object { @{ Name = [System.IO.Path]::GetRelativePath($root, $_.FullName).Replace('\', '/'); Path = $_.FullName } })
}

BeforeAll {
    Import-Module -Name (Join-Path $PSScriptRoot '../../src/Bylaw.psd1') -Force
    # Bylaw's console report (errors as blocks, and the summary) isn't what these tests read (ADR-0037).
    $PSDefaultParameterValues['Build-Bylaw:InformationAction'] = 'Ignore'
    $PSDefaultParameterValues['ConvertTo-Bylaw:InformationAction'] = 'Ignore'
    $root = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
    $paths = @(Get-ChildItem -Path (Join-Path $root 'tests/Golden'), (Join-Path $root 'tests/GoldenPlainJson'), (Join-Path $root 'examples') -Recurse -Filter '*.json' |
            Where-Object { $_.Directory.Name -ne 'templates' -and $_.Name -ne 'bylaw.json' } | ForEach-Object FullName)
    # One call, so every file is proven in one parallel batch.
    $script:Results = @{}
    # A failure is an error, which the test below reports with its diagnostics.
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
        $expected = if ($result.Name -in $EscapeHatchExpected) { 'EscapeHatch' } else { 'Converted' }
        $result.Status | Should -Be $expected -Because (($result.Diagnostics | ForEach-Object { "$_" }) -join '; ')
    }
}
