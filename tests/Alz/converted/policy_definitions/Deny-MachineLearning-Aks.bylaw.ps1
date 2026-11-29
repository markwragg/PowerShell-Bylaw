# Converted from Deny-MachineLearning-Aks.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Deny-MachineLearning-Aks' {

    Properties @{
        DisplayName = 'Deny AKS cluster creation in Azure Machine Learning'
        Description = 'Deny AKS cluster creation in Azure Machine Learning and enforce connecting to existing clusters.'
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

    Resource 'Microsoft.MachineLearningServices/workspaces/computes' {

        When {
            Field 'Microsoft.MachineLearningServices/workspaces/computes/computeType' -AllowUnknownAlias | Must -Be 'AKS'
        }

        Require 'Microsoft.MachineLearningServices/workspaces/computes/resourceId'' exists' {
            Field 'Microsoft.MachineLearningServices/workspaces/computes/resourceId' -AllowUnknownAlias | Must -Exist
        }

        Require 'Requirement 2' {
            Arm '[empty(field(''Microsoft.MachineLearningServices/workspaces/computes/resourceId''))]' | Must -Not -Be $true
        }
    }

    Effect (Param Effect)
}
