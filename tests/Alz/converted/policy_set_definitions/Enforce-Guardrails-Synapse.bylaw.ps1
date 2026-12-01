# Converted from Enforce-Guardrails-Synapse.alz_policy_set_definition.json by ConvertTo-Bylaw.
Initiative 'Enforce-Guardrails-Synapse' {

    Properties @{
        DisplayName = 'Enforce recommended guardrails for Synapse workspaces'
        Description = 'This policy initiative is a group of policies that ensures Synapse workspaces is compliant per regulated Landing Zones.'
        Category    = 'Synapse'
        Version     = '1.2.0'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter SynapseAllowedTenantIds @{
        Type    = 'array'
        Default = @('[subscription().tenantId]')
    }
    Parameter SynapseDataTraffic @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter SynapseDefender @{
        Type          = 'string'
        AllowedValues = @('DeployIfNotExists', 'Disabled')
        Default       = 'DeployIfNotExists'
    }
    Parameter SynapseFwRules @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Disabled')
        Default       = 'Audit'
    }
    Parameter SynapseLocalAuth @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter SynapseManagedVnet @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter SynapseModifyLocalAuth @{
        Type          = 'string'
        AllowedValues = @('Modify', 'Disabled')
        Default       = 'Modify'
    }
    Parameter SynapseModifyPublicNetworkAccess @{
        Type          = 'string'
        AllowedValues = @('Modify', 'Disabled')
        Default       = 'Modify'
    }
    Parameter SynapseModifyTlsVersion @{
        Type          = 'string'
        AllowedValues = @('Modify', 'Disabled')
        Default       = 'Modify'
    }
    Parameter SynapseTenants @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }

    PolicyDefinition @{
        Id          = '951c1558-50a5-4ca3-abb6-a93e3e2367a6'
        ReferenceId = 'Dine-Synapse-Defender'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param SynapseDefender)
        }
    }

    PolicyDefinition @{
        Id          = 'c3624673-d2ff-48e0-b28c-5de1c6767c3c'
        ReferenceId = 'Modify-Synapse-Local-Auth'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param SynapseModifyLocalAuth)
        }
    }

    PolicyDefinition @{
        Id          = '56fd377d-098c-4f02-8406-81eb055902b8'
        ReferenceId = 'Deny-Synapse-Fw-Rules'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param SynapseFwRules)
        }
    }

    PolicyDefinition @{
        Id          = '3a003702-13d2-4679-941b-937e58c443f0'
        ReferenceId = 'Deny-Synapse-Tenant-Access'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            allowedTenantIds = (Param SynapseAllowedTenantIds)
            effect           = (Param SynapseTenants)
        }
    }

    PolicyDefinition @{
        Id          = '3484ce98-c0c5-4c83-994b-c5ac24785218'
        ReferenceId = 'Deny-Synapse-Data-Traffic'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param SynapseDataTraffic)
        }
    }

    PolicyDefinition @{
        Id          = '2d9dbfa3-927b-4cf0-9d0f-08747f971650'
        ReferenceId = 'Deny-Synapse-Managed-Vnet'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param SynapseManagedVnet)
        }
    }

    PolicyDefinition @{
        Id          = '2158ddbe-fefa-408e-b43f-d4faef8ff3b8'
        ReferenceId = 'Deny-Synapse-Local-Auth'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param SynapseLocalAuth)
        }
    }

    PolicyDefinition @{
        Id          = '8b5c654c-fb07-471b-aa8f-15fea733f140'
        ReferenceId = 'Modify-Synapse-Tls-Version'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param SynapseModifyTlsVersion)
        }
    }

    PolicyDefinition @{
        Id          = '5c8cad01-ef30-4891-b230-652dadb4876a'
        ReferenceId = 'Modify-Synapse-Public-Network-Access'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param SynapseModifyPublicNetworkAccess)
        }
    }
}
