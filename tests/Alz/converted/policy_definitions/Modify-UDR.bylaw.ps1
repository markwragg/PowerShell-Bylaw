# Converted from Modify-UDR.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Modify-UDR' {

    Properties @{
        DisplayName = 'Enforce specific configuration of User-Defined Routes (UDR)'
        Description = 'This policy enforces the configuration of User-Defined Routes (UDR) within a subnet.'
        Category    = 'Network'
        Version     = '1.0.0'
        Mode        = 'All'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter AddressPrefix @{
        Type        = 'string'
        DisplayName = 'Address Prefix'
        Description = 'The destination IP address range in CIDR notation that this Policy checks for within the UDR. Example: 0.0.0.0/0 to check for the presence of a default route.'
    }
    Parameter Effect @{
        AllowedValues = @('Modify', 'Disabled')
        Default       = 'Modify'
        DisplayName   = 'Effect'
        Description   = 'Enable or disable the execution of the policy'
    }
    Parameter NextHopIpAddress @{
        Type        = 'string'
        DisplayName = 'Next Hop IP Address'
        Description = 'The IP address packets should be forwarded to.'
    }
    Parameter NextHopType @{
        Type          = 'string'
        AllowedValues = @('VnetLocal', 'VirtualNetworkGateway', 'Internet', 'VirtualAppliance', 'None')
        DisplayName   = 'Next Hop Type'
        Description   = 'The next hope type that the policy checks for within the inspected route. The value can be Virtual Network, Virtual Network Gateway, Internet, Virtual Appliance, or None.'
    }

    Resource 'Microsoft.Network/routeTables' {

        Require 'Requirement 1' {
            Condition -Violation '{ "count": { "field": "Microsoft.Network/routeTables/routes[*]" }, "equals": 0 }'
        }
    }

    Modify -Role 'Network Contributor' -ConflictEffect Audit -Effect (Param Effect) {
        Field 'Microsoft.Network/routeTables/routes[*]' -AllowUnknownAlias | Add ([ordered]@{ name = 'default'; properties = [ordered]@{ addressPrefix = '[parameters(''addressPrefix'')]'; nextHopIpAddress = '[parameters(''nextHopIpAddress'')]'; nextHopType = '[parameters(''nextHopType'')]' } })
    }
}
