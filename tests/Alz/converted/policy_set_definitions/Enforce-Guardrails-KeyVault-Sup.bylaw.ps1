# Converted from Enforce-Guardrails-KeyVault-Sup.alz_policy_set_definition.json by ConvertTo-Bylaw.
Initiative 'Enforce-Guardrails-KeyVault-Sup' {

    Properties @{
        DisplayName = 'Enforce additional recommended guardrails for Key Vault'
        Description = 'This policy initiative is a group of policies that ensures Key Vault is compliant per regulated Landing Zones.'
        Category    = 'Key Vault'
        Version     = '1.1.0'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter KeyVaultManagedHsmDisablePublicNetworkModify @{
        Type          = 'string'
        AllowedValues = @('Modify', 'Disabled')
        Default       = 'Modify'
    }
    Parameter KeyVaultModifyFw @{
        Type          = 'string'
        AllowedValues = @('Modify', 'Disabled')
        Default       = 'Modify'
    }

    $modifyKVPublicNetworkAccess = @{
        Id          = '84d327c3-164a-4685-b453-900478614456'
        ReferenceId = 'Modify-KV-PublicNetworkAccess'
        Version     = '2.*.*-preview'
        Parameters  = @{
            effect = (Param KeyVaultManagedHsmDisablePublicNetworkModify)
        }
    }
    PolicyDefinition @modifyKVPublicNetworkAccess

    PolicyDefinition -Id 'ac673a9a-f77d-4846-b2d8-a57f8e1c01dc' -ReferenceId 'Modify-KV-Fw' -Version '1.*.*' -Parameters @{
        effect = (Param KeyVaultModifyFw)
    }
}
