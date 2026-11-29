# Converted from Deny-Subnet-Without-Udr.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Deny-Subnet-Without-Udr' {

    Properties @{
        DisplayName = 'Subnets should have a User Defined Route'
        Description = 'This policy denies the creation of a subnet without a User Defined Route (UDR).'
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
        Default     = @('AzureBastionSubnet', 'RouteServerSubnet')
        DisplayName = 'Excluded Subnets'
        Description = 'Array of subnet names that are excluded from this policy'
    }

    Resource * {

        Require 'type, subnets, routeTable.id and 1 more are as required' {
            AnyOf {
                Field type | Must -Not -Be 'Microsoft.Network/virtualNetworks' -IfPresent
                Count 'Microsoft.Network/virtualNetworks/subnets[*]' -Where {
                    Field routeTable.id | Must -Not -Exist
                    Field name | Must -Not -BeIn (Param ExcludedSubnets)
                } | Must -Be 0
            }
        }

        Require 'type, name and routeTable.id are as required' {
            AnyOf {
                Field type | Must -Not -Be 'Microsoft.Network/virtualNetworks/subnets' -IfPresent
                Field name | Must -BeIn (Param ExcludedSubnets)
                Field 'Microsoft.Network/virtualNetworks/subnets/routeTable.id' | Must -Exist
            }
        }
    }

    Effect (Param Effect)
}
