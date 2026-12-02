# Converted from Enforce-Guardrails-ServiceBus.alz_policy_set_definition.json by ConvertTo-Bylaw.
Initiative 'Enforce-Guardrails-ServiceBus' {

    Properties @{
        DisplayName = 'Enforce recommended guardrails for Service Bus'
        Description = 'This policy initiative is a group of policies that ensures Service Bus is compliant per regulated Landing Zones.'
        Category    = 'Service Bus'
        Version     = '1.1.0'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter ServiceBusAuthzRules @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter ServiceBusDenyDisabledLocalAuth @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter ServiceBusDoubleEncryption @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter ServiceBusModifyDisableLocalAuth @{
        Type          = 'string'
        AllowedValues = @('Modify', 'Disabled')
        Default       = 'Modify'
    }

    PolicyDefinition @{
        Id          = 'a1817ec0-a368-432a-8057-8371e17ac6ee'
        ReferenceId = 'Deny-Sb-Authz-Rules'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param ServiceBusAuthzRules)
        }
    }

    PolicyDefinition @{
        Id          = 'ebaf4f25-a4e8-415f-86a8-42d9155bef0b'
        ReferenceId = 'Deny-Sb-Encryption'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param ServiceBusDoubleEncryption)
        }
    }

    PolicyDefinition @{
        Id          = 'cfb11c26-f069-4c14-8e36-56c394dae5af'
        ReferenceId = 'Deny-Sb-LocalAuth'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param ServiceBusDenyDisabledLocalAuth)
        }
    }

    PolicyDefinition @{
        Id          = '910711a6-8aa2-4f15-ae62-1e5b2ed3ef9e'
        ReferenceId = 'Modify-Sb-LocalAuth'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param ServiceBusModifyDisableLocalAuth)
        }
    }
}
