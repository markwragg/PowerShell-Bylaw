# Converted from Deny-CognitiveServices-NetworkAcls.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Deny-CognitiveServices-NetworkAcls' {

    Properties @{
        DisplayName = 'Network ACLs should be restricted for Cognitive Services'
        Description = 'Azure Cognitive Services should not allow adding individual IPs or virtual network rules to the service-level firewall. Enable this to restrict inbound network access and enforce the usage of private endpoints.'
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

        Require 'Requirement 1' {
            Condition -Violation '{ "count": { "field": "Microsoft.CognitiveServices/accounts/networkAcls.ipRules[*]" }, "greater": 0 }'
        }

        Require 'Requirement 2' {
            Condition -Violation '{ "count": { "field": "Microsoft.CognitiveServices/accounts/networkAcls.virtualNetworkRules[*]" }, "greater": 0 }'
        }
    }

    Effect (Param Effect)
}
