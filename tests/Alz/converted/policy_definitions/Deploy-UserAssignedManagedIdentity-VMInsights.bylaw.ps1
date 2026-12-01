# Converted from Deploy-UserAssignedManagedIdentity-VMInsights.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Deploy-UserAssignedManagedIdentity-VMInsights' {

    Properties @{
        DisplayName = '[Deprecated]: Deploy User Assigned Managed Identity for VM Insights'
        Description = 'Policy is deprecated as it''s no longer required. User-Assigned Management Identity is now centralized and deployed by Azure Landing Zones to the Management Subscription.'
        Category    = 'Managed Identity'
        Deprecated  = $true
        Version     = '1.0.0-deprecated'
        Mode        = 'Indexed'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter BringYourOwnUserAssignedManagedIdentity @{
        Type          = 'Boolean'
        AllowedValues = @($true, $false)
        DisplayName   = 'Bring Your Own User-Assigned Identity'
        Description   = 'Enable this to use your pre-created user-assigned managed identity. The pre-created identity MUST exist within the subscription otherwise the policy deployment will fail. If enabled, ensure that the User-Assigned Identity Name and Identity Resource Group Name parameters match the pre-created identity. If not enabled, the policy will create per subscription, per resource user-assigned managed identities in a new resource group named ''Built-In-Identity-RG''.'
    }
    Parameter BuiltInIdentityResourceGroupLocation @{
        Default     = 'eastus'
        DisplayName = 'Built-In-Identity-RG Location'
        Description = 'The location of the resource group ''Built-In-Identity-RG'' created by the policy. This parameter is only used when ''Bring Your Own User Assigned Identity'' parameter is false.'
    }
    Parameter Effect @{
        AllowedValues = @('AuditIfNotExists', 'DeployIfNotExists', 'Disabled')
        Default       = 'DeployIfNotExists'
        DisplayName   = 'Policy Effect'
        Description   = 'The effect determines what happens when the policy rule is evaluated to match.'
    }
    Parameter IdentityResourceGroup @{
        Default     = ''
        DisplayName = 'User-Assigned Managed Identity Resource Group Name'
        Description = 'The resource group in which the pre-created user-assigned managed identity resides.'
    }
    Parameter UserAssignedIdentityName @{
        Default     = ''
        DisplayName = 'User-Assigned Managed Identity Name'
        Description = 'The name of the pre-created user-assigned managed identity.'
    }

    Resource 'Microsoft.Compute/virtualMachines' {

        Require 'Requirement 1' {
            Arm '[requestContext().apiVersion]' | Must -BeLessThan '2018-10-01'
        }
    }

    DeployIfNotExists 'Microsoft.Compute/virtualMachines' -Role 'Contributor' -Name (Arm '[field(''name'')]') -EvaluationDelay AfterProvisioning -Effect (Param Effect) {
        Require 'identity.type, identity.userAssignedIdentities and location are as required' {
            AnyOf {
                AllOf {
                    Field identity.type | Must -ContainText 'UserAssigned'
                    Field identity.userAssignedIdentities | Must -ContainKey (Arm '[if(parameters(''bringYourOwnUserAssignedManagedIdentity''), concat(''/subscriptions/'', subscription().subscriptionId, ''/resourceGroups/'', trim(parameters(''identityResourceGroup'')), ''/providers/Microsoft.ManagedIdentity/userAssignedIdentities/'', trim(parameters(''userAssignedIdentityName''))), concat(''/subscriptions/'', subscription().subscriptionId, ''/resourceGroups/Built-In-Identity-RG/providers/Microsoft.ManagedIdentity/userAssignedIdentities/Built-In-Identity-'', field(''location'')))]')
                }
                AllOf {
                    Field identity.type | Must -Be 'UserAssigned'
                    Arm '[string(length(field(''identity.userAssignedIdentities'')))]' | Must -Be '1'
                }
            }
        }
        Deployment @{
            TemplateFile = './templates/Deploy-UserAssignedManagedIdentity-VMInsights.json'
            Scope        = 'Subscription'
            Location     = 'eastus'
            Parameters   = [ordered]@{
                bringYourOwnUserAssignedManagedIdentity = (Param BringYourOwnUserAssignedManagedIdentity)
                builtInIdentityResourceGroupLocation    = (Param BuiltInIdentityResourceGroupLocation)
                identityResourceGroup                   = (Arm '[if(parameters(''bringYourOwnUserAssignedManagedIdentity''), parameters(''identityResourceGroup''), ''Built-In-Identity-RG'')]')
                location                                = (Arm '[field(''location'')]')
                resourceId                              = (Arm '[field(''id'')]')
                uaName                                  = (Arm '[if(parameters(''bringYourOwnUserAssignedManagedIdentity''), parameters(''userAssignedIdentityName''), ''Built-In-Identity'')]')
                vmName                                  = (Arm '[field(''name'')]')
                vmResourceGroup                         = (Arm '[resourceGroup().name]')
            }
        }
    }
}
