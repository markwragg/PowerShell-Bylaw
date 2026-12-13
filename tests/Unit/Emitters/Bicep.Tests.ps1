# Bicep output (ADR-0064): the writer, the build's layout, and, where the Bicep CLI is installed,
# that every file compiles to the plain JSON's properties.

BeforeDiscovery {
    $script:HasBicep = $null -ne (Get-Command -Name bicep -CommandType Application -ErrorAction SilentlyContinue)
}

BeforeAll {
    Import-Module -Name (Join-Path $PSScriptRoot '../../../src/Bylaw.psd1') -Force
    # Bylaw's console report (errors as blocks, and the summary) isn't what these tests read (ADR-0037).
    $PSDefaultParameterValues['Build-Bylaw:InformationAction'] = 'Ignore'

    function script:Get-TestPolicyText {
        param([string] $Name = 'test-policy')
        @"
Policy '$Name' {
    Properties @{ DisplayName = 'Test policy'; Category = 'Storage'; Version = '1.0.0' }
    Parameter Effect -AllowedValues Deny, Audit -Default Deny
    Resource 'Microsoft.Storage/storageAccounts' {
        Require 'r' { Field publicNetworkAccess | Must -Be 'Disabled' }
    }
    Effect (Param Effect)
}
"@
    }

    function script:New-TestProject {
        # A project folder in TestDrive with a .git folder, so no settings file above it is found.
        param([hashtable] $Files)
        $root = Join-Path $TestDrive ([guid]::NewGuid().ToString('n').Substring(0, 8))
        $null = New-Item -ItemType Directory -Force -Path (Join-Path $root '.git')
        foreach ($relative in $Files.Keys) {
            $path = Join-Path $root $relative
            $null = New-Item -ItemType Directory -Force -Path (Split-Path $path)
            [System.IO.File]::WriteAllText($path, $Files[$relative])
        }
        $root
    }

    function script:ConvertTo-TestBicepValue {
        # One value as the writer writes it.
        param([AllowNull()] [object] $Value)
        InModuleScope Bylaw -Parameters @{ Value = $Value } {
            param($Value)
            $builder = [System.Text.StringBuilder]::new()
            Write-BylawBicepValue -Builder $builder -Value $Value -Depth 0
            $builder.ToString()
        }
    }

    $script:Initiative = @'
Initiative 'storage-baseline' {
    Properties @{ DisplayName = 'Storage baseline' }
    PolicyDefinition 'test-policy'
    PolicyDefinition -Id '/providers/Microsoft.Management/managementGroups/contoso/providers/Microsoft.Authorization/policyDefinitions/other' -ReferenceId 'other'
}
'@
}

AfterAll {
    Remove-Module -Name Bylaw -Force -ErrorAction SilentlyContinue
}

Describe 'Write-BylawBicepValue (ADR-0064)' {
    It 'writes <Case>' -ForEach @(
        @{ Case = 'null'; Value = $null; Expected = 'null' }
        @{ Case = 'true'; Value = $true; Expected = 'true' }
        @{ Case = 'an integer'; Value = 42; Expected = '42' }
        @{ Case = 'a negative long'; Value = [long] -9000000000; Expected = '-9000000000' }
        @{ Case = 'an integral double as an integer'; Value = 5.0; Expected = '5' }
        @{ Case = 'a double with json(), as Bicep has no decimals'; Value = 0.1; Expected = "json('0.1')" }
        @{ Case = 'a decimal with json()'; Value = [decimal] '2.25'; Expected = "json('2.25')" }
        @{ Case = 'a number beyond Bicep''s integers with json()'; Value = [uint64]::MaxValue; Expected = "json('18446744073709551615')" }
        @{ Case = 'a string'; Value = 'Disabled'; Expected = "'Disabled'" }
        @{ Case = 'an ARM expression, quotes escaped'; Value = "[parameters('effect')]"; Expected = "'[parameters(\'effect\')]'" }
        @{ Case = 'an escaped ARM expression as it is'; Value = '[[literal]'; Expected = "'[[literal]'" }
        @{ Case = 'backslashes'; Value = 'a\b'; Expected = "'a\\b'" }
        @{ Case = 'control characters'; Value = "a`tb`nc`r" + [char] 1; Expected = "'a\tb\nc\r\u{1}'" }
        @{ Case = '${ escaped, so it is not interpolation'; Value = 'cost-${center}'; Expected = "'cost-\`${center}'" }
        @{ Case = 'a $ that needs no escape'; Value = '$5 {x}'; Expected = "'`$5 {x}'" }
        @{ Case = 'an empty object'; Value = @{}; Expected = '{}' }
        @{ Case = 'an empty array'; Value = @(); Expected = '[]' }
    ) {
        ConvertTo-TestBicepValue -Value $Value | Should -BeExactly $Expected
    }

    It 'writes an object one property per line, quoting keys that aren''t identifiers' {
        $value = [ordered]@{
            'if'       = [ordered]@{ 'field' = 'kind'; 'in' = @('StorageV2') }
            'a-b'      = 1
            'true'     = 2
            'null'     = 3
            'resource' = 4
            '1st'      = 5
            "it's"     = 6
        }
        $expected = @(
            '{'
            '  if: {'
            "    field: 'kind'"
            '    in: ['
            "      'StorageV2'"
            '    ]'
            '  }'
            "  'a-b': 1"
            "  'true': 2"
            "  'null': 3"
            '  resource: 4'
            "  '1st': 5"
            "  'it\'s': 6"
            '}'
        ) -join "`n"
        ConvertTo-TestBicepValue -Value $value | Should -BeExactly $expected
    }
}

