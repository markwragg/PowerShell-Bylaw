# Converted from Enforce-Guardrails-PostgreSQL.alz_policy_set_definition.json by ConvertTo-Bylaw.
Initiative 'Enforce-Guardrails-PostgreSQL' {

    Properties @{
        DisplayName = 'Enforce recommended guardrails for PostgreSQL'
        Description = 'This policy initiative is a group of policies that ensures PostgreSQL is compliant per regulated Landing Zones.'
        Category    = 'PostgreSQL'
        Version     = '1.2.0'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter PostgreSqlAdvThreatProtection @{
        Type          = 'string'
        AllowedValues = @('DeployIfNotExists', 'Disabled')
        Default       = 'DeployIfNotExists'
    }

    $dinePostgreSqlAdvThreatProtection = @{
        Id          = 'db048e65-913c-49f9-bb5f-1084184671d3'
        ReferenceId = 'Dine-PostgreSql-Adv-Threat-Protection'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param PostgreSqlAdvThreatProtection)
        }
    }
    PolicyDefinition @dinePostgreSqlAdvThreatProtection

    $dinePostgreSqlFlexibleAdvThreatProtection = @{
        Id          = '2a6ae02f-7590-40d7-88ba-b18e205a32fd'
        ReferenceId = 'Dine-PostgreSql-Flexible-Adv-Threat-Protection'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param PostgreSqlAdvThreatProtection)
        }
    }
    PolicyDefinition @dinePostgreSqlFlexibleAdvThreatProtection
}
