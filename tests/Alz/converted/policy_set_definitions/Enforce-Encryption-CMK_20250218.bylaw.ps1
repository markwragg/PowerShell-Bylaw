# Converted from Enforce-Encryption-CMK_20250218.alz_policy_set_definition.json by ConvertTo-Bylaw.
Initiative 'Enforce-Encryption-CMK_20250218' {

    Properties @{
        DisplayName = 'Deny or Audit resources without Encryption with a customer-managed key (CMK)'
        Description = 'Deny or Audit resources without Encryption with a customer-managed key (CMK)'
        Category    = 'Encryption'
        Version     = '1.1.0'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud'); replacesPolicy = 'Enforce-Encryption-CMK'; source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter ACRCmkEffect @{
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
        DisplayName   = 'Container registries should be encrypted with a customer-managed key (CMK)'
        Description   = 'Use customer-managed keys to manage the encryption at rest of the contents of your registries. By default, the data is encrypted at rest with service-managed keys, but customer-managed keys (CMK) are commonly required to meet regulatory compliance standards. CMKs enable the data to be encrypted with an Azure Key Vault key created and owned by you. You have full control and responsibility for the key lifecycle, including rotation and management. Learn more about CMK encryption at https://aka.ms/acr/CMK.'
        JsonName      = 'ACRCmkEffect'
    }
    Parameter AksCmkEffect @{
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
        DisplayName   = 'Azure Kubernetes Service clusters both operating systems and data disks should be encrypted by customer-managed keys'
        Description   = 'Encrypting OS and data disks using customer-managed keys provides more control and greater flexibility in key management. This is a common requirement in many regulatory and industry compliance standards.'
        JsonName      = 'AksCmkEffect'
    }
    Parameter AutomationAccountCmkEffect @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
        JsonName      = 'AutomationAccountCmkEffect'
    }
    Parameter AzureBatchCMKEffect @{
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
        DisplayName   = 'Azure Batch account should use customer-managed keys to encrypt data'
        Description   = 'Use customer-managed keys (CMKs) to manage the encryption at rest of your Batch account''s data. By default, customer data is encrypted with service-managed keys, but CMKs are commonly required to meet regulatory compliance standards. CMKs enable the data to be encrypted with an Azure Key Vault key created and owned by you. You have full control and responsibility for the key lifecycle, including rotation and management. Learn more about CMK encryption at https://aka.ms/Batch-CMK.'
        JsonName      = 'AzureBatchCMKEffect'
    }
    Parameter BackupCmkEffect @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
        JsonName      = 'BackupCmkEffect'
    }
    Parameter CognitiveServicesCMKEffect @{
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
        DisplayName   = 'Cognitive Services accounts should enable data encryption with a customer-managed key (CMK)'
        Description   = 'Customer-managed keys (CMK) are commonly required to meet regulatory compliance standards. CMKs enable the data stored in Cognitive Services to be encrypted with an Azure Key Vault key created and owned by you. You have full control and responsibility for the key lifecycle, including rotation and management. Learn more about CMK encryption at https://aka.ms/cosmosdb-cmk.'
        JsonName      = 'CognitiveServicesCMKEffect'
    }
    Parameter CosmosCMKEffect @{
        AllowedValues = @('audit', 'deny', 'disabled')
        Default       = 'deny'
        DisplayName   = 'Azure Cosmos DB accounts should use customer-managed keys to encrypt data at rest'
        Description   = 'Use customer-managed keys to manage the encryption at rest of your Azure Cosmos DB. By default, the data is encrypted at rest with service-managed keys, but customer-managed keys (CMK) are commonly required to meet regulatory compliance standards. CMKs enable the data to be encrypted with an Azure Key Vault key created and owned by you. You have full control and responsibility for the key lifecycle, including rotation and management. Learn more about CMK encryption at https://aka.ms/cosmosdb-cmk.'
        JsonName      = 'CosmosCMKEffect'
    }
    Parameter DataBoxCMKEffect @{
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
        DisplayName   = 'Azure Data Box jobs should use a customer-managed key to encrypt the device unlock password'
        Description   = 'Use a customer-managed key to control the encryption of the device unlock password for Azure Data Box. Customer-managed keys also help manage access to the device unlock password by the Data Box service in order to prepare the device and copy data in an automated manner. The data on the device itself is already encrypted at rest with Advanced Encryption Standard 256-bit encryption, and the device unlock password is encrypted by default with a Microsoft managed key.'
        JsonName      = 'DataBoxCMKEffect'
    }
    Parameter EncryptedVMDisksEffect @{
        AllowedValues = @('AuditIfNotExists', 'Disabled')
        Default       = 'AuditIfNotExists'
        DisplayName   = 'Disk encryption should be applied on virtual machines'
        Description   = 'Virtual machines without an enabled disk encryption will be monitored by Azure Security Center as recommendations.'
        JsonName      = 'EncryptedVMDisksEffect'
    }
    Parameter HealthcareAPIsCMKEffect @{
        AllowedValues = @('audit', 'disabled')
        Default       = 'audit'
        DisplayName   = 'Azure API for FHIR should use a customer-managed key (CMK) to encrypt data at rest'
        Description   = 'Use a customer-managed key to control the encryption at rest of the data stored in Azure API for FHIR when this is a regulatory or compliance requirement. Customer-managed keys also deliver double encryption by adding a second layer of encryption on top of the default one done with service-managed keys.'
        JsonName      = 'HealthcareAPIsCMKEffect'
    }
    Parameter MySQLCMKEffect @{
        AllowedValues = @('AuditIfNotExists', 'Disabled')
        Default       = 'AuditIfNotExists'
        DisplayName   = 'Azure MySQL servers bring your own key data protection should be enabled'
        Description   = 'Use customer-managed keys to manage the encryption at rest of your MySQL servers. By default, the data is encrypted at rest with service-managed keys, but customer-managed keys (CMK) are commonly required to meet regulatory compliance standards. CMKs enable the data to be encrypted with an Azure Key Vault key created and owned by you. You have full control and responsibility for the key lifecycle, including rotation and management.'
        JsonName      = 'MySQLCMKEffect'
    }
    Parameter PostgreSQLCMKEffect @{
        AllowedValues = @('AuditIfNotExists', 'Disabled')
        Default       = 'AuditIfNotExists'
        DisplayName   = 'Azure PostgreSQL servers bring your own key data protection should be enabled'
        Description   = 'Use customer-managed keys to manage the encryption at rest of your PostgreSQL servers. By default, the data is encrypted at rest with service-managed keys, but customer-managed keys (CMK) are commonly required to meet regulatory compliance standards. CMKs enable the data to be encrypted with an Azure Key Vault key created and owned by you. You have full control and responsibility for the key lifecycle, including rotation and management.'
        JsonName      = 'PostgreSQLCMKEffect'
    }
    Parameter SqlServerTDECMKEffect @{
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
        DisplayName   = 'SQL servers should use customer-managed keys to encrypt data at rest'
        Description   = 'Implementing Transparent Data Encryption (TDE) with your own key provides increased transparency and control over the TDE Protector, increased security with an HSM-backed external service, and promotion of separation of duties. This recommendation applies to organizations with a related compliance requirement.'
        JsonName      = 'SqlServerTDECMKEffect'
    }
    Parameter StorageCMKEffect @{
        AllowedValues = @('Audit', 'Disabled')
        Default       = 'Audit'
        DisplayName   = 'Storage accounts should use customer-managed key (CMK) for encryption, no deny as this would result in not able to create storage account because the first need of MSI for encryption'
        Description   = 'Secure your storage account with greater flexibility using customer-managed keys (CMKs). When you specify a CMK, that key is used to protect and control access to the key that encrypts your data. Using CMKs provides additional capabilities to control rotation of the key encryption key or cryptographically erase data.'
        JsonName      = 'StorageCMKEffect'
    }
    Parameter StreamAnalyticsCMKEffect @{
        AllowedValues = @('audit', 'deny', 'disabled')
        Default       = 'deny'
        DisplayName   = 'Azure Stream Analytics jobs should use customer-managed keys to encrypt data'
        Description   = 'Use customer-managed keys when you want to securely store any metadata and private data assets of your Stream Analytics jobs in your storage account. This gives you total control over how your Stream Analytics data is encrypted.'
        JsonName      = 'StreamAnalyticsCMKEffect'
    }
    Parameter SynapseWorkspaceCMKEffect @{
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
        DisplayName   = 'Azure Synapse workspaces should use customer-managed keys to encrypt data at rest'
        Description   = 'Use customer-managed keys to control the encryption at rest of the data stored in Azure Synapse workspaces. Customer-managed keys deliver double encryption by adding a second layer of encryption on top of the default encryption with service-managed keys.'
        JsonName      = 'SynapseWorkspaceCMKEffect'
    }
    Parameter WorkspaceCMKEffect @{
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
        DisplayName   = 'Azure Machine Learning workspaces should be encrypted with a customer-managed key (CMK)'
        Description   = 'Manage encryption at rest of your Azure Machine Learning workspace data with customer-managed keys (CMK). By default, customer data is encrypted with service-managed keys, but CMKs are commonly required to meet regulatory compliance standards. CMKs enable the data to be encrypted with an Azure Key Vault key created and owned by you. You have full control and responsibility for the key lifecycle, including rotation and management. Learn more about CMK encryption at https://aka.ms/azureml-workspaces-cmk.'
        JsonName      = 'WorkspaceCMKEffect'
    }
    Parameter AdfCmk @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter AdxCmk @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter BotServiceCmk @{
        Type          = 'string'
        AllowedValues = @('Audit', 'audit', 'Deny', 'deny', 'Disabled', 'disabled')
        Default       = 'Deny'
    }
    Parameter CognitiveSearchCmk @{
        Type          = 'string'
        AllowedValues = @('AuditIfNotExists', 'Disabled')
        Default       = 'AuditIfNotExists'
    }
    Parameter ContainerInstanceCmk @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter EventHubNamespacesCmk @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Disabled')
        Default       = 'Audit'
    }
    Parameter EventHubPremiumCmk @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter OsAndDataDiskCmk @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter ServiceBusDenyCmk @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Disabled')
        Default       = 'Audit'
    }
    Parameter SqlManagedCmk @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter StorageAccountsEncryptionCmk @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter StorageQueueCmk @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter StorageTableCmk @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }

    PolicyDefinition -Id '5b9159ae-1701-4a6f-9a7a-aa9c8ddd0580' -ReferenceId 'ACRCmkDeny' -Version '1.*.*' -Parameters @{
        effect = (Param ACRCmkEffect)
    }

    PolicyDefinition -Id '7d7be79c-23ba-4033-84dd-45e2a5ccdd67' -ReferenceId 'AksCmkDeny' -Version '1.*.*' -Parameters @{
        effect = (Param AksCmkEffect)
    }

    PolicyDefinition -Id 'ba769a63-b8cc-4b2d-abf6-ac33c7204be8' -ReferenceId 'WorkspaceCMK' -Version '1.*.*' -Parameters @{
        effect = (Param WorkspaceCMKEffect)
    }

    PolicyDefinition @{
        Id          = '67121cc7-ff39-4ab8-b7e3-95b84dab487d'
        ReferenceId = 'CognitiveServicesCMK'
        Version     = '2.*.*'
        Parameters  = @{
            effect = (Param CognitiveServicesCMKEffect)
        }
    }

    PolicyDefinition @{
        Id          = '1f905d99-2ab7-462c-a6b0-f709acca6c8f'
        ReferenceId = 'CosmosCMKEffect'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param CosmosCMKEffect)
        }
    }

    PolicyDefinition @{
        Id          = '86efb160-8de7-451d-bc08-5d475b0aadae'
        ReferenceId = 'DataBoxCMKEffect'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param DataBoxCMKEffect)
        }
    }

    PolicyDefinition @{
        Id          = '87ba29ef-1ab3-4d82-b763-87fcd4f531f7'
        ReferenceId = 'StreamAnalyticsCMKEffect'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param StreamAnalyticsCMKEffect)
        }
    }

    PolicyDefinition @{
        Id          = 'f7d52b2d-e161-4dfa-a82b-55e564167385'
        ReferenceId = 'SynapseWorkspaceCMKEffect'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param SynapseWorkspaceCMKEffect)
        }
    }

    PolicyDefinition @{
        Id          = '6fac406b-40ca-413b-bf8e-0bf964659c25'
        ReferenceId = 'StorageCMKEffect'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param StorageCMKEffect)
        }
    }

    PolicyDefinition @{
        Id          = '83cef61d-dbd1-4b20-a4fc-5fbc7da10833'
        ReferenceId = 'MySQLCMKEffect'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param MySQLCMKEffect)
        }
    }

    PolicyDefinition @{
        Id          = '18adea5e-f416-4d0f-8aa8-d24321e3e274'
        ReferenceId = 'PostgreSQLCMKEffect'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param PostgreSQLCMKEffect)
        }
    }

    PolicyDefinition @{
        Id          = '0a370ff3-6cab-4e85-8995-295fd854c5b8'
        ReferenceId = 'SqlServerTDECMKEffect'
        Version     = '2.*.*'
        Parameters  = @{
            effect = (Param SqlServerTDECMKEffect)
        }
    }

    PolicyDefinition @{
        Id          = '051cba44-2429-45b9-9649-46cec11c7119'
        ReferenceId = 'HealthcareAPIsCMKEffect'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param HealthcareAPIsCMKEffect)
        }
    }

    PolicyDefinition @{
        Id          = '99e9ccd8-3db9-4592-b0d1-14b1715a4d8a'
        ReferenceId = 'AzureBatchCMKEffect'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param AzureBatchCMKEffect)
        }
    }

    PolicyDefinition @{
        Id          = '3dc5edcd-002d-444c-b216-e123bbfa37c0'
        ReferenceId = 'EncryptedVMDisksEffectWin'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param EncryptedVMDisksEffect)
        }
    }

    PolicyDefinition @{
        Id          = 'ca88aadc-6e2b-416c-9de2-5a0f01d1693f'
        ReferenceId = 'EncryptedVMDisksEffectLin'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param EncryptedVMDisksEffect)
        }
    }

    PolicyDefinition -Id '56a5ee18-2ae6-4810-86f7-18e39ce5629b' -ReferenceId 'Deny-Aa-Cmk' -Version '1.*.*' -Parameters @{
        effect = (Param AutomationAccountCmkEffect)
    }

    PolicyDefinition @{
        Id          = '2e94d99a-8a36-4563-bc77-810d8893b671'
        ReferenceId = 'Deny-Backup-Cmk'
        Version     = '1.*.*-preview'
        Parameters  = @{
            effect = (Param BackupCmkEffect)
        }
    }

    PolicyDefinition @{
        Id          = '76a56461-9dc0-40f0-82f5-2453283afa2f'
        ReferenceId = 'Deny-CognitiveSearch-Cmk'
        Version     = '2.*.*'
        Parameters  = @{
            effect = (Param CognitiveSearchCmk)
        }
    }

    PolicyDefinition @{
        Id          = '702dd420-7fcc-42c5-afe8-4026edd20fe0'
        ReferenceId = 'Deny-OsAndDataDisk-Cmk'
        Version     = '3.*.*'
        Parameters  = @{
            effect = (Param OsAndDataDiskCmk)
        }
    }

    PolicyDefinition @{
        Id          = '0aa61e00-0a01-4a3c-9945-e93cffedf0e6'
        ReferenceId = 'Deny-ContainerInstance-Cmk'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param ContainerInstanceCmk)
        }
    }

    PolicyDefinition -Id '81e74cea-30fd-40d5-802f-d72103c2aaaa' -ReferenceId 'Deny-ADX-Cmk' -Version '1.*.*' -Parameters @{
        effect = (Param AdxCmk)
    }

    PolicyDefinition -Id '4ec52d6d-beb7-40c4-9a9e-fe753254690e' -ReferenceId 'Deny-Adf-Cmk' -Version '1.*.*' -Parameters @{
        effect = (Param AdfCmk)
    }

    PolicyDefinition -Id 'a1ad735a-e96f-45d2-a7b2-9a4932cab7ec' -ReferenceId 'Deny-EH-Cmk' -Version '1.*.*' -Parameters @{
        effect = (Param EventHubNamespacesCmk)
    }

    PolicyDefinition @{
        Id          = '/providers/Microsoft.Management/managementGroups/contoso/providers/Microsoft.Authorization/policyDefinitions/Deny-EH-Premium-CMK'
        ReferenceId = 'Deny-EH-Premium-CMK'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param EventHubPremiumCmk)
        }
    }

    PolicyDefinition -Id '295fc8b1-dc9f-4f53-9c61-3f313ceab40a' -ReferenceId 'Deny-Sb-Cmk' -Version '1.*.*' -Parameters @{
        effect = (Param ServiceBusDenyCmk)
    }

    PolicyDefinition @{
        Id          = 'ac01ad65-10e5-46df-bdd9-6b0cad13e1d2'
        ReferenceId = 'Deny-Sql-Managed-Cmk'
        Version     = '2.*.*'
        Parameters  = @{
            effect = (Param SqlManagedCmk)
        }
    }

    PolicyDefinition @{
        Id          = '7c322315-e26d-4174-a99e-f49d351b4688'
        ReferenceId = 'Deny-Storage-Table-Cmk'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param StorageTableCmk)
        }
    }

    PolicyDefinition @{
        Id          = 'b5ec538c-daa0-4006-8596-35468b9148e8'
        ReferenceId = 'Deny-Storage-Encryption-Cmk'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param StorageAccountsEncryptionCmk)
        }
    }

    PolicyDefinition @{
        Id          = 'f0e5abd0-2554-4736-b7c0-4ffef23475ef'
        ReferenceId = 'Deny-Storage-Queue-Cmk'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param StorageQueueCmk)
        }
    }

    PolicyDefinition @{
        Id          = '51522a96-0869-4791-82f3-981000c2c67f'
        ReferenceId = 'Deny-BotService-Cmk'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param BotServiceCmk)
        }
    }
}
