# Converted from Deny-Storage-ResourceAccessRulesTenantId.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Deny-Storage-ResourceAccessRulesTenantId' {

    Properties @{
        DisplayName = 'Resource Access Rules Tenants should be restricted for Storage Accounts'
        Description = 'Azure Storage accounts should restrict the resource access rule for service-level network ACLs to service from the same AAD tenant. Enforce this for increased data exfiltration protection.'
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

        Require 'networkAcls.resourceAccessRules and tenantId are as required' {
            Count 'networkAcls.resourceAccessRules[*]' -Where {
                Field tenantId | Must -Be (Arm '[subscription().tenantId]')
            } | Must -Not -Be 0
        }
    }

    Effect (Param Effect)
}
