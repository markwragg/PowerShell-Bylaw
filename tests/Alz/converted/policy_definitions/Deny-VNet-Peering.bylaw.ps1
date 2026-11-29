# Converted from Deny-VNet-Peering.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Deny-VNet-Peering' {

    Properties @{
        DisplayName = 'Deny vNet peering '
        Description = 'This policy denies the creation of vNet Peerings under the assigned scope.'
        Category    = 'Network'
        Version     = '1.0.1'
        Mode        = 'All'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter Effect @{
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
        DisplayName   = 'Effect'
        Description   = 'Enable or disable the execution of the policy'
    }

    Resource 'Microsoft.Network/virtualNetworks/virtualNetworkPeerings'

    Effect (Param Effect)
}
