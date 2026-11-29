# Converted from Deny-VNET-Peer-Cross-Sub.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Deny-VNET-Peer-Cross-Sub' {

    Properties @{
        DisplayName = 'Deny vNet peering cross subscription.'
        Description = 'This policy denies the creation of vNet Peerings outside of the same subscriptions under the assigned scope.'
        Category    = 'Network'
        Version     = '1.1.0'
        Mode        = 'All'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter AllowedVnets @{
        Type        = 'Array'
        Default     = @()
        DisplayName = 'Allowed vNets to peer with'
        Description = 'Array of allowed vNets that can be peered with. Must be entered using their resource ID. Example: /subscriptions/{subId}/resourceGroups/{resourceGroupName}/providers/Microsoft.Network/virtualNetworks/{vnetName}'
    }
    Parameter Effect @{
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
        DisplayName   = 'Effect'
        Description   = 'Enable or disable the execution of the policy'
    }

    Resource 'Microsoft.Network/virtualNetworks/virtualNetworkPeerings' {

        When {
            Field 'Microsoft.Network/virtualNetworks/virtualNetworkPeerings/remoteVirtualNetwork.id' -AllowUnknownAlias | Must -Not -BeIn (Param AllowedVnets)
        }

        Require 'Requirement 1' {
            Field 'Microsoft.Network/virtualNetworks/virtualNetworkPeerings/remoteVirtualNetwork.id' -AllowUnknownAlias | Must -BeLike (Arm '[concat(subscription().id, ''/*'')]')
        }
    }

    Effect (Param Effect)
}
