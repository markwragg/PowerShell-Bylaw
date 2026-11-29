# Converted from DenyAction-DiagnosticLogs.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'DenyAction-DiagnosticLogs' {

    Properties @{
        DisplayName = 'DenyAction implementation on Diagnostic Logs.'
        Description = 'DenyAction implementation on Diagnostic Logs.'
        Category    = 'Monitoring'
        Deprecated  = $false
        Version     = '1.0.1'
        Mode        = 'All'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Resource 'Microsoft.Insights/diagnosticSettings'

    DenyAction Delete
}
