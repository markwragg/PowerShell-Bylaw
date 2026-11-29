# Converted from Deny-Sql-minTLS.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Deny-Sql-minTLS' {

    Properties @{
        DisplayName = 'Azure SQL Database should have the minimal TLS version set to the highest version'
        Description = 'Setting minimal TLS version to 1.2 improves security by ensuring your Azure SQL Database can only be accessed from clients using TLS 1.2. Using versions of TLS less than 1.2 is not recommended since they have well documented security vulnerabilities.'
        Category    = 'SQL'
        Version     = '1.1.1'
        Mode        = 'Indexed'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter Effect @{
        AllowedValues = @('Audit', 'Disabled', 'Deny')
        Default       = 'Audit'
        DisplayName   = 'Effect'
        Description   = 'Enable or disable the execution of the policy'
    }
    Parameter MinimalTlsVersion @{
        AllowedValues = @('1.2', '1.1', '1.0')
        Default       = '1.2'
        DisplayName   = 'Select version for SQL server'
        Description   = 'Select version minimum TLS version SQL servers to enforce'
    }

    Resource 'Microsoft.Sql/servers' {

        Require 'Microsoft.Sql/servers/minimalTlsVersion'' exists' {
            Field 'Microsoft.Sql/servers/minimalTlsVersion' -AllowUnknownAlias | Must -Exist
        }

        Require 'Microsoft.Sql/servers/minimalTlsVersion'' is at least (Param MinimalTlsVersion)' {
            Field 'Microsoft.Sql/servers/minimalTlsVersion' -AllowUnknownAlias | Must -BeGreaterOrEqual (Param MinimalTlsVersion) -IfPresent
        }
    }

    Effect (Param Effect)
}
