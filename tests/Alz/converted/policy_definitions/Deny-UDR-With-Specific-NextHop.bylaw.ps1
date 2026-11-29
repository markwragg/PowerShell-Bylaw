# Converted from Deny-UDR-With-Specific-NextHop.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Deny-UDR-With-Specific-NextHop' {

    Properties @{
        DisplayName = 'User Defined Routes with ''Next Hop Type'' set to ''Internet'' or ''VirtualNetworkGateway'' should be denied'
        Description = 'This policy denies the creation of a User Defined Route with ''Next Hop Type'' set to ''Internet'' or ''VirtualNetworkGateway''.'
        Category    = 'Network'
        Version     = '1.0.0'
        Mode        = 'All'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter Effect @{
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
        DisplayName   = 'Effect'
        Description   = 'The effect determines what happens when the policy rule is evaluated to match'
    }
    Parameter ExcludedDestinations @{
        Type        = 'Array'
        Default     = @('Internet', 'VirtualNetworkGateway')
        DisplayName = 'Excluded Destinations'
        Description = 'Array of route destinations that are to be denied'
    }

    Resource * {

        Require 'Requirement 1' {
            AnyOf {
                Field type | Must -Not -Be 'Microsoft.Network/routeTables' -IfPresent
                Condition -Violation '{ "count": { "field": "Microsoft.Network/routeTables/routes[*]", "where": { "field": "Microsoft.Network/routeTables/routes[*].nextHopType", "in": "[parameters(''excludedDestinations'')]" } }, "notEquals": 0 }'
            }
        }

        Require 'Requirement 2' {
            AnyOf {
                Field type | Must -Not -Be 'Microsoft.Network/routeTables/routes' -IfPresent
                Field 'Microsoft.Network/routeTables/routes/nextHopType' -AllowUnknownAlias | Must -Not -BeIn (Param ExcludedDestinations) -IfPresent
            }
        }
    }

    Effect (Param Effect)
}
