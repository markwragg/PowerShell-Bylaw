# Converted from Deny-MachineLearning-Compute-SubnetId.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Deny-MachineLearning-Compute-SubnetId' {

    Properties @{
        DisplayName = 'Enforce subnet connectivity for Azure Machine Learning compute clusters and compute instances'
        Description = 'Enforce subnet connectivity for Azure Machine Learning compute clusters and compute instances.'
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
            Field 'Microsoft.MachineLearningServices/workspaces/computes/computeType' -AllowUnknownAlias | Must -BeIn @('AmlCompute', 'ComputeInstance')
        }

        Require 'Microsoft.MachineLearningServices/workspaces/computes/subnet.id'' exists' {
            Field 'Microsoft.MachineLearningServices/workspaces/computes/subnet.id' -AllowUnknownAlias | Must -Exist
        }

        Require 'Requirement 2' {
            Arm '[empty(field(''Microsoft.MachineLearningServices/workspaces/computes/subnet.id''))]' | Must -Not -Be $true
        }
    }

    Effect (Param Effect)
}
