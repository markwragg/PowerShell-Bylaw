# Converted from Deny-Storage-CorsRules.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Deny-Storage-CorsRules' {

    Properties @{
        DisplayName = 'Storage Accounts should restrict CORS rules'
        Description = 'Deny CORS rules for storage account for increased data exfiltration protection and endpoint protection.'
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

    Resource * {

        Require 'Requirement 1' {
            AnyOf {
                Field type | Must -Not -Be 'Microsoft.Storage/storageAccounts/blobServices' -IfPresent
                Count 'Microsoft.Storage/storageAccounts/blobServices/cors.corsRules[*]' | Must -BeLessOrEqual 0
            }
        }

        Require 'Requirement 2' {
            AnyOf {
                Field type | Must -Not -Be 'Microsoft.Storage/storageAccounts/fileServices' -IfPresent
                Count 'Microsoft.Storage/storageAccounts/fileServices/cors.corsRules[*]' | Must -BeLessOrEqual 0
            }
        }

        Require 'Requirement 3' {
            AnyOf {
                Field type | Must -Not -Be 'Microsoft.Storage/storageAccounts/tableServices' -IfPresent
                Count 'Microsoft.Storage/storageAccounts/tableServices/cors.corsRules[*]' | Must -BeLessOrEqual 0
            }
        }

        Require 'Requirement 4' {
            AnyOf {
                Field type | Must -Not -Be 'Microsoft.Storage/storageAccounts/queueServices' -IfPresent
                Count 'Microsoft.Storage/storageAccounts/queueServices/cors.corsRules[*]' | Must -BeLessOrEqual 0
            }
        }
    }

    Effect (Param Effect)
}
