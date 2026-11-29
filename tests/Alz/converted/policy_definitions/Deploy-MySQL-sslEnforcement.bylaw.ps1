# Converted from Deploy-MySQL-sslEnforcement.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Deploy-MySQL-sslEnforcement' {

    Properties @{
        DisplayName = 'Azure Database for MySQL server deploy a specific min TLS version and enforce SSL.'
        Description = 'Deploy a specific min TLS version requirement and enforce SSL on Azure Database for MySQL server. Enforce the Server to client applications using minimum version of Tls to secure the connection between your database server and your client applications helps protect against ''man in the middle'' attacks by encrypting the data stream between the server and your application. This configuration enforces that SSL is always enabled for accessing your database server.'
        Category    = 'SQL'
        Version     = '1.2.0'
        Mode        = 'Indexed'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter Effect @{
        AllowedValues = @('DeployIfNotExists', 'Disabled')
        Default       = 'DeployIfNotExists'
        DisplayName   = 'Effect minimum TLS version Azure Database for MySQL server'
        Description   = 'Enable or disable the execution of the policy minimum TLS version Azure Database for MySQL server'
    }
    Parameter MinimalTlsVersion @{
        AllowedValues = @('TLS1_2', 'TLS1_0', 'TLS1_1', 'TLSEnforcementDisabled')
        Default       = 'TLS1_2'
        DisplayName   = 'Select version minimum TLS for MySQL server'
        Description   = 'Select version  minimum TLS version Azure Database for MySQL server to enforce'
    }

    Resource 'Microsoft.DBforMySQL/servers' {

        Require 'Microsoft.DBforMySQL/servers/sslEnforcement'' is Enabled' {
            Field 'Microsoft.DBforMySQL/servers/sslEnforcement' -AllowUnknownAlias | Must -Be 'Enabled'
        }

        Require 'Microsoft.DBforMySQL/servers/minimalTlsVersion'' is at least (Param MinimalTlsVersion)' {
            Field 'Microsoft.DBforMySQL/servers/minimalTlsVersion' -AllowUnknownAlias | Must -BeGreaterOrEqual (Param MinimalTlsVersion) -IfPresent
        }
    }

    DeployIfNotExists 'Microsoft.DBforMySQL/servers' -Role 'Contributor' -Effect (Param Effect) {
        Require 'Requirement 1' {
            Field 'Microsoft.DBforMySQL/servers/sslEnforcement' -AllowUnknownAlias | Must -Be 'Enabled'
            Field 'Microsoft.DBforMySQL/servers/minimalTlsVersion' -AllowUnknownAlias | Must -Be (Param MinimalTlsVersion)
        }
        Deployment -TemplateFile './templates/Deploy-MySQL-sslEnforcement.json' -Parameters ([ordered]@{
                location          = (Arm '[field(''location'')]')
                minimalTlsVersion = (Param MinimalTlsVersion)
                resourceName      = (Arm '[field(''name'')]')
            })
    }
}
