# Converted from Enforce-Guardrails-BotService.alz_policy_set_definition.json by ConvertTo-Bylaw.
Initiative 'Enforce-Guardrails-BotService' {

    Properties @{
        DisplayName = 'Enforce recommended guardrails for Bot Service'
        Description = 'This policy initiative is a group of policies that ensures Bot Service is compliant per regulated Landing Zones.'
        Category    = 'Bot Service'
        Version     = '1.1.0'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter BotServiceIsolatedMode @{
        Type          = 'string'
        AllowedValues = @('Audit', 'audit', 'Deny', 'deny', 'Disabled', 'disabled')
        Default       = 'Deny'
    }
    Parameter BotServiceLocalAuth @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter BotServicePrivateLink @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Disabled')
        Default       = 'Audit'
    }
    Parameter BotServiceValidUri @{
        Type          = 'string'
        AllowedValues = @('Audit', 'audit', 'Deny', 'deny', 'Disabled', 'disabled')
        Default       = 'Deny'
    }

    PolicyDefinition @{
        Id          = '6164527b-e1ee-4882-8673-572f425f5e0a'
        ReferenceId = 'Deny-BotService-Valid-Uri'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param BotServiceValidUri)
        }
    }

    PolicyDefinition @{
        Id          = '52152f42-0dda-40d9-976e-abb1acdd611e'
        ReferenceId = 'Deny-BotService-Isolated-Mode'
        Version     = '2.*.*'
        Parameters  = @{
            effect = (Param BotServiceIsolatedMode)
        }
    }

    PolicyDefinition @{
        Id          = 'ffea632e-4e3a-4424-bf78-10e179bb2e1a'
        ReferenceId = 'Deny-BotService-Local-Auth'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param BotServiceLocalAuth)
        }
    }

    PolicyDefinition @{
        Id          = 'ad5621d6-a877-4407-aa93-a950b428315e'
        ReferenceId = 'Audit-BotService-Private-Link'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param BotServicePrivateLink)
        }
    }
}
