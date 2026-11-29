# Converted from Deny-CognitiveServices-RestrictOutboundNetworkAccess.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Deny-CognitiveServices-RestrictOutboundNetworkAccess' {

    Properties @{
        DisplayName = 'Outbound network access should be restricted for Cognitive Services'
        Description = 'Azure Cognitive Services allow restricting outbound network access. Enable this to limit outbound connectivity for the service.'
        Category    = 'Cognitive Services'
        Version     = '1.0.0'
        Mode        = 'All'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter Effect @{
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
        DisplayName   = 'Effect'
        Description   = 'Enable or disable the execution of the policy'
    }

    Resource 'Microsoft.CognitiveServices/accounts' {

        Require 'Microsoft.CognitiveServices/accounts/restrictOutboundNetworkAccess'' exists' {
            Field 'Microsoft.CognitiveServices/accounts/restrictOutboundNetworkAccess' -AllowUnknownAlias | Must -Exist
        }

        Require 'Microsoft.CognitiveServices/accounts/restrictOutboundNetworkAccess'' is $true' {
            Field 'Microsoft.CognitiveServices/accounts/restrictOutboundNetworkAccess' -AllowUnknownAlias | Must -Be $true
        }
    }

    Effect (Param Effect)
}
