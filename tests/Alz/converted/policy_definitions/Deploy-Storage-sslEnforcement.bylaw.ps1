# Converted from Deploy-Storage-sslEnforcement.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Deploy-Storage-sslEnforcement' {

    Properties @{
        DisplayName = 'Azure Storage deploy a specific min TLS version requirement and enforce SSL/HTTPS '
        Description = 'Deploy a specific min TLS version requirement and enforce SSL on Azure Storage. Enables secure server to client by enforce minimal Tls Version to secure the connection between your database server and your client applications helps protect against ''man in the middle'' attacks by encrypting the data stream between the server and your application. This configuration enforces that SSL is always enabled for accessing your Azure Storage.'
        Category    = 'Storage'
        Version     = '1.3.0'
        Mode        = 'Indexed'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter Effect @{
        AllowedValues = @('DeployIfNotExists', 'Disabled')
        Default       = 'DeployIfNotExists'
        DisplayName   = 'Effect Azure Storage'
        Description   = 'Enable or disable the execution of the policy minimum TLS version Azure STorage'
    }
    Parameter MinimumTlsVersion @{
        AllowedValues = @('TLS1_2', 'TLS1_1', 'TLS1_0')
        Default       = 'TLS1_2'
        DisplayName   = 'Select TLS version for Azure Storage server'
        Description   = 'Select version minimum TLS version Azure STorage to enforce'
    }

    Resource 'Microsoft.Storage/storageAccounts' {

        Require 'supportsHttpsTrafficOnly is true' {
            Field supportsHttpsTrafficOnly | Must -Be 'true'
        }

        Require 'minimumTlsVersion is at least the MinimumTlsVersion parameter' {
            Field minimumTlsVersion | Must -BeGreaterOrEqual (Param MinimumTlsVersion) -IfPresent
        }
    }

    DeployIfNotExists 'Microsoft.Storage/storageAccounts' -Role 'Storage Account Contributor' -Name 'current' -Effect (Param Effect) {
        Require 'supportsHttpsTrafficOnly is true and minimumTlsVersion is the MinimumTlsVersion parameter' {
            Field supportsHttpsTrafficOnly | Must -Be 'true'
            Field minimumTlsVersion | Must -Be (Param MinimumTlsVersion)
        }
        Deployment -TemplateFile './templates/Deploy-Storage-sslEnforcement.json' -Parameters ([ordered]@{
                location          = (Arm '[field(''location'')]')
                minimumTlsVersion = (Param MinimumTlsVersion)
                resourceName      = (Arm '[field(''name'')]')
            })
    }
}
