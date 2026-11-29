# Converted from Deny-Storage-NetworkAclsVirtualNetworkRules.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Deny-Storage-NetworkAclsVirtualNetworkRules' {

    Properties @{
        DisplayName = 'Virtual network rules should be restricted for Storage Accounts'
        Description = 'Azure Storage accounts should restrict the virtual network service-level network ACLs. Enforce this for increased data exfiltration protection.'
        Category    = 'Storage'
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

    Resource 'Microsoft.Storage/storageAccounts' {

        Require 'networkAcls.virtualNetworkRules is as required' {
            Count 'networkAcls.virtualNetworkRules[*]' | Must -BeLessOrEqual 0
        }
    }

    Effect (Param Effect)
}
