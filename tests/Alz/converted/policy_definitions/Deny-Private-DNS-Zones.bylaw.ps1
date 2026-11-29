# Converted from Deny-Private-DNS-Zones.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Deny-Private-DNS-Zones' {

    Properties @{
        DisplayName = 'Deny the creation of private DNS'
        Description = 'This policy denies the creation of a private DNS in the current scope, used in combination with policies that create centralized private DNS in connectivity subscription'
        Category    = 'Network'
        Version     = '1.0.0'
        Mode        = 'Indexed'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter Effect @{
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
        DisplayName   = 'Effect'
        Description   = 'Enable or disable the execution of the policy'
    }

    Resource 'Microsoft.Network/privateDnsZones'

    Effect (Param Effect)
}
