# Converted from DenyAction-ActivityLogs.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'DenyAction-ActivityLogs' {

    Properties @{
        DisplayName = 'DenyAction implementation on Activity Logs'
        Description = 'This is a DenyAction implementation policy on Activity Logs.'
        Category    = 'Monitoring'
        Deprecated  = $false
        Version     = '1.0.1'
        Mode        = 'All'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Resource 'Microsoft.Resources/subscriptions/providers/diagnosticSettings'

    DenyAction Delete
}
