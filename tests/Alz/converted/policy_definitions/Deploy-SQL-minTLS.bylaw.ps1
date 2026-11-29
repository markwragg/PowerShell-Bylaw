# Converted from Deploy-SQL-minTLS.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Deploy-SQL-minTLS' {

    Properties @{
        DisplayName = 'SQL servers deploys a specific min TLS version requirement.'
        Description = 'Deploys a specific min TLS version requirement and enforce SSL on SQL servers. Enables secure server to client by enforce  minimal Tls Version to secure the connection between your database server and your client applications helps protect against ''man in the middle'' attacks by encrypting the data stream between the server and your application. This configuration enforces that SSL is always enabled for accessing your database server.'
        Category    = 'SQL'
        Version     = '1.2.0'
        Mode        = 'Indexed'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter Effect @{
        AllowedValues = @('DeployIfNotExists', 'Disabled')
        Default       = 'DeployIfNotExists'
        DisplayName   = 'Effect SQL servers'
        Description   = 'Enable or disable the execution of the policy minimum TLS version SQL servers'
    }
    Parameter MinimalTlsVersion @{
        AllowedValues = @('1.2', '1.1', '1.0')
        Default       = '1.2'
        DisplayName   = 'Select version for SQL server'
        Description   = 'Select version minimum TLS version SQL servers to enforce'
    }

    Resource 'Microsoft.Sql/servers' {

        Require 'Microsoft.Sql/servers/minimalTlsVersion'' is at least (Param MinimalTlsVersion)' {
            Field 'Microsoft.Sql/servers/minimalTlsVersion' -AllowUnknownAlias | Must -BeGreaterOrEqual (Param MinimalTlsVersion) -IfPresent
        }
    }

    DeployIfNotExists 'Microsoft.Sql/servers' -Role '6d8ee4ec-f05a-4a1d-8b00-a9b17e38b437' -Name 'current' -Effect (Param Effect) {
        Require 'Microsoft.Sql/servers/minimalTlsVersion'' is (Param MinimalTlsVersion)' {
            Field 'Microsoft.Sql/servers/minimalTlsVersion' -AllowUnknownAlias | Must -Be (Param MinimalTlsVersion)
        }
        Deployment -TemplateFile './templates/Deploy-SQL-minTLS.json' -Parameters ([ordered]@{
                location          = (Arm '[field(''location'')]')
                minimalTlsVersion = (Param MinimalTlsVersion)
                resourceName      = (Arm '[field(''name'')]')
            })
    }
}
