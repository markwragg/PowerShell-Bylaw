# Converted from Deny-Storage-CopyScope.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Deny-Storage-CopyScope' {

    Properties @{
        DisplayName = 'Allowed Copy scope should be restricted for Storage Accounts'
        Description = 'Azure Storage accounts should restrict the allowed copy scope. Enforce this for increased data exfiltration protection.'
        Category    = 'Storage'
        Version     = '1.0.0'
        Mode        = 'All'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter AllowedCopyScope @{
        AllowedValues = @('AAD', 'PrivateLink')
        Default       = 'AAD'
        DisplayName   = 'Allowed Copy Scope'
        Description   = 'Specify the allowed copy scope.'
    }
    Parameter Effect @{
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
        DisplayName   = 'Effect'
        Description   = 'Enable or disable the execution of the policy'
    }

    Resource 'Microsoft.Storage/storageAccounts' {

        Require 'allowedCopyScope exists' {
            Field allowedCopyScope | Must -Exist
        }

        Require 'allowedCopyScope is the AllowedCopyScope parameter' {
            Field allowedCopyScope | Must -Be (Param AllowedCopyScope)
        }
    }

    Effect (Param Effect)
}
