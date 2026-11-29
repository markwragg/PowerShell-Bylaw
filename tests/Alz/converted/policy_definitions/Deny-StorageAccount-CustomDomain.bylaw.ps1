# Converted from Deny-StorageAccount-CustomDomain.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Deny-StorageAccount-CustomDomain' {

    Properties @{
        DisplayName = 'Storage Accounts with custom domains assigned should be denied'
        Description = 'This policy denies the creation of Storage Accounts with custom domains assigned as communication cannot be encrypted, and always uses HTTP.'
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

    Resource 'Microsoft.Storage/storageAccounts' {

        Require 'customDomain does not exist' {
            Field customDomain | Must -Not -Exist
        }

        Require 'customDomain.useSubDomainName is not true' {
            Field customDomain.useSubDomainName | Must -Not -Be 'true' -IfPresent
        }
    }

    Effect (Param Effect)
}
