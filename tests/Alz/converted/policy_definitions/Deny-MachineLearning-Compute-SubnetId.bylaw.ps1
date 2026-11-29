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
            Field computeType | Must -BeIn @('AmlCompute', 'ComputeInstance')
        }

        Require 'subnet.id exists' {
            Field subnet.id | Must -Exist
        }

        Require 'subnet.id is as required' {
            Arm '[empty(field(''Microsoft.MachineLearningServices/workspaces/computes/subnet.id''))]' | Must -Not -Be $true
        }
    }

    Effect (Param Effect)
}
