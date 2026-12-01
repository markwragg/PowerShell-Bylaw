# Converted from Deploy-FirewallPolicy.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Deploy-FirewallPolicy' {

    Properties @{
        DisplayName = 'Deploy Azure Firewall Manager policy in the subscription'
        Description = 'Deploys Azure Firewall Manager policy in subscription where the policy is assigned.'
        Category    = 'Network'
        Version     = '1.0.0'
        Mode        = 'All'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter Effect @{
        AllowedValues = @('DeployIfNotExists', 'Disabled')
        Default       = 'DeployIfNotExists'
        DisplayName   = 'Effect'
        Description   = 'Enable or disable the execution of the policy'
    }
    Parameter FwPolicyRegion @{
        Type        = 'String'
        DisplayName = 'fwPolicyRegion'
        Description = 'Select Azure region for Azure Firewall Policy'
        Metadata    = [ordered]@{ strongType = 'location' }
    }
    Parameter Fwpolicy @{
        Type        = 'Object'
        Default     = [ordered]@{  }
        DisplayName = 'fwpolicy'
        Description = 'Object describing Azure Firewall Policy'
    }
    Parameter RgName @{
        Type        = 'String'
        DisplayName = 'rgName'
        Description = 'Provide name for resource group.'
    }

    Resource 'Microsoft.Resources/subscriptions'

    DeployIfNotExists 'Microsoft.Network/firewallPolicies' -Role 'Contributor' -ResourceGroupName (Param RgName) -ExistenceScope ResourceGroup -Effect (Param Effect) {
        Deployment @{
            TemplateFile = './templates/Deploy-FirewallPolicy.json'
            Scope        = 'Subscription'
            Location     = 'northeurope'
            Parameters   = [ordered]@{
                fwPolicy       = (Arm '[parameters(''fwPolicy'')]')
                fwPolicyRegion = (Param FwPolicyRegion)
                rgName         = (Param RgName)
            }
        }
    }
}
