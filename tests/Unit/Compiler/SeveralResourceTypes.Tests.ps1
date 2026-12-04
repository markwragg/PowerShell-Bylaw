# Several resource types in a policy (ADR-0055): several types in one Resource, where a short name
# is the alias every type has, and several Resource blocks, compiled as an anyOf of one branch each.

BeforeAll {
    Import-Module -Name (Join-Path $PSScriptRoot '../../../src/Bylaw.psd1') -Force
    . (Join-Path $PSScriptRoot '../../Helpers/BylawTestHelpers.ps1')
    $PSDefaultParameterValues['ConvertTo-Bylaw:InformationAction'] = 'Ignore'

    $script:Vm = 'Microsoft.Compute/virtualMachines'
    $script:Vmss = 'Microsoft.Compute/virtualMachineScaleSets'

    function Format-Policy {
        # A policy with the given body: its Resource blocks and anything else before the effect.
        param(
            [Parameter(Mandatory)] [string] $Body,
            [string] $Effect = 'Effect Deny',
            [string] $Mode = 'Indexed',
            [string] $Extra = ''
        )
        @"
Policy 'several' {
    Properties @{ DisplayName = 'Several types'; Mode = '$Mode' }
    $Extra
    $Body
    $Effect
}
"@
    }

    function Get-Message {
        param([Parameter(Mandatory)] $Result, [Parameter(Mandatory)] [string] $Code)
        @($Result.Diagnostics | Where-Object Code -EQ $Code | ForEach-Object Message)
    }

    function ConvertTo-TestDefinition {
        # A plain JSON definition with the given if condition and effect.
        param([Parameter(Mandatory)] [string] $If, [string] $Effect = '"Deny"')
        "{ ""name"": ""converted"", ""properties"": { ""displayName"": ""converted"", ""mode"": ""Indexed"", ""policyRule"": { ""if"": $If, ""then"": { ""effect"": $Effect } } } }"
    }
}

AfterAll {
    Remove-Module -Name Bylaw -Force -ErrorAction SilentlyContinue
}

