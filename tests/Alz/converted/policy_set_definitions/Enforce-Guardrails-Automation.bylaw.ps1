# Converted from Enforce-Guardrails-Automation.alz_policy_set_definition.json by ConvertTo-Bylaw.
Initiative 'Enforce-Guardrails-Automation' {

    Properties @{
        DisplayName = '[Deprecated]: Enforce recommended guardrails for Automation Account'
        Description = 'This policy initiative is a group of policies that ensures Automation Account is compliant per regulated Landing Zones. Superseded by https://www.azadvertizer.net/azpolicyinitiativesadvertizer/Enforce-Guardrails-Automation_20260910.html'
        Category    = 'Automation'
        Deprecated  = $true
        Version     = '1.1.0-deprecated'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/'; supersededBy = 'Enforce-Guardrails-Automation_20260910' }
    }

    Parameter AaLocalAuth @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Disabled', 'Deny')
        Default       = 'Deny'
    }
    Parameter AaManagedIdentity @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Disabled')
        Default       = 'Audit'
    }
    Parameter AaModifyLocalAuth @{
        Type          = 'string'
        AllowedValues = @('Modify', 'Disabled')
        Default       = 'Modify'
    }
    Parameter AaModifyPublicNetworkAccess @{
        Type          = 'string'
        AllowedValues = @('Modify', 'Disabled')
        Default       = 'Modify'
    }
    Parameter AaVariablesEncryption @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Disabled', 'Deny')
        Default       = 'Deny'
    }
    Parameter AutoHotPatch @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Disabled', 'Deny')
        Default       = 'Deny'
    }

    PolicyDefinition @{
        Id          = '6d02d2f7-e38b-4bdc-96f3-adc0a8726abc'
        ReferenceId = 'Deny-Windows-Vm-HotPatch'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param AutoHotPatch)
        }
    }

    PolicyDefinition @{
        Id          = 'dea83a72-443c-4292-83d5-54a2f98749c0'
        ReferenceId = 'Deny-Aa-Managed-Identity'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param AaManagedIdentity)
        }
    }

    PolicyDefinition @{
        Id          = '48c5f1cb-14ad-4797-8e3b-f78ab3f8d700'
        ReferenceId = 'Deny-Aa-Local-Auth'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param AaLocalAuth)
        }
    }

    PolicyDefinition @{
        Id          = '3657f5a0-770e-44a3-b44e-9431ba1e9735'
        ReferenceId = 'Deny-Aa-Variables-Encrypt'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param AaVariablesEncryption)
        }
    }

    PolicyDefinition @{
        Id          = '30d1d58e-8f96-47a5-8564-499a3f3cca81'
        ReferenceId = 'Modify-Aa-Local-Auth'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param AaModifyLocalAuth)
        }
    }

    PolicyDefinition @{
        Id          = '23b36a7c-9d26-4288-a8fd-c1d2fa284d8c'
        ReferenceId = 'Modify-Aa-Public-Network-Access'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param AaModifyPublicNetworkAccess)
        }
    }
}
