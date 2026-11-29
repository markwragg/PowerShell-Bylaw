# Converted from Deploy-Sql-Security_20240529.alz_policy_set_definition.json by ConvertTo-Bylaw.
Initiative 'Deploy-Sql-Security_20240529' {

    Properties @{
        DisplayName = 'Deploy SQL Database built-in SQL security configuration'
        Description = 'Deploy auditing, Alert, TDE and SQL vulnerability to SQL Databases when it not exist in the deployment'
        Category    = 'SQL'
        Version     = '1.1.0'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); replacesPolicy = 'Deploy-Sql-Security'; source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter SqlDbAuditingSettingsDeploySqlSecurityEffect @{
        AllowedValues = @('DeployIfNotExists', 'Disabled')
        Default       = 'DeployIfNotExists'
        DisplayName   = 'Deploy SQL database auditing settings'
        Description   = 'Deploy auditing settings to SQL Database when it not exist in the deployment'
        JsonName      = 'SqlDbAuditingSettingsDeploySqlSecurityEffect'
    }
    Parameter SqlDbSecurityAlertPoliciesDeploySqlSecurityEffect @{
        AllowedValues = @('DeployIfNotExists', 'Disabled')
        Default       = 'DeployIfNotExists'
        DisplayName   = 'Deploy SQL Database security Alert Policies configuration with email admin accounts'
        Description   = 'Deploy the security Alert Policies configuration with email admin accounts when it not exist in current configuration'
        JsonName      = 'SqlDbSecurityAlertPoliciesDeploySqlSecurityEffect'
    }
    Parameter SqlDbTdeDeploySqlSecurityEffect @{
        AllowedValues = @('DeployIfNotExists', 'Disabled')
        Default       = 'DeployIfNotExists'
        DisplayName   = 'Deploy SQL Database Transparent Data Encryption '
        Description   = 'Deploy the Transparent Data Encryption when it is not enabled in the deployment'
        JsonName      = 'SqlDbTdeDeploySqlSecurityEffect'
    }
    Parameter SqlDbVulnerabilityAssessmentsDeploySqlSecurityEffect @{
        AllowedValues = @('DeployIfNotExists', 'Disabled')
        Default       = 'DeployIfNotExists'
        DisplayName   = 'Deploy SQL Database vulnerability Assessments'
        Description   = 'Deploy SQL Database vulnerability Assessments when it not exist in the deployment. To the specific  storage account in the parameters'
        JsonName      = 'SqlDbVulnerabilityAssessmentsDeploySqlSecurityEffect'
    }
    Parameter VulnerabilityAssessmentsEmail @{
        Type        = 'Array'
        DisplayName = 'The email address to send alerts'
        Description = 'The email address to send alerts'
    }
    Parameter VulnerabilityAssessmentsStorageID @{
        Type        = 'String'
        DisplayName = 'The storage account ID to store assessments'
        Description = 'The storage account ID to store assessments'
    }

    PolicyDefinition -Id '86a912f6-9a06-4e26-b447-11b16ba8659f' -ReferenceId 'SqlDbTdeDeploySqlSecurity' -Version '2.*.*' -Parameters @{
        effect = (Param SqlDbTdeDeploySqlSecurityEffect)
    }

    $sqlDbSecurityAlertPoliciesDeploySqlSecurity = @{
        Id          = '/providers/Microsoft.Management/managementGroups/contoso/providers/Microsoft.Authorization/policyDefinitions/Deploy-Sql-SecurityAlertPolicies'
        ReferenceId = 'SqlDbSecurityAlertPoliciesDeploySqlSecurity'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param SqlDbSecurityAlertPoliciesDeploySqlSecurityEffect)
        }
    }
    PolicyDefinition @sqlDbSecurityAlertPoliciesDeploySqlSecurity

    $sqlDbAuditingSettingsDeploySqlSecurity = @{
        Id          = '/providers/Microsoft.Management/managementGroups/contoso/providers/Microsoft.Authorization/policyDefinitions/Deploy-Sql-AuditingSettings'
        ReferenceId = 'SqlDbAuditingSettingsDeploySqlSecurity'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param SqlDbAuditingSettingsDeploySqlSecurityEffect)
        }
    }
    PolicyDefinition @sqlDbAuditingSettingsDeploySqlSecurity

    $sqlDbVulnerabilityAssessmentsDeploySqlSecurity = @{
        Id          = '/providers/Microsoft.Management/managementGroups/contoso/providers/Microsoft.Authorization/policyDefinitions/Deploy-Sql-vulnerabilityAssessments_20230706'
        ReferenceId = 'SqlDbVulnerabilityAssessmentsDeploySqlSecurity'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            effect                            = (Param SqlDbVulnerabilityAssessmentsDeploySqlSecurityEffect)
            vulnerabilityAssessmentsEmail     = (Param VulnerabilityAssessmentsEmail)
            vulnerabilityAssessmentsStorageID = (Param VulnerabilityAssessmentsStorageID)
        }
    }
    PolicyDefinition @sqlDbVulnerabilityAssessmentsDeploySqlSecurity
}
