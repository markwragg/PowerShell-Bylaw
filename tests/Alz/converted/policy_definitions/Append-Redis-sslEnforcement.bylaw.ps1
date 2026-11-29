# Converted from Append-Redis-sslEnforcement.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Append-Redis-sslEnforcement' {

    Properties @{
        DisplayName = 'Azure Cache for Redis Append a specific min TLS version requirement and enforce TLS.'
        Description = 'Append a specific min TLS version requirement and enforce SSL on Azure Cache for Redis. Enables secure server to client by enforce  minimal Tls Version to secure the connection between your database server and your client applications helps protect against ''man in the middle'' attacks by encrypting the data stream between the server and your application. This configuration enforces that SSL is always enabled for accessing your database server.'
        Category    = 'Cache'
        Version     = '1.1.0'
        Mode        = 'Indexed'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter Effect @{
        AllowedValues = @('Append', 'Disabled')
        Default       = 'Append'
        DisplayName   = 'Effect Azure Cache for Redis'
        Description   = 'Enable or disable the execution of the policy minimum TLS version Azure Cache for Redis'
    }
    Parameter MinimumTlsVersion @{
        AllowedValues = @('1.2', '1.1', '1.0')
        Default       = '1.2'
        DisplayName   = 'Select version for Redis server'
        Description   = 'Select version minimum TLS version Azure Cache for Redis to enforce'
    }

    Resource 'Microsoft.Cache/redis' {

        Require 'Microsoft.Cache/Redis/minimumTlsVersion'' is at least (Param MinimumTlsVersion)' {
            Field 'Microsoft.Cache/Redis/minimumTlsVersion' -AllowUnknownAlias | Must -BeGreaterOrEqual (Param MinimumTlsVersion) -IfPresent
        }
    }

    Append -Effect (Param Effect) {
        Field 'Microsoft.Cache/Redis/minimumTlsVersion' -AllowUnknownAlias | Add (Param MinimumTlsVersion)
    }
}
