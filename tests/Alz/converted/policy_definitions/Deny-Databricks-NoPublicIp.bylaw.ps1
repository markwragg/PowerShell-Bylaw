# Converted from Deny-Databricks-NoPublicIp.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Deny-Databricks-NoPublicIp' {

    Properties @{
        DisplayName = 'Deny public IPs for Databricks cluster'
        Description = 'Denies the deployment of workspaces that do not use the noPublicIp feature to host Databricks clusters without public IPs.'
        Category    = 'Databricks'
        Version     = '1.0.0'
        Mode        = 'Indexed'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter Effect @{
        AllowedValues = @('Audit', 'Disabled', 'Deny')
        Default       = 'Deny'
        DisplayName   = 'Effect'
        Description   = 'Enable or disable the execution of the policy'
    }

    Resource 'Microsoft.Databricks/workspaces' {

        Require 'Microsoft.DataBricks/workspaces/parameters.enableNoPublicIp.value'' is $true' {
            Field 'Microsoft.DataBricks/workspaces/parameters.enableNoPublicIp.value' -AllowUnknownAlias | Must -Be $true
        }
    }

    Effect (Param Effect)
}
