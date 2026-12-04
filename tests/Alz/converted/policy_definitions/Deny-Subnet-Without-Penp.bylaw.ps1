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

    Resource 'Microsoft.Network/virtualNetworks' {

        Require 'subnets, privateEndpointNetworkPolicies and name are as required' {
            Count 'subnets[*]' -Where {
                Field privateEndpointNetworkPolicies | Must -Not -Be (Param PenpValue)
                Field name | Must -Not -BeIn (Param ExcludedSubnets)
            } | Must -Be 0
        }
    }

    Resource 'Microsoft.Network/virtualNetworks/subnets' {

        When {
            Field name | Must -Not -BeIn (Param ExcludedSubnets)
        }

        Require 'privateEndpointNetworkPolicies is the PenpValue parameter' {
            Field privateEndpointNetworkPolicies | Must -Be (Param PenpValue)
        }
    }

    Effect (Param Effect)
}
