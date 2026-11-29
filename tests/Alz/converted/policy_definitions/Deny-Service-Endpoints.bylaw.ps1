# Converted from Deny-Service-Endpoints.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Deny-Service-Endpoints' {

    Properties @{
        DisplayName = 'Deny or Audit service endpoints on subnets'
        Description = 'This Policy will deny/audit Service Endpoints on subnets. Service Endpoints allows the network traffic to bypass Network appliances, such as the Azure Firewall.'
        Category    = 'Network'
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

    Resource 'Microsoft.Network/virtualNetworks/subnets' {

        Require 'Requirement 1' {
            Condition -Violation '{ "count": { "field": "Microsoft.Network/virtualNetworks/subnets/serviceEndpoints[*]", "where": { "exists": true, "field": "Microsoft.Network/virtualNetworks/subnets/serviceEndpoints[*].service" } }, "greater": 0 }'
        }
    }

    Effect (Param Effect)
}
