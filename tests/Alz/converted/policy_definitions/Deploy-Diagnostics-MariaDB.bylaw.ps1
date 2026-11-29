# Converted from Deploy-Diagnostics-MariaDB.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Deploy-Diagnostics-MariaDB' {

    Properties @{
        DisplayName = '[Deprecated] Diagnostic Settings for MariaDB to Log Analytics Workspace'
        Description = 'Deploys the diagnostic settings for MariaDB to stream to a Log Analytics workspace when any MariaDB  which is missing this diagnostic settings is created or updated. The Policy will set the diagnostic with all metrics and category enabled. Deprecating due to service retirement, https://learn.microsoft.com/en-us/azure/mariadb/whats-happening-to-mariadb'
        Category    = 'Monitoring'
        Deprecated  = $true
        Version     = '1.1.0-deprecated'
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

    Resource 'Microsoft.DBforMariaDB/servers'

    DeployIfNotExists 'Microsoft.Insights/diagnosticSettings' -Role 'Monitoring Contributor', 'Log Analytics Contributor' -Name (Param ProfileName) -Effect (Param Effect) {
        Require 'logs.enabled is true, metrics.enabled is true and workspaceId is the LogAnalytics parameter' {
            Field logs.enabled | Must -Be 'true'
            Field metrics.enabled | Must -Be 'true'
            Field workspaceId | Must -Be (Param LogAnalytics)
        }
        Deployment -TemplateFile './templates/Deploy-Diagnostics-MariaDB.json' -Parameters ([ordered]@{
                location       = (Arm '[field(''location'')]')
                logAnalytics   = (Param LogAnalytics)
                logsEnabled    = (Param LogsEnabled)
                metricsEnabled = (Param MetricsEnabled)
                profileName    = (Param ProfileName)
                resourceName   = (Arm '[field(''name'')]')
            })
    }
}
