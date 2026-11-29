# Converted from Audit-MachineLearning-PrivateEndpointId.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Audit-MachineLearning-PrivateEndpointId' {

    Properties @{
        DisplayName = 'Control private endpoint connections to Azure Machine Learning'
        Description = 'Audit private endpoints that are created in other subscriptions and/or tenants for Azure Machine Learning.'
        Category    = 'Machine Learning'
        Version     = '1.0.0'
        Mode        = 'Indexed'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter Effect @{
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Audit'
        DisplayName   = 'Effect'
        Description   = 'Enable or disable the execution of the policy'
    }

    Resource 'Microsoft.MachineLearningServices/workspaces/privateEndpointConnections' {

        When {
            Field 'Microsoft.MachineLearningServices/workspaces/privateEndpointConnections/privateLinkServiceConnectionState.status' -AllowUnknownAlias | Must -Be 'Approved'
        }

        Require 'Microsoft.MachineLearningServices/workspaces/privateEndpointConnections/privateEndpoint.id'' exists' {
            Field 'Microsoft.MachineLearningServices/workspaces/privateEndpointConnections/privateEndpoint.id' -AllowUnknownAlias | Must -Exist
        }

        Require 'Requirement 2' {
            Arm '[split(concat(field(''Microsoft.MachineLearningServices/workspaces/privateEndpointConnections/privateEndpoint.id''), ''//''), ''/'')[2]]' | Must -Be (Arm '[subscription().subscriptionId]')
        }
    }

    Effect (Param Effect)
}
