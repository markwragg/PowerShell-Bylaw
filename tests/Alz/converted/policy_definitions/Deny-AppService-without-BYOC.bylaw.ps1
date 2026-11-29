# Converted from Deny-AppService-without-BYOC.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Deny-AppService-without-BYOC' {

    Properties @{
        DisplayName = 'App Service certificates must be stored in Key Vault'
        Description = 'App Service (including Logic apps and Function apps) must use certificates stored in Key Vault'
        Category    = 'App Service'
        Version     = '1.0.0'
        Mode        = 'All'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter Effect @{
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Audit'
        DisplayName   = 'Effect'
        Description   = 'Enable or disable the execution of the policy'
    }

    Resource 'Microsoft.Web/certificates' {

        Require 'Microsoft.Web/certificates/keyVaultId'' exists' {
            Field 'Microsoft.Web/certificates/keyVaultId' -AllowUnknownAlias | Must -Exist
        }

        Require 'Microsoft.Web/certificates/keyVaultSecretName'' exists' {
            Field 'Microsoft.Web/certificates/keyVaultSecretName' -AllowUnknownAlias | Must -Exist
        }
    }

    Effect (Param Effect)
}
