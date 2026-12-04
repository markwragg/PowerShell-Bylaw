# AddToNetworkGroup and Mode = 'Microsoft.Network.Data' (ADR-0056). What Azure accepts was measured
# in a sandbox on 2026-12-03: see build/verify-network-data.

BeforeAll {
    Import-Module -Name (Join-Path $PSScriptRoot '../../../src/Bylaw.psd1') -Force
    . (Join-Path $PSScriptRoot '../../Helpers/BylawTestHelpers.ps1')
    $PSDefaultParameterValues['ConvertTo-Bylaw:InformationAction'] = 'Ignore'

    $script:GroupId = '/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-network/providers/Microsoft.Network/networkManagers/nm-hub/networkGroups/ng-production'

    function script:Format-NetworkPolicy {
        # A Virtual Network Manager policy: Mode, the Resource block, and the given effect statement.
        param(
            [string] $Effect = "AddToNetworkGroup -NetworkGroupId '$GroupId'",
            [string] $Extra = '',
            [string] $Mode = "; Mode = 'Microsoft.Network.Data'",
            [string] $Resource = "Resource 'Microsoft.Network/virtualNetworks' { When { Tag Environment | Must -Be 'Production' } }"
        )
        @"
Policy 'avnm-production' {
    Properties @{ DisplayName = 'Production networks'; Category = 'Network'; Version = '1.0.0'$Mode }
    $Extra
    $Resource
    $Effect
}
"@
    }

    function script:Get-Message {
        param([Parameter(Mandatory)] $Result, [Parameter(Mandatory)] [string] $Code)
        @($Result.Diagnostics | Where-Object Code -EQ $Code | ForEach-Object Message)
    }
}

AfterAll {
    Remove-Module -Name Bylaw -Force -ErrorAction SilentlyContinue
}

Describe 'AddToNetworkGroup' {
    It 'compiles to addToNetworkGroup with the network group ID as its only detail' {
        $result = Invoke-BylawTestCompile -Script (Format-NetworkPolicy)
        $result.Errors | Should -BeNullOrEmpty -Because ($result.Diagnostics -join '; ')
        $then = $result.RuleObject['then']
        @($then.Keys) | Should -Be @('effect', 'details')
        @($then['details'].Keys) | Should -Be @('networkGroupId')
        $then['details']['networkGroupId'] | Should -BeExactly $GroupId
        $result.RuleObject['if']['allOf'][0]['equals'] | Should -Be 'Microsoft.Network/virtualNetworks'
    }

    It 'emits the mode, and in EPAC an effect parameter of addToNetworkGroup and Disabled, as Information that the EPAC schema leaves it out' {
        $result = Invoke-BylawTestCompile -Script (Format-NetworkPolicy)
        $document = $result.Emitted.Document
        $document['properties']['mode'] | Should -BeExactly 'Microsoft.Network.Data'
        @($document['properties']['parameters']['effect']['allowedValues']) | Should -Be @('addToNetworkGroup', 'Disabled')
        $document['properties']['parameters']['effect']['defaultValue'] | Should -BeExactly 'addToNetworkGroup'
        @($result.Emitted.Diagnostics | ForEach-Object Code) | Should -Contain 'BYL4014'
    }

    It 'takes the effect as a parameter' {
        $script = Format-NetworkPolicy -Effect "AddToNetworkGroup -NetworkGroupId '$GroupId' -Effect (Param Effect)" -Extra 'Parameter Effect -AllowedValues addToNetworkGroup, Disabled -Default addToNetworkGroup'
        $result = Invoke-BylawTestCompile -Script $script
        $result.Errors | Should -BeNullOrEmpty -Because ($result.Diagnostics -join '; ')
        $result.RuleObject['then']['effect'] | Should -BeExactly "[parameters('effect')]"
    }

    It 'reports BYL1070 for <Case>' -ForEach @(
        @{ Case = 'no -NetworkGroupId'; Effect = 'AddToNetworkGroup'; Message = '*needs -NetworkGroupId*' }
        @{ Case = 'a parameter'; Effect = 'AddToNetworkGroup -NetworkGroupId (Param GroupId)'; Message = '*not a parameter or expression*' }
        @{ Case = 'an ID that isn''t a network group''s'; Effect = "AddToNetworkGroup -NetworkGroupId '/subscriptions/x/resourceGroups/rg'"; Message = "*isn't a network group ID*" }
    ) {
        $result = Invoke-BylawTestCompile -Script (Format-NetworkPolicy -Effect $Effect)
        @(Get-Message $result 'BYL1070')[0] | Should -BeLike $Message
    }

    It 'reports BYL1030 for a literal -Effect' {
        $result = Invoke-BylawTestCompile -Script (Format-NetworkPolicy -Effect "AddToNetworkGroup -NetworkGroupId '$GroupId' -Effect Disabled")
        $result.Codes | Should -Contain 'BYL1030'
    }

    It 'reports BYL3163 for AddToNetworkGroup without the mode' {
        $result = Invoke-BylawTestCompile -Script (Format-NetworkPolicy -Mode '')
        @(Get-Message $result 'BYL3163')[0] | Should -BeLike "*needs Mode = 'Microsoft.Network.Data', but the policy has no Mode*"
    }

    It 'reports BYL3163 for the mode with another effect' {
        $result = Invoke-BylawTestCompile -Script (Format-NetworkPolicy -Effect 'Effect Deny')
        @(Get-Message $result 'BYL3163')[0] | Should -BeLike '*needs AddToNetworkGroup in place of Effect*'
    }

    It 'reports BYL3164 for <Case>, which the mode doesn''t allow' -ForEach @(
        @{ Case = 'an alias'; Condition = 'Field addressSpace.addressPrefixes[*] | Must -BeLike ''10.*''' }
        @{ Case = 'kind'; Condition = 'Field kind | Must -Exist' }
    ) {
        $result = Invoke-BylawTestCompile -Script (Format-NetworkPolicy -Resource "Resource 'Microsoft.Network/virtualNetworks' { When { $Condition } }")
        @(Get-Message $result 'BYL3164')[0] | Should -BeLike '*allows only id, name, type, location, tags and no aliases*'
    }

    It 'allows id, name, location and tags' {
        $resource = "Resource 'Microsoft.Network/virtualNetworks' { When { Field id | Must -ContainText '/resourceGroups/rg-prod'; Field name | Must -BeLike 'vnet-*'; Field location | Must -Be 'uksouth'; Tag Environment | Must -Be 'Production' } }"
        $result = Invoke-BylawTestCompile -Script (Format-NetworkPolicy -Resource $resource)
        $result.Errors | Should -BeNullOrEmpty -Because ($result.Diagnostics -join '; ')
    }

    It 'reports BYL3165 for a Require block' {
        $result = Invoke-BylawTestCompile -Script (Format-NetworkPolicy -Resource "Resource 'Microsoft.Network/virtualNetworks' { Require 'r' { Tag Environment | Must -Be 'Production' } }")
        @(Get-Message $result 'BYL3165')[0] | Should -BeLike '*say which virtual networks with When*'
    }

    It 'reports BYL3165 for a Require block in a second Resource block (ADR-0055)' {
        $result = Invoke-BylawTestCompile -Script (Format-NetworkPolicy -Resource "Resource 'Microsoft.Network/virtualNetworks' { When { Tag Environment | Must -Be 'Production' } }; Resource 'Microsoft.Network/virtualNetworks/subnets' { Require 'r' { Field name | Must -BeLike 'snet-*' } }")
        @(Get-Message $result 'BYL3165')[0] | Should -BeLike '*say which virtual networks with When*'
    }

    It 'warns with BYL3166 for a type a network group can''t hold, and not for subnets' {
        $nsg = Invoke-BylawTestCompile -Script (Format-NetworkPolicy -Resource "Resource 'Microsoft.Network/networkSecurityGroups' { When { Field name | Must -BeLike 'nsg-*' } }")
        @($nsg.Diagnostics | Where-Object Code -EQ 'BYL3166' | ForEach-Object { $_.Severity.ToString() }) | Should -Be @('Warning')
        $subnets = Invoke-BylawTestCompile -Script (Format-NetworkPolicy -Resource "Resource 'Microsoft.Network/virtualNetworks/subnets' { When { Field name | Must -BeLike 'snet-*' } }")
        $subnets.Codes | Should -Not -Contain 'BYL3166'
    }

    It 'reports BYL3072, an error, for an effect parameter that allows Audit' {
        $script = Format-NetworkPolicy -Effect "AddToNetworkGroup -NetworkGroupId '$GroupId' -Effect (Param Effect)" -Extra 'Parameter Effect -AllowedValues addToNetworkGroup, Audit -Default addToNetworkGroup'
        $result = Invoke-BylawTestCompile -Script $script
        $result.Errors | Should -Contain 'BYL3072'
        $result.Codes | Should -Not -Contain 'BYL3076'
    }
}

