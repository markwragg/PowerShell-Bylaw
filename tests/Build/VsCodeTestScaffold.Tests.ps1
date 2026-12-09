# The VS Code extension's Bylaw: Create Behaviour Test, in editors/vscode/powershell/TestScaffold.ps1.
# What it writes must be true of this version of Bylaw: for every example policy, the tests it
# writes pass with Pester, except the ones it marks TODO, which fail until they are filled in.

BeforeDiscovery {
    $script:Examples = @(Get-ChildItem -Path (Join-Path $PSScriptRoot '../../examples') -Recurse -Filter '*.bylaw.ps1' |
            Where-Object { $_.Directory.Name -ne 'initiatives' } |
            ForEach-Object { @{ Name = $_.Name -replace '\.bylaw\.ps1$', ''; Path = $_.FullName } })
}

BeforeAll {
    Set-StrictMode -Version Latest
    . (Join-Path $PSScriptRoot '../Helpers/BylawTestHelpers.ps1')
    $script:RepositoryRoot = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
    $script:ModulePath = Join-Path $RepositoryRoot 'src/Bylaw.psd1'
    Import-Module -Name $ModulePath -Force
    . (Join-Path $RepositoryRoot 'editors/vscode/powershell/TestScaffold.ps1')
    $script:Import = "Import-Module '$($ModulePath.Replace("'", "''"))' -Force"

    function script:New-Scaffold([string] $Path) {
        $results = @(Build-Bylaw -Path $Path -PassThru -InformationAction Ignore -WarningAction SilentlyContinue 6>$null)
        New-BylawTestScaffold -Results $results -SourceFile $Path -ImportLine $Import
    }
}

AfterAll {
    Remove-Module -Name Bylaw -Force -ErrorAction SilentlyContinue
}

