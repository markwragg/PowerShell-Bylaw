# Converted from Enforce-Guardrails-APIM.alz_policy_set_definition.json by ConvertTo-Bylaw.
Initiative 'Enforce-Guardrails-APIM' {

    Properties @{
        DisplayName = 'Enforce recommended guardrails for API Management'
        Description = 'This policy initiative is a group of policies that ensures API Management is compliant per regulated Landing Zones.'
        Category    = 'API Management'
        Version     = '1.1.0'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter ApiSubscriptionScope @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter ApimApiBackendCertValidation @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter ApimCallApiAuthn @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter ApimDirectApiEndpoint @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter ApimDisablePublicNetworkAccess @{
        Type          = 'string'
        AllowedValues = @('DeployIfNotExists', 'Disabled')
        Default       = 'DeployIfNotExists'
    }
    Parameter ApimEncryptedProtocols @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter ApimSecrets @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter ApimSkuVnet @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter ApimTls @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter ApimVnetUsage @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter MinimumApiVersion @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }

    PolicyDefinition @{
        Id          = 'f1cc7827-022c-473e-836e-5a51cae0b249'
        ReferenceId = 'Deny-Apim-without-Kv'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param ApimSecrets)
        }
    }

    PolicyDefinition @{
        Id          = 'ef619a2c-cc4d-4d03-b2ba-8c94a834d85b'
        ReferenceId = 'Deny-Apim-without-Vnet'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param ApimVnetUsage)
        }
    }

    PolicyDefinition @{
        Id          = '/providers/Microsoft.Management/managementGroups/contoso/providers/Microsoft.Authorization/policyDefinitions/Deny-APIM-TLS'
        ReferenceId = 'Deny-APIM-TLS'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param ApimTls)
        }
    }

    PolicyDefinition @{
        Id          = 'ee7495e7-3ba7-40b6-bfee-c29e22cc75d4'
        ReferenceId = 'Deny-Apim-Protocols'
        Version     = '2.*.*'
        Parameters  = @{
            effect = (Param ApimEncryptedProtocols)
        }
    }

    PolicyDefinition @{
        Id          = 'c15dcc82-b93c-4dcb-9332-fbf121685b54'
        ReferenceId = 'Deny-Apim-Authn'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param ApimCallApiAuthn)
        }
    }

    PolicyDefinition @{
        Id          = 'b741306c-968e-4b67-b916-5675e5c709f4'
        ReferenceId = 'Deny-Apim-Direct-Endpoint'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param ApimDirectApiEndpoint)
        }
    }

    PolicyDefinition @{
        Id          = '92bb331d-ac71-416a-8c91-02f2cb734ce4'
        ReferenceId = 'Deny-Apim-Cert-Validation'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param ApimApiBackendCertValidation)
        }
    }

    PolicyDefinition @{
        Id          = '7ca8c8ac-3a6e-493d-99ba-c5fa35347ff2'
        ReferenceId = 'Dine-Apim-Public-NetworkAccess'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param ApimDisablePublicNetworkAccess)
        }
    }

    PolicyDefinition @{
        Id          = '73ef9241-5d81-4cd4-b483-8443d1730fe5'
        ReferenceId = 'Deny-Apim-Sku-Vnet'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param ApimSkuVnet)
        }
    }

    PolicyDefinition @{
        Id          = '549814b6-3212-4203-bdc8-1548d342fb67'
        ReferenceId = 'Deny-Apim-Version'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param MinimumApiVersion)
        }
    }

    PolicyDefinition @{
        Id          = '3aa03346-d8c5-4994-a5bc-7652c2a2aef1'
        ReferenceId = 'Deny-Api-subscription-scope'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param ApiSubscriptionScope)
        }
    }
}
