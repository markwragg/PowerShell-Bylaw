# Converted from Deny-VNET-Peering-To-Non-Approved-VNETs.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Deny-VNET-Peering-To-Non-Approved-VNETs' {

    Properties @{
        DisplayName = 'Deny vNet peering to non-approved vNets'
        Description = 'This policy denies the creation of vNet Peerings to non-approved vNets under the assigned scope.'
        Category    = 'Network'
        Version     = '1.0.0'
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

    Resource * {

        Require 'type and remoteVirtualNetwork.id are as required' {
            AnyOf {
                Field type | Must -Not -Be 'Microsoft.Network/virtualNetworks/virtualNetworkPeerings' -IfPresent
                Field 'Microsoft.Network/virtualNetworks/virtualNetworkPeerings/remoteVirtualNetwork.id' | Must -BeIn (Param AllowedVnets)
            }
        }

        Require 'type, virtualNetworkPeerings and remoteVirtualNetwork.id are as required' {
            AnyOf {
                Field type | Must -Not -Be 'Microsoft.Network/virtualNetworks' -IfPresent
                AllOf {
                    Field 'Microsoft.Network/virtualNetworks/virtualNetworkPeerings' | Must -Exist
                    Each 'Microsoft.Network/virtualNetworks/virtualNetworkPeerings[*]' {
                        Field remoteVirtualNetwork.id | Must -BeIn (Param AllowedVnets) -Strict
                    }
                }
                Each 'Microsoft.Network/virtualNetworks/virtualNetworkPeerings[*]' {
                    Field remoteVirtualNetwork.id | Must -Not -Exist
                }
            }
        }
    }

    Effect (Param Effect)
}
