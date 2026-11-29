# Converted from Deny-MySql-http.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Deny-MySql-http' {

    Properties @{
        DisplayName = 'MySQL database servers enforce SSL connections.'
        Description = 'Azure Database for MySQL supports connecting your Azure Database for MySQL server to client applications using Secure Sockets Layer (SSL). Enforcing SSL connections between your database server and your client applications helps protect against ''man in the middle'' attacks by encrypting the data stream between the server and your application. This configuration enforces that SSL is always enabled for accessing your database server.'
        Category    = 'SQL'
        Version     = '1.1.0'
        Mode        = 'Indexed'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter Effect @{
        AllowedValues = @('Audit', 'Disabled', 'Deny')
        Default       = 'Deny'
        DisplayName   = 'Effect'
        Description   = 'Enable or disable the execution of the policy'
    }
    Parameter MinimalTlsVersion @{
        AllowedValues = @('TLS1_2', 'TLS1_0', 'TLS1_1', 'TLSEnforcementDisabled')
        Default       = 'TLS1_2'
        DisplayName   = 'Select version minimum TLS for MySQL server'
        Description   = 'Select version  minimum TLS version Azure Database for MySQL server to enforce'
    }

    Resource 'Microsoft.DBforMySQL/servers' {

        Require 'Microsoft.DBforMySQL/servers/sslEnforcement'' exists' {
            Field 'Microsoft.DBforMySQL/servers/sslEnforcement' -AllowUnknownAlias | Must -Exist
        }

        Require 'Microsoft.DBforMySQL/servers/sslEnforcement'' is Enabled' {
            Field 'Microsoft.DBforMySQL/servers/sslEnforcement' -AllowUnknownAlias | Must -Be 'Enabled'
        }

        Require 'Microsoft.DBforMySQL/servers/minimalTlsVersion'' is at least (Param MinimalTlsVersion)' {
            Field 'Microsoft.DBforMySQL/servers/minimalTlsVersion' -AllowUnknownAlias | Must -BeGreaterOrEqual (Param MinimalTlsVersion) -IfPresent
        }
    }

    Effect (Param Effect)
}
