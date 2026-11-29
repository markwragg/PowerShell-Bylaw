# Converted from Deny-FileServices-InsecureAuth.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Deny-FileServices-InsecureAuth' {

    Properties @{
        DisplayName = 'File Services with insecure authentication methods should be denied'
        Description = 'This policy denies the use of insecure authentication methods (NTLMv2) when using File Services on a storage account.'
        Category    = 'Storage'
        Version     = '1.0.0'
        Mode        = 'All'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter Effect @{
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
        DisplayName   = 'Effect'
        Description   = 'The effect determines what happens when the policy rule is evaluated to match'
    }
    Parameter NotAllowedAuthMethods @{
        AllowedValues = @('NTLMv2', 'Kerberos')
        Default       = 'NTLMv2'
        DisplayName   = 'Authentication methods supported by server. Valid values are NTLMv2, Kerberos.'
        Description   = 'The list of channelEncryption not allowed.'
    }

    Resource 'Microsoft.Storage/storageAccounts/fileServices' {

        Require 'protocolSettings.smb.authenticationMethods does not satisfy: contains (Param NotAllowedAuthMethods)' {
            Field protocolSettings.smb.authenticationMethods | Must -Not -ContainText (Param NotAllowedAuthMethods) -IfPresent
        }
    }

    Effect (Param Effect)
}
