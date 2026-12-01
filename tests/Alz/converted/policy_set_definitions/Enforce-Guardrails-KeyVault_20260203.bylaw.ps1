# Converted from Enforce-Guardrails-KeyVault_20260203.alz_policy_set_definition.json by ConvertTo-Bylaw.
Initiative 'Enforce-Guardrails-KeyVault_20260203' {

    Properties @{
        DisplayName = 'Enforce recommended guardrails for Azure Key Vault'
        Description = 'Enforce recommended guardrails for Azure Key Vault.'
        Category    = 'Key Vault'
        Version     = '1.0.0'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); replacesPolicy = 'Enforce-Guardrails-KeyVault'; source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter EffectKvCertLifetime @{
        AllowedValues = @('audit', 'Audit', 'deny', 'Deny', 'disabled', 'Disabled')
        Default       = 'Audit'
        DisplayName   = 'Effect - KV Certificate Lifetime'
        Description   = 'Enable or disable the execution of the policy'
    }
    Parameter EffectKvFirewallEnabled @{
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Audit'
        DisplayName   = 'Effect - KV Firewall Enabled'
        Description   = 'Enable or disable the execution of the policy'
    }
    Parameter EffectKvKeysExpire @{
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Audit'
        DisplayName   = 'Effect - KV Keys Expiry'
        Description   = 'Enable or disable the execution of the policy'
    }
    Parameter EffectKvKeysLifetime @{
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Audit'
        DisplayName   = 'Effect - KV Keys Lifetime'
        Description   = 'Enable or disable the execution of the policy'
    }
    Parameter EffectKvPurgeProtection @{
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
        DisplayName   = 'Effect - KV Purge Protection'
        Description   = 'Enable or disable the execution of the policy'
    }
    Parameter EffectKvSecretsExpire @{
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Audit'
        DisplayName   = 'Effect - KV Secrets Expiry'
        Description   = 'Enable or disable the execution of the policy'
    }
    Parameter EffectKvSecretsLifetime @{
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Audit'
        DisplayName   = 'Effect - KV Secrets Lifetime'
        Description   = 'Enable or disable the execution of the policy'
    }
    Parameter EffectKvSoftDelete @{
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
        DisplayName   = 'Effect - KV Soft Delete'
        Description   = 'Enable or disable the execution of the policy'
    }
    Parameter KeyVaultArmRbac @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter KeyVaultCertKeyTypes @{
        Type          = 'string'
        AllowedValues = @('audit', 'Audit', 'deny', 'Deny', 'disabled', 'Disabled')
        Default       = 'Deny'
    }
    Parameter KeyVaultCertValidPeriod @{
        Type    = 'integer'
        Default = 12
    }
    Parameter KeyVaultCertificateNotExpireWithinSpecifiedNumberOfDays @{
        Type          = 'string'
        AllowedValues = @('audit', 'Audit', 'deny', 'Deny', 'disabled', 'Disabled')
        Default       = 'Deny'
    }
    Parameter KeyVaultCertificateNotExpireWithinSpecifiedNumberOfDaysValue @{
        Type    = 'integer'
        Default = 90
    }
    Parameter KeyVaultCertificatesPeriod @{
        Type          = 'string'
        AllowedValues = @('audit', 'Audit', 'deny', 'Deny', 'disabled', 'Disabled')
        Default       = 'Disabled'
    }
    Parameter KeyVaultCheckMinimumRSACertificateSize @{
        Type          = 'string'
        AllowedValues = @('audit', 'Audit', 'deny', 'Deny', 'disabled', 'Disabled')
        Default       = 'Deny'
    }
    Parameter KeyVaultCheckMinimumRSAKeySize @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter KeyVaultCryptographicType @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter KeyVaultEllipticCurve @{
        Type          = 'string'
        AllowedValues = @('audit', 'Audit', 'deny', 'Deny', 'disabled', 'Disabled')
        Default       = 'Deny'
    }
    Parameter KeyVaultHsmCurveNames @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter KeyVaultHsmCurveNamesValue @{
        Type    = 'array'
        Default = @('P-256', 'P-256K', 'P-384', 'P-521')
    }
    Parameter KeyVaultHsmKeysExpiration @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter KeyVaultHsmMinimumDaysBeforeExpiration @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter KeyVaultHsmMinimumDaysBeforeExpirationValue @{
        Type    = 'integer'
        Default = 90
    }
    Parameter KeyVaultHsmPurgeProtection @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter KeyVaultIntegratedCa @{
        Type          = 'string'
        AllowedValues = @('audit', 'Audit', 'deny', 'Deny', 'disabled', 'Disabled')
        Default       = 'Deny'
    }
    Parameter KeyVaultIntegratedCaValue @{
        Type    = 'array'
        Default = @('DigiCert', 'GlobalSign')
    }
    Parameter KeyVaultManagedHsmCheckMinimumRSAKeySize @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter KeyVaultManagedHsmMinimumRSAKeySizeValue @{
        Type          = 'integer'
        AllowedValues = @(2048, 3072, 4096)
        Default       = 2048
    }
    Parameter KeyVaultMinimumRSACertificateSizeValue @{
        Type          = 'integer'
        AllowedValues = @(2048, 3072, 4096)
        Default       = 2048
    }
    Parameter KeyVaultMinimumRSAKeySizeValue @{
        Type          = 'integer'
        AllowedValues = @(2048, 3072, 4096)
        Default       = 2048
    }
    Parameter KeyVaultNonIntegratedCa @{
        Type          = 'string'
        AllowedValues = @('audit', 'Audit', 'deny', 'Deny', 'disabled', 'Disabled')
        Default       = 'Disabled'
    }
    Parameter KeyVaultNonIntegratedCaValue @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'The common name of the certificate authority'
        Description = 'The common name (CN) of the Certificate Authority (CA) provider. For example, for an issuer CN = Contoso, OU = .., DC = .., you can specify Contoso'
    }
    Parameter KeyVaultSecretContentType @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter KeysActive @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Disabled'
    }
    Parameter KeysActiveInDays @{
        Type    = 'integer'
        Default = 90
    }
    Parameter KeysCurveNames @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter KeysValidPeriod @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Disabled'
    }
    Parameter KeysValidityInDays @{
        Type    = 'integer'
        Default = 90
    }
    Parameter MaximumCertLifePercentageLife @{
        Type        = 'Integer'
        Default     = 80
        DisplayName = 'The maximum lifetime percentage'
        Description = 'Enter the percentage of lifetime of the certificate when you want to trigger the policy action. For example, to trigger a policy action at 80% of the certificate''s valid life, enter ''80''.'
    }
    Parameter MinimumCertLifeDaysBeforeExpiry @{
        Type        = 'Integer'
        Default     = 90
        DisplayName = 'The minimum days before expiry'
        Description = 'Enter the days before expiration of the certificate when you want to trigger the policy action. For example, to trigger a policy action 90 days before the certificate''s expiration, enter ''90''.'
    }
    Parameter MinimumKeysLifeDaysBeforeExpiry @{
        Type        = 'Integer'
        Default     = 90
        DisplayName = 'The minimum days before expiry'
        Description = 'Enter the days before expiration of the certificate when you want to trigger the policy action. For example, to trigger a policy action 90 days before the certificate''s expiration, enter ''90''.'
    }
    Parameter MinimumSecretsLifeDaysBeforeExpiry @{
        Type        = 'Integer'
        Default     = 90
        DisplayName = 'The minimum days before expiry'
        Description = 'Enter the days before expiration of the certificate when you want to trigger the policy action. For example, to trigger a policy action 90 days before the certificate''s expiration, enter ''90''.'
    }
    Parameter SecretsActive @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Disabled'
    }
    Parameter SecretsActiveInDays @{
        Type    = 'integer'
        Default = 90
    }
    Parameter SecretsValidPeriod @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter SecretsValidityInDays @{
        Type    = 'integer'
        Default = 90
    }

    PolicyDefinition -Id '1e66c121-a66a-4b1f-9b83-0fd99bf0fc2d' -ReferenceId 'KvSoftDelete' -Version '3.*.*' -Parameters @{
        effect = (Param EffectKvSoftDelete)
    }

    PolicyDefinition @{
        Id          = '0b60c0b2-2dc2-4e1c-b5c9-abbed971de53'
        ReferenceId = 'KvPurgeProtection'
        Version     = '2.*.*'
        Parameters  = @{
            effect = (Param EffectKvPurgeProtection)
        }
    }

    PolicyDefinition @{
        Id          = '98728c90-32c7-4049-8429-847dc0f4fe37'
        ReferenceId = 'KvSecretsExpire'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param EffectKvSecretsExpire)
        }
    }

    PolicyDefinition -Id '152b15f7-8e1f-4c1f-ab71-8c010ba5dbc0' -ReferenceId 'KvKeysExpire' -Version '1.*.*' -Parameters @{
        effect = (Param EffectKvKeysExpire)
    }

    PolicyDefinition @{
        Id          = '55615ac9-af46-4a59-874e-391cc3dfb490'
        ReferenceId = 'KvFirewallEnabled'
        Version     = '3.*.*'
        Parameters  = @{
            effect = (Param EffectKvFirewallEnabled)
        }
    }

    PolicyDefinition @{
        Id          = '12ef42cb-9903-4e39-9c26-422d29570417'
        ReferenceId = 'KvCertLifetime'
        Version     = '2.*.*'
        Parameters  = [ordered]@{
            effect                  = (Param EffectKvCertLifetime)
            maximumPercentageLife   = (Param MaximumCertLifePercentageLife)
            minimumDaysBeforeExpiry = (Param MinimumCertLifeDaysBeforeExpiry)
        }
    }

    PolicyDefinition @{
        Id          = '5ff38825-c5d8-47c5-b70e-069a21955146'
        ReferenceId = 'KvKeysLifetime'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            effect                      = (Param EffectKvKeysLifetime)
            minimumDaysBeforeExpiration = (Param MinimumKeysLifeDaysBeforeExpiry)
        }
    }

    PolicyDefinition @{
        Id          = 'b0eb591a-5e70-4534-a8bf-04b9c489584a'
        ReferenceId = 'KvSecretsLifetime'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            effect                      = (Param EffectKvSecretsLifetime)
            minimumDaysBeforeExpiration = (Param MinimumSecretsLifeDaysBeforeExpiry)
        }
    }

    PolicyDefinition @{
        Id          = 'cee51871-e572-4576-855c-047c820360f0'
        ReferenceId = 'Deny-KV-RSA-Keys-without-MinCertSize'
        Version     = '2.*.*'
        Parameters  = [ordered]@{
            effect            = (Param KeyVaultCheckMinimumRSACertificateSize)
            minimumRSAKeySize = (Param KeyVaultMinimumRSACertificateSizeValue)
        }
    }

    PolicyDefinition @{
        Id          = '86810a98-8e91-4a44-8386-ec66d0de5d57'
        ReferenceId = 'Deny-keyVaultManagedHsm-RSA-Keys-without-MinKeySize'
        Version     = '1.*.*-preview'
        Parameters  = [ordered]@{
            effect            = (Param KeyVaultManagedHsmCheckMinimumRSAKeySize)
            minimumRSAKeySize = (Param KeyVaultManagedHsmMinimumRSAKeySizeValue)
        }
    }

    PolicyDefinition @{
        Id          = '82067dbb-e53b-4e06-b631-546d197452d9'
        ReferenceId = 'Deny-KV-RSA-Keys-without-MinKeySize'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            effect            = (Param KeyVaultCheckMinimumRSAKeySize)
            minimumRSAKeySize = (Param KeyVaultMinimumRSAKeySizeValue)
        }
    }

    PolicyDefinition @{
        Id          = '12d4fa5e-1f9f-4c21-97a9-b99b3c6611b5'
        ReferenceId = 'Deny-KV-without-ArmRbac'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param KeyVaultArmRbac)
        }
    }

    PolicyDefinition @{
        Id          = 'c39ba22d-4428-4149-b981-70acb31fc383'
        ReferenceId = 'Deny-KV-Hsm-PurgeProtection'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param KeyVaultHsmPurgeProtection)
        }
    }

    PolicyDefinition @{
        Id          = '0a075868-4c26-42ef-914c-5bc007359560'
        ReferenceId = 'Deny-KV-Cert-Period'
        Version     = '2.*.*'
        Parameters  = [ordered]@{
            effect                  = (Param KeyVaultCertificatesPeriod)
            maximumValidityInMonths = (Param KeyVaultCertValidPeriod)
        }
    }

    PolicyDefinition @{
        Id          = '1d478a74-21ba-4b9f-9d8f-8e6fced0eec5'
        ReferenceId = 'Deny-KV-Hsm-Key-Expire'
        Version     = '1.*.*-preview'
        Parameters  = @{
            effect = (Param KeyVaultHsmKeysExpiration)
        }
    }

    PolicyDefinition @{
        Id          = '49a22571-d204-4c91-a7b6-09b1a586fbc9'
        ReferenceId = 'Deny-KV-Keys-Expire'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            effect                = (Param KeysValidPeriod)
            maximumValidityInDays = (Param KeysValidityInDays)
        }
    }

    PolicyDefinition @{
        Id          = '342e8053-e12e-4c44-be01-c3c2f318400f'
        ReferenceId = 'Deny-KV-Secrets-ValidityDays'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            effect                = (Param SecretsValidPeriod)
            maximumValidityInDays = (Param SecretsValidityInDays)
        }
    }

    PolicyDefinition @{
        Id          = '1151cede-290b-4ba0-8b38-0ad145ac888f'
        ReferenceId = 'Deny-KV-Key-Types'
        Version     = '2.*.*'
        Parameters  = @{
            effect = (Param KeyVaultCertKeyTypes)
        }
    }

    PolicyDefinition @{
        Id          = 'bd78111f-4953-4367-9fd5-7e08808b54bf'
        ReferenceId = 'Deny-KV-Elliptic-Curve'
        Version     = '2.*.*'
        Parameters  = @{
            effect = (Param KeyVaultEllipticCurve)
        }
    }

    PolicyDefinition @{
        Id          = '75c4f823-d65c-4f29-a733-01d0077fdbcb'
        ReferenceId = 'Deny-KV-Cryptographic-Type'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param KeyVaultCryptographicType)
        }
    }

    PolicyDefinition @{
        Id          = 'c26e4b24-cf98-4c67-b48b-5a25c4c69eb9'
        ReferenceId = 'Deny-KV-Key-Active'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            effect                = (Param KeysActive)
            maximumValidityInDays = (Param KeysActiveInDays)
        }
    }

    PolicyDefinition @{
        Id          = 'ff25f3c8-b739-4538-9d07-3d6d25cfb255'
        ReferenceId = 'Deny-KV-Curve-Names'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param KeysCurveNames)
        }
    }

    PolicyDefinition @{
        Id          = 'e8d99835-8a06-45ae-a8e0-87a91941ccfe'
        ReferenceId = 'Deny-KV-Secret-ActiveDays'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            effect                = (Param SecretsActive)
            maximumValidityInDays = (Param SecretsActiveInDays)
        }
    }

    PolicyDefinition @{
        Id          = '75262d3e-ba4a-4f43-85f8-9f72c090e5e3'
        ReferenceId = 'Deny-Kv-Secret-Content-Type'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param KeyVaultSecretContentType)
        }
    }

    PolicyDefinition @{
        Id          = 'a22f4a40-01d3-4c7d-8071-da157eeff341'
        ReferenceId = 'Deny-Kv-Non-Integrated-Ca'
        Version     = '2.*.*'
        Parameters  = [ordered]@{
            caCommonName = (Param KeyVaultNonIntegratedCaValue)
            effect       = (Param KeyVaultNonIntegratedCa)
        }
    }

    PolicyDefinition @{
        Id          = '8e826246-c976-48f6-b03e-619bb92b3d82'
        ReferenceId = 'Deny-Kv-Integrated-Ca'
        Version     = '2.*.*'
        Parameters  = [ordered]@{
            allowedCAs = (Param KeyVaultIntegratedCaValue)
            effect     = (Param KeyVaultIntegratedCa)
        }
    }

    PolicyDefinition @{
        Id          = 'ad27588c-0198-4c84-81ef-08efd0274653'
        ReferenceId = 'Deny-Kv-Hsm-MinimumDays-Before-Expiration'
        Version     = '1.*.*-preview'
        Parameters  = [ordered]@{
            effect                      = (Param KeyVaultHsmMinimumDaysBeforeExpiration)
            minimumDaysBeforeExpiration = (Param KeyVaultHsmMinimumDaysBeforeExpirationValue)
        }
    }

    PolicyDefinition @{
        Id          = 'e58fd0c1-feac-4d12-92db-0a7e9421f53e'
        ReferenceId = 'Deny-Kv-Hsm-Curve-Names'
        Version     = '1.*.*-preview'
        Parameters  = [ordered]@{
            allowedECNames = (Param KeyVaultHsmCurveNamesValue)
            effect         = (Param KeyVaultHsmCurveNames)
        }
    }

    PolicyDefinition @{
        Id          = 'f772fb64-8e40-40ad-87bc-7706e1949427'
        ReferenceId = 'Deny-Kv-Cert-Expiration-Within-Specific-Number-Days'
        Version     = '2.*.*'
        Parameters  = [ordered]@{
            daysToExpire = (Param KeyVaultCertificateNotExpireWithinSpecifiedNumberOfDaysValue)
            effect       = (Param KeyVaultCertificateNotExpireWithinSpecifiedNumberOfDays)
        }
    }
}
