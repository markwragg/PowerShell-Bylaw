# Converted from Enforce-Guardrails-DataExplorer.alz_policy_set_definition.json by ConvertTo-Bylaw.
Initiative 'Enforce-Guardrails-DataExplorer' {

    Properties @{
        DisplayName = 'Enforce recommended guardrails for Data Explorer'
        Description = 'This policy initiative is a group of policies that ensures Data Explorer is compliant per regulated Landing Zones.'
        Category    = 'Azure Data Explorer'
        Version     = '1.1.0'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter AdxDoubleEncryption @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter AdxEncryption @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter AdxModifyPublicNetworkAccess @{
        Type          = 'string'
        AllowedValues = @('Modify', 'Disabled')
        Default       = 'Modify'
    }
    Parameter AdxSku @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }

    PolicyDefinition @{
        Id          = '1fec9658-933f-4b3e-bc95-913ed22d012b'
        ReferenceId = 'Deny-ADX-Sku-without-PL-Support'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param AdxSku)
        }
    }

    PolicyDefinition @{
        Id          = 'ec068d99-e9c7-401f-8cef-5bdde4e6ccf1'
        ReferenceId = 'Deny-ADX-Double-Encryption'
        Version     = '2.*.*'
        Parameters  = @{
            effect = (Param AdxDoubleEncryption)
        }
    }

    PolicyDefinition @{
        Id          = 'f4b53539-8df9-40e4-86c6-6b607703bd4e'
        ReferenceId = 'Deny-ADX-Encryption'
        Version     = '2.*.*'
        Parameters  = @{
            effect = (Param AdxEncryption)
        }
    }

    PolicyDefinition @{
        Id          = '7b32f193-cb28-4e15-9a98-b9556db0bafa'
        ReferenceId = 'Modify-ADX-Public-Network-Access'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param AdxModifyPublicNetworkAccess)
        }
    }
}
