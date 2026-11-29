# Converted from Deny-Storage-LocalUser.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Deny-Storage-LocalUser' {

    Properties @{
        DisplayName = 'Local users should be restricted for Storage Accounts'
        Description = 'Azure Storage accounts should disable local users for features like SFTP. Enforce this for increased data exfiltration protection.'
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

        Require 'isLocalUserEnabled exists' {
            Field isLocalUserEnabled | Must -Exist
        }

        Require 'isLocalUserEnabled is $false' {
            Field isLocalUserEnabled | Must -Be $false
        }
    }

    Effect (Param Effect)
}
