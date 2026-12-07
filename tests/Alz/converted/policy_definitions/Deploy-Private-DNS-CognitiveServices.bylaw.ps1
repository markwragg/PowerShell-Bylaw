# Converted from Deploy-Private-DNS-CognitiveServices.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Deploy-Private-DNS-CognitiveServices' {

    Properties @{
        DisplayName = 'Configure Cognitive Services, Azure OpenAI and Azure AI Foundry accounts to use private DNS zones'
        Description = 'Use private DNS zones to override the DNS resolution for private endpoints to Cognitive Services accounts, including kinds ''OpenAI'' and ''AIServices''. Links every provided zone: privatelink.cognitiveservices.azure.com, privatelink.openai.azure.com and privatelink.services.ai.azure.com. Interim replacement for built-in c4bc6f10-cb41-49eb-b000-d5ab82e2a091 until it supports multiple zones. Learn more at: https://aka.ms/pepdnszones.'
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
    Parameter PrivateDnsZoneId @{
        Type        = 'String'
        DisplayName = 'Private DNS Zone ID for Cognitive Services account'
        Description = 'The resource ID of the ''privatelink.cognitiveservices.azure.com'' private DNS zone.'
        Metadata    = [ordered]@{ assignPermissions = $true; strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter PrivateDnsZoneIdAIServices @{
        Default     = ''
        DisplayName = 'Private DNS Zone ID for Azure AI Foundry (AI Services)'
        Description = 'The resource ID of the ''privatelink.services.ai.azure.com'' private DNS zone. Leave empty to skip this zone.'
        Metadata    = [ordered]@{ assignPermissions = $true; strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter PrivateDnsZoneIdOpenAI @{
        Default     = ''
        DisplayName = 'Private DNS Zone ID for Azure OpenAI'
        Description = 'The resource ID of the ''privatelink.openai.azure.com'' private DNS zone. Leave empty to skip this zone.'
        Metadata    = [ordered]@{ assignPermissions = $true; strongType = 'Microsoft.Network/privateDnsZones' }
    }

    Resource 'Microsoft.Network/privateEndpoints' {

        When {
            AnyOf {
                Count 'privateLinkServiceConnections[*]' -Where {
                    Field privateLinkServiceId | Must -ContainText 'Microsoft.CognitiveServices/accounts'
                    Field groupIds | Must -Exist
                    Count 'groupIds[*]' -Where {
                        Element | Must -Not -Be 'account'
                    } | Must -Be 0
                } | Must -BeGreaterOrEqual 1
                Count 'manualPrivateLinkServiceConnections[*]' -Where {
                    Field privateLinkServiceId | Must -ContainText 'Microsoft.CognitiveServices/accounts'
                    Field groupIds | Must -Exist
                    Count 'groupIds[*]' -Where {
                        Element | Must -Not -Be 'account'
                    } | Must -Be 0
                } | Must -BeGreaterOrEqual 1
            }
        }
    }

    DeployIfNotExists 'Microsoft.Network/privateEndpoints/privateDnsZoneGroups' -Role 'Network Contributor' -Effect (Param Effect) {
        Require 'name, privateDnsZoneConfigs and privateDnsZoneId are as required' {
            AnyOf {
                Field name | Must -Not -Be 'deployedByPolicy'
                AllOf {
                    Count 'privateDnsZoneConfigs[*]' -Where {
                        Field privateDnsZoneId | Must -Be (Param PrivateDnsZoneId)
                    } | Must -BeGreaterOrEqual 1
                    AnyOf {
                        Param PrivateDnsZoneIdOpenAI | Must -Be ''
                        Count 'privateDnsZoneConfigs[*]' -Where {
                            Field privateDnsZoneId | Must -Be (Param PrivateDnsZoneIdOpenAI)
                        } | Must -BeGreaterOrEqual 1
                    }
                    AnyOf {
                        Param PrivateDnsZoneIdAIServices | Must -Be ''
                        Count 'privateDnsZoneConfigs[*]' -Where {
                            Field privateDnsZoneId | Must -Be (Param PrivateDnsZoneIdAIServices)
                        } | Must -BeGreaterOrEqual 1
                    }
                }
            }
        }
        Deployment -TemplateFile './templates/Deploy-Private-DNS-CognitiveServices.json' -Parameters ([ordered]@{
                location                   = (Arm '[field(''location'')]')
                privateDnsZoneId           = (Param PrivateDnsZoneId)
                privateDnsZoneIdAIServices = (Param PrivateDnsZoneIdAIServices)
                privateDnsZoneIdOpenAI     = (Param PrivateDnsZoneIdOpenAI)
                privateEndpointName        = (Arm '[field(''name'')]')
            })
    }
}