Describe 'ConvertTo-Bylaw and AddToNetworkGroup' {
    BeforeAll {
        $script:Definition = @"
{
  "name": "avnm-production",
  "properties": {
    "displayName": "Production networks",
    "mode": "Microsoft.Network.Data",
    "policyRule": {
      "if": {
        "allOf": [
          { "field": "type", "equals": "Microsoft.Network/virtualNetworks" },
          { "field": "name", "contains": "prod" },
          { "field": "tags['Environment']", "equals": "Production" }
        ]
      },
      "then": { "effect": "addToNetworkGroup", "details": { "networkGroupId": "$GroupId" } }
    }
  }
}
"@
    }

    It 'converts and proves a definition, writing its conditions as When' {
        $result = $Definition | ConvertTo-Bylaw -WarningAction SilentlyContinue
        $result.Status | Should -Be 'Converted' -Because (@($result.Diagnostics) -join '; ')
        $result.Script | Should -Match "Mode\s+= 'Microsoft\.Network\.Data'"
        $result.Script | Should -Match 'When \{'
        $result.Script | Should -Not -Match 'Require'
        $result.Script | Should -Match ([regex]::Escape("AddToNetworkGroup -NetworkGroupId '$GroupId'"))
    }

    It 'converts a rule on its own' {
        $rule = ($Definition | ConvertFrom-Json -AsHashtable)['properties']['policyRule'] | ConvertTo-Json -Depth 20
        $result = $rule | ConvertTo-Bylaw -WarningAction SilentlyContinue
        $result.Status | Should -Be 'Converted' -Because (@($result.Diagnostics) -join '; ')
        $result.Script | Should -Match 'AddToNetworkGroup'
    }

    It 'doesn''t convert details other than one network group ID' {
        $other = $Definition.Replace('"networkGroupId": "', '"other": "x", "networkGroupId": "')
        $result = $other | ConvertTo-Bylaw -WarningAction SilentlyContinue -ErrorAction SilentlyContinue
        $result.Status | Should -Be 'Failed'
        (@($result.Diagnostics) -join '; ') | Should -BeLike "*aren't one network group ID written out*"
    }
}
