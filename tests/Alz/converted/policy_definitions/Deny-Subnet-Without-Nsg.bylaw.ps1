# Converted from Deny-Subnet-Without-Nsg.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Deny-Subnet-Without-Nsg' {

    Properties @{
        DisplayName = 'Subnets should have a Network Security Group'
        Description = 'This policy denies the creation of a subnet without a Network Security Group. NSG help to protect traffic across subnet-level.'
        Category    = 'Network'
        Version     = '2.1.0'
        Mode        = 'All'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter Effect @{
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
        DisplayName   = 'Effect'
        Description   = 'Enable or disable the execution of the policy'
    }
    Parameter ExcludedSubnets @{
        Type        = 'Array'
        Default     = @('GatewaySubnet', 'AzureFirewallSubnet', 'AzureFirewallManagementSubnet', 'RouteServerSubnet')
        DisplayName = 'Excluded Subnets'
        Description = 'Array of subnet names that are excluded from this policy'
    }

    Resource * {

        Require 'Requirement 1' {
            AnyOf {
                Field type | Must -Not -Be 'Microsoft.Network/virtualNetworks' -IfPresent
                Condition -Violation '{ "count": { "field": "Microsoft.Network/virtualNetworks/subnets[*]", "where": { "allOf": [ { "exists": false, "field": "Microsoft.Network/virtualNetworks/subnets[*].networkSecurityGroup.id" }, { "field": "Microsoft.Network/virtualNetworks/subnets[*].name", "notIn": "[parameters(''excludedSubnets'')]" } ] } }, "notEquals": 0 }'
            }
        }

        Require 'Requirement 2' {
            AnyOf {
                Field type | Must -Not -Be 'Microsoft.Network/virtualNetworks/subnets' -IfPresent
                Field name | Must -BeIn (Param ExcludedSubnets)
                Field 'Microsoft.Network/virtualNetworks/subnets/networkSecurityGroup.id' -AllowUnknownAlias | Must -Exist
            }
        }
    }

    Effect (Param Effect)
}
