# Converted from Enforce-Backup.1.0.0.alz_policy_set_definition.json by ConvertTo-Bylaw.
Initiative 'Enforce-Backup' {

    Properties @{
        DisplayName   = 'Enforce enhanced recovery and backup policies'
        Description   = 'Enforce enhanced recovery and backup policies on assigned scopes.'
        Category      = 'Backup'
        Version       = '1.1.0'
        PolicyVersion = '1.0.0'
        Metadata      = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter CheckAlwaysOnSoftDeleteOnly @{
        Type          = 'Boolean'
        AllowedValues = @($true, $false)
        Default       = $false
        DisplayName   = 'CheckAlwaysOnSoftDeleteOnly'
        Description   = 'This parameter checks if Soft Delete is ''Locked'' for Backup Vaults in scope. Selecting ''true'' will mark only vaults with Soft Delete ''AlwaysOn'' as compliant. Selecting ''false'' will mark vaults that have Soft Delete either ''On'' or ''AlwaysOn'' as compliant.'
    }
    Parameter CheckLockedImmutabilityOnly @{
        Type          = 'Boolean'
        AllowedValues = @($true, $false)
        Default       = $false
        DisplayName   = 'checkLockedImmutabilityOnly'
        Description   = 'This parameter checks if Immutability is locked for Backup Vaults in scope. Selecting ''true'' will mark only vaults with Immutability ''Locked'' as compliant. Selecting ''false'' will mark vaults that have Immutability either ''Enabled'' or ''Locked'' as compliant.'
    }
    Parameter Effect @{
        AllowedValues = @('Audit', 'Disabled')
        Default       = 'Audit'
        DisplayName   = 'Effect'
        Description   = 'Enable or disable the execution of the policy.'
    }

    $backupBVaultImmutability = @{
        Id          = '2514263b-bc0d-4b06-ac3e-f262c0979018'
        ReferenceId = 'BackupBVault-Immutability'
        Version     = '1.*.*-preview'
        Parameters  = [ordered]@{
            checkLockedImmutabiltyOnly = (Param CheckLockedImmutabilityOnly)
            effect                     = (Param Effect)
        }
    }
    PolicyDefinition @backupBVaultImmutability

    $backupRVaultImmutability = @{
        Id          = 'd6f6f560-14b7-49a4-9fc8-d2c3a9807868'
        ReferenceId = 'BackupRVault-Immutability'
        Version     = '1.*.*-preview'
        Parameters  = [ordered]@{
            checkLockedImmutabilityOnly = (Param CheckLockedImmutabilityOnly)
            effect                      = (Param Effect)
        }
    }
    PolicyDefinition @backupRVaultImmutability

    $backupBVaultSoftDelete = @{
        Id          = '9798d31d-6028-4dee-8643-46102185c016'
        ReferenceId = 'BackupBVault-SoftDelete'
        Version     = '1.*.*-preview'
        Parameters  = [ordered]@{
            checkAlwaysOnSoftDeleteOnly = (Param CheckAlwaysOnSoftDeleteOnly)
            effect                      = (Param Effect)
        }
    }
    PolicyDefinition @backupBVaultSoftDelete

    $backupRVaultSoftDelete = @{
        Id          = '31b8092a-36b8-434b-9af7-5ec844364148'
        ReferenceId = 'BackupRVault-SoftDelete'
        Version     = '1.*.*-preview'
        Parameters  = [ordered]@{
            checkAlwaysOnSoftDeleteOnly = (Param CheckAlwaysOnSoftDeleteOnly)
            effect                      = (Param Effect)
        }
    }
    PolicyDefinition @backupRVaultSoftDelete

    PolicyDefinition -Id 'c58e083e-7982-4e24-afdc-be14d312389e' -ReferenceId 'BackupBVault-MUA' -Version '1.*.*-preview' -Parameters @{
        effect = (Param Effect)
    }

    PolicyDefinition -Id 'c7031eab-0fc0-4cd9-acd0-4497bd66d91a' -ReferenceId 'BackupRVault-MUA' -Version '1.*.*-preview' -Parameters @{
        effect = (Param Effect)
    }
}
