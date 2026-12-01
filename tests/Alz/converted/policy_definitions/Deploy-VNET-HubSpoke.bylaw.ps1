# Converted from Deploy-VNET-HubSpoke.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Deploy-VNET-HubSpoke' {

    Properties @{
        DisplayName = 'Deploy Virtual Network with peering to the hub'
        Description = 'This policy deploys virtual network and peer to the hub'
        Category    = 'Network'
        Version     = '1.1.0'
        Mode        = 'All'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter DnsServers @{
        Type        = 'Array'
        Default     = @()
        DisplayName = 'DNSServers'
        Description = 'Default domain servers for the vNET.'
    }
    Parameter HubResourceId @{
        Type        = 'String'
        DisplayName = 'hubResourceId'
        Description = 'Resource ID for the HUB vNet'
    }
    Parameter VNetCidrRange @{
        Type        = 'String'
        DisplayName = 'vNetCidrRange'
        Description = 'CIDR Range for the vNet'
    }
    Parameter VNetLocation @{
        Type        = 'String'
        DisplayName = 'vNetLocation'
        Description = 'Location for the vNet'
    }
    Parameter VNetName @{
        Type        = 'String'
        DisplayName = 'vNetName'
        Description = 'Name of the landing zone vNet'
    }
    Parameter VNetPeerUseRemoteGateway @{
        Type        = 'Boolean'
        Default     = $false
        DisplayName = 'vNetPeerUseRemoteGateway'
        Description = 'Enable gateway transit for the LZ network'
    }
    Parameter VNetRgName @{
        Type        = 'String'
        DisplayName = 'vNetRgName'
        Description = 'Name of the landing zone vNet RG'
    }

    Resource 'Microsoft.Resources/subscriptions'

    DeployIfNotExists 'Microsoft.Network/virtualNetworks' -Role 'Contributor' -Name (Param VNetName) -ResourceGroupName (Param VNetRgName) -ExistenceScope ResourceGroup {
        Require 'name is like the VNetName parameter and location is the VNetLocation parameter' {
            Field name | Must -BeLike (Param VNetName)
            Field location | Must -Be (Param VNetLocation)
        }
        Deployment @{
            TemplateFile = './templates/Deploy-VNET-HubSpoke.json'
            Scope        = 'Subscription'
            Location     = 'northeurope'
            Parameters   = [ordered]@{
                dnsServers               = (Param DnsServers)
                hubResourceId            = (Param HubResourceId)
                vNetCidrRange            = (Param VNetCidrRange)
                vNetLocation             = (Param VNetLocation)
                vNetName                 = (Param VNetName)
                vNetPeerUseRemoteGateway = (Param VNetPeerUseRemoteGateway)
                vNetRgName               = (Param VNetRgName)
            }
        }
    }
}
