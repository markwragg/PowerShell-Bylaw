# Converted from DenyAction-DeleteProtection.alz_policy_set_definition.json by ConvertTo-Bylaw.
Initiative 'DenyAction-DeleteProtection' {

    Properties @{
        DisplayName = 'DenyAction Delete - Activity Log Settings and Diagnostic Settings'
        Description = 'Enforces DenyAction - Delete on Activity Log Settings and Diagnostic Settings.'
        Category    = 'Monitoring'
        Version     = '1.1.0'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    $denyActionDeleteDiagnosticSettings = @{
        Id          = '/providers/Microsoft.Management/managementGroups/contoso/providers/Microsoft.Authorization/policyDefinitions/DenyAction-DiagnosticLogs'
        ReferenceId = 'DenyActionDelete-DiagnosticSettings'
        Version     = '1.*.*'
    }
    PolicyDefinition @denyActionDeleteDiagnosticSettings

    $denyActionDeleteActivityLogSettings = @{
        Id          = '/providers/Microsoft.Management/managementGroups/contoso/providers/Microsoft.Authorization/policyDefinitions/DenyAction-ActivityLogs'
        ReferenceId = 'DenyActionDelete-ActivityLogSettings'
        Version     = '1.*.*'
    }
    PolicyDefinition @denyActionDeleteActivityLogSettings
}
