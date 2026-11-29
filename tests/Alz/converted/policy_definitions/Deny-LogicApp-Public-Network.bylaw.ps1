# Converted from Deny-LogicApp-Public-Network.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Deny-LogicApp-Public-Network' {

    Properties @{
        DisplayName = 'Logic apps should disable public network access'
        Description = 'Disabling public network access improves security by ensuring that the Logic App is not exposed on the public internet. Creating private endpoints can limit exposure of a Logic App. Learn more at: https://aka.ms/app-service-private-endpoint.'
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

        Require 'Microsoft.Web/sites/publicNetworkAccess'' exists' {
            Field 'Microsoft.Web/sites/publicNetworkAccess' -AllowUnknownAlias | Must -Exist
        }

        Require 'Microsoft.Web/sites/publicNetworkAccess'' is Disabled' {
            Field 'Microsoft.Web/sites/publicNetworkAccess' -AllowUnknownAlias | Must -Be 'Disabled'
        }
    }

    Effect (Param Effect)
}
