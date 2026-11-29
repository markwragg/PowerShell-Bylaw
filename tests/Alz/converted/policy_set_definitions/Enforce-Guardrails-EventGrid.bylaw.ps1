# Converted from Enforce-Guardrails-EventGrid.alz_policy_set_definition.json by ConvertTo-Bylaw.
Initiative 'Enforce-Guardrails-EventGrid' {

    Properties @{
        DisplayName = 'Enforce recommended guardrails for Event Grid'
        Description = 'This policy initiative is a group of policies that ensures Event Grid is compliant per regulated Landing Zones.'
        Category    = 'Event Grid'
        Version     = '1.1.0'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter EventGridDomainModifyLocalAuth @{
        Type          = 'string'
        AllowedValues = @('Modify', 'Disabled')
        Default       = 'Modify'
    }
    Parameter EventGridDomainModifyPublicNetworkAccess @{
        Type          = 'string'
        AllowedValues = @('Modify', 'Disabled')
        Default       = 'Modify'
    }
    Parameter EventGridLocalAuth @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter EventGridPartnerNamespaceLocalAuth @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter EventGridPartnerNamespaceModifyLocalAuth @{
        Type          = 'string'
        AllowedValues = @('Modify', 'Disabled')
        Default       = 'Modify'
    }
    Parameter EventGridTopicLocalAuth @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter EventGridTopicModifyLocalAuth @{
        Type          = 'string'
        AllowedValues = @('Modify', 'Disabled')
        Default       = 'Modify'
    }
    Parameter EventGridTopicModifyPublicNetworkAccess @{
        Type          = 'string'
        AllowedValues = @('Modify', 'Disabled')
        Default       = 'Modify'
    }

    $modifyEventGridPartnerNamespaceLocalAuth = @{
        Id          = '2dd0e8b9-4289-4bb0-b813-1883298e9924'
        ReferenceId = 'Modify-EventGrid-Partner-Namespace-Local-Auth'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param EventGridPartnerNamespaceModifyLocalAuth)
        }
    }
    PolicyDefinition @modifyEventGridPartnerNamespaceLocalAuth

    $modifyEventGridDomainLocalAuth = @{
        Id          = '8ac2748f-3bf1-4c02-a3b6-92ae68cf75b1'
        ReferenceId = 'Modify-EventGrid-Domain-Local-Auth'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param EventGridDomainModifyLocalAuth)
        }
    }
    PolicyDefinition @modifyEventGridDomainLocalAuth

    $denyEventGridTopicLocalAuth = @{
        Id          = 'ae9fb87f-8a17-4428-94a4-8135d431055c'
        ReferenceId = 'Deny-EventGrid-Topic-Local-Auth'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param EventGridTopicLocalAuth)
        }
    }
    PolicyDefinition @denyEventGridTopicLocalAuth

    $modifyEventGridTopicLocalAuth = @{
        Id          = '1c8144d9-746a-4501-b08c-093c8d29ad04'
        ReferenceId = 'Modify-EventGrid-Topic-Local-Auth'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param EventGridTopicModifyLocalAuth)
        }
    }
    PolicyDefinition @modifyEventGridTopicLocalAuth

    $denyEventGridPartnerNamespaceLocalAuth = @{
        Id          = '8632b003-3545-4b29-85e6-b2b96773df1e'
        ReferenceId = 'Deny-EventGrid-Partner-Namespace-Local-Auth'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param EventGridPartnerNamespaceLocalAuth)
        }
    }
    PolicyDefinition @denyEventGridPartnerNamespaceLocalAuth

    PolicyDefinition -Id '8bfadddb-ee1c-4639-8911-a38cb8e0b3bd' -ReferenceId 'Deny-EventGrid-Local-Auth' -Version '1.*.*' -Parameters @{
        effect = (Param EventGridLocalAuth)
    }

    $modifyEventGridDomainPublicNetworkAccess = @{
        Id          = '898e9824-104c-4965-8e0e-5197588fa5d4'
        ReferenceId = 'Modify-EventGrid-Domain-Public-Network-Access'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param EventGridDomainModifyPublicNetworkAccess)
        }
    }
    PolicyDefinition @modifyEventGridDomainPublicNetworkAccess

    $modifyEventGridTopicPublicNetworkAccess = @{
        Id          = '36ea4b4b-0f7f-4a54-89fa-ab18f555a172'
        ReferenceId = 'Modify-EventGrid-Topic-Public-Network-Access'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param EventGridTopicModifyPublicNetworkAccess)
        }
    }
    PolicyDefinition @modifyEventGridTopicPublicNetworkAccess
}
