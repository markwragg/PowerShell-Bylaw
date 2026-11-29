# Converted from Deny-LogicApps-Without-Https.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Deny-LogicApps-Without-Https' {

    Properties @{
        DisplayName = 'Logic app should only be accessible over HTTPS'
        Description = 'Use of HTTPS ensures server/service authentication and protects data in transit from network layer eavesdropping attacks.'
        Category    = 'Logic Apps'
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

    Resource 'Microsoft.Web/sites' {

        When {
            Field kind | Must -ContainText 'workflowapp'
        }

        Require 'Microsoft.Web/sites/httpsOnly'' exists' {
            Field 'Microsoft.Web/sites/httpsOnly' -AllowUnknownAlias | Must -Exist
        }

        Require 'Microsoft.Web/sites/httpsOnly'' is not false' {
            Field 'Microsoft.Web/sites/httpsOnly' -AllowUnknownAlias | Must -Not -Be 'false' -IfPresent
        }
    }

    Effect (Param Effect)
}
