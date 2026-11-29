# Converted from Deny-Redis-http.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Deny-Redis-http' {

    Properties @{
        DisplayName = 'Azure Cache for Redis only secure connections should be enabled'
        Description = 'Audit enabling of only connections via SSL to Azure Cache for Redis. Validate both minimum TLS version and enableNonSslPort is disabled. Use of secure connections ensures authentication between the server and the service and protects data in transit from network layer attacks such as man-in-the-middle, eavesdropping, and session-hijacking'
        Category    = 'Cache'
        Version     = '1.1.0'
        Mode        = 'Indexed'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter Effect @{
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
        DisplayName   = 'Effect'
        Description   = 'The effect determines what happens when the policy rule is evaluated to match'
    }
    Parameter MinimumTlsVersion @{
        AllowedValues = @('1.2', '1.1', '1.0')
        Default       = '1.2'
        DisplayName   = 'Select minimum TLS version for Azure Cache for Redis.'
        Description   = 'Select minimum TLS version for Azure Cache for Redis.'
    }

    Resource 'Microsoft.Cache/redis' {

        Require 'Microsoft.Cache/Redis/enableNonSslPort'' is not true' {
            Field 'Microsoft.Cache/Redis/enableNonSslPort' -AllowUnknownAlias | Must -Not -Be 'true' -IfPresent
        }

        Require 'Microsoft.Cache/Redis/minimumTlsVersion'' is at least (Param MinimumTlsVersion)' {
            Field 'Microsoft.Cache/Redis/minimumTlsVersion' -AllowUnknownAlias | Must -BeGreaterOrEqual (Param MinimumTlsVersion) -IfPresent
        }
    }

    Effect (Param Effect)
}
