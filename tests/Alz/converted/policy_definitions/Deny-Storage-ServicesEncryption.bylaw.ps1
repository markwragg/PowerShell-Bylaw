# Converted from Deny-Storage-ServicesEncryption.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Deny-Storage-ServicesEncryption' {

    Properties @{
        DisplayName = 'Encryption for storage services should be enforced for Storage Accounts'
        Description = 'Azure Storage accounts should enforce encryption for all storage services. Enforce this for increased encryption scope.'
        Category    = 'Storage'
        Version     = '1.0.0'
        Mode        = 'All'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter Effect @{
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
        DisplayName   = 'Effect'
        Description   = 'Enable or disable the execution of the policy'
    }

    Resource 'Microsoft.Storage/storageAccounts' {

        Require 'encryption.services.blob.enabled is as required' {
            Condition -Violation '{ "anyOf": [ { "exists": false, "field": "Microsoft.Storage/storageAccounts/encryption.services.blob.enabled" }, { "field": "Microsoft.Storage/storageAccounts/encryption.services.blob.enabled", "notEquals": true } ] }'
        }

        Require 'encryption.services.file.enabled is as required' {
            Condition -Violation '{ "anyOf": [ { "exists": false, "field": "Microsoft.Storage/storageAccounts/encryption.services.file.enabled" }, { "field": "Microsoft.Storage/storageAccounts/encryption.services.file.enabled", "notEquals": true } ] }'
        }

        Require 'encryption.services.queue.keyType is as required' {
            Condition -Violation '{ "anyOf": [ { "exists": false, "field": "Microsoft.Storage/storageAccounts/encryption.services.queue.keyType" }, { "field": "Microsoft.Storage/storageAccounts/encryption.services.queue.keyType", "notEquals": "Account" } ] }'
        }

        Require 'encryption.services.table.keyType is as required' {
            Condition -Violation '{ "anyOf": [ { "exists": false, "field": "Microsoft.Storage/storageAccounts/encryption.services.table.keyType" }, { "field": "Microsoft.Storage/storageAccounts/encryption.services.table.keyType", "notEquals": "Account" } ] }'
        }
    }

    Effect (Param Effect)
}
