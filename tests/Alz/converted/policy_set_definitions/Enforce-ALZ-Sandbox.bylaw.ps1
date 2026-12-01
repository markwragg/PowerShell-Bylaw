# Converted from Enforce-ALZ-Sandbox.alz_policy_set_definition.json by ConvertTo-Bylaw.
Initiative 'Enforce-ALZ-Sandbox' {

    Properties @{
        DisplayName = 'Enforce policies in the Sandbox Landing Zone'
        Description = 'Enforce policies in the Sandbox Landing Zone.'
        Category    = 'Sandbox'
        Version     = '1.1.0'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter EffectDenyVnetPeering @{
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
        DisplayName   = 'Effect'
        Description   = 'Enable or disable the execution of the policy'
    }
    Parameter EffectNotAllowedResources @{
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
        DisplayName   = 'Effect'
        Description   = 'Enable or disable the execution of the policy'
    }
    Parameter ListOfResourceTypesNotAllowed @{
        Type        = 'Array'
        Default     = @()
        DisplayName = 'Not allowed resource types in the Sandbox landing zone'
        Description = 'Not allowed resource types in the Sandbox landing zone, default is none.'
        Metadata    = [ordered]@{ strongType = 'resourceTypes' }
    }

    PolicyDefinition @{
        Id          = '6c112d4e-5bc7-47ae-a041-ea2d9dccd749'
        ReferenceId = 'SandboxNotAllowed'
        Version     = '2.*.*'
        Parameters  = [ordered]@{
            effect                        = (Param EffectNotAllowedResources)
            listOfResourceTypesNotAllowed = (Param ListOfResourceTypesNotAllowed)
        }
    }

    PolicyDefinition @{
        Id          = '/providers/Microsoft.Management/managementGroups/contoso/providers/Microsoft.Authorization/policyDefinitions/Deny-VNET-Peer-Cross-Sub'
        ReferenceId = 'SandboxDenyVnetPeering'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param EffectDenyVnetPeering)
        }
    }
}
