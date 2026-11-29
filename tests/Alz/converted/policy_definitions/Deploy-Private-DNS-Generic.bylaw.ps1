# Converted from Deploy-Private-DNS-Generic.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Deploy-Private-DNS-Generic' {

    Properties @{
        DisplayName = 'Deploy-Private-DNS-Generic'
        Description = 'Configure private DNS zone group to override the DNS resolution for PaaS services private endpoint. See https://aka.ms/pepdnszones for information on values to provide to parameters in this policy.'
        Category    = 'Networking'
        Version     = '2.1.0'
        Mode        = 'All'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter Effect @{
        AllowedValues = @('DeployIfNotExists', 'Disabled')
        Default       = 'DeployIfNotExists'
        DisplayName   = 'Effect'
        Description   = 'Enable or disable the execution of the policy'
    }
    Parameter EvaluationDelay @{
        Default     = 'PT10M'
        DisplayName = 'Evaluation Delay'
        Description = 'The delay in evaluation of the policy. Review delay options at https://learn.microsoft.com/en-us/azure/governance/policy/concepts/effect-deploy-if-not-exists'
    }
    Parameter GroupId @{
        Type        = 'String'
        DisplayName = 'PaaS Private endpoint group ID (subresource)'
        Description = 'The group ID of the PaaS private endpoint. Also referred to as subresource.'
    }
    Parameter Location @{
        Default     = 'northeurope'
        DisplayName = 'Location (Specify the Private Endpoint location)'
        Description = 'Specify the Private Endpoint location'
        Metadata    = [ordered]@{ strongType = 'location' }
    }
    Parameter PrivateDnsZoneId @{
        Type        = 'String'
        DisplayName = 'Private DNS Zone ID for PaaS services'
        Description = 'The private DNS zone name required for specific PaaS Services to resolve a private DNS Zone.'
        Metadata    = [ordered]@{ assignPermissions = $true; strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter ResourceType @{
        Type        = 'String'
        DisplayName = 'PaaS private endpoint resource type'
        Description = 'The PaaS endpoint resource type.'
    }

    Resource 'Microsoft.Network/privateEndpoints' {

        When {
            Field location | Must -Be (Param Location)
        }

        Require 'Requirement 1' {
            Condition -Violation '{ "count": { "field": "Microsoft.Network/privateEndpoints/privateLinkServiceConnections[*]", "where": { "allOf": [ { "contains": "[parameters(''resourceType'')]", "field": "Microsoft.Network/privateEndpoints/privateLinkServiceConnections[*].privateLinkServiceId" }, { "equals": "[parameters(''groupId'')]", "field": "Microsoft.Network/privateEndpoints/privateLinkServiceConnections[*].groupIds[*]" } ] } }, "greaterOrEquals": 1 }'
        }

        Require 'Requirement 2' {
            Condition -Violation '{ "count": { "field": "Microsoft.Network/privateEndpoints/manualPrivateLinkServiceConnections[*]", "where": { "allOf": [ { "contains": "[parameters(''resourceType'')]", "field": "Microsoft.Network/privateEndpoints/manualPrivateLinkServiceConnections[*].privateLinkServiceId" }, { "equals": "[parameters(''groupId'')]", "field": "Microsoft.Network/privateEndpoints/manualPrivateLinkServiceConnections[*].groupIds[*]" } ] } }, "greaterOrEquals": 1 }'
        }
    }

    DeployIfNotExists 'Microsoft.Network/privateEndpoints/privateDnsZoneGroups' -Role 'Network Contributor' -EvaluationDelay (Param EvaluationDelay) -Effect (Param Effect) {
        Deployment -TemplateFile './templates/Deploy-Private-DNS-Generic.json' -Parameters ([ordered]@{
                location            = (Arm '[field(''location'')]')
                privateDnsZoneId    = (Param PrivateDnsZoneId)
                privateEndpointName = (Arm '[field(''name'')]')
            })
    }
}
