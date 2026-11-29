# Converted from Append-AppService-httpsonly.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Append-AppService-httpsonly' {

    Properties @{
        DisplayName = 'AppService append enable https only setting to enforce https setting.'
        Description = 'Appends the AppService sites object to ensure that  HTTPS only is enabled for  server/service authentication and protects data in transit from network layer eavesdropping attacks. Please note Append does not enforce compliance use then deny.'
        Category    = 'App Service'
        Version     = '1.0.0'
        Mode        = 'All'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter Effect @{
        AllowedValues = @('Append', 'Disabled')
        Default       = 'Append'
        DisplayName   = 'Effect'
        Description   = 'Enable or disable the execution of the policy'
    }

    Resource 'Microsoft.Web/sites' {

        Require 'Microsoft.Web/sites/httpsOnly'' is $true' {
            Field 'Microsoft.Web/sites/httpsOnly' -AllowUnknownAlias | Must -Be $true
        }
    }

    Append -Effect (Param Effect) {
        Field 'Microsoft.Web/sites/httpsOnly' -AllowUnknownAlias | Add $true
    }
}
