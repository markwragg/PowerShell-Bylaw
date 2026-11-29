# Converted from Enforce-Guardrails-CognitiveServices.alz_policy_set_definition.json by ConvertTo-Bylaw.
Initiative 'Enforce-Guardrails-CognitiveServices' {

    Properties @{
        DisplayName = 'Enforce recommended guardrails for Cognitive Services'
        Description = 'This policy initiative is a group of policies that ensures Cognitive Services is compliant per regulated Landing Zones.'
        Category    = 'Cognitive Services'
        Version     = '1.2.0'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter CognitiveSearchLocalAuth @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter CognitiveSearchSku @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter CognitiveServicesCustomerStorage @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter CognitiveServicesLocalAuth @{
        Type          = 'string'
        AllowedValues = @('Modify', 'Disabled')
        Default       = 'Modify'
    }
    Parameter CognitiveServicesManagedIdentity @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter CognitiveServicesModifyPublicNetworkAccess @{
        Type          = 'string'
        AllowedValues = @('Modify', 'Disabled')
        Default       = 'Modify'
    }
    Parameter CognitiveServicesResourceLogs @{
        Type          = 'string'
        AllowedValues = @('AuditIfNotExists', 'Disabled')
        Default       = 'AuditIfNotExists'
    }
    Parameter ModifyCognitiveSearchLocalAuth @{
        Type          = 'string'
        AllowedValues = @('Modify', 'Disabled')
        Default       = 'Modify'
    }
    Parameter ModifyCognitiveSearchPublicEndpoint @{
        Type          = 'string'
        AllowedValues = @('Modify', 'Disabled')
        Default       = 'Modify'
    }

    PolicyDefinition -Id 'a049bf77-880b-470f-ba6d-9f21c530cf83' -ReferenceId 'Deny-CognitiveSearch-SKU' -Version '1.*.*' -Parameters @{
        effect = (Param CognitiveSearchSku)
    }

    $denyCongitiveSearchLocalAuth = @{
        Id          = '6300012e-e9a4-4649-b41f-a85f5c43be91'
        ReferenceId = 'Deny-CongitiveSearch-LocalAuth'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param CognitiveSearchLocalAuth)
        }
    }
    PolicyDefinition @denyCongitiveSearchLocalAuth

    $modifyCogntiveSearchLocalAuth = @{
        Id          = '4eb216f2-9dba-4979-86e6-5d7e63ce3b75'
        ReferenceId = 'Modify-CogntiveSearch-LocalAuth'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param ModifyCognitiveSearchLocalAuth)
        }
    }
    PolicyDefinition @modifyCogntiveSearchLocalAuth

    $modifyCogntiveSearchPublicEndpoint = @{
        Id          = '9cee519f-d9c1-4fd9-9f79-24ec3449ed30'
        ReferenceId = 'Modify-CogntiveSearch-PublicEndpoint'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param ModifyCognitiveSearchPublicEndpoint)
        }
    }
    PolicyDefinition @modifyCogntiveSearchPublicEndpoint

    $modifyCognitiveServicesPublicNetworkAccess = @{
        Id          = '47ba1dd7-28d9-4b07-a8d5-9813bed64e0c'
        ReferenceId = 'Modify-Cognitive-Services-Public-Network-Access'
        Version     = '3.*.*'
        Parameters  = @{
            effect = (Param CognitiveServicesModifyPublicNetworkAccess)
        }
    }
    PolicyDefinition @modifyCognitiveServicesPublicNetworkAccess

    $denyCognitiveServicesManagedIdentity = @{
        Id          = 'fe3fd216-4f83-4fc1-8984-2bbec80a3418'
        ReferenceId = 'Deny-Cognitive-Services-Managed-Identity'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param CognitiveServicesManagedIdentity)
        }
    }
    PolicyDefinition @denyCognitiveServicesManagedIdentity

    $denyCognitiveServicesCustomerStorage = @{
        Id          = '46aa9b05-0e60-4eae-a88b-1e9d374fa515'
        ReferenceId = 'Deny-Cognitive-Services-Customer-Storage'
        Version     = '2.*.*'
        Parameters  = @{
            effect = (Param CognitiveServicesCustomerStorage)
        }
    }
    PolicyDefinition @denyCognitiveServicesCustomerStorage

    $modifyCognitiveServicesLocalAuth = @{
        Id          = '14de9e63-1b31-492e-a5a3-c3f7fd57f555'
        ReferenceId = 'Modify-Cognitive-Services-Local-Auth'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param CognitiveServicesLocalAuth)
        }
    }
    PolicyDefinition @modifyCognitiveServicesLocalAuth

    $aineCognitiveServicesResourceLogs = @{
        Id          = 'b4330a05-a843-4bc8-bf9a-cacce50c67f4'
        ReferenceId = 'Aine-Cognitive-Services-Resource-Logs'
        Version     = '5.*.*'
        Parameters  = @{
            effect = (Param CognitiveServicesResourceLogs)
        }
    }
    PolicyDefinition @aineCognitiveServicesResourceLogs
}
