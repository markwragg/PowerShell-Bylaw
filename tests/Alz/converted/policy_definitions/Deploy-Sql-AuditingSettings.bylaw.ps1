# Converted from Deploy-Sql-AuditingSettings.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Deploy-Sql-AuditingSettings' {

    Properties @{
        DisplayName = 'Deploy SQL database auditing settings'
        Description = 'Deploy auditing settings to SQL Database when it not exist in the deployment'
        Category    = 'SQL'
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

    Resource 'Microsoft.Sql/servers/databases'

    DeployIfNotExists 'Microsoft.Sql/servers/databases/auditingSettings' -Role '056cd41c-7e88-42e1-933e-88ba6a50c9c3' -Name 'default' -Effect (Param Effect) {
        Require 'Requirement 1' {
            Field 'Microsoft.Sql/servers/databases/auditingSettings/state' -AllowUnknownAlias | Must -Be 'enabled'
            Field 'Microsoft.Sql/servers/databases/auditingSettings/isAzureMonitorTargetEnabled' -AllowUnknownAlias | Must -Be 'true'
        }
        Deployment -TemplateFile './templates/Deploy-Sql-AuditingSettings.json' -Parameters ([ordered]@{
                location              = (Arm '[field(''location'')]')
                sqlServerDataBaseName = (Arm '[field(''name'')]')
                sqlServerName         = (Arm '[first(split(field(''fullname''),''/''))]')
            })
    }
}
