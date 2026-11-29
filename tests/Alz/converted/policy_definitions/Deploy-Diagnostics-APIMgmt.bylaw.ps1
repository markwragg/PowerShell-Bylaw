# Converted from Deploy-Diagnostics-APIMgmt.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Deploy-Diagnostics-APIMgmt' {

    Properties @{
        DisplayName = '[Deprecated]: Deploy Diagnostic Settings for API Management to Log Analytics workspace'
        Description = 'Deploys the diagnostic settings for API Management to stream to a Log Analytics workspace when any API Management which is missing this diagnostic settings is created or updated. This policy is superseded by built-in initiative https://www.azadvertizer.net/azpolicyinitiativesadvertizer/0884adba-2312-4468-abeb-5422caed1038.html.'
        Category    = 'Monitoring'
        Deprecated  = $true
        Version     = '1.2.0-deprecated'
        Mode        = 'Indexed'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter Effect @{
        AllowedValues = @('DeployIfNotExists', 'Disabled')
        Default       = 'DeployIfNotExists'
        DisplayName   = 'Effect'
        Description   = 'Enable or disable the execution of the policy'
    }
    Parameter LogAnalytics @{
        Type        = 'String'
        DisplayName = 'Log Analytics workspace'
        Description = 'Select Log Analytics workspace from dropdown list. If this workspace is outside of the scope of the assignment you must manually grant ''Log Analytics Contributor'' permissions (or similar) to the policy assignment''s principal ID.'
        Metadata    = [ordered]@{ strongType = 'omsWorkspace' }
    }
    Parameter LogAnalyticsDestinationType @{
        AllowedValues = @('AzureDiagnostics', 'Dedicated')
        Default       = 'AzureDiagnostics'
        DisplayName   = 'Log Analytics destination type'
        Description   = 'Select destination type for Log Analytics. Allowed values are ''Dedicated'' (resource specific) and ''AzureDiagnostics''. Default is ''AzureDiagnostics'''
    }
    Parameter LogsEnabled @{
        AllowedValues = @('True', 'False')
        Default       = 'True'
        DisplayName   = 'Enable logs'
        Description   = 'Whether to enable logs stream to the Log Analytics workspace - True or False'
    }
    Parameter MetricsEnabled @{
        AllowedValues = @('True', 'False')
        Default       = 'True'
        DisplayName   = 'Enable metrics'
        Description   = 'Whether to enable metrics stream to the Log Analytics workspace - True or False'
    }
    Parameter ProfileName @{
        Default     = 'setbypolicy'
        DisplayName = 'Profile name'
        Description = 'The diagnostic settings profile name'
    }

    Resource 'Microsoft.ApiManagement/service'

    DeployIfNotExists 'Microsoft.Insights/diagnosticSettings' -Role 'Monitoring Contributor', 'Log Analytics Contributor' -Name (Param ProfileName) -Effect (Param Effect) {
        Require 'logs.enabled is true, metrics.enabled is true and workspaceId is the LogAnalytics parameter' {
            Field logs.enabled | Must -Be 'true'
            Field metrics.enabled | Must -Be 'true'
            Field workspaceId | Must -Be (Param LogAnalytics)
        }
        Deployment -TemplateFile './templates/Deploy-Diagnostics-APIMgmt.json' -Parameters ([ordered]@{
                location                    = (Arm '[field(''location'')]')
                logAnalytics                = (Param LogAnalytics)
                logAnalyticsDestinationType = (Param LogAnalyticsDestinationType)
                logsEnabled                 = (Param LogsEnabled)
                metricsEnabled              = (Param MetricsEnabled)
                profileName                 = (Param ProfileName)
                resourceName                = (Arm '[field(''name'')]')
            })
    }
}
