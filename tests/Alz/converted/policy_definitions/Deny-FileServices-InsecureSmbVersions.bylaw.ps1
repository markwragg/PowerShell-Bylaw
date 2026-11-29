# Converted from Deny-FileServices-InsecureSmbVersions.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Deny-FileServices-InsecureSmbVersions' {

    Properties @{
        DisplayName = 'File Services with insecure SMB versions should be denied'
        Description = 'This policy denies the use of insecure versions of SMB (2.1 & 3.0) when using File Services on a storage account.'
        Category    = 'Storage'
        Version     = '1.1.0'
        Mode        = 'All'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter AllowedSmbVersion @{
        AllowedValues = @('SMB2.1', 'SMB3.0', 'SMB3.1.1')
        Default       = 'SMB3.1.1'
        DisplayName   = 'Allowed SMB Version'
        Description   = 'The allowed SMB version for maximum security'
    }
    Parameter Effect @{
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
        DisplayName   = 'Effect'
        Description   = 'The effect determines what happens when the policy rule is evaluated to match'
    }

    Resource 'Microsoft.Storage/storageAccounts/fileServices' {

        Require 'Microsoft.Storage/storageAccounts/fileServices/protocolSettings.smb.versions'' exists' {
            Field 'Microsoft.Storage/storageAccounts/fileServices/protocolSettings.smb.versions' -AllowUnknownAlias | Must -Exist
        }

        Require 'Requirement 2' {
            Condition -Violation '{ "not": { "contains": "[parameters(''allowedSmbVersion'')]", "field": "Microsoft.Storage/storageAccounts/fileServices/protocolSettings.smb.versions" } }'
        }
    }

    Effect (Param Effect)
}