Describe 'ConvertTo-BylawBicep (ADR-0064)' {
    It 'writes a definition as a resource with an id output' {
        InModuleScope Bylaw {
            $document = [ordered]@{ name = 'a'; properties = [ordered]@{ displayName = 'A'; mode = 'All' } }
            $expected = @(
                '// Generated by Bylaw from storage/a.bylaw.ps1. Edit that file, not this one.'
                "targetScope = 'subscription'"
                ''
                "resource policy 'Microsoft.Authorization/policyDefinitions@$script:BylawBicepApiVersion' = {"
                "  name: 'a'"
                '  properties: {'
                "    displayName: 'A'"
                "    mode: 'All'"
                '  }'
                '}'
                ''
                'output id string = policy.id'
                ''
            ) -join "`n"
            ConvertTo-BylawBicep -Document $document -Kind Policy -SourceFile 'storage\a.bylaw.ps1' -TargetScope subscription | Should -BeExactly $expected
        }
    }

    It 'turns off no-hardcoded-env-urls only in a file with a host it flags' {
        InModuleScope Bylaw {
            $kubernetes = [ordered]@{ name = 'k'; properties = [ordered]@{ policyRule = [ordered]@{ then = [ordered]@{ details = [ordered]@{ templateInfo = [ordered]@{ url = 'https://store.policy.CORE.windows.net/kubernetes/x/template.yaml' } } } } } }
            $text = ConvertTo-BylawBicep -Document $kubernetes -Kind Policy -SourceFile 'k.bylaw.ps1' -TargetScope managementGroup
            $text | Should -BeLike "// Generated by Bylaw from k.bylaw.ps1. Edit that file, not this one.`n// The policy's URLs are data for Azure Policy, not for this deployment.`n#disable-diagnostics no-hardcoded-env-urls`ntargetScope = 'managementGroup'`n*"
            $other = [ordered]@{ name = 'o'; properties = [ordered]@{ description = 'See https://learn.microsoft.com' } }
            ConvertTo-BylawBicep -Document $other -Kind Policy -SourceFile 'o.bylaw.ps1' -TargetScope managementGroup | Should -Not -BeLike '*#disable-diagnostics*'
        }
    }

    It 'deploys members from the build as modules, one per policy, with distinct symbols' {
        InModuleScope Bylaw {
            $members = @(
                [ordered]@{ policyDefinitionReferenceId = 'one'; policyDefinitionName = 'a-b' }
                [ordered]@{ policyDefinitionReferenceId = 'two'; policyDefinitionName = 'a_b'; parameters = [ordered]@{ effect = [ordered]@{ value = 'Audit' } } }
                [ordered]@{ policyDefinitionReferenceId = 'three'; policyDefinitionName = 'A-B' }
                [ordered]@{ policyDefinitionReferenceId = 'four'; policyDefinitionId = '/providers/Microsoft.Authorization/policyDefinitions/x' }
            )
            $document = [ordered]@{ name = 'set'; properties = [ordered]@{ displayName = 'Set'; policyDefinitions = $members } }
            $text = ConvertTo-BylawBicep -Document $document -Kind Initiative -SourceFile 'set.bylaw.ps1' -TargetScope managementGroup -MemberPath @{ 'a-b' = '../p/a-b.bicep'; 'a_b' = 'a_b.bicep' }
            $text | Should -BeLike "*`nmodule def_a_b '../p/a-b.bicep' = {}`nmodule def_a_b_2 'a_b.bicep' = {}`n`nresource initiative 'Microsoft.Authorization/policySetDefinitions@*"
            $text | Should -BeLike "*policyDefinitionReferenceId: 'one'`n        policyDefinitionId: def_a_b.outputs.id`n*"
            $text | Should -BeLike "*policyDefinitionReferenceId: 'two'`n        policyDefinitionId: def_a_b_2.outputs.id`n        parameters: {*"
            # The same policy, named in another case, is the same module.
            $text | Should -BeLike "*policyDefinitionReferenceId: 'three'`n        policyDefinitionId: def_a_b.outputs.id`n*"
            $text | Should -BeLike "*policyDefinitionId: '/providers/Microsoft.Authorization/policyDefinitions/x'*"
            $text | Should -Not -BeLike '*policyDefinitionName*'
            $text | Should -BeLike "*`noutput id string = initiative.id`n"
        }
    }

    It 'refers to a member that isn''t in the build at the <Scope> scope' -ForEach @(
        @{ Scope = 'managementGroup'; Function = 'managementGroupResourceId' }
        @{ Scope = 'subscription'; Function = 'subscriptionResourceId' }
    ) {
        InModuleScope Bylaw -Parameters @{ Scope = $Scope; Function = $Function } {
            param($Scope, $Function)
            $document = [ordered]@{ name = 'set'; properties = [ordered]@{ policyDefinitions = @([ordered]@{ policyDefinitionReferenceId = 'a'; policyDefinitionName = 'a' }) } }
            $text = ConvertTo-BylawBicep -Document $document -Kind Initiative -SourceFile 'set.bylaw.ps1' -TargetScope $Scope
            $text | Should -BeLike "*policyDefinitionId: $Function('Microsoft.Authorization/policyDefinitions', 'a')*"
            $text | Should -Not -BeLike '*module *'
        }
    }
}

