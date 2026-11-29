# Converted from Deploy-Custom-Route-Table.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Deploy-Custom-Route-Table' {

    Properties @{
        DisplayName = 'Deploy a route table with specific user defined routes'
        Description = 'Deploys a route table with specific user defined routes when one does not exist. The route table deployed by the policy must be manually associated to subnet(s)'
        Category    = 'Network'
        Version     = '1.0.0'
        Mode        = 'Indexed'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter DisableBgpPropagation @{
        Type        = 'Boolean'
        Default     = $false
        DisplayName = 'DisableBgpPropagation'
        Description = 'Disable BGP Propagation'
    }
    Parameter Effect @{
        AllowedValues = @('DeployIfNotExists', 'Disabled')
        Default       = 'DeployIfNotExists'
        DisplayName   = 'Effect'
        Description   = 'Enable or disable the execution of the policy'
    }
    Parameter RequiredRoutes @{
        Type        = 'Array'
        DisplayName = 'requiredRoutes'
        Description = 'Routes that must exist in compliant route tables deployed by this policy'
    }
    Parameter RouteTableName @{
        Type        = 'String'
        DisplayName = 'routeTableName'
        Description = 'Name of the route table automatically deployed by this policy'
    }
    Parameter VnetRegion @{
        Type        = 'String'
        DisplayName = 'vnetRegion'
        Description = 'Only VNets in this region will be evaluated against this policy'
    }

    Resource 'Microsoft.Network/virtualNetworks' {

        Require 'location is not (Param VnetRegion)' {
            Field location | Must -Not -Be (Param VnetRegion) -IfPresent
        }
    }

    DeployIfNotExists 'Microsoft.Network/routeTables' -Role 'Network Contributor' -Effect (Param Effect) {
        Require 'Requirement 1' {
            Field name | Must -Be (Param RouteTableName)
            Condition -Compliant '{ "count": { "field": "Microsoft.Network/routeTables/routes[*]", "where": { "in": "[parameters(''requiredRoutes'')]", "value": "[concat(current(''Microsoft.Network/routeTables/routes[*].addressPrefix''), '';'', current(''Microsoft.Network/routeTables/routes[*].nextHopType''), if(equals(toLower(current(''Microsoft.Network/routeTables/routes[*].nextHopType'')),''virtualappliance''), concat('';'', current(''Microsoft.Network/routeTables/routes[*].nextHopIpAddress'')), ''''))]" } }, "equals": "[length(parameters(''requiredRoutes''))]" }'
        }
        Deployment -TemplateFile './templates/Deploy-Custom-Route-Table.json' -Parameters ([ordered]@{
                disableBgpPropagation = (Param DisableBgpPropagation)
                requiredRoutes        = (Param RequiredRoutes)
                routeTableName        = (Param RouteTableName)
                vnetRegion            = (Param VnetRegion)
            })
    }
}
