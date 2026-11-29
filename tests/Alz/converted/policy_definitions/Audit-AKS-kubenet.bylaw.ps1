# Converted from Audit-AKS-kubenet.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Audit-AKS-kubenet' {

    Properties @{
        DisplayName = 'Detect AKS clusters using kubenet network plugin'
        Description = 'Detects Azure Kubernetes Service (AKS) clusters that are configured to use the ''kubenet'' network plugin that will be deprecated 31 March 2028. For more information review https://learn.microsoft.com/en-us/azure/aks/configure-kubenet'
        Category    = 'Kubernetes'
        Version     = '1.0.0'
        Mode        = 'Indexed'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter Effect @{
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Audit'
        DisplayName   = 'Effect'
        Description   = 'Enable or disable the execution of the policy.'
    }

    Resource 'Microsoft.ContainerService/managedClusters' {

        Require 'Microsoft.ContainerService/managedClusters/networkProfile.networkPlugin'' is not kubenet' {
            Field 'Microsoft.ContainerService/managedClusters/networkProfile.networkPlugin' -AllowUnknownAlias | Must -Not -Be 'kubenet' -IfPresent
        }
    }

    Effect (Param Effect)
}
