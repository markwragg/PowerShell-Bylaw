# Converted from Deploy-Sql-Tde.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Deploy-Sql-Tde' {

    Properties @{
        DisplayName = '[Deprecated] Deploy SQL Database Transparent Data Encryption'
        Description = 'Deploy the Transparent Data Encryption when it is not enabled in the deployment. Please use this policy instead https://www.azadvertizer.net/azpolicyadvertizer/86a912f6-9a06-4e26-b447-11b16ba8659f.html'
        Category    = 'SQL'
        Deprecated  = $true
        Version     = '1.1.1-deprecated'
        Mode        = 'Indexed'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/'; supersededBy = '86a912f6-9a06-4e26-b447-11b16ba8659f' }
    }

    Parameter Effect @{
        AllowedValues = @('DeployIfNotExists', 'Disabled')
        Default       = 'DeployIfNotExists'
        DisplayName   = 'Effect'
        Description   = 'Enable or disable the execution of the policy'
    }
    Parameter ExcludedDatabases @{
        Type        = 'Array'
        Default     = @('master', 'model', 'tempdb', 'msdb', 'resource')
        DisplayName = 'Excluded Databases'
        Description = 'Array of databases that are excluded from this policy'
    }

    Resource 'Microsoft.Sql/servers/databases' {

        Require 'name is one of (Param ExcludedDatabases)' {
            Field name | Must -BeIn (Param ExcludedDatabases)
        }
    }

    DeployIfNotExists 'Microsoft.Sql/servers/databases/transparentDataEncryption' -Role '056cd41c-7e88-42e1-933e-88ba6a50c9c3' -Effect (Param Effect) {
        Require 'Microsoft.Sql/transparentDataEncryption.status'' is Enabled' {
            Field 'Microsoft.Sql/transparentDataEncryption.status' -AllowUnknownAlias | Must -Be 'Enabled'
        }
        Deployment -TemplateFile './templates/Deploy-Sql-Tde.json' -Parameters ([ordered]@{
                location              = (Arm '[field(''location'')]')
                sqlServerDataBaseName = (Arm '[field(''name'')]')
                sqlServerName         = (Arm '[first(split(field(''fullname''),''/''))]')
            })
    }
}
