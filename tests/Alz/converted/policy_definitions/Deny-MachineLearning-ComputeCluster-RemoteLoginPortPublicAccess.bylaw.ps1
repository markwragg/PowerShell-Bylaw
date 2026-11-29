# Converted from Deny-MachineLearning-ComputeCluster-RemoteLoginPortPublicAccess.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Deny-MachineLearning-ComputeCluster-RemoteLoginPortPublicAccess' {

    Properties @{
        DisplayName = 'Deny public access of Azure Machine Learning clusters via SSH'
        Description = 'Deny public access of Azure Machine Learning clusters via SSH.'
        Category    = 'Machine Learning'
        Version     = '1.1.0'
        Mode        = 'All'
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
            Field computeType | Must -Be 'AmlCompute'
        }

        Require 'remoteLoginPortPublicAccess exists' {
            Field remoteLoginPortPublicAccess | Must -Exist
        }

        Require 'remoteLoginPortPublicAccess is Disabled' {
            Field remoteLoginPortPublicAccess | Must -Be 'Disabled'
        }
    }

    Effect (Param Effect)
}
