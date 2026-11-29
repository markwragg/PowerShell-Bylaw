# Converted from Deny-Databricks-Sku.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Deny-Databricks-Sku' {

    Properties @{
        DisplayName = 'Deny non-premium Databricks sku'
        Description = 'Enforces the use of Premium Databricks workspaces to make sure appropriate security features are available including Databricks Access Controls, Credential Passthrough and SCIM provisioning for Microsoft Entra ID.'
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

        Require 'Microsoft.DataBricks/workspaces/sku.name'' is premium' {
            Field 'Microsoft.DataBricks/workspaces/sku.name' -AllowUnknownAlias | Must -Be 'premium'
        }
    }

    Effect (Param Effect)
}
