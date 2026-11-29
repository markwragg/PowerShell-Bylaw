# Converted from Deny-FileServices-InsecureSmbChannel.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Deny-FileServices-InsecureSmbChannel' {

    Properties @{
        DisplayName = 'File Services with insecure SMB channel encryption should be denied'
        Description = 'This policy denies the use of insecure channel encryption (AES-128-CCM) when using File Services on a storage account.'
        Category    = 'Storage'
        Version     = '1.1.0'
        Mode        = 'All'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter Effect @{
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
        DisplayName   = 'Effect'
        Description   = 'The effect determines what happens when the policy rule is evaluated to match'
    }
    Parameter NotAllowedChannelEncryption @{
        AllowedValues = @('AES-128-CCM', 'AES-128-GCM', 'AES-256-GCM')
        Default       = 'AES-128-CCM'
        DisplayName   = 'SMB channel encryption supported by server. Valid values are AES-128-CCM, AES-128-GCM, AES-256-GCM.'
        Description   = 'The list of channelEncryption not allowed.'
    }

    Resource 'Microsoft.Storage/storageAccounts/fileServices' {

        Require 'Microsoft.Storage/storageAccounts/fileServices/protocolSettings.smb.channelEncryption'' exists' {
            Field 'Microsoft.Storage/storageAccounts/fileServices/protocolSettings.smb.channelEncryption' -AllowUnknownAlias | Must -Exist
        }

        Require 'Requirement 2' {
            Field 'Microsoft.Storage/storageAccounts/fileServices/protocolSettings.smb.channelEncryption' -AllowUnknownAlias | Must -Not -ContainText (Param NotAllowedChannelEncryption) -IfPresent
        }
    }

    Effect (Param Effect)
}