Describe 'Build-Bylaw -Format Bicep (ADR-0064)' {
    It 'writes .bicep files, keeping Json as JSON and giving the file in Text' {
        $project = New-TestProject @{ 'src/storage/a.bylaw.ps1' = Get-TestPolicyText }
        $out = Join-Path $project 'out'
        $result = Build-Bylaw -Path (Join-Path $project 'src') -OutputPath $out -Format Bicep -PassThru
        $result.OutputFile | Should -Be ([System.IO.Path]::GetFullPath((Join-Path $out 'storage/test-policy.bicep')))
        $text = [System.IO.File]::ReadAllText($result.OutputFile)
        $result.Text | Should -BeExactly $text
        $text | Should -BeLike "// Generated by Bylaw from storage/a.bylaw.ps1. Edit that file, not this one.`ntargetScope = 'managementGroup'`n`nresource policy *"
        $text.Contains("effect: '[parameters(\'effect\')]'") | Should -BeTrue
        ($result.Json | ConvertFrom-Json).properties.policyRule.then.effect | Should -Be "[parameters('effect')]"
    }

    It 'gives the same Json as a plain JSON build' {
        $project = New-TestProject @{ 'a.bylaw.ps1' = Get-TestPolicyText }
        $bicep = Build-Bylaw -Path $project -Format Bicep -PassThru
        $plain = Build-Bylaw -Path $project -Format PlainJson -PassThru
        $bicep.Json | Should -BeExactly $plain.Json
        $plain.Text | Should -BeExactly $plain.Json
    }

    It 'targets <Expected> from <Source>' -ForEach @(
        @{ Source = 'the default'; Settings = $null; Parameter = $null; Expected = 'managementGroup' }
        @{ Source = 'targetScope in bylaw.json'; Settings = '{ "targetScope": "subscription" }'; Parameter = $null; Expected = 'subscription' }
        @{ Source = '-TargetScope, over bylaw.json'; Settings = '{ "targetScope": "subscription" }'; Parameter = 'managementGroup'; Expected = 'managementGroup' }
    ) {
        $files = @{ 'a.bylaw.ps1' = Get-TestPolicyText }
        if ($Settings) {
            $files['bylaw.json'] = $Settings
        }
        $project = New-TestProject $files
        $arguments = @{ Path = $project; Format = 'Bicep'; PassThru = $true }
        if ($Parameter) {
            $arguments.TargetScope = $Parameter
        }
        (Build-Bylaw @arguments).Text | Should -BeLikeExactly "*`ntargetScope = '$Expected'`n*"
    }

    It 'writes -TargetScope as Bicep spells it, whatever case it is given in' {
        # Bicep's targetScope is case-sensitive: 'ManagementGroup' doesn't compile (BCP033).
        $project = New-TestProject @{ 'a.bylaw.ps1' = Get-TestPolicyText }
        (Build-Bylaw -Path $project -Format Bicep -TargetScope ManagementGroup -PassThru).Text | Should -BeLikeExactly "*`ntargetScope = 'managementGroup'`n*"
        (Build-Bylaw -Path $project -Format Bicep -TargetScope SUBSCRIPTION -PassThru).Text | Should -BeLikeExactly "*`ntargetScope = 'subscription'`n*"
    }

    It 'reports a targetScope Bicep can''t target, with BYL5015' {
        $project = New-TestProject @{ 'a.bylaw.ps1' = Get-TestPolicyText; 'bylaw.json' = '{ "targetScope": "tenant" }' }
        { Build-Bylaw -Path $project -PassThru } | Should -Throw '*BYL5015*targetScope ''tenant''*'
    }

    It 'takes "format": "Bicep" from bylaw.json' {
        $project = New-TestProject @{ 'a.bylaw.ps1' = Get-TestPolicyText; 'bylaw.json' = '{ "format": "Bicep" }' }
        (Build-Bylaw -Path $project -PassThru).Text | Should -BeLike '// Generated by Bylaw*'
    }

    It 'needs no definition scope for an initiative, and deploys its members as modules' {
        $project = New-TestProject @{ 'src/storage/a.bylaw.ps1' = Get-TestPolicyText; 'src/sets/b.bylaw.ps1' = $Initiative }
        $out = Join-Path $project 'out'
        $results = @(Build-Bylaw -Path (Join-Path $project 'src') -OutputPath $out -InitiativeOutputPath (Join-Path $project 'sets') -Format Bicep -PassThru)
        $initiative = $results | Where-Object Kind -EQ 'Initiative'
        $initiative.OutputFile | Should -Be ([System.IO.Path]::GetFullPath((Join-Path $project 'sets/sets/storage-baseline.bicep')))
        $initiative.Text | Should -BeLike "*`nmodule def_test_policy '../../out/storage/test-policy.bicep' = {}`n*"
        $initiative.Text | Should -BeLike "*policyDefinitionId: def_test_policy.outputs.id*"
        $initiative.Text | Should -BeLike "*policyDefinitionId: '/providers/Microsoft.Management/managementGroups/contoso/providers/Microsoft.Authorization/policyDefinitions/other'*"
        # Json still names the member, as nothing gives it a full ID.
        $initiative.Json | Should -BeLike '*"policyDefinitionName": "test-policy"*'
    }

    It 'lays out the module paths as a build would, with -PassThru alone' {
        $project = New-TestProject @{ 'src/storage/a.bylaw.ps1' = Get-TestPolicyText; 'src/sets/b.bylaw.ps1' = $Initiative }
        $initiative = Build-Bylaw -Path (Join-Path $project 'src') -Format Bicep -PassThru | Where-Object Kind -EQ 'Initiative'
        $initiative.OutputFile | Should -BeNullOrEmpty
        $initiative.Text | Should -BeLike "*`nmodule def_test_policy '../storage/test-policy.bicep' = {}`n*"
    }

    It 'reports BYL5016 for an initiative whose policies are on another drive, which has no relative path' -Skip:(-not $IsWindows) {
        InModuleScope Bylaw {
            $policy = [pscustomobject]@{ Kind = 'Policy'; OutputFile = 'C:\out\a.bicep'; Source = [pscustomobject]@{ Relative = 'a.bylaw.ps1'; File = 'C:\src\a.bylaw.ps1' }; Policy = [pscustomobject]@{ Name = 'a'; Line = 1; Text = '{ "name": "a", "properties": {} }' } }
            $initiative = [pscustomobject]@{ Kind = 'Initiative'; OutputFile = 'D:\sets\set.bicep'; Source = [pscustomobject]@{ Relative = 'a.bylaw.ps1'; File = 'C:\src\a.bylaw.ps1' }; Policy = [pscustomobject]@{ Name = 'set'; Line = 9; Text = '{ "name": "set", "properties": { "policyDefinitions": [ { "policyDefinitionReferenceId": "a", "policyDefinitionName": "a" } ] } }' } }
            $diagnostics = @(Complete-BylawBicepOutput -Compiled @($policy, $initiative) -TargetScope managementGroup -Extension '.bicep')
            $diagnostics.Code | Should -Be @('BYL5016')
            $diagnostics[0].Location.Line | Should -Be 9
            $diagnostics[0].Message | Should -BeLike "*Initiative 'set' deploys policy 'a'*same drive*"
        }
    }

    It 'names files .policy.bicep and .initiative.bicep with "fileSuffix": true' {
        $project = New-TestProject @{ 'a.bylaw.ps1' = (Get-TestPolicyText) + "`n" + $Initiative; 'bylaw.json' = '{ "fileSuffix": true }' }
        $out = Join-Path $project 'out'
        $results = @(Build-Bylaw -Path $project -OutputPath $out -Format Bicep -PassThru)
        @(Get-ChildItem -LiteralPath $out -File | ForEach-Object Name | Sort-Object) | Should -Be @('storage-baseline.initiative.bicep', 'test-policy.policy.bicep')
        ($results | Where-Object Kind -EQ 'Initiative').Text | Should -BeLike "*module def_test_policy 'test-policy.policy.bicep' = {}*"
    }

    It 'reports stale .bicep files, and leaves .json ones to their own builds' {
        $project = New-TestProject @{ 'src/a.bylaw.ps1' = Get-TestPolicyText; 'out/old.bicep' = ''; 'out/old.json' = '{}' }
        $null = Build-Bylaw -Path (Join-Path $project 'src') -OutputPath (Join-Path $project 'out') -Format Bicep -WarningVariable warnings -WarningAction SilentlyContinue
        $text = $warnings -join "`n"
        $text | Should -BeLike '*old.bicep BYL5030*'
        $text | Should -Not -BeLike '*old.json BYL5030*'
    }

    It 'leaves an unchanged file alone' {
        $project = New-TestProject @{ 'a.bylaw.ps1' = Get-TestPolicyText }
        $out = Join-Path $project 'out'
        $null = Build-Bylaw -Path $project -OutputPath $out -Format Bicep
        $file = Join-Path $out 'test-policy.bicep'
        $written = (Get-Item -LiteralPath $file).LastWriteTimeUtc
        Start-Sleep -Milliseconds 50
        $null = Build-Bylaw -Path $project -OutputPath $out -Format Bicep -Verbose 4>&1 | Out-Null
        (Get-Item -LiteralPath $file).LastWriteTimeUtc | Should -Be $written
    }
}

