# Converted from Enforce-Guardrails-ContainerRegistry.alz_policy_set_definition.json by ConvertTo-Bylaw.
Initiative 'Enforce-Guardrails-ContainerRegistry' {

    Properties @{
        DisplayName = 'Enforce recommended guardrails for Container Registry'
        Description = 'This policy initiative is a group of policies that ensures Container Apps is compliant per regulated Landing Zones.'
        Category    = 'Container Registry'
        Version     = '1.1.0'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter ContainerRegistryAnAuth @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter ContainerRegistryArmAudience @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter ContainerRegistryExports @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter ContainerRegistryLocalAuth @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter ContainerRegistryModifyAnAuth @{
        Type          = 'string'
        AllowedValues = @('Modify', 'Disabled')
        Default       = 'Modify'
    }
    Parameter ContainerRegistryModifyArmAudience @{
        Type          = 'string'
        AllowedValues = @('Modify', 'Disabled')
        Default       = 'Modify'
    }
    Parameter ContainerRegistryModifyLocalAuth @{
        Type          = 'string'
        AllowedValues = @('Modify', 'Disabled')
        Default       = 'Modify'
    }
    Parameter ContainerRegistryModifyPublicNetworkAccess @{
        Type          = 'string'
        AllowedValues = @('Modify', 'Disabled')
        Default       = 'Modify'
    }
    Parameter ContainerRegistryModifyRepositoryToken @{
        Type          = 'string'
        AllowedValues = @('Modify', 'Disabled')
        Default       = 'Modify'
    }
    Parameter ContainerRegistryRepositoryToken @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter ContainerRegistrySkuPrivateLink @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter ContainerRegistryUnrestrictedNetworkAccess @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }

    $modifyContainerRegistryLocalAuth = @{
        Id          = '79fdfe03-ffcb-4e55-b4d0-b925b8241759'
        ReferenceId = 'Modify-ContainerRegistry-Local-Auth'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param ContainerRegistryModifyLocalAuth)
        }
    }
    PolicyDefinition @modifyContainerRegistryLocalAuth

    $modifyContainerRegistryRepoToken = @{
        Id          = 'a9b426fe-8856-4945-8600-18c5dd1cca2a'
        ReferenceId = 'Modify-ContainerRegistry-Repo-Token'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param ContainerRegistryModifyRepositoryToken)
        }
    }
    PolicyDefinition @modifyContainerRegistryRepoToken

    $denyContainerRegistryArmAudience = @{
        Id          = '42781ec6-6127-4c30-bdfa-fb423a0047d3'
        ReferenceId = 'Deny-ContainerRegistry-Arm-Audience'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param ContainerRegistryArmAudience)
        }
    }
    PolicyDefinition @denyContainerRegistryArmAudience

    $modifyContainerRegistryArmAudience = @{
        Id          = '785596ed-054f-41bc-aaec-7f3d0ba05725'
        ReferenceId = 'Modify-ContainerRegistry-Arm-Audience'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param ContainerRegistryModifyArmAudience)
        }
    }
    PolicyDefinition @modifyContainerRegistryArmAudience

    $denyContainerRegistrySkuPrivateLink = @{
        Id          = 'bd560fc0-3c69-498a-ae9f-aa8eb7de0e13'
        ReferenceId = 'Deny-ContainerRegistry-Sku-PrivateLink'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param ContainerRegistrySkuPrivateLink)
        }
    }
    PolicyDefinition @denyContainerRegistrySkuPrivateLink

    $modifyContainerRegistryAnonymousAuth = @{
        Id          = 'cced2946-b08a-44fe-9fd9-e4ed8a779897'
        ReferenceId = 'Modify-ContainerRegistry-Anonymous-Auth'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param ContainerRegistryModifyAnAuth)
        }
    }
    PolicyDefinition @modifyContainerRegistryAnonymousAuth

    $denyContainerRegistryAnonymousAuth = @{
        Id          = '9f2dea28-e834-476c-99c5-3507b4728395'
        ReferenceId = 'Deny-ContainerRegistry-Anonymous-Auth'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param ContainerRegistryAnAuth)
        }
    }
    PolicyDefinition @denyContainerRegistryAnonymousAuth

    $denyContainerRegistryExports = @{
        Id          = '524b0254-c285-4903-bee6-bb8126cde579'
        ReferenceId = 'Deny-ContainerRegistry-Exports'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param ContainerRegistryExports)
        }
    }
    PolicyDefinition @denyContainerRegistryExports

    $denyContainerRegistryLocalAuth = @{
        Id          = 'dc921057-6b28-4fbe-9b83-f7bec05db6c2'
        ReferenceId = 'Deny-ContainerRegistry-Local-Auth'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param ContainerRegistryLocalAuth)
        }
    }
    PolicyDefinition @denyContainerRegistryLocalAuth

    $denyContainerRegistryRepoToken = @{
        Id          = 'ff05e24e-195c-447e-b322-5e90c9f9f366'
        ReferenceId = 'Deny-ContainerRegistry-Repo-Token'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param ContainerRegistryRepositoryToken)
        }
    }
    PolicyDefinition @denyContainerRegistryRepoToken

    $denyContainerRegistryUnrestrictedNetworkAccess = @{
        Id          = 'd0793b48-0edc-4296-a390-4c75d1bdfd71'
        ReferenceId = 'Deny-ContainerRegistry-Unrestricted-Network-Access'
        Version     = '2.*.*'
        Parameters  = @{
            effect = (Param ContainerRegistryUnrestrictedNetworkAccess)
        }
    }
    PolicyDefinition @denyContainerRegistryUnrestrictedNetworkAccess

    $modifyContainerRegistryPublicNetworkAccess = @{
        Id          = 'a3701552-92ea-433e-9d17-33b7f1208fc9'
        ReferenceId = 'Modify-ContainerRegistry-Public-Network-Access'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param ContainerRegistryModifyPublicNetworkAccess)
        }
    }
    PolicyDefinition @modifyContainerRegistryPublicNetworkAccess
}
