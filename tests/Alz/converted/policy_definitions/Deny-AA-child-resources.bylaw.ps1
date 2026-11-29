# Converted from Deny-AA-child-resources.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Deny-AA-child-resources' {

    Properties @{
        DisplayName = 'No child resources in Automation Account'
        Description = 'This policy denies the creation of child resources on the Automation Account'
        Category    = 'Automation'
        Version     = '1.0.0'
        Mode        = 'Indexed'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter Effect @{
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
        DisplayName   = 'Effect'
        Description   = 'Enable or disable the execution of the policy'
    }

    Resource * {

        Require 'type is not one of 6 values' {
            Field type | Must -Not -BeIn @('Microsoft.Automation/automationAccounts/runbooks', 'Microsoft.Automation/automationAccounts/variables', 'Microsoft.Automation/automationAccounts/modules', 'Microsoft.Automation/automationAccounts/credentials', 'Microsoft.Automation/automationAccounts/connections', 'Microsoft.Automation/automationAccounts/certificates') -IfPresent
        }
    }

    Effect (Param Effect)
}
