# Converted from Enforce-Guardrails-Kubernetes.alz_policy_set_definition.json by ConvertTo-Bylaw.
Initiative 'Enforce-Guardrails-Kubernetes' {

    Properties @{
        DisplayName = 'Enforce recommended guardrails for Kubernetes'
        Description = 'This policy initiative is a group of policies that ensures Kubernetes is compliant per regulated Landing Zones.'
        Category    = 'Kubernetes'
        Version     = '2.0.0'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter AksAllowedCapabilities @{
        Type          = 'string'
        AllowedValues = @('audit', 'Audit', 'deny', 'Deny', 'disabled', 'Disabled')
        Default       = 'Deny'
    }
    Parameter AksCni @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Disabled')
        Default       = 'Audit'
    }
    Parameter AksCommandInvoke @{
        Type          = 'string'
        AllowedValues = @('DeployIfNotExists', 'Disabled')
        Default       = 'DeployIfNotExists'
    }
    Parameter AksDefaultNamespace @{
        Type          = 'string'
        AllowedValues = @('audit', 'Audit', 'deny', 'Deny', 'disabled', 'Disabled')
        Default       = 'Deny'
    }
    Parameter AksInternalLb @{
        Type          = 'string'
        AllowedValues = @('audit', 'Audit', 'deny', 'Deny', 'disabled', 'Disabled')
        Default       = 'Deny'
    }
    Parameter AksKms @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Disabled')
        Default       = 'Audit'
    }
    Parameter AksKubenetEffect @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Audit'
    }
    Parameter AksLocalAuth @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter AksNakedPods @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter AksPolicy @{
        Type          = 'string'
        AllowedValues = @('DeployIfNotExists', 'Disabled')
        Default       = 'DeployIfNotExists'
    }
    Parameter AksPrivContainers @{
        Type          = 'string'
        AllowedValues = @('audit', 'Audit', 'deny', 'Deny', 'disabled', 'Disabled')
        Default       = 'Deny'
    }
    Parameter AksPrivEscalation @{
        Type          = 'string'
        AllowedValues = @('audit', 'Audit', 'deny', 'Deny', 'disabled', 'Disabled')
        Default       = 'Deny'
    }
    Parameter AksPrivateCluster @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter AksReadinessOrLivenessProbes @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter AksShareHostProcessAndNamespace @{
        Type          = 'string'
        AllowedValues = @('audit', 'Audit', 'deny', 'Deny', 'disabled', 'Disabled')
        Default       = 'Deny'
    }
    Parameter AksTempDisk @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter AksWindowsContainerAdministrator @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }

    PolicyDefinition @{
        Id          = '5485eac0-7e8f-4964-998b-a44f4f0c1e75'
        ReferenceId = 'Deny-Aks-Windows-Container-Administrator'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param AksWindowsContainerAdministrator)
        }
    }

    PolicyDefinition @{
        Id          = '47a1ee2f-2a2a-4576-bf2a-e0e36709c2b8'
        ReferenceId = 'Deny-Aks-Shared-Host-Process-Namespace'
        Version     = '5.*.*'
        Parameters  = @{
            effect = (Param AksShareHostProcessAndNamespace)
        }
    }

    PolicyDefinition @{
        Id          = '65280eef-c8b4-425e-9aec-af55e55bf581'
        ReferenceId = 'Deny-Aks-Naked-Pods'
        Version     = '2.*.*'
        Parameters  = @{
            effect = (Param AksNakedPods)
        }
    }

    PolicyDefinition @{
        Id          = '9f061a12-e40d-4183-a00e-171812443373'
        ReferenceId = 'Deny-Aks-Default-Namespace'
        Version     = '4.*.*'
        Parameters  = @{
            effect = (Param AksDefaultNamespace)
        }
    }

    PolicyDefinition @{
        Id          = '3fc4dc25-5baf-40d8-9b05-7fe74c1bc64e'
        ReferenceId = 'Deny-Aks-Internal-Lb'
        Version     = '8.*.*'
        Parameters  = @{
            effect = (Param AksInternalLb)
        }
    }

    PolicyDefinition @{
        Id          = '41425d9f-d1a5-499a-9932-f8ed8453932c'
        ReferenceId = 'Deny-Aks-Temp-Disk-Encryption'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param AksTempDisk)
        }
    }

    PolicyDefinition @{
        Id          = 'c26596ff-4d70-4e6a-9a30-c2506bd2f80c'
        ReferenceId = 'Deny-Aks-Allowed-Capabilities'
        Version     = '6.*.*'
        Parameters  = @{
            effect = (Param AksAllowedCapabilities)
        }
    }

    PolicyDefinition @{
        Id          = '1c6e92c9-99f0-4e55-9cf2-0c234dc48f99'
        ReferenceId = 'Deny-Aks-Priv-Escalation'
        Version     = '7.*.*'
        Parameters  = @{
            effect = (Param AksPrivEscalation)
        }
    }

    PolicyDefinition @{
        Id          = '95edb821-ddaf-4404-9732-666045e056b4'
        ReferenceId = 'Deny-Aks-Priv-Containers'
        Version     = '9.*.*'
        Parameters  = @{
            effect = (Param AksPrivContainers)
        }
    }

    PolicyDefinition @{
        Id          = 'b1a9997f-2883-4f12-bdff-2280f99b5915'
        ReferenceId = 'Deny-Aks-ReadinessOrLiveness-Probes'
        Version     = '3.*.*'
        Parameters  = @{
            effect = (Param AksReadinessOrLivenessProbes)
        }
    }

    PolicyDefinition @{
        Id          = '1b708b0a-3380-40e9-8b79-821f9fa224cc'
        ReferenceId = 'Dine-Aks-Command-Invoke'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param AksCommandInvoke)
        }
    }

    PolicyDefinition @{
        Id          = 'a8eff44f-8c92-45c3-a3fb-9880802d67a7'
        ReferenceId = 'Dine-Aks-Policy'
        Version     = '4.*.*'
        Parameters  = @{
            effect = (Param AksPolicy)
        }
    }

    PolicyDefinition @{
        Id          = '040732e8-d947-40b8-95d6-854c95024bf8'
        ReferenceId = 'Deny-Aks-Private-Cluster'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param AksPrivateCluster)
        }
    }

    PolicyDefinition @{
        Id          = '993c2fcd-2b29-49d2-9eb0-df2c3a730c32'
        ReferenceId = 'Deny-Aks-Local-Auth'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param AksLocalAuth)
        }
    }

    PolicyDefinition -Id 'dbbdc317-9734-4dd8-9074-993b29c69008' -ReferenceId 'Deny-Aks-Kms' -Version '1.*.*' -Parameters @{
        effect = (Param AksKms)
    }

    PolicyDefinition -Id '46238e2f-3f6f-4589-9f3f-77bed4116e67' -ReferenceId 'Deny-Aks-Cni' -Version '1.*.*' -Parameters @{
        effect = (Param AksCni)
    }

    PolicyDefinition @{
        Id          = '/providers/Microsoft.Management/managementGroups/contoso/providers/Microsoft.Authorization/policyDefinitions/Audit-AKS-kubenet'
        ReferenceId = 'Audit-AKS-Kubenet'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param AksKubenetEffect)
        }
    }
}
