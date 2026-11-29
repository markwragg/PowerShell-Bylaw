# Converted from Audit-PublicIpAddresses-UnusedResourcesCostOptimization.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Audit-PublicIpAddresses-UnusedResourcesCostOptimization' {

    Properties @{
        DisplayName = 'Unused Public IP addresses driving cost should be avoided'
        Description = 'Optimize cost by detecting unused but chargeable resources. Leverage this Policy definition as a cost control to reveal orphaned Public IP addresses that are driving cost.'
        Category    = 'Cost Optimization'
        Version     = '1.1.0'
        Mode        = 'All'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter Effect @{
        AllowedValues = @('Audit', 'Disabled')
        Default       = 'Audit'
        DisplayName   = 'Effect'
        Description   = 'Enable or disable the execution of the policy'
    }

    Resource 'microsoft.network/publicIpAddresses' {

        When {
            Field 'Microsoft.Network/publicIPAddresses/publicIPAllocationMethod' -AllowUnknownAlias | Must -Be 'Static'
            AnyOf {
                Field 'Microsoft.Network/publicIPAddresses/natGateway' -AllowUnknownAlias | Must -Not -Exist
                Arm '[equals(length(field(''Microsoft.Network/publicIPAddresses/natGateway'')), 0)]' | Must -Be $true
            }
            AnyOf {
                Field 'Microsoft.Network/publicIPAddresses/ipConfiguration' -AllowUnknownAlias | Must -Not -Exist
                Arm '[equals(length(field(''Microsoft.Network/publicIPAddresses/ipConfiguration'')), 0)]' | Must -Be $true
            }
        }

        Require 'Microsoft.Network/publicIPAddresses/publicIPPrefix'' exists' {
            Field 'Microsoft.Network/publicIPAddresses/publicIPPrefix' -AllowUnknownAlias | Must -Exist
        }

        Require 'Requirement 2' {
            Arm '[equals(length(field(''Microsoft.Network/publicIPAddresses/publicIPPrefix'')), 0)]' | Must -Not -Be $true
        }
    }

    Effect (Param Effect)
}
