# Converted from Deny-Storage-ResourceAccessRulesResourceId.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Deny-Storage-ResourceAccessRulesResourceId' {

    Properties @{
        DisplayName = 'Resource Access Rules resource IDs should be restricted for Storage Accounts'
        Description = 'Azure Storage accounts should restrict the resource access rule for service-level network ACLs to services from a specific Azure subscription. Enforce this for increased data exfiltration protection.'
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

        When {
            Count 'networkAcls.resourceAccessRules[*]' | Must -BeGreaterThan 0
        }

        Require 'networkAcls.resourceAccessRules is as required' {
            Count 'networkAcls.resourceAccessRules[*]' -Where {
                Arm '[split(current(''Microsoft.Storage/storageAccounts/networkAcls.resourceAccessRules[*].resourceId''), ''/'')[2]]' | Must -Be '*'
            } | Must -BeLessOrEqual 0
        }
    }

    Effect (Param Effect)
}
