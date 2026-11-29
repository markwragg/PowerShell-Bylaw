# Converted from Deny-FileServices-InsecureKerberos.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Deny-FileServices-InsecureKerberos' {

    Properties @{
        DisplayName = 'File Services with insecure Kerberos ticket encryption should be denied'
        Description = 'This policy denies the use of insecure Kerberos ticket encryption (RC4-HMAC) when using File Services on a storage account.'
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
    Parameter NotAllowedKerberosTicketEncryption @{
        AllowedValues = @('RC4-HMAC', 'AES-256')
        Default       = 'RC4-HMAC'
        DisplayName   = 'Kerberos ticket encryption supported by server. Valid values are RC4-HMAC, AES-256.'
        Description   = 'The list of kerberosTicketEncryption not allowed.'
    }

    Resource 'Microsoft.Storage/storageAccounts/fileServices' {

        Require 'Requirement 1' {
            Field 'Microsoft.Storage/storageAccounts/fileServices/protocolSettings.smb.kerberosTicketEncryption' -AllowUnknownAlias | Must -Not -ContainText (Param NotAllowedKerberosTicketEncryption) -IfPresent
        }
    }

    Effect (Param Effect)
}
