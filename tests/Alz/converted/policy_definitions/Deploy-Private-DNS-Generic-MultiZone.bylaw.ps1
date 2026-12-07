# Converted from Deploy-Private-DNS-Generic-MultiZone.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Deploy-Private-DNS-Generic-MultiZone' {

    Properties @{
        DisplayName = 'Configure private endpoints that require multiple private DNS zones to use private DNS zones'
        Description = 'Configure a private DNS zone group that links every provided private DNS zone to private endpoints of the specified resource type and group ID. Use for PaaS services whose private endpoint group ID requires more than one private DNS zone (for example Azure Health Data Services or Power BI). Empty zone IDs are skipped. Interim implementation until a built-in policy definition is available. See https://aka.ms/pepdnszones for the values to provide.'
        Category    = 'Network'
        Version     = '1.0.0'
        Mode        = 'Indexed'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud'); source = 'https://github.com/Azure/Enterprise-Scale/' }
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
        Default     = '*'
        DisplayName = 'Location (Specify the Private Endpoint location)'
        Description = 'Specify the Private Endpoint location. Use ''*'' to match private endpoints in any location.'
        Metadata    = [ordered]@{ strongType = 'location' }
    }
    Parameter PrivateDnsZoneId @{
        Default     = ''
        DisplayName = 'Private DNS Zone ID 1'
        Description = 'The resource ID of the first private DNS zone to link. Leave empty to skip.'
        Metadata    = [ordered]@{ assignPermissions = $true; strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter PrivateDnsZoneId2 @{
        Default     = ''
        DisplayName = 'Private DNS Zone ID 2'
        Description = 'The resource ID of the second private DNS zone to link. Leave empty to skip.'
        Metadata    = [ordered]@{ assignPermissions = $true; strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter PrivateDnsZoneId3 @{
        Default     = ''
        DisplayName = 'Private DNS Zone ID 3'
        Description = 'The resource ID of the third private DNS zone to link. Leave empty to skip.'
        Metadata    = [ordered]@{ assignPermissions = $true; strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter PrivateDnsZoneId4 @{
        Default     = ''
        DisplayName = 'Private DNS Zone ID 4'
        Description = 'The resource ID of the fourth private DNS zone to link. Leave empty to skip.'
        Metadata    = [ordered]@{ assignPermissions = $true; strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter ResourceType @{
        Type        = 'String'
        DisplayName = 'PaaS private endpoint resource type'
        Description = 'The PaaS endpoint resource type, for example ''Microsoft.HealthcareApis/workspaces''.'
    }

    Resource 'Microsoft.Network/privateEndpoints' {

        When {
            Arm '[concat(parameters(''privateDnsZoneId''), parameters(''privateDnsZoneId2''), parameters(''privateDnsZoneId3''), parameters(''privateDnsZoneId4''))]' | Must -Not -Be ''
            AnyOf {
                Param Location | Must -Be '*'
                Field location | Must -Be (Param Location)
            }
            AnyOf {
                Count 'privateLinkServiceConnections[*]' -Where {
                    Field privateLinkServiceId | Must -ContainText (Param ResourceType)
                    Field groupIds | Must -Exist
                    Count 'groupIds[*]' -Where {
                        Element | Must -Not -Be (Param GroupId)
                    } | Must -Be 0
                } | Must -BeGreaterOrEqual 1
                Count 'manualPrivateLinkServiceConnections[*]' -Where {
                    Field privateLinkServiceId | Must -ContainText (Param ResourceType)
                    Field groupIds | Must -Exist
                    Count 'groupIds[*]' -Where {
                        Element | Must -Not -Be (Param GroupId)
                    } | Must -Be 0
                } | Must -BeGreaterOrEqual 1
            }
        }
    }

    DeployIfNotExists 'Microsoft.Network/privateEndpoints/privateDnsZoneGroups' -Role 'Network Contributor' -EvaluationDelay (Param EvaluationDelay) -Effect (Param Effect) {
        Require 'name, privateDnsZoneConfigs and privateDnsZoneId are as required' {
            AnyOf {
                Field name | Must -Not -Be 'deployedByPolicy'
                AllOf {
                    AnyOf {
                        Param PrivateDnsZoneId | Must -Be ''
                        Count 'privateDnsZoneConfigs[*]' -Where {
                            Field privateDnsZoneId | Must -Be (Param PrivateDnsZoneId)
                        } | Must -BeGreaterOrEqual 1
                    }
                    AnyOf {
                        Param PrivateDnsZoneId2 | Must -Be ''
                        Count 'privateDnsZoneConfigs[*]' -Where {
                            Field privateDnsZoneId | Must -Be (Param PrivateDnsZoneId2)
                        } | Must -BeGreaterOrEqual 1
                    }
                    AnyOf {
                        Param PrivateDnsZoneId3 | Must -Be ''
                        Count 'privateDnsZoneConfigs[*]' -Where {
                            Field privateDnsZoneId | Must -Be (Param PrivateDnsZoneId3)
                        } | Must -BeGreaterOrEqual 1
                    }
                    AnyOf {
                        Param PrivateDnsZoneId4 | Must -Be ''
                        Count 'privateDnsZoneConfigs[*]' -Where {
                            Field privateDnsZoneId | Must -Be (Param PrivateDnsZoneId4)
                        } | Must -BeGreaterOrEqual 1
                    }
                }
            }
        }
        Deployment -TemplateFile './templates/Deploy-Private-DNS-Generic-MultiZone.json' -Parameters ([ordered]@{
                location            = (Arm '[field(''location'')]')
                privateDnsZoneId    = (Param PrivateDnsZoneId)
                privateDnsZoneId2   = (Param PrivateDnsZoneId2)
                privateDnsZoneId3   = (Param PrivateDnsZoneId3)
                privateDnsZoneId4   = (Param PrivateDnsZoneId4)
                privateEndpointName = (Arm '[field(''name'')]')
            })
    }
}
