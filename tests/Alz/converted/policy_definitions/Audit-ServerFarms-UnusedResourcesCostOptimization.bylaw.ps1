# Converted from Audit-ServerFarms-UnusedResourcesCostOptimization.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Audit-ServerFarms-UnusedResourcesCostOptimization' {

    Properties @{
        DisplayName = 'Unused App Service plans driving cost should be avoided'
        Description = 'Optimize cost by detecting unused but chargeable resources. Leverage this Policy definition as a cost control to reveal orphaned App Service plans that are driving cost.'
        Category    = 'Cost Optimization'
        Version     = '1.0.0'
        Mode        = 'All'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter Effect @{
        AllowedValues = @('Audit', 'Disabled')
        Default       = 'Audit'
        DisplayName   = 'Effect'
        Description   = 'Enable or disable the execution of the policy'
    }

    Resource 'Microsoft.Web/serverfarms' {

        When {
            Field 'Microsoft.Web/serverFarms/sku.tier' -AllowUnknownAlias | Must -Not -Be 'Free'
        }

        Require 'Microsoft.Web/serverFarms/numberOfSites'' is not 0' {
            Field 'Microsoft.Web/serverFarms/numberOfSites' -AllowUnknownAlias | Must -Not -Be 0 -IfPresent
        }
    }

    Effect (Param Effect)
}
