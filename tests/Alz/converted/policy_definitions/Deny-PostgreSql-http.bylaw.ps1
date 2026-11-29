# Converted from Deny-PostgreSql-http.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Deny-PostgreSql-http' {

    Properties @{
        DisplayName = 'PostgreSQL database servers enforce SSL connection.'
        Description = 'Azure Database for PostgreSQL supports connecting your Azure Database for PostgreSQL server to client applications using Secure Sockets Layer (SSL). Enforcing SSL connections between your database server and your client applications helps protect against ''man in the middle'' attacks by encrypting the data stream between the server and your application. This configuration enforces that SSL is always enabled for accessing your database server.'
        Category    = 'SQL'
        Version     = '1.0.1'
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
        DisplayName   = 'Select version minimum TLS for PostgreSQL server'
        Description   = 'Select version  minimum TLS version Azure Database for PostgreSQL server to enforce'
    }

    Resource 'Microsoft.DBforPostgreSQL/servers' {

        Require 'sslEnforcement exists' {
            Field sslEnforcement | Must -Exist
        }

        Require 'sslEnforcement is Enabled' {
            Field sslEnforcement | Must -Be 'Enabled'
        }

        Require 'minimalTlsVersion is the MinimalTlsVersion parameter' {
            Field minimalTlsVersion | Must -Be (Param MinimalTlsVersion)
        }
    }

    Effect (Param Effect)
}
