# Converted from Deny-AppServiceApiApp-http.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Deny-AppServiceApiApp-http' {

    Properties @{
        DisplayName = 'API App should only be accessible over HTTPS'
        Description = 'Use of HTTPS ensures server/service authentication and protects data in transit from network layer eavesdropping attacks.'
        Category    = 'App Service'
        Version     = '1.0.0'
        Mode        = 'Indexed'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter Effect @{
        AllowedValues = @('Audit', 'Disabled', 'Deny')
        Default       = 'Deny'
        DisplayName   = 'Effect'
        Description   = 'Enable or disable the execution of the policy'
    }

    Resource 'Microsoft.Web/sites' {

        When {
            Field kind | Must -BeLike '*api'
        }

        Require 'Microsoft.Web/sites/httpsOnly'' is not false' {
            Field 'Microsoft.Web/sites/httpsOnly' -AllowUnknownAlias | Must -Not -Be 'false' -IfPresent
        }
    }

    Effect (Param Effect)
}
