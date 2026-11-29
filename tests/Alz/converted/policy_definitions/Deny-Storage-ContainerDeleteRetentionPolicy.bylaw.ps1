# Converted from Deny-Storage-ContainerDeleteRetentionPolicy.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Deny-Storage-ContainerDeleteRetentionPolicy' {

    Properties @{
        DisplayName = 'Storage Accounts should use a container delete retention policy'
        Description = 'Enforce container delete retention policies larger than seven days for storage account. Enable this for increased data loss protection.'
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
    Parameter MinContainerDeleteRetentionInDays @{
        Type        = 'Integer'
        Default     = 7
        DisplayName = 'Minimum Container Delete Retention in Days'
        Description = 'Specifies the minimum number of days for the container delete retention policy'
    }

    Resource 'Microsoft.Storage/storageAccounts/blobServices' {

        Require 'Microsoft.Storage/storageAccounts/blobServices/containerDeleteRetentionPolicy.enabled'' exists' {
            Field 'Microsoft.Storage/storageAccounts/blobServices/containerDeleteRetentionPolicy.enabled' -AllowUnknownAlias | Must -Exist
        }

        Require 'Microsoft.Storage/storageAccounts/blobServices/containerDeleteRetentionPolicy.enabled'' is $true' {
            Field 'Microsoft.Storage/storageAccounts/blobServices/containerDeleteRetentionPolicy.enabled' -AllowUnknownAlias | Must -Be $true
        }

        Require 'Requirement 3' {
            Field 'Microsoft.Storage/storageAccounts/blobServices/containerDeleteRetentionPolicy.days' -AllowUnknownAlias | Must -BeGreaterOrEqual (Param MinContainerDeleteRetentionInDays) -IfPresent
        }
    }

    Effect (Param Effect)
}
