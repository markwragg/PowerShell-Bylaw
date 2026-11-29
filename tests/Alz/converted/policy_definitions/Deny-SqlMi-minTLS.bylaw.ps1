# Converted from Deny-SqlMi-minTLS.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Deny-SqlMi-minTLS' {

    Properties @{
        DisplayName = 'SQL Managed Instance should have the minimal TLS version set to the highest version'
        Description = 'Setting minimal TLS version to 1.2 improves security by ensuring your SQL Managed Instance can only be accessed from clients using TLS 1.2. Using versions of TLS less than 1.2 is not recommended since they have well documented security vulnerabilities.'
        Category    = 'SQL'
        Version     = '1.1.0'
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

    Resource 'Microsoft.Sql/managedInstances' {

        Require 'Microsoft.Sql/managedInstances/minimalTlsVersion'' exists' {
            Field 'Microsoft.Sql/managedInstances/minimalTlsVersion' -AllowUnknownAlias | Must -Exist
        }

        Require 'Microsoft.Sql/managedInstances/minimalTlsVersion'' is at least (Param MinimalTlsVersion)' {
            Field 'Microsoft.Sql/managedInstances/minimalTlsVersion' -AllowUnknownAlias | Must -BeGreaterOrEqual (Param MinimalTlsVersion) -IfPresent
        }
    }

    Effect (Param Effect)
}
