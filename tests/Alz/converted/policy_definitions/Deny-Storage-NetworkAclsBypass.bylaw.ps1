# Converted from Deny-Storage-NetworkAclsBypass.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Deny-Storage-NetworkAclsBypass' {

    Properties @{
        DisplayName = 'Network ACL bypass option should be restricted for Storage Accounts'
        Description = 'Azure Storage accounts should restrict the bypass option for service-level network ACLs. Enforce this for increased data exfiltration protection.'
        Category    = 'Storage'
        Version     = '1.0.0'
        Mode        = 'All'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter AllowedBypassOptions @{
        Type          = 'Array'
        AllowedValues = @('None', 'Logging', 'Metrics', 'AzureServices', 'Logging, Metrics', 'Logging, AzureServices', 'Metrics, AzureServices', 'Logging, Metrics, AzureServices', 'Logging, Metrics, AzureServices')
        Default       = @('Logging', 'Metrics', 'AzureServices', 'Logging, Metrics', 'Logging, AzureServices', 'Metrics, AzureServices', 'Logging, Metrics, AzureServices', 'Logging, Metrics, AzureServices')
        DisplayName   = 'Allowed Bypass Options'
        Description   = 'Specifies which options are allowed to bypass the vnet configuration'
    }
    Parameter Effect @{
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
        DisplayName   = 'Effect'
        Description   = 'Enable or disable the execution of the policy'
    }

    Resource 'Microsoft.Storage/storageAccounts' {

        Require 'networkAcls.bypass exists' {
            Field networkAcls.bypass | Must -Exist
        }

        Require 'networkAcls.bypass is one of the AllowedBypassOptions parameter' {
            Field networkAcls.bypass | Must -BeIn (Param AllowedBypassOptions)
        }
    }

    Effect (Param Effect)
}
