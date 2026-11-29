# Converted from Deny-Subnet-Without-Penp.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Deny-Subnet-Without-Penp' {

    Properties @{
        DisplayName = 'Subnets without Private Endpoint Network Policies enabled should be denied'
        Description = 'This policy denies the creation of a subnet without Private Endpoint Netwotk Policies enabled. This policy is intended for ''workload'' subnets, not ''central infrastructure'' (aka, ''hub'') subnets.'
        Category    = 'Network'
        Version     = '1.2.0'
        Mode        = 'All'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter Effect @{
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
        DisplayName   = 'Effect'
        Description   = 'The effect determines what happens when the policy rule is evaluated to match'
    }
    Parameter ExcludedSubnets @{
        Type        = 'Array'
        Default     = @('GatewaySubnet', 'AzureFirewallSubnet', 'AzureFirewallManagementSubnet', 'AzureBastionSubnet', 'RouteServerSubnet')
        DisplayName = 'Excluded Subnets'
        Description = 'Array of subnet names that are excluded from this policy'
    }
    Parameter PenpValue @{
        AllowedValues = @('Disabled', 'NetworkSecurityGroupEnabled', 'RouteTableEnabled', 'Enabled')
        Default       = 'Enabled'
        DisplayName   = 'Private Endpoint Network Policies Value'
        Description   = 'The privateEndpointNetworkPolicies value required for evaluated subnets'
    }

    Resource * {

        Require 'Requirement 1' {
            AnyOf {
                Field type | Must -Not -Be 'Microsoft.Network/virtualNetworks' -IfPresent
                Condition -Violation '{ "count": { "field": "Microsoft.Network/virtualNetworks/subnets[*]", "where": { "allOf": [ { "field": "Microsoft.Network/virtualNetworks/subnets[*].privateEndpointNetworkPolicies", "notEquals": "[parameters(''penpValue'')]" }, { "field": "Microsoft.Network/virtualNetworks/subnets[*].name", "notIn": "[parameters(''excludedSubnets'')]" } ] } }, "notEquals": 0 }'
            }
        }

        Require 'Requirement 2' {
            AnyOf {
                Field type | Must -Not -Be 'Microsoft.Network/virtualNetworks/subnets' -IfPresent
                Field name | Must -BeIn (Param ExcludedSubnets)
                Field 'Microsoft.Network/virtualNetworks/subnets/privateEndpointNetworkPolicies' -AllowUnknownAlias | Must -Be (Param PenpValue)
            }
        }
    }

    Effect (Param Effect)
}
