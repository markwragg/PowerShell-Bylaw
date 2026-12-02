# Converted from Enforce-Guardrails-MySQL.alz_policy_set_definition.json by ConvertTo-Bylaw.
Initiative 'Enforce-Guardrails-MySQL' {

    Properties @{
        DisplayName = 'Enforce recommended guardrails for MySQL'
        Description = 'This policy initiative is a group of policies that ensures MySQL is compliant per regulated Landing Zones.'
        Category    = 'MySQL'
        Version     = '1.1.0'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter MySqlAdvThreatProtection @{
        Type          = 'string'
        AllowedValues = @('DeployIfNotExists', 'Disabled')
        Default       = 'DeployIfNotExists'
    }
    Parameter MySqlInfraEncryption @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }

    PolicyDefinition @{
        Id          = '80ed5239-4122-41ed-b54a-6f1fa7552816'
        ReferenceId = 'Dine-MySql-Adv-Threat-Protection'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param MySqlAdvThreatProtection)
        }
    }

    PolicyDefinition @{
        Id          = '3a58212a-c829-4f13-9872-6371df2fd0b4'
        ReferenceId = 'Deny-MySql-Infra-Encryption'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param MySqlInfraEncryption)
        }
    }
}
