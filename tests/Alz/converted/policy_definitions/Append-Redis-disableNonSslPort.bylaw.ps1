# Converted from Append-Redis-disableNonSslPort.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Append-Redis-disableNonSslPort' {

    Properties @{
        DisplayName = 'Azure Cache for Redis Append and the enforcement that enableNonSslPort is disabled.'
        Description = 'Azure Cache for Redis Append and the enforcement that enableNonSslPort is disabled. Enables secure server to client by enforce  minimal Tls Version to secure the connection between your database server and your client applications helps protect against ''man in the middle'' attacks by encrypting the data stream between the server and your application. This configuration enforces that SSL is always enabled for accessing your database server.'
        Category    = 'Cache'
        Version     = '1.0.1'
        Mode        = 'Indexed'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter Effect @{
        AllowedValues = @('Append', 'Disabled')
        Default       = 'Append'
        DisplayName   = 'Effect Azure Cache for Redis'
        Description   = 'Enable or disable the execution of the policy minimum TLS version Azure Cache for Redis'
    }

    Resource 'Microsoft.Cache/redis' {

        Require 'Microsoft.Cache/Redis/enableNonSslPort'' is not true' {
            Field 'Microsoft.Cache/Redis/enableNonSslPort' -AllowUnknownAlias | Must -Not -Be 'true' -IfPresent
        }
    }

    Append -Effect (Param Effect) {
        Field 'Microsoft.Cache/Redis/enableNonSslPort' -AllowUnknownAlias | Add $false
    }
}
