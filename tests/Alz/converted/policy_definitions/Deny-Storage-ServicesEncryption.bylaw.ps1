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

        Require 'encryption.services.blob.enabled exists and is true' {
            Field encryption.services.blob.enabled | Must -Exist
            Field encryption.services.blob.enabled | Must -Be $true
        }

        Require 'encryption.services.file.enabled exists and is true' {
            Field encryption.services.file.enabled | Must -Exist
            Field encryption.services.file.enabled | Must -Be $true
        }

        Require 'encryption.services.queue.keyType exists and is Account' {
            Field encryption.services.queue.keyType | Must -Exist
            Field encryption.services.queue.keyType | Must -Be 'Account'
        }

        Require 'encryption.services.table.keyType exists and is Account' {
            Field encryption.services.table.keyType | Must -Exist
            Field encryption.services.table.keyType | Must -Be 'Account'
        }
    }

    Effect (Param Effect)
}
