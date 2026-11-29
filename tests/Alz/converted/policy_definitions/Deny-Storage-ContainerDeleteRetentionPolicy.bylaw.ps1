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

        Require 'containerDeleteRetentionPolicy.enabled exists' {
            Field containerDeleteRetentionPolicy.enabled | Must -Exist
        }

        Require 'containerDeleteRetentionPolicy.enabled is true' {
            Field containerDeleteRetentionPolicy.enabled | Must -Be $true
        }

        Require 'containerDeleteRetentionPolicy.days is at least the MinContainerDeleteRetentionInDays parameter' {
            Field containerDeleteRetentionPolicy.days | Must -BeGreaterOrEqual (Param MinContainerDeleteRetentionInDays) -IfPresent
        }
    }

    Effect (Param Effect)
}
