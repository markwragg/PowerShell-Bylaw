# Converted from Append-AppService-latestTLS.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Append-AppService-latestTLS' {

    Properties @{
        DisplayName = 'AppService append sites with minimum TLS version to enforce.'
        Description = 'Append the AppService sites object to ensure that min Tls version is set to required minimum TLS version. Please note Append does not enforce compliance use then deny.'
        Category    = 'App Service'
        Version     = '1.2.0'
        Mode        = 'All'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter Effect @{
        AllowedValues = @('Append', 'Disabled')
        Default       = 'Append'
        DisplayName   = 'Effect'
        Description   = 'Enable or disable the execution of the policy'
    }
    Parameter MinTlsVersion @{
        AllowedValues = @('1.3', '1.2', '1.0', '1.1')
        Default       = '1.2'
        DisplayName   = 'Select version minimum TLS Web App config'
        Description   = 'Select version  minimum TLS version for a  Web App config to enforce'
    }

    Resource * {

        Require 'minTlsVersion is as required' {
            AnyOf {
                Field 'Microsoft.Web/sites/config/minTlsVersion' | Must -Not -Exist
                Field 'Microsoft.Web/sites/config/minTlsVersion' | Must -BeGreaterOrEqual (Param MinTlsVersion) -IfPresent
            }
        }
    }

    Append -Effect (Param Effect) {
        Field 'Microsoft.Web/sites/config/minTlsVersion' | Add (Param MinTlsVersion)
    }
}
