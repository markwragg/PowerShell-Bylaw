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

    Resource 'Microsoft.Network/virtualNetworks' {

        Require 'subnets, networkSecurityGroup.id and name are as required' {
            Count 'subnets[*]' -Where {
                Field networkSecurityGroup.id | Must -Not -Exist
                Field name | Must -Not -BeIn (Param ExcludedSubnets)
            } | Must -Be 0
        }
    }

    Resource 'Microsoft.Network/virtualNetworks/subnets' {

        When {
            Field name | Must -Not -BeIn (Param ExcludedSubnets)
        }

        Require 'networkSecurityGroup.id exists' {
            Field networkSecurityGroup.id | Must -Exist
        }
    }

    Effect (Param Effect)
}
