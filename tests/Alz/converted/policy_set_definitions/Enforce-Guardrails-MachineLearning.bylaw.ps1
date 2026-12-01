# Converted from Enforce-Guardrails-MachineLearning.alz_policy_set_definition.json by ConvertTo-Bylaw.
Initiative 'Enforce-Guardrails-MachineLearning' {

    Properties @{
        DisplayName = 'Enforce recommended guardrails for Machine Learning'
        Description = 'This policy initiative is a group of policies that ensures Machine Learning is compliant per regulated Landing Zones.'
        Category    = 'Machine Learning'
        Version     = '1.2.0'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter MlAllowedModule @{
        Type          = 'string'
        AllowedValues = @('enforceSetting', 'disabled')
        Default       = 'enforceSetting'
    }
    Parameter MlAllowedPython @{
        Type          = 'string'
        AllowedValues = @('enforceSetting', 'disabled')
        Default       = 'enforceSetting'
    }
    Parameter MlAllowedRegistries @{
        Type          = 'string'
        AllowedValues = @('enforceSetting', 'disabled')
        Default       = 'enforceSetting'
    }
    Parameter MlAllowedRegistryDeploy @{
        Type          = 'string'
        AllowedValues = @('Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter MlIdleShutdown @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter MlLegacyMode @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter MlLocalAuth @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter MlModifyLocalAuth @{
        Type          = 'string'
        AllowedValues = @('Modify', 'Disabled')
        Default       = 'Modify'
    }
    Parameter MlModifyPublicNetworkAccess @{
        Type          = 'string'
        AllowedValues = @('Modify', 'Disabled')
        Default       = 'Modify'
    }
    Parameter MlOutdatedOS @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Disabled')
        Default       = 'Audit'
    }
    Parameter MlPrivateLink @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Disabled')
        Default       = 'Audit'
    }
    Parameter MlResourceLogs @{
        Type          = 'string'
        AllowedValues = @('AuditIfNotExists', 'Disabled')
        Default       = 'AuditIfNotExists'
    }
    Parameter MlUserAssignedIdentity @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter MlVirtualNetwork @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Disabled')
        Default       = 'Audit'
    }

    PolicyDefinition @{
        Id          = 'f110a506-2dcb-422e-bcea-d533fc8c35e2'
        ReferenceId = 'Deny-ML-Outdated-Os'
        Version     = '1.*.*'
        Parameters  = @{
            effects = (Param MlOutdatedOS)
        }
    }

    PolicyDefinition @{
        Id          = 'e96a9a5f-07ca-471b-9bc5-6a0f33cbd68f'
        ReferenceId = 'Deny-ML-Local-Auth'
        Version     = '2.*.*'
        Parameters  = @{
            effect = (Param MlLocalAuth)
        }
    }

    PolicyDefinition @{
        Id          = 'a6f9a2d0-cff7-4855-83ad-4cd750666512'
        ReferenceId = 'Modify-ML-Local-Auth'
        Version     = '2.*.*'
        Parameters  = @{
            effect = (Param MlModifyLocalAuth)
        }
    }

    PolicyDefinition @{
        Id          = '5f0c7d88-c7de-45b8-ac49-db49e72eaa78'
        ReferenceId = 'Deny-ML-User-Assigned-Identity'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param MlUserAssignedIdentity)
        }
    }

    PolicyDefinition @{
        Id          = 'a10ee784-7409-4941-b091-663697637c0f'
        ReferenceId = 'Modify-ML-Public-Network-Access'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param MlModifyPublicNetworkAccess)
        }
    }

    PolicyDefinition @{
        Id          = '679ddf89-ab8f-48a5-9029-e76054077449'
        ReferenceId = 'Deny-ML-Idle-Shutdown'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param MlIdleShutdown)
        }
    }

    PolicyDefinition @{
        Id          = '7804b5c7-01dc-4723-969b-ae300cc07ff1'
        ReferenceId = 'Audit-ML-Virtual-Network'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param MlVirtualNetwork)
        }
    }

    PolicyDefinition @{
        Id          = 'e413671a-dd10-4cc1-a943-45b598596cb7'
        ReferenceId = 'Deny-ML-Legacy-Mode'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param MlLegacyMode)
        }
    }

    PolicyDefinition @{
        Id          = '45e05259-1eb5-4f70-9574-baf73e9d219b'
        ReferenceId = 'Audit-ML-Private-Link'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param MlPrivateLink)
        }
    }

    PolicyDefinition @{
        Id          = 'afe0c3be-ba3b-4544-ba52-0c99672a8ad6'
        ReferenceId = 'Aine-ML-Resource-Logs'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param MlResourceLogs)
        }
    }

    PolicyDefinition @{
        Id          = '19539b54-c61e-4196-9a38-67598701be90'
        ReferenceId = 'Deny-ML-Allowed-Registry-Deploy'
        Version     = '1.*.*-preview'
        Parameters  = @{
            effect = (Param MlAllowedRegistryDeploy)
        }
    }

    PolicyDefinition @{
        Id          = '53c70b02-63dd-11ea-bc55-0242ac130003'
        ReferenceId = 'Deny-ML-Allowed-Module'
        Version     = '6.*.*-preview'
        Parameters  = @{
            effect = (Param MlAllowedModule)
        }
    }

    PolicyDefinition @{
        Id          = '77eeea86-7e81-4a7d-9067-de844d096752'
        ReferenceId = 'Deny-ML-Allowed-Python'
        Version     = '5.*.*-preview'
        Parameters  = @{
            effect = (Param MlAllowedPython)
        }
    }

    PolicyDefinition @{
        Id          = '5853517a-63de-11ea-bc55-0242ac130003'
        ReferenceId = 'Deny-ML-Allowed-Registries'
        Version     = '6.*.*-preview'
        Parameters  = @{
            effect = (Param MlAllowedRegistries)
        }
    }
}
