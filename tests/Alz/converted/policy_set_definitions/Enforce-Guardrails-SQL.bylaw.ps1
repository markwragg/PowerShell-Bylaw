# Converted from Enforce-Guardrails-SQL.alz_policy_set_definition.json by ConvertTo-Bylaw.
Initiative 'Enforce-Guardrails-SQL' {

    Properties @{
        DisplayName = 'Enforce recommended guardrails for SQL and SQL Managed Instance'
        Description = 'This policy initiative is a group of policies that ensures SQL and SQL Managed Instance is compliant per regulated Landing Zones.'
        Category    = 'SQL'
        Version     = '2.0.0'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter ModifySqlPublicNetworkAccess @{
        Type          = 'string'
        AllowedValues = @('Modify', 'Disabled')
        Default       = 'Modify'
    }
    Parameter SqlAadOnly @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter SqlManagedAadOnly @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter SqlManagedDefender @{
        Type          = 'string'
        AllowedValues = @('DeployIfNotExists', 'Disabled')
        Default       = 'DeployIfNotExists'
    }

    PolicyDefinition @{
        Id          = 'c5a62eb0-c65a-4220-8a4d-f70dd4ca95dd'
        ReferenceId = 'Dine-Sql-Managed-Defender'
        Version     = '2.*.*'
        Parameters  = @{
            effect = (Param SqlManagedDefender)
        }
    }

    PolicyDefinition @{
        Id          = 'abda6d70-9778-44e7-84a8-06713e6db027'
        ReferenceId = 'Deny-Sql-Aad-Only'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param SqlAadOnly)
        }
    }

    PolicyDefinition @{
        Id          = 'b3a22bc9-66de-45fb-98fa-00f5df42f41a'
        ReferenceId = 'Deny-Sql-Entra-Required'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param SqlAadOnly)
        }
    }

    PolicyDefinition @{
        Id          = '78215662-041e-49ed-a9dd-5385911b3a1f'
        ReferenceId = 'Deny-Sql-Managed-Aad-Only'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param SqlManagedAadOnly)
        }
    }

    PolicyDefinition @{
        Id          = '0c28c3fb-c244-42d5-a9bf-f35f2999577b'
        ReferenceId = 'Deny-Sql-Managed-Entra-Required'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param SqlManagedAadOnly)
        }
    }

    PolicyDefinition -Id '6134c3db-786f-471e-87bc-8f479dc890f6' -ReferenceId 'Dine-Sql-Adv-Data' -Version '1.*.*'

    PolicyDefinition @{
        Id          = '28b0b1e5-17ba-4963-a7a4-5a1ab4400a0b'
        ReferenceId = 'Modify-Sql-PublicNetworkAccess'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param ModifySqlPublicNetworkAccess)
        }
    }
}
