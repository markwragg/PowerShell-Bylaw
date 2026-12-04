# Azure Virtual Network Manager adds the virtual networks this policy selects to a network group.
# Its Resource and When say which virtual networks, by name, location and tags: the mode allows no
# other fields. The network group's ID is written out, as Azure requires.

Policy 'network-avnm-production-group' {

    Properties @{
        DisplayName = 'Production virtual networks join the production network group'
        Description = 'Adds virtual networks tagged Environment = Production, in UK South, to the network group Virtual Network Manager connects production networks with.'
        Category    = 'Network'
        Version     = '1.0.0'
        Mode        = 'Microsoft.Network.Data'
    }

    Parameter Effect -AllowedValues addToNetworkGroup, Disabled -Default addToNetworkGroup

    Resource 'Microsoft.Network/virtualNetworks' {
        When {
            Tag Environment | Must -Be 'Production'
            Field location | Must -Be 'uksouth'
        }
    }

    AddToNetworkGroup -Effect (Param Effect) -NetworkGroupId '/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-network/providers/Microsoft.Network/networkManagers/nm-hub/networkGroups/ng-production'
}
