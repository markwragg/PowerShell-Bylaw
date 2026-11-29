# Converted from Deny-EH-minTLS.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Deny-EH-minTLS' {

    Properties @{
        DisplayName = 'Event Hub namespaces should use a valid TLS version'
        Description = 'Event Hub namespaces should use a valid TLS version.'
        Category    = 'Event Hub'
        Version     = '1.1.2'
        Mode        = 'All'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter Effect @{
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
        DisplayName   = 'Effect'
        Description   = 'Enable or disable the execution of the policy'
    }
    Parameter MinTlsVersion @{
        Type        = 'string'
        Default     = '1.2'
        DisplayName = 'Minimum TLS Version'
        Description = 'Minimum TLS version to be used by Event Hub'
    }

    Resource 'Microsoft.EventHub/namespaces' {

        Require 'Microsoft.EventHub/namespaces/minimumTlsVersion'' is at least (Param MinTlsVersion)' {
            Field 'Microsoft.EventHub/namespaces/minimumTlsVersion' -AllowUnknownAlias | Must -BeGreaterOrEqual (Param MinTlsVersion) -IfPresent
        }

        Require 'Microsoft.EventHub/namespaces/minimumTlsVersion'' exists' {
            Field 'Microsoft.EventHub/namespaces/minimumTlsVersion' -AllowUnknownAlias | Must -Exist
        }
    }

    Effect (Param Effect)
}
