# Converted from Enforce-Guardrails-VirtualDesktop.alz_policy_set_definition.json by ConvertTo-Bylaw.
Initiative 'Enforce-Guardrails-VirtualDesktop' {

    Properties @{
        DisplayName = 'Enforce recommended guardrails for Virtual Desktop'
        Description = 'This policy initiative is a group of policies that ensures Virtual Desktop is compliant per regulated Landing Zones.'
        Category    = 'Desktop Virtualization'
        Version     = '1.1.0'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter AvdHostPoolModifyPublicNetworkAccess @{
        Type          = 'string'
        AllowedValues = @('Modify', 'Disabled')
        Default       = 'Modify'
    }
    Parameter AvdWorkspaceModifyPublicNetworkAccess @{
        Type          = 'string'
        AllowedValues = @('Modify', 'Disabled')
        Default       = 'Modify'
    }

    $modifyWorkspacePublicNetworkAccess = @{
        Id          = 'ce6ebf1d-0b94-4df9-9257-d8cacc238b4f'
        ReferenceId = 'Modify-Workspace-PublicNetworkAccess'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param AvdWorkspaceModifyPublicNetworkAccess)
        }
    }
    PolicyDefinition @modifyWorkspacePublicNetworkAccess

    $modifyHostpoolPublicNetworkAccess = @{
        Id          = '2a0913ff-51e7-47b8-97bb-ea17127f7c8d'
        ReferenceId = 'Modify-Hostpool-PublicNetworkAccess'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param AvdHostPoolModifyPublicNetworkAccess)
        }
    }
    PolicyDefinition @modifyHostpoolPublicNetworkAccess
}
