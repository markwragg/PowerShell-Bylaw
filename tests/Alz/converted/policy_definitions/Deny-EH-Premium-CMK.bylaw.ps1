# Converted from Deny-EH-Premium-CMK.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Deny-EH-Premium-CMK' {

    Properties @{
        DisplayName = 'Event Hub namespaces (Premium) should use a customer-managed key for encryption'
        Description = 'Event Hub namespaces (Premium) should use a customer-managed key for encryption.'
        Category    = 'Event Hub'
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

    Resource 'Microsoft.EventHub/namespaces' {

        When {
            Field 'Microsoft.EventHub/namespaces/sku.name' -AllowUnknownAlias | Must -Be 'Premium'
        }

        Require 'Requirement 1' {
            Condition -Violation '{ "not": { "equals": "Microsoft.Keyvault", "field": "Microsoft.EventHub/namespaces/encryption.keySource" } }'
        }
    }

    Effect (Param Effect)
}