Describe 'Several types in one Resource (ADR-0055)' {
    It 'emits type in, and resolves a short name to the alias every type has' {
        $result = Invoke-BylawTestCompile -Script (Format-Policy -Body @"
Resource '$Vm', '$Vmss' {
    When { Field imagePublisher | Must -Be 'MicrosoftWindowsServer' }
    Require 'licence' { Field licenseType | Must -Be 'Windows_Server' }
}
"@)
        $result.Errors | Should -BeNullOrEmpty -Because ($result.Diagnostics -join '; ')
        $result.RuleObject['if']['allOf'].Count | Should -Be 3
        $result.RuleObject['if']['allOf'][0]['in'] | Should -Be @($Vm, $Vmss)
        $result.RuleObject['if']['allOf'][1]['field'] | Should -BeExactly 'Microsoft.Compute/imagePublisher'
        $result.RuleObject['if']['allOf'][2]['field'] | Should -BeExactly 'Microsoft.Compute/licenseType'
    }

    It 'still resolves a short name to the type''s own alias under one type' {
        $result = Invoke-BylawTestCompile -Script (Format-Policy -Body "Resource '$Vm' { Require 'licence' { Field licenseType | Must -Be 'Windows_Server' } }")
        $result.RuleObject['if']['allOf'][1]['field'] | Should -BeExactly 'Microsoft.Compute/virtualMachines/licenseType'
    }

    It 'reports BYL2021 for a short name one type doesn''t have, saying what it is on each' {
        $result = Invoke-BylawTestCompile -Script (Format-Policy -Body "Resource '$Vm', '$Vmss' { Require 'r' { Field securityProfile.encryptionAtHost | Must -Be `$true } }")
        $result.Errors | Should -Contain 'BYL2021'
        @(Get-Message $result 'BYL2021')[0] | Should -BeLike "Field 'securityProfile.encryptionAtHost' isn't an alias that every type in Resource has: on '$Vm' it is '$Vm/securityProfile.encryptionAtHost'; '$Vmss' has no such alias.*"
    }

    It 'allows the full alias of one type' {
        $result = Invoke-BylawTestCompile -Script (Format-Policy -Body "Resource '$Vm', '$Vmss' { Require 'r' { Field '$Vm/securityProfile.encryptionAtHost' | Must -Be `$true -IfPresent } }")
        $result.Errors | Should -BeNullOrEmpty -Because ($result.Diagnostics -join '; ')
    }

    It 'reports BYL1072 for a type named twice' {
        $result = Invoke-BylawTestScript -Script (Format-Policy -Body "Resource '$Vm', '$($Vm.ToLowerInvariant())' { Require 'r' { Field location | Must -Be 'uksouth' } }")
        $result.Codes | Should -Be @('BYL1072')
    }

    It 'reports BYL3044 for Mode Indexed on resource groups among other types, and BYL3043 for only them' {
        $mixed = Invoke-BylawTestCompile -Script (Format-Policy -Body "Resource '$Vm', 'Microsoft.Resources/subscriptions/resourceGroups' { Require 'r' { Tag owner | Must -Exist } }")
        $mixed.Codes | Should -Contain 'BYL3044'
        $mixed.Errors | Should -BeNullOrEmpty
        $only = Invoke-BylawTestCompile -Script (Format-Policy -Body "Resource 'Microsoft.Resources/subscriptions', 'Microsoft.Resources/subscriptions/resourceGroups' { Require 'r' { Tag owner | Must -Exist } }")
        $only.Errors | Should -Contain 'BYL3043'
    }
}

Describe 'Several Resource blocks (ADR-0055)' {
    BeforeAll {
        $script:TwoBlocks = @"
Resource '$Vm' {
    Require 'encryption at host' { Field securityProfile.encryptionAtHost | Must -Be `$true }
}
Resource '$Vmss' {
    Require 'encryption at host' { Field virtualMachineProfile.securityProfile.encryptionAtHost | Must -Be `$true }
}
"@
    }

    It 'keeps every block, the first as Resource' {
        $result = Invoke-BylawTestScript -Script (Format-Policy -Body $TwoBlocks)
        $policy = $result.Policies[0]
        $policy.Resources.Count | Should -Be 2
        $policy.Resource.Type | Should -Be $Vm
        $policy.Resources[1].Type | Should -Be $Vmss
    }

    It 'compiles an anyOf with a branch for each block, each resolved against its own type' {
        $result = Invoke-BylawTestCompile -Script (Format-Policy -Body $TwoBlocks)
        $result.Errors | Should -BeNullOrEmpty -Because ($result.Diagnostics -join '; ')
        $branches = $result.RuleObject['if']['anyOf']
        $branches.Count | Should -Be 2
        $branches[0]['allOf'][0]['equals'] | Should -Be $Vm
        $branches[0]['allOf'][1]['field'] | Should -BeExactly "$Vm/securityProfile.encryptionAtHost"
        $branches[1]['allOf'][0]['equals'] | Should -Be $Vmss
        $branches[1]['allOf'][1]['field'] | Should -BeExactly "$Vmss/virtualMachineProfile.securityProfile.encryptionAtHost"
    }

    It 'reports BYL1071 for Resource * with another block' {
        $result = Invoke-BylawTestScript -Script (Format-Policy -Body "Resource '$Vm' { Require 'r' { Field location | Must -Be 'uksouth' } }; Resource * { Require 'r' { Field location | Must -Be 'uksouth' } }")
        $result.Codes | Should -Be @('BYL1071')
        $result.Diagnostics[0].Message | Should -BeLike "Resource * can't be used with another Resource block (first at line *"
    }

    It 'reports BYL3167 for a block repeated, ignoring whitespace, and not for the same type with another block' {
        $same = Invoke-BylawTestCompile -Script (Format-Policy -Body "Resource '$Vm' { Require 'r' { Field location | Must -Be 'uksouth' } }`nResource '$Vm' {   Require 'r' {`n Field location | Must -Be 'uksouth' } }")
        @(Get-Message $same 'BYL3167')[0] | Should -BeLike 'This Resource block is the same as the one at line *'
        $other = Invoke-BylawTestCompile -Script (Format-Policy -Body "Resource '$Vm' { Require 'r' { Field location | Must -Be 'uksouth' } }`nResource '$Vm' { Require 'r' { Field location | Must -Be 'ukwest' } }")
        $other.Codes | Should -Not -Contain 'BYL3167'
    }

    It 'reports BYL3041 for each block without a Require' {
        $result = Invoke-BylawTestCompile -Script (Format-Policy -Body "Resource '$Vm' { When { Field location | Must -Be 'uksouth' } }; Resource '$Vmss' { Require 'r' { Field location | Must -Be 'uksouth' } }")
        @(Get-Message $result 'BYL3041') | Should -HaveCount 1
        @(Get-Message $result 'BYL3041')[0] | Should -BeLike 'This Resource block of policy *'
    }

    It 'resolves a Modify field against every type of every block, and checks identity.type on each' {
        $modify = "Modify -Role 'Virtual Machine Contributor' { Field identity.type | AddOrReplace 'SystemAssigned' }"
        $both = Invoke-BylawTestCompile -Script (Format-Policy -Mode 'Indexed' -Effect $modify -Body "Resource '$Vm' { Require 'r' { Field identity.type | Must -Be 'SystemAssigned' } }; Resource '$Vmss' { Require 'r' { Field identity.type | Must -Be 'SystemAssigned' } }")
        $both.Errors | Should -BeNullOrEmpty -Because ($both.Diagnostics -join '; ')
        $storage = Invoke-BylawTestCompile -Script (Format-Policy -Mode 'Indexed' -Effect $modify -Body "Resource '$Vm' { Require 'r' { Field identity.type | Must -Be 'SystemAssigned' } }; Resource 'Microsoft.Storage/storageAccounts' { Require 'r' { Field identity.type | Must -Be 'SystemAssigned' } }")
        @(Get-Message $storage 'BYL3065')[0] | Should -BeLike "*Azure skips the operation for 'Microsoft.Storage/storageAccounts'*"
    }

    It 'reports BYL3162 for several blocks under the Kubernetes mode' {
        $result = Invoke-BylawTestCompile -Script (Format-Policy -Mode 'Microsoft.Kubernetes.Data' -Extra 'Parameter Effect -AllowedValues Audit, Deny, Disabled -Default Audit' -Effect "Kubernetes -Effect (Param Effect) -TemplateUrl 'https://store.policy.core.windows.net/kubernetes/block-host-namespace/v4/template.yaml' -Kinds @('Pod')" -Body "Resource 'Microsoft.ContainerService/managedClusters'; Resource 'Microsoft.Kubernetes/connectedClusters'")
        @(Get-Message $result 'BYL3162')[0] | Should -BeLike 'A policy has one Resource under Mode*'
    }
}

Describe 'ConvertTo-Bylaw with several types (ADR-0055)' {
    It 'writes type in [ ... ] as Resource with each type, with short names where every type has the alias' {
        $if = "{ ""allOf"": [ { ""field"": ""type"", ""in"": [ ""$Vm"", ""$Vmss"" ] }, { ""field"": ""Microsoft.Compute/imagePublisher"", ""equals"": ""MicrosoftWindowsServer"" }, { ""field"": ""Microsoft.Compute/licenseType"", ""notEquals"": ""Windows_Server"" } ] }"
        $result = ConvertTo-TestDefinition -If $if | ConvertTo-Bylaw -WarningAction SilentlyContinue
        $result.Status | Should -Be 'Converted'
        $result.Script | Should -BeLike "*Resource '$Vm', '$Vmss' {*"
        $result.Script | Should -BeLike '*Field imagePublisher | Must -Be ''MicrosoftWindowsServer''*'
        $result.Script | Should -BeLike '*Field licenseType | Must -Be ''Windows_Server''*'
    }

    It 'keeps type in [ ... ] in When when a type isn''t in the alias snapshot, as a retired classic type isn''t' {
        $if = "{ ""allOf"": [ { ""field"": ""type"", ""in"": [ ""$Vm"", ""Microsoft.ClassicCompute/virtualMachines"" ] }, { ""field"": ""location"", ""notEquals"": ""uksouth"" } ] }"
        $result = ConvertTo-TestDefinition -If $if | ConvertTo-Bylaw -WarningAction SilentlyContinue
        $result.Status | Should -Be 'Converted'
        $result.Script | Should -BeLike '*Resource `* {*Field type | Must -BeIn*'
    }

    It 'keeps in full an alias only one of the types has' {
        $if = "{ ""allOf"": [ { ""field"": ""type"", ""in"": [ ""$Vm"", ""$Vmss"" ] }, { ""field"": ""$Vm/licenseType"", ""notEquals"": ""Windows_Server"" } ] }"
        $result = ConvertTo-TestDefinition -If $if | ConvertTo-Bylaw -WarningAction SilentlyContinue
        $result.Status | Should -Be 'Converted'
        $result.Script | Should -BeLike "*Field '$Vm/licenseType'*"
    }

    It 'writes an if that is an anyOf of branches on their own types as a Resource block for each' {
        $if = "{ ""anyOf"": [ { ""allOf"": [ { ""field"": ""type"", ""equals"": ""$Vm"" }, { ""field"": ""$Vm/securityProfile.encryptionAtHost"", ""notEquals"": ""true"" } ] }, { ""allOf"": [ { ""field"": ""type"", ""equals"": ""$Vmss"" }, { ""field"": ""$Vmss/virtualMachineProfile.securityProfile.encryptionAtHost"", ""notEquals"": ""true"" } ] } ] }"
        $result = ConvertTo-TestDefinition -If $if | ConvertTo-Bylaw -WarningAction SilentlyContinue
        $result.Status | Should -Be 'Converted'
        $result.Script | Should -BeLike "*Resource '$Vm' {*Field securityProfile.encryptionAtHost | Must -Be 'true'*Resource '$Vmss' {*Field virtualMachineProfile.securityProfile.encryptionAtHost | Must -Be 'true'*"
        $result.Script | Should -Not -BeLike '*Resource `**'
    }

    It 'keeps one Resource when the anyOf of branches is beside other conditions' {
        $branches = "{ ""anyOf"": [ { ""allOf"": [ { ""field"": ""type"", ""equals"": ""$Vm"" }, { ""field"": ""$Vm/securityProfile.encryptionAtHost"", ""notEquals"": ""true"" } ] }, { ""allOf"": [ { ""field"": ""type"", ""equals"": ""$Vmss"" }, { ""field"": ""$Vmss/virtualMachineProfile.securityProfile.encryptionAtHost"", ""notEquals"": ""true"" } ] } ] }"
        $if = "{ ""allOf"": [ { ""field"": ""location"", ""equals"": ""uksouth"" }, $branches ] }"
        $result = ConvertTo-TestDefinition -If $if | ConvertTo-Bylaw -WarningAction SilentlyContinue
        $result.Status | Should -Be 'Converted'
        $result.Script | Should -BeLike '*Resource `* {*'
    }
}
