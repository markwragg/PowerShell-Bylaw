# Converted from Enforce-Guardrails-Storage.alz_policy_set_definition.json by ConvertTo-Bylaw.
Initiative 'Enforce-Guardrails-Storage' {

    Properties @{
        DisplayName = 'Enforce recommended guardrails for Storage Account'
        Description = 'This policy initiative is a group of policies that ensures Storage is compliant per regulated Landing Zones.'
        Category    = 'Storage'
        Version     = '1.1.0'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter ModifyStorageAccountPublicEndpoint @{
        Type          = 'string'
        AllowedValues = @('Modify', 'Disabled')
        Default       = 'Modify'
    }
    Parameter ModifyStorageFileSyncPublicEndpoint @{
        Type          = 'string'
        AllowedValues = @('Modify', 'Disabled')
        Default       = 'Modify'
    }
    Parameter StorageAccountNetworkRules @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter StorageAccountRestrictNetworkRules @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter StorageAccountSharedKey @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter StorageAccountsAllowedCopyScope @{
        Type    = 'string'
        Default = 'AAD'
    }
    Parameter StorageAccountsCopyScope @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter StorageAccountsCrossTenant @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter StorageAccountsDoubleEncryption @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter StorageAccountsInfraEncryption @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter StorageAccountsModifyDisablePublicNetworkAccess @{
        Type          = 'string'
        AllowedValues = @('Modify', 'Disabled')
        Default       = 'Modify'
    }
    Parameter StorageAllowedNetworkAclsBypass @{
        Type    = 'array'
        Default = @('None')
    }
    Parameter StorageClassicToArm @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter StorageContainerDeleteRetentionPolicy @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter StorageCorsRules @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter StorageKeysExpiration @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter StorageLocalUser @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Disabled'
    }
    Parameter StorageMinContainerDeleteRetentionInDays @{
        Type    = 'Integer'
        Default = 7
    }
    Parameter StorageNetworkAclsBypass @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter StorageNetworkAclsVirtualNetworkRules @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter StorageResourceAccessRulesResourceId @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter StorageResourceAccessRulesTenantId @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter StorageServicesEncryption @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter StorageSftp @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter StorageThreatProtection @{
        Type          = 'string'
        AllowedValues = @('DeployIfNotExists', 'Disabled')
        Default       = 'DeployIfNotExists'
    }

    $denyStorageCopyScope = @{
        Id          = '/providers/Microsoft.Management/managementGroups/contoso/providers/Microsoft.Authorization/policyDefinitions/Deny-Storage-CopyScope'
        ReferenceId = 'Deny-Storage-CopyScope'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            allowedCopyScope = (Param StorageAccountsAllowedCopyScope)
            effect           = (Param StorageAccountsCopyScope)
        }
    }
    PolicyDefinition @denyStorageCopyScope

    $denyStorageServicesEncryption = @{
        Id          = '/providers/Microsoft.Management/managementGroups/contoso/providers/Microsoft.Authorization/policyDefinitions/Deny-Storage-ServicesEncryption'
        ReferenceId = 'Deny-Storage-ServicesEncryption'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param StorageServicesEncryption)
        }
    }
    PolicyDefinition @denyStorageServicesEncryption

    $denyStorageLocalUser = @{
        Id          = '/providers/Microsoft.Management/managementGroups/contoso/providers/Microsoft.Authorization/policyDefinitions/Deny-Storage-LocalUser'
        ReferenceId = 'Deny-Storage-LocalUser'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param StorageLocalUser)
        }
    }
    PolicyDefinition @denyStorageLocalUser

    $denyStorageSFTP = @{
        Id          = '/providers/Microsoft.Management/managementGroups/contoso/providers/Microsoft.Authorization/policyDefinitions/Deny-Storage-SFTP'
        ReferenceId = 'Deny-Storage-SFTP'
        Parameters  = @{
            effect = (Param StorageSftp)
        }
    }
    PolicyDefinition @denyStorageSFTP

    $denyStorageNetworkAclsBypass = @{
        Id          = '/providers/Microsoft.Management/managementGroups/contoso/providers/Microsoft.Authorization/policyDefinitions/Deny-Storage-NetworkAclsBypass'
        ReferenceId = 'Deny-Storage-NetworkAclsBypass'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            allowedBypassOptions = (Param StorageAllowedNetworkAclsBypass)
            effect               = (Param StorageNetworkAclsBypass)
        }
    }
    PolicyDefinition @denyStorageNetworkAclsBypass

    $denyStorageResourceAccessRulesTenantId = @{
        Id          = '/providers/Microsoft.Management/managementGroups/contoso/providers/Microsoft.Authorization/policyDefinitions/Deny-Storage-ResourceAccessRulesTenantId'
        ReferenceId = 'Deny-Storage-ResourceAccessRulesTenantId'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param StorageResourceAccessRulesTenantId)
        }
    }
    PolicyDefinition @denyStorageResourceAccessRulesTenantId

    $denyStorageResourceAccessRulesResourceId = @{
        Id          = '/providers/Microsoft.Management/managementGroups/contoso/providers/Microsoft.Authorization/policyDefinitions/Deny-Storage-ResourceAccessRulesResourceId'
        ReferenceId = 'Deny-Storage-ResourceAccessRulesResourceId'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param StorageResourceAccessRulesResourceId)
        }
    }
    PolicyDefinition @denyStorageResourceAccessRulesResourceId

    $denyStorageNetworkAclsVirtualNetworkRules = @{
        Id          = '/providers/Microsoft.Management/managementGroups/contoso/providers/Microsoft.Authorization/policyDefinitions/Deny-Storage-NetworkAclsVirtualNetworkRules'
        ReferenceId = 'Deny-Storage-NetworkAclsVirtualNetworkRules'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param StorageNetworkAclsVirtualNetworkRules)
        }
    }
    PolicyDefinition @denyStorageNetworkAclsVirtualNetworkRules

    $denyStorageContainerDeleteRetentionPolicy = @{
        Id          = '/providers/Microsoft.Management/managementGroups/contoso/providers/Microsoft.Authorization/policyDefinitions/Deny-Storage-ContainerDeleteRetentionPolicy'
        ReferenceId = 'Deny-Storage-ContainerDeleteRetentionPolicy'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            effect                            = (Param StorageContainerDeleteRetentionPolicy)
            minContainerDeleteRetentionInDays = (Param StorageMinContainerDeleteRetentionInDays)
        }
    }
    PolicyDefinition @denyStorageContainerDeleteRetentionPolicy

    $denyStorageCorsRules = @{
        Id          = '/providers/Microsoft.Management/managementGroups/contoso/providers/Microsoft.Authorization/policyDefinitions/Deny-Storage-CorsRules'
        ReferenceId = 'Deny-Storage-CorsRules'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param StorageCorsRules)
        }
    }
    PolicyDefinition @denyStorageCorsRules

    $denyStorageAccountEncryption = @{
        Id          = 'bfecdea6-31c4-4045-ad42-71b9dc87247d'
        ReferenceId = 'Deny-Storage-Account-Encryption'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param StorageAccountsDoubleEncryption)
        }
    }
    PolicyDefinition @denyStorageAccountEncryption

    PolicyDefinition -Id '92a89a79-6c52-4a7e-a03f-61306fc49312' -ReferenceId 'Deny-Storage-Cross-Tenant' -Version '1.*.*' -Parameters @{
        effect = (Param StorageAccountsCrossTenant)
    }

    PolicyDefinition -Id '8c6a50c6-9ffd-4ae7-986f-5fa6111f9a54' -ReferenceId 'Deny-Storage-Shared-Key' -Version '2.*.*' -Parameters @{
        effect = (Param StorageAccountSharedKey)
    }

    $denyStorageInfraEncryption = @{
        Id          = '4733ea7b-a883-42fe-8cac-97454c2a9e4a'
        ReferenceId = 'Deny-Storage-Infra-Encryption'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param StorageAccountsInfraEncryption)
        }
    }
    PolicyDefinition @denyStorageInfraEncryption

    PolicyDefinition -Id '37e0d2fe-28a5-43d6-a273-67d37d1f5606' -ReferenceId 'Deny-Storage-Classic' -Version '1.*.*' -Parameters @{
        effect = (Param StorageClassicToArm)
    }

    $dineStorageThreatProtection = @{
        Id          = '361c2074-3595-4e5d-8cab-4f21dffc835c'
        ReferenceId = 'Dine-Storage-Threat-Protection'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param StorageThreatProtection)
        }
    }
    PolicyDefinition @dineStorageThreatProtection

    $denyStorageRestrictNetworkRules = @{
        Id          = '34c877ad-507e-4c82-993e-3452a6e0ad3c'
        ReferenceId = 'Deny-Storage-Restrict-NetworkRules'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param StorageAccountRestrictNetworkRules)
        }
    }
    PolicyDefinition @denyStorageRestrictNetworkRules

    PolicyDefinition -Id '2a1a9cdf-e04d-429a-8416-3bfb72a1b26f' -ReferenceId 'Deny-Storage-NetworkRules' -Version '1.*.*' -Parameters @{
        effect = (Param StorageAccountNetworkRules)
    }

    $denyStorageAccountKeysExpire = @{
        Id          = '044985bb-afe1-42cd-8a36-9d5d42424537'
        ReferenceId = 'Deny-Storage-Account-Keys-Expire'
        Version     = '3.*.*'
        Parameters  = @{
            effect = (Param StorageKeysExpiration)
        }
    }
    PolicyDefinition @denyStorageAccountKeysExpire

    $modifyStorageFileSyncPublicEndpoint = @{
        Id          = '0e07b2e9-6cd9-4c40-9ccb-52817b95133b'
        ReferenceId = 'Modify-Storage-FileSync-PublicEndpoint'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param ModifyStorageFileSyncPublicEndpoint)
        }
    }
    PolicyDefinition @modifyStorageFileSyncPublicEndpoint

    $modifyBlobStorageAccountPublicEndpoint = @{
        Id          = '13502221-8df0-4414-9937-de9c5c4e396b'
        ReferenceId = 'Modify-Blob-Storage-Account-PublicEndpoint'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param ModifyStorageAccountPublicEndpoint)
        }
    }
    PolicyDefinition @modifyBlobStorageAccountPublicEndpoint

    $modifyStorageAccountPublicEndpoint = @{
        Id          = 'a06d0189-92e8-4dba-b0c4-08d7669fce7d'
        ReferenceId = 'Modify-Storage-Account-PublicEndpoint'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param StorageAccountsModifyDisablePublicNetworkAccess)
        }
    }
    PolicyDefinition @modifyStorageAccountPublicEndpoint
}
