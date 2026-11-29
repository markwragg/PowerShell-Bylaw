# Converted from Deploy-LogicApp-TLS.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Deploy-LogicApp-TLS' {

    Properties @{
        DisplayName = 'Configure Logic apps to use the latest TLS version'
        Description = 'Periodically, newer versions are released for TLS either due to security flaws, include additional functionality, and enhance speed. Upgrade to the latest TLS version for Function apps to take advantage of security fixes, if any, and/or new functionalities of the latest version.'
        Category    = 'Logic Apps'
        Version     = '1.0.0'
        Mode        = 'Indexed'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter Effect @{
        AllowedValues = @('DeployIfNotExists', 'Disabled')
        Default       = 'DeployIfNotExists'
        DisplayName   = 'Effect'
        Description   = 'Enable or disable the execution of the policy'
    }

    Resource 'Microsoft.Web/sites' {

        Require 'kind does not satisfy: contains workflowapp' {
            Field kind | Must -Not -ContainText 'workflowapp' -IfPresent
        }
    }

    DeployIfNotExists 'Microsoft.Web/sites/config' -Role 'de139f84-1756-47ae-9be6-808fbbe84772' -Name 'web' -Effect (Param Effect) {
        Require 'Microsoft.Web/sites/config/minTlsVersion'' is 1.2' {
            Field 'Microsoft.Web/sites/config/minTlsVersion' -AllowUnknownAlias | Must -Be '1.2'
        }
        Deployment -TemplateFile './templates/Deploy-LogicApp-TLS.json' -Parameters ([ordered]@{
                siteName = (Arm '[field(''name'')]')
            })
    }
}
