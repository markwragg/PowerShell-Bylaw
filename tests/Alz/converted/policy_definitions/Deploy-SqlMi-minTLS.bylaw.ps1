# Converted from Deploy-SqlMi-minTLS.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Deploy-SqlMi-minTLS' {

    Properties @{
        DisplayName = 'SQL managed instances deploy a specific min TLS version requirement.'
        Description = 'Deploy a specific min TLS version requirement and enforce SSL on SQL managed instances. Enables secure server to client by enforce  minimal Tls Version to secure the connection between your database server and your client applications helps protect against ''man in the middle'' attacks by encrypting the data stream between the server and your application. This configuration enforces that SSL is always enabled for accessing your database server.'
        Category    = 'SQL'
        Version     = '1.3.0'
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

    Resource 'Microsoft.Sql/managedInstances' {

        Require 'minimalTlsVersion is at least the MinimalTlsVersion parameter' {
            Field minimalTlsVersion | Must -BeGreaterOrEqual (Param MinimalTlsVersion) -IfPresent
        }
    }

    DeployIfNotExists 'Microsoft.Sql/managedInstances' -Role 'SQL Managed Instance Contributor' -Name 'current' -EvaluationDelay AfterProvisioningSuccess -Effect (Param Effect) {
        Require 'minimalTlsVersion is the MinimalTlsVersion parameter' {
            Field minimalTlsVersion | Must -Be (Param MinimalTlsVersion)
        }
        Deployment -TemplateFile './templates/Deploy-SqlMi-minTLS.json' -Parameters ([ordered]@{
                location          = (Arm '[field(''location'')]')
                minimalTlsVersion = (Param MinimalTlsVersion)
                resourceName      = (Arm '[field(''name'')]')
            })
    }
}
