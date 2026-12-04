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

    Resource 'Microsoft.Storage/storageAccounts/blobServices' {

        Require 'cors.corsRules is as required' {
            Count 'cors.corsRules[*]' | Must -Be 0
        }
    }

    Resource 'Microsoft.Storage/storageAccounts/fileServices' {

        Require 'cors.corsRules is as required' {
            Count 'cors.corsRules[*]' | Must -Be 0
        }
    }

    Resource 'Microsoft.Storage/storageAccounts/tableServices' {

        Require 'cors.corsRules is as required' {
            Count 'cors.corsRules[*]' | Must -Be 0
        }
    }

    Resource 'Microsoft.Storage/storageAccounts/queueServices' {

        Require 'cors.corsRules is as required' {
            Count 'cors.corsRules[*]' | Must -Be 0
        }
    }

    Effect (Param Effect)
}