Describe 'Create Behaviour Test, for the examples' {
    BeforeAll {
        # Each example's tests, written to TestDrive with its policy's path in full, run at once.
        $script:Folder = Join-Path $TestDrive 'scaffold'
        $null = New-Item -ItemType Directory -Path $Folder -Force
        $script:Texts = @{}
        foreach ($file in Get-ChildItem -Path (Join-Path $RepositoryRoot 'examples') -Recurse -Filter '*.bylaw.ps1' | Where-Object { $_.Directory.Name -ne 'initiatives' }) {
            $name = $file.Name -replace '\.bylaw\.ps1$', ''
            $text = New-Scaffold -Path $file.FullName
            $Texts[$name] = $text
            $text = $text.Replace("(Join-Path `$PSScriptRoot '", "(Join-Path '$($file.DirectoryName.Replace("'", "''"))' '")
            Set-Content -LiteralPath (Join-Path $Folder "$name.Tests.ps1") -Value $text -Encoding utf8NoBOM -NoNewline
        }
        $script:Run = @(Invoke-BylawTestPester -Path $Folder)
    }

    It '<Name> has tests, or says why it can''t' -ForEach $Examples {
        $text = $Texts[$Name]
        $text | Should -Match "It '|# Test-BylawCompliance can't say"
        $text | Should -Match 'Build-Bylaw \(Join-Path \$PSScriptRoot '
    }

    It '<Name>''s tests pass, but for those marked TODO' -ForEach $Examples {
        $file = Join-Path $Folder "$Name.Tests.ps1"
        $tests = @($Run | Where-Object { $_.File -eq $file })
        $text = $Texts[$Name]
        if ($text -match "It '") {
            $tests.Count | Should -BeGreaterThan 0 -Because "$Name's tests should run"
        }
        foreach ($test in $tests) {
            if ($test.Name -match 'when TODO$') {
                $test.Result | Should -Be 'Failed' -Because 'a TODO test fails until it is filled in'
            }
            else {
                $test.Result | Should -Be 'Passed' -Because "$($test.Name) failed: $($test.Message)"
            }
        }
    }

    It 'finds the violations and exemptions of storage-deny-public-network-access' {
        $text = $Texts['storage-deny-public-network-access']
        $names = @([regex]::Matches($text, "It '([^']*(?:''[^']*)*)'") | ForEach-Object { $_.Groups[1].Value.Replace("''", "'") })
        $names | Should -Be @(
            'complies'
            'is denied when publicNetworkAccess is Enabled'
            'is denied when networkAcls.ipRules[*].value is 0.0.0.0/0'
            "isn't checked when kind is other-value"
        )
        $text | Should -Match "kind\s+= 'StorageV2'"
        $text | Should -Match "\`$resource\.properties\.networkAcls\.ipRules\[0\]\.value = '0\.0\.0\.0/0'"
    }

    It 'tests an AuditIfNotExists policy with and without its related resource' {
        $text = $Texts['compute-audit-antimalware']
        $text | Should -Match 'function script:New-VirtualMachine'
        $text | Should -Match 'function script:New-Extension'
        $text | Should -Match "It 'complies with an extension' \{"
        $text | Should -Match 'New-VirtualMachine \| Should -ViolatePolicy \$Policy -Related @\(\)'
        $text | Should -Match "It 'isn''t checked when storageProfile\.osDisk\.osType is other-value'"
    }

    It 'gives the parameters with no default a value, and the resource group a policy reads' {
        $text = $Texts['tags-inherit-if-missing']
        $text | Should -Match '\$script:Parameters = @\{ tagName = ''example'' \}'
        $text | Should -Match '\$script:ResourceGroup = '
        $text | Should -Match 'Should -BeCompliantWith \$Policy -Parameters \$Parameters -ResourceGroup \$ResourceGroup'
    }

    It 'says why for a policy Test-BylawCompliance can''t decide' {
        $Texts['storage-protect-from-deletion'] | Should -Match '# The effect is DenyAction'
    }

    It 'picks each policy from a file with several' {
        $text = $Texts['allowed-skus']
        $text | Should -Match '\$script:Results = Build-Bylaw'
        ([regex]::Matches($text, '\$script:Policy = \$Results \| Where-Object Name -EQ ')).Count | Should -Be 3
    }
}

Describe 'Create Behaviour Test' {
    It 'refuses a file with only an initiative' {
        $path = Join-Path $TestDrive 'set.bylaw.ps1'
        Set-Content -LiteralPath $path -Encoding utf8NoBOM -Value "Initiative 'set' {`n    Properties @{ DisplayName = 'Set' }`n    PolicyDefinition -Id '/providers/Microsoft.Authorization/policyDefinitions/404c3081-a854-4457-ae30-26a93ef643f9' -ReferenceId 'secure-transfer'`n}"
        { New-Scaffold -Path $path } | Should -Throw '*has no policies to test*'
    }

    It 'names a helper for its type: <Type>' -ForEach @(
        @{ Type = 'Microsoft.Storage/storageAccounts'; Expected = 'New-StorageAccount' }
        @{ Type = 'Microsoft.Authorization/policies'; Expected = 'New-Policy' }
        @{ Type = 'Microsoft.Network/publicIPAddresses'; Expected = 'New-PublicIPAddress' }
        @{ Type = 'Microsoft.Network/networkSecurityGroups/securityRules'; Expected = 'New-SecurityRule' }
    ) {
        Get-BylawScaffoldFunctionName -Type $Type | Should -BeExactly $Expected
    }

    It 'works out a field made with concat' {
        Resolve-BylawScaffoldField -Field "[concat('tags[', parameters('tagName'), ']')]" -Parameters @{ tagName = 'costCenter' } | Should -BeExactly 'tags[costCenter]'
        Resolve-BylawScaffoldField -Field "[concat('tags[', field('name'), ']')]" -Parameters @{} | Should -BeNullOrEmpty
    }

    It 'writes a value as PowerShell' {
        ConvertTo-BylawScaffoldLiteral -Value ([ordered]@{ a = 'it''s'; 'b c' = $true; d = @(1, 2); e = @{} }) | Should -BeExactly "@{ a = 'it''s'; 'b c' = `$true; d = @(1, 2); e = @{} }"
    }
}
