# Converted from Enforce-Guardrails-DataFactory.alz_policy_set_definition.json by ConvertTo-Bylaw.
Initiative 'Enforce-Guardrails-DataFactory' {

    Properties @{
        DisplayName = 'Enforce recommended guardrails for Data Factory'
        Description = 'This policy initiative is a group of policies that ensures Data Factory is compliant per regulated Landing Zones.'
        Category    = 'Data Factory'
        Version     = '1.1.0'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter AdfGit @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter AdfLinkedServiceKeyVault @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter AdfManagedIdentity @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter AdfModifyPublicNetworkAccess @{
        Type          = 'string'
        AllowedValues = @('Modify', 'Disabled')
        Default       = 'Modify'
    }
    Parameter AdfSqlIntegration @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }

    PolicyDefinition @{
        Id          = 'f78ccdb4-7bf4-4106-8647-270491d2978a'
        ReferenceId = 'Deny-Adf-Managed-Identity'
        Version     = '2.*.*'
        Parameters  = @{
            effect = (Param AdfManagedIdentity)
        }
    }

    PolicyDefinition -Id '77d40665-3120-4348-b539-3192ec808307' -ReferenceId 'Deny-Adf-Git' -Version '1.*.*' -Parameters @{
        effect = (Param AdfGit)
    }

    PolicyDefinition @{
        Id          = '127ef6d7-242f-43b3-9eef-947faf1725d0'
        ReferenceId = 'Deny-Adf-Linked-Service-Key-Vault'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param AdfLinkedServiceKeyVault)
        }
    }

    PolicyDefinition @{
        Id          = '0088bc63-6dee-4a9c-9d29-91cfdc848952'
        ReferenceId = 'Deny-Adf-Sql-Integration'
        Version     = '2.*.*'
        Parameters  = @{
            effect = (Param AdfSqlIntegration)
        }
    }

    PolicyDefinition @{
        Id          = '08b1442b-7789-4130-8506-4f99a97226a7'
        ReferenceId = 'Modify-Adf-Public-Network-Access'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param AdfModifyPublicNetworkAccess)
        }
    }
}
