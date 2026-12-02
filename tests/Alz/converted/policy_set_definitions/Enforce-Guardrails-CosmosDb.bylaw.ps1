# Converted from Enforce-Guardrails-CosmosDb.alz_policy_set_definition.json by ConvertTo-Bylaw.
Initiative 'Enforce-Guardrails-CosmosDb' {

    Properties @{
        DisplayName = 'Enforce recommended guardrails for Cosmos DB'
        Description = 'This policy initiative is a group of policies that ensures Cosmos DB is compliant per regulated Landing Zones.'
        Category    = 'Cosmos DB'
        Version     = '1.1.0'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter CosmosDbAtp @{
        Type          = 'string'
        AllowedValues = @('DeployIfNotExists', 'Disabled')
        Default       = 'DeployIfNotExists'
    }
    Parameter CosmosDbFwRules @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter CosmosDbLocalAuth @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter CosmosDbModifyLocalAuth @{
        Type          = 'string'
        AllowedValues = @('Modify', 'Disabled')
        Default       = 'Modify'
    }
    Parameter CosmosDbModifyPublicAccess @{
        Type          = 'string'
        AllowedValues = @('Modify', 'Disabled')
        Default       = 'Modify'
    }

    PolicyDefinition @{
        Id          = 'dc2d41d1-4ab1-4666-a3e1-3d51c43e0049'
        ReferenceId = 'Modify-CosmosDb-Local-Auth'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param CosmosDbModifyLocalAuth)
        }
    }

    PolicyDefinition @{
        Id          = 'b5f04e03-92a3-4b09-9410-2cc5e5047656'
        ReferenceId = 'Dine-CosmosDb-Atp'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param CosmosDbAtp)
        }
    }

    PolicyDefinition @{
        Id          = '862e97cf-49fc-4a5c-9de4-40d4e2e7c8eb'
        ReferenceId = 'Deny-CosmosDb-Fw-Rules'
        Version     = '2.*.*'
        Parameters  = @{
            effect = (Param CosmosDbFwRules)
        }
    }

    PolicyDefinition @{
        Id          = '5450f5bd-9c72-4390-a9c4-a7aba4edfdd2'
        ReferenceId = 'Deny-CosmosDb-Local-Auth'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param CosmosDbLocalAuth)
        }
    }

    PolicyDefinition -Id '4750c32b-89c0-46af-bfcb-2e4541a818d5' -ReferenceId 'Append-CosmosDb-Metadata' -Version '1.*.*'

    PolicyDefinition @{
        Id          = 'da69ba51-aaf1-41e5-8651-607cd0b37088'
        ReferenceId = 'Modify-CosmosDb-Public-Network-Access'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param CosmosDbModifyPublicAccess)
        }
    }
}
