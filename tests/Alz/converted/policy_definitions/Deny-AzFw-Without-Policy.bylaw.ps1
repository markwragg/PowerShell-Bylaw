# Converted from Deny-AzFw-Without-Policy.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Deny-AzFw-Without-Policy' {

    Properties @{
        DisplayName = 'Azure Firewall should have a default Firewall Policy'
        Description = 'This policy denies the creation of Azure Firewall without a default Firewall Policy.'
        Category    = 'Network'
        Version     = '1.0.0'
        Mode        = 'All'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter Effect @{
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
        DisplayName   = 'Effect'
        Description   = 'Enable or disable the execution of the policy'
    }

    Resource 'Microsoft.Network/azureFirewalls' {

        Require 'Microsoft.Network/azureFirewalls/firewallPolicy.id'' exists' {
            Field 'Microsoft.Network/azureFirewalls/firewallPolicy.id' -AllowUnknownAlias | Must -Exist
        }
    }

    Effect (Param Effect)
}
