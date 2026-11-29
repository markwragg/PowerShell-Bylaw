# Converted from Deny-MachineLearning-PublicAccessWhenBehindVnet.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Deny-MachineLearning-PublicAccessWhenBehindVnet' {

    Properties @{
        DisplayName = 'Deny public access behind vnet to Azure Machine Learning workspace'
        Description = 'Deny public access behind vnet to Azure Machine Learning workspaces.'
        Category    = 'Machine Learning'
        Version     = '1.0.1'
        Mode        = 'Indexed'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter Effect @{
        AllowedValues = @('Audit', 'Disabled', 'Deny')
        Default       = 'Deny'
        DisplayName   = 'Effect'
        Description   = 'Enable or disable the execution of the policy'
    }

    Resource 'Microsoft.MachineLearningServices/workspaces' {

        Require 'Microsoft.MachineLearningServices/workspaces/allowPublicAccessWhenBehindVnet'' exists' {
            Field 'Microsoft.MachineLearningServices/workspaces/allowPublicAccessWhenBehindVnet' -AllowUnknownAlias | Must -Exist
        }

        Require 'Microsoft.MachineLearningServices/workspaces/allowPublicAccessWhenBehindVnet'' is $false' {
            Field 'Microsoft.MachineLearningServices/workspaces/allowPublicAccessWhenBehindVnet' -AllowUnknownAlias | Must -Be $false
        }
    }

    Effect (Param Effect)
}
