# Converted from Enforce-Guardrails-OpenAI.alz_policy_set_definition.json by ConvertTo-Bylaw.
Initiative 'Enforce-Guardrails-OpenAI' {

    Properties @{
        DisplayName = 'Enforce recommended guardrails for Open AI (Cognitive Service)'
        Description = 'This policy initiative is a group of policies that ensures Open AI (Cognitive Service) is compliant per regulated Landing Zones.'
        Category    = 'Cognitive Services'
        Version     = '1.2.0'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter AzureAiDiagSettings @{
        Type          = 'string'
        AllowedValues = @('AuditIfNotExists', 'Disabled')
        Default       = 'AuditIfNotExists'
    }
    Parameter AzureAiDisableLocalKey @{
        Type          = 'string'
        AllowedValues = @('DeployIfNotExists', 'Disabled')
        Default       = 'DeployIfNotExists'
    }
    Parameter AzureAiDisableLocalKey2 @{
        Type          = 'string'
        AllowedValues = @('DeployIfNotExists', 'Disabled')
        Default       = 'DeployIfNotExists'
    }
    Parameter AzureAiNetworkAccess @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter AzureAiPrivateLink @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Disabled')
        Default       = 'Audit'
    }
    Parameter CognitiveServicesCustomerStorage @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter CognitiveServicesDisableLocalAuth @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter CognitiveServicesManagedIdentity @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter CognitiveServicesModifyDisableLocalAuth @{
        Type          = 'string'
        AllowedValues = @('Modify', 'Disabled')
        Default       = 'Modify'
    }
    Parameter CognitiveServicesNetworkAcls @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter CognitiveServicesOutboundNetworkAccess @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }

    $denyOpenAiOutboundNetworkAccess = @{
        Id          = '/providers/Microsoft.Management/managementGroups/contoso/providers/Microsoft.Authorization/policyDefinitions/Deny-CognitiveServices-RestrictOutboundNetworkAccess'
        ReferenceId = 'Deny-OpenAi-OutboundNetworkAccess'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param CognitiveServicesOutboundNetworkAccess)
        }
    }
    PolicyDefinition @denyOpenAiOutboundNetworkAccess

    $denyOpenAiNetworkAcls = @{
        Id          = '/providers/Microsoft.Management/managementGroups/contoso/providers/Microsoft.Authorization/policyDefinitions/Deny-CognitiveServices-NetworkAcls'
        ReferenceId = 'Deny-OpenAi-NetworkAcls'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param CognitiveServicesNetworkAcls)
        }
    }
    PolicyDefinition @denyOpenAiNetworkAcls

    $denyCognitiveServicesManagedIdentity = @{
        Id          = 'fe3fd216-4f83-4fc1-8984-2bbec80a3418'
        ReferenceId = 'Deny-Cognitive-Services-Managed-Identity'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param CognitiveServicesManagedIdentity)
        }
    }
    PolicyDefinition @denyCognitiveServicesManagedIdentity

    $denyCognitiveServicesLocalAuth = @{
        Id          = '71ef260a-8f18-47b7-abcb-62d0673d94dc'
        ReferenceId = 'Deny-Cognitive-Services-Local-Auth'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param CognitiveServicesDisableLocalAuth)
        }
    }
    PolicyDefinition @denyCognitiveServicesLocalAuth

    $denyCognitiveServicesCustStorage = @{
        Id          = '46aa9b05-0e60-4eae-a88b-1e9d374fa515'
        ReferenceId = 'Deny-Cognitive-Services-Cust-Storage'
        Version     = '2.*.*'
        Parameters  = @{
            effect = (Param CognitiveServicesCustomerStorage)
        }
    }
    PolicyDefinition @denyCognitiveServicesCustStorage

    $modifyCognitiveServicesLocalAuth = @{
        Id          = '14de9e63-1b31-492e-a5a3-c3f7fd57f555'
        ReferenceId = 'Modify-Cognitive-Services-Local-Auth'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param CognitiveServicesModifyDisableLocalAuth)
        }
    }
    PolicyDefinition @modifyCognitiveServicesLocalAuth

    PolicyDefinition -Id '037eea7a-bd0a-46c5-9a66-03aea78705d3' -ReferenceId 'Deny-AzureAI-Network-Access' -Version '3.*.*' -Parameters @{
        effect = (Param AzureAiNetworkAccess)
    }

    PolicyDefinition -Id 'd6759c02-b87f-42b7-892e-71b3f471d782' -ReferenceId 'Audit-AzureAI-Private-Link' -Version '1.*.*' -Parameters @{
        effect = (Param AzureAiPrivateLink)
    }

    PolicyDefinition -Id 'd45520cb-31ca-44ba-8da2-fcf914608544' -ReferenceId 'Dine-AzureAI-Local-Key' -Version '1.*.*' -Parameters @{
        effect = (Param AzureAiDisableLocalKey)
    }

    PolicyDefinition -Id '55eff01b-f2bd-4c32-9203-db285f709d30' -ReferenceId 'Dine-AzureAI-Local-Key2' -Version '1.*.*' -Parameters @{
        effect = (Param AzureAiDisableLocalKey2)
    }

    PolicyDefinition -Id '1b4d1c4e-934c-4703-944c-27c82c06bebb' -ReferenceId 'Aine-AzureAI-Diag-Settings' -Version '1.*.*' -Parameters @{
        effect = (Param AzureAiDiagSettings)
    }
}