Describe 'Bicep output compiled by the Bicep CLI (ADR-0064)' -Skip:(-not $HasBicep) {
    BeforeAll {
        . (Join-Path $PSScriptRoot '../../Helpers/BylawTestHelpers.ps1')
    }

    It 'compiles <Root> without errors or warnings, to exactly the plain JSON properties' -ForEach @(
        @{ Root = 'examples' }
        @{ Root = 'tests/GoldenPlainJson' }
        @{ Root = 'tests/GoldenBicep' }
    ) {
        $source = Join-Path $PSScriptRoot "../../../$Root"
        $out = Join-Path $TestDrive ([guid]::NewGuid().ToString('n').Substring(0, 8))
        $scope = '/providers/Microsoft.Management/managementGroups/golden'
        $bicep = @(Build-Bylaw -Path $source -OutputPath $out -Format Bicep -PassThru -WarningAction SilentlyContinue)
        $plain = @{}
        foreach ($result in Build-Bylaw -Path $source -Format PlainJson -DefinitionScope $scope -PassThru -WarningAction SilentlyContinue) {
            $plain[$result.Name] = $result.Json
        }
        $bicep | Should -Not -BeNullOrEmpty
        Compare-BylawTestBicepBuild -Bicep $bicep -PlainJson $plain -OutputPath $out -DefinitionScope $scope | Should -BeNullOrEmpty
    }

    It 'writes files bicep format leaves as they are, as an advisory check' {
        # Advisory (ADR-0064): the formatter can change between CLI versions, so a difference is
        # reported as inconclusive, not as a failure.
        $out = Join-Path $TestDrive 'format'
        $bicep = @(Build-Bylaw -Path (Join-Path $PSScriptRoot '../../../tests/GoldenBicep') -OutputPath $out -Format Bicep -PassThru -WarningAction SilentlyContinue)
        $null = & bicep format --pattern "$($out.Replace('\', '/'))/**/*.bicep" 2>&1
        $changed = @($bicep | Where-Object { [System.IO.File]::ReadAllText($_.OutputFile) -cne $_.Text } | ForEach-Object Name)
        if ($changed) {
            Set-ItResult -Inconclusive -Because "bicep format $(& bicep --version) changes $($changed -join ', ')"
        }
    }
}
