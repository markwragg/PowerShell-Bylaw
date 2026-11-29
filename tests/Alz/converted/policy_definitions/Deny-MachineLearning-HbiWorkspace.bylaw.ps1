# Converted from Deny-MachineLearning-HbiWorkspace.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Deny-MachineLearning-HbiWorkspace' {

    Properties @{
        DisplayName = 'Enforces high business impact Azure Machine Learning Workspaces'
        Description = 'Enforces high business impact Azure Machine Learning workspaces.'
        Category    = 'Machine Learning'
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

    Resource 'Microsoft.MachineLearningServices/workspaces' {

        Require 'Microsoft.MachineLearningServices/workspaces/hbiWorkspace'' exists' {
            Field 'Microsoft.MachineLearningServices/workspaces/hbiWorkspace' -AllowUnknownAlias | Must -Exist
        }

        Require 'Microsoft.MachineLearningServices/workspaces/hbiWorkspace'' is $true' {
            Field 'Microsoft.MachineLearningServices/workspaces/hbiWorkspace' -AllowUnknownAlias | Must -Be $true
        }
    }

    Effect (Param Effect)
}
