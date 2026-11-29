# Converted from Deny-Databricks-VirtualNetwork.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Deny-Databricks-VirtualNetwork' {

    Properties @{
        DisplayName = 'Deny Databricks workspaces without Vnet injection'
        Description = 'Enforces the use of vnet injection for Databricks workspaces.'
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

        Require 'Microsoft.DataBricks/workspaces/parameters.customVirtualNetworkId.value'' exists' {
            Field 'Microsoft.DataBricks/workspaces/parameters.customVirtualNetworkId.value' -AllowUnknownAlias | Must -Exist
        }

        Require 'Microsoft.DataBricks/workspaces/parameters.customPublicSubnetName.value'' exists' {
            Field 'Microsoft.DataBricks/workspaces/parameters.customPublicSubnetName.value' -AllowUnknownAlias | Must -Exist
        }

        Require 'Microsoft.DataBricks/workspaces/parameters.customPrivateSubnetName.value'' exists' {
            Field 'Microsoft.DataBricks/workspaces/parameters.customPrivateSubnetName.value' -AllowUnknownAlias | Must -Exist
        }
    }

    Effect (Param Effect)
}
