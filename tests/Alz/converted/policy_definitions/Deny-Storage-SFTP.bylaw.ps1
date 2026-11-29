# Converted from Deny-Storage-SFTP.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Deny-Storage-SFTP' {

    Properties @{
        DisplayName = 'Storage Accounts with SFTP enabled should be denied'
        Description = 'This policy denies the creation of Storage Accounts with SFTP enabled for Blob Storage.'
        Category    = 'Storage'
        Version     = '1.0.0'
        Mode        = 'Indexed'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter Effect @{
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
        DisplayName   = 'Effect'
        Description   = 'The effect determines what happens when the policy rule is evaluated to match'
    }

    Resource 'Microsoft.Storage/storageAccounts' {

        Require 'isSftpEnabled is not true' {
            Field isSftpEnabled | Must -Not -Be 'true' -IfPresent
        }
    }

    Effect (Param Effect)
}
