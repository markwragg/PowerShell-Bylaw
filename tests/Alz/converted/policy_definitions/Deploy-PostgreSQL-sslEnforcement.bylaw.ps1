# Converted from Deploy-PostgreSQL-sslEnforcement.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Deploy-PostgreSQL-sslEnforcement' {

    Properties @{
        DisplayName = 'Azure Database for PostgreSQL server deploy a specific min TLS version requirement and enforce SSL '
        Description = 'Deploy a specific min TLS version requirement and enforce SSL on Azure Database for PostgreSQL server. Enables secure server to client by enforce  minimal Tls Version to secure the connection between your database server and your client applications helps protect against ''man in the middle'' attacks by encrypting the data stream between the server and your application. This configuration enforces that SSL is always enabled for accessing your database server.'
        Category    = 'SQL'
        Version     = '1.2.0'
        Mode        = 'Indexed'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter Effect @{
        AllowedValues = @('DeployIfNotExists', 'Disabled')
        Default       = 'DeployIfNotExists'
        DisplayName   = 'Effect Azure Database for PostgreSQL server'
        Description   = 'Enable or disable the execution of the policy minimum TLS version Azure Database for PostgreSQL server'
    }
    Parameter MinimalTlsVersion @{
        AllowedValues = @('TLS1_2', 'TLS1_0', 'TLS1_1', 'TLSEnforcementDisabled')
        Default       = 'TLS1_2'
        DisplayName   = 'Select version for PostgreSQL server'
        Description   = 'Select version minimum TLS version Azure Database for PostgreSQL server to enforce'
    }

    Resource 'Microsoft.DBforPostgreSQL/servers' {

        Require 'Microsoft.DBforPostgreSQL/servers/sslEnforcement'' is Enabled' {
            Field 'Microsoft.DBforPostgreSQL/servers/sslEnforcement' -AllowUnknownAlias | Must -Be 'Enabled'
        }

        Require 'Microsoft.DBforPostgreSQL/servers/minimalTlsVersion'' is at least (Param MinimalTlsVersion)' {
            Field 'Microsoft.DBforPostgreSQL/servers/minimalTlsVersion' -AllowUnknownAlias | Must -BeGreaterOrEqual (Param MinimalTlsVersion) -IfPresent
        }
    }

    DeployIfNotExists 'Microsoft.DBforPostgreSQL/servers' -Role 'Contributor' -Name 'current' -Effect (Param Effect) {
        Require 'Requirement 1' {
            Field 'Microsoft.DBforPostgreSQL/servers/sslEnforcement' -AllowUnknownAlias | Must -Be 'Enabled'
            Field 'Microsoft.DBforPostgreSQL/servers/minimalTlsVersion' -AllowUnknownAlias | Must -Be (Param MinimalTlsVersion)
        }
        Deployment -TemplateFile './templates/Deploy-PostgreSQL-sslEnforcement.json' -Parameters ([ordered]@{
                location          = (Arm '[field(''location'')]')
                minimalTlsVersion = (Param MinimalTlsVersion)
                resourceName      = (Arm '[field(''name'')]')
            })
    }
}
