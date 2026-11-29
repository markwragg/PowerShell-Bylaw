# Converted from Deploy-Sql-SecurityAlertPolicies.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Deploy-Sql-SecurityAlertPolicies' {

    Properties @{
        DisplayName = 'Deploy SQL Database security Alert Policies configuration with email admin accounts'
        Description = 'Deploy the security Alert Policies configuration with email admin accounts when it not exist in current configuration'
        Category    = 'SQL'
        Version     = '1.1.1'
        Mode        = 'Indexed'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter Effect @{
        AllowedValues = @('DeployIfNotExists', 'Disabled')
        Default       = 'DeployIfNotExists'
        DisplayName   = 'Effect'
        Description   = 'Enable or disable the execution of the policy'
    }
    Parameter EmailAddresses @{
        Type    = 'Array'
        Default = @('admin@contoso.com', 'admin@fabrikam.com')
    }

    Resource 'Microsoft.Sql/servers/databases'

    DeployIfNotExists 'Microsoft.Sql/servers/databases/securityAlertPolicies' -Role 'SQL Security Manager' -Effect (Param Effect) {
        Require 'state is Enabled' {
            Field state | Must -Be 'Enabled'
        }
        Deployment -TemplateFile './templates/Deploy-Sql-SecurityAlertPolicies.json' -Parameters ([ordered]@{
                emailAddresses        = (Param EmailAddresses)
                location              = (Arm '[field(''location'')]')
                sqlServerDataBaseName = (Arm '[field(''name'')]')
                sqlServerName         = (Arm '[first(split(field(''fullname''),''/''))]')
            })
    }
}
