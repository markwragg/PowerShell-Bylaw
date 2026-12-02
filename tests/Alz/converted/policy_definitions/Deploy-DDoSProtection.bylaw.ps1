# Converted from Deploy-DDoSProtection.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Deploy-DDoSProtection' {

    Properties @{
        DisplayName = 'Deploy an Azure DDoS Network Protection'
        Description = 'Deploys an Azure DDoS Network Protection'
        Category    = 'Network'
        Version     = '1.0.1'
        Mode        = 'All'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter DdosName @{
        Type        = 'String'
        DisplayName = 'ddosName'
        Description = 'DDoSVnet'
    }
    Parameter DdosRegion @{
        Type        = 'String'
        DisplayName = 'ddosRegion'
        Description = 'DDoSVnet location'
        Metadata    = [ordered]@{ strongType = 'location' }
    }
    Parameter Effect @{
        AllowedValues = @('DeployIfNotExists', 'Disabled')
        Default       = 'DeployIfNotExists'
        DisplayName   = 'Effect'
        Description   = 'Enable or disable the execution of the policy'
    }
    Parameter RgName @{
        Type        = 'String'
        DisplayName = 'rgName'
        Description = 'Provide name for resource group.'
    }

    Resource 'Microsoft.Resources/subscriptions'

    DeployIfNotExists 'Microsoft.Network/ddosProtectionPlans' -Role 'Network Contributor' -Name (Param DdosName) -ResourceGroupName (Param RgName) -ExistenceScope ResourceGroup -Effect (Param Effect) {
        Deployment @{
            TemplateFile = './templates/Deploy-DDoSProtection.json'
            Scope        = 'Subscription'
            Location     = 'northeurope'
            Parameters   = [ordered]@{
                ddosname   = (Arm '[parameters(''ddosname'')]')
                ddosregion = (Param DdosRegion)
                rgName     = (Param RgName)
            }
        }
    }
}
