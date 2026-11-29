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

        Require 'parameters.customVirtualNetworkId.value exists' {
            Field parameters.customVirtualNetworkId.value | Must -Exist
        }

        Require 'parameters.customPublicSubnetName.value exists' {
            Field parameters.customPublicSubnetName.value | Must -Exist
        }

        Require 'parameters.customPrivateSubnetName.value exists' {
            Field parameters.customPrivateSubnetName.value | Must -Exist
        }
    }

    Effect (Param Effect)
}
