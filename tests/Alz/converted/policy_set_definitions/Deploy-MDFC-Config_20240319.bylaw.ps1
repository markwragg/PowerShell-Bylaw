# Converted from Deploy-MDFC-Config_20240319.alz_policy_set_definition.json by ConvertTo-Bylaw.
Initiative 'Deploy-MDFC-Config_20240319' {

    Properties @{
        DisplayName = 'Deploy Microsoft Defender for Cloud configuration'
        Description = 'Deploy Microsoft Defender for Cloud configuration'
        Category    = 'Security Center'
        Version     = '2.4.3'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud'); replacesPolicy = 'Deploy-MDFC-Config'; source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter AscExportResourceGroupLocation @{
        Type        = 'String'
        DisplayName = 'Resource Group location for the export to Log Analytics workspace configuration'
        Description = 'The location where the resource group and the export to Log Analytics workspace configuration are created.'
    }
    Parameter AscExportResourceGroupName @{
        Type        = 'String'
        DisplayName = 'Resource Group name for the export to Log Analytics workspace configuration'
        Description = 'The resource group name where the export to Log Analytics workspace configuration is created. If you enter a name for a resource group that doesn''t exist, it''ll be created in the subscription. Note that each resource group can only have one export to Log Analytics workspace configured.'
    }
    Parameter AscForAIIsAIPromptEvidenceEnabled @{
        AllowedValues = @('true', 'false')
        Default       = 'true'
        DisplayName   = 'AI Prompt Evidence Enabled'
        Description   = 'Enable or disable the AI Prompt Evidence add-on feature'
    }
    Parameter AscForArmSubPlan @{
        AllowedValues = @('PerSubscription', 'PerApiCall')
        Default       = 'PerSubscription'
        DisplayName   = 'Defender for Resource Manager plans'
        Description   = 'Select a Defender for Resource Manager plan'
    }
    Parameter AscForCspmIsAgentlessDiscoveryForKubernetesEnabled @{
        AllowedValues = @('true', 'false')
        Default       = 'true'
        DisplayName   = 'Agentless Discovery for Kubernetes Enabled'
        Description   = 'Enable or disable the Agentless Discovery for Kubernetes add-on feature'
    }
    Parameter AscForCspmIsAgentlessVmScanningEnabled @{
        AllowedValues = @('true', 'false')
        Default       = 'true'
        DisplayName   = 'Agentless VM Scanning Enabled'
        Description   = 'Enable or disable the Agentless VM Scanning add-on feature'
    }
    Parameter AscForCspmIsContainerRegistriesVulnerabilityAssessmentsEnabled @{
        AllowedValues = @('true', 'false')
        Default       = 'true'
        DisplayName   = 'Container Registries Vulnerability Assessments Enabled'
        Description   = 'Enable or disable the Container Registries Vulnerability Assessments add-on feature'
    }
    Parameter AscForCspmIsEntraPermissionsManagementEnabled @{
        AllowedValues = @('true', 'false')
        Default       = 'true'
        DisplayName   = 'Permissions Management Enabled'
        Description   = 'Enable or disable the Permissions Management add-on feature'
    }
    Parameter AscForCspmIsSensitiveDataDiscoveryEnabled @{
        AllowedValues = @('true', 'false')
        Default       = 'true'
        DisplayName   = 'Sensitive Data Discovery Enabled'
        Description   = 'Enable or disable the Sensitive Data Discovery add-on feature'
    }
    Parameter AscForKeyVaultSubPlan @{
        AllowedValues = @('PerTransaction', 'PerKeyVault')
        Default       = 'PerKeyVault'
        DisplayName   = 'Key Vaults bundle''s sub plan'
        Description   = 'Select a Defender for Key Vault plan'
    }
    Parameter AscForServersIsAgentlessVmScanningEnabled @{
        AllowedValues = @('true', 'false')
        Default       = 'true'
        DisplayName   = 'Agentless VM Scanning Enabled'
        Description   = 'Enable or disable the Agentless VM Scanning add-on feature'
    }
    Parameter AscForServersIsMdeDesignatedSubscriptionEnabled @{
        AllowedValues = @('true', 'false')
        Default       = 'false'
        DisplayName   = 'MDE Designated Subscription Enabled'
        Description   = 'Enable or disable the MDE Designated Subscription add-on feature'
    }
    Parameter AscForServersSubPlan @{
        AllowedValues = @('P1', 'P2')
        Default       = 'P2'
        DisplayName   = 'Defender for Servers plans'
        Description   = 'Select a Defender for Servers plan'
    }
    Parameter AscForStorageCapGBPerMonthPerStorageAccount @{
        Type        = 'Integer'
        Default     = 5000
        DisplayName = 'Cap GB Per Month Per Storage Account'
        Description = 'Limit the GB scanned per month for each storage account within the subscription. Value must be an integer, 10GB or higher. Set to -1 for unlimited scanning'
    }
    Parameter AscForStorageIsOnUploadMalwareScanningEnabled @{
        AllowedValues = @('true', 'false')
        Default       = 'true'
        DisplayName   = 'Malware Scanning Enabled'
        Description   = 'Enable or disable the Malware Scanning add-on feature'
    }
    Parameter AscForStorageIsSensitiveDataDiscoveryEnabled @{
        AllowedValues = @('true', 'false')
        Default       = 'true'
        DisplayName   = 'Sensitive Data Threat Detection Enabled'
        Description   = 'Enable or disable the Sensitive Data Threat Detection add-on feature'
    }
    Parameter AttackPathSeverity @{
        Type          = 'string'
        AllowedValues = @('Critical', 'High', 'Medium', 'Low')
        Default       = 'Critical'
        DisplayName   = 'Attack path minimal severity'
        Description   = 'Defines the minimal attack path severity which will be sent as email notifications'
    }
    Parameter CreateResourceGroup @{
        Type          = 'Boolean'
        AllowedValues = @($true, $false)
        Default       = $true
        DisplayName   = 'Create resource group'
        Description   = 'If a resource group does not exists in the scope, a new resource group will be created. If the resource group exists and this flag is set to ''true'' the policy will re-deploy the resource group. Please note this will reset any Azure Tag on the resource group.'
    }
    Parameter EmailSecurityContact @{
        Type        = 'string'
        DisplayName = 'Security contacts email address'
        Description = 'Provide email address for Microsoft Defender for Cloud contact details'
    }
    Parameter EnableAscForAI @{
        AllowedValues = @('DeployIfNotExists', 'Disabled')
        Default       = 'DeployIfNotExists'
        DisplayName   = 'Effect'
        Description   = 'Enable or disable the execution of the policy'
    }
    Parameter EnableAscForAppServices @{
        AllowedValues = @('DeployIfNotExists', 'Disabled')
        Default       = 'DeployIfNotExists'
        DisplayName   = 'Effect'
        Description   = 'Enable or disable the execution of the policy'
    }
    Parameter EnableAscForArm @{
        AllowedValues = @('DeployIfNotExists', 'Disabled')
        Default       = 'DeployIfNotExists'
        DisplayName   = 'Effect'
        Description   = 'Enable or disable the execution of the policy'
    }
    Parameter EnableAscForContainers @{
        AllowedValues = @('DeployIfNotExists', 'Disabled')
        Default       = 'DeployIfNotExists'
        DisplayName   = 'Effect'
        Description   = 'Enable or disable the execution of the policy'
    }
    Parameter EnableAscForCosmosDbs @{
        AllowedValues = @('DeployIfNotExists', 'Disabled')
        Default       = 'DeployIfNotExists'
        DisplayName   = 'Effect'
        Description   = 'Enable or disable the execution of the policy'
    }
    Parameter EnableAscForCspm @{
        AllowedValues = @('DeployIfNotExists', 'Disabled')
        Default       = 'DeployIfNotExists'
        DisplayName   = 'Effect'
        Description   = 'Enable or disable the execution of the policy'
    }
    Parameter EnableAscForKeyVault @{
        AllowedValues = @('DeployIfNotExists', 'Disabled')
        Default       = 'DeployIfNotExists'
        DisplayName   = 'Effect'
        Description   = 'Enable or disable the execution of the policy'
    }
    Parameter EnableAscForOssDb @{
        AllowedValues = @('DeployIfNotExists', 'Disabled')
        Default       = 'DeployIfNotExists'
        DisplayName   = 'Effect'
        Description   = 'Enable or disable the execution of the policy'
    }
    Parameter EnableAscForServers @{
        AllowedValues = @('DeployIfNotExists', 'Disabled')
        Default       = 'DeployIfNotExists'
        DisplayName   = 'Effect'
        Description   = 'Enable or disable the execution of the policy'
    }
    Parameter EnableAscForServersVulnerabilityAssessments @{
        AllowedValues = @('DeployIfNotExists', 'Disabled')
        Default       = 'DeployIfNotExists'
        DisplayName   = 'Effect'
        Description   = 'Enable or disable the execution of the policy'
    }
    Parameter EnableAscForSql @{
        AllowedValues = @('DeployIfNotExists', 'Disabled')
        Default       = 'DeployIfNotExists'
        DisplayName   = 'Effect'
        Description   = 'Enable or disable the execution of the policy'
    }
    Parameter EnableAscForSqlOnVm @{
        AllowedValues = @('DeployIfNotExists', 'Disabled')
        Default       = 'DeployIfNotExists'
        DisplayName   = 'Effect'
        Description   = 'Enable or disable the execution of the policy'
    }
    Parameter EnableAscForStorage @{
        AllowedValues = @('DeployIfNotExists', 'Disabled')
        Default       = 'DeployIfNotExists'
        DisplayName   = 'Effect'
        Description   = 'Enable or disable the execution of the policy'
    }
    Parameter EnableTvmCheck @{
        AllowedValues = @('DeployIfNotExists', 'Disabled')
        Default       = 'DeployIfNotExists'
        DisplayName   = 'Effect'
        Description   = 'Enable or disable the execution of the policy'
    }
    Parameter LogAnalytics @{
        Type        = 'String'
        DisplayName = 'Primary Log Analytics workspace'
        Description = 'Select Log Analytics workspace from dropdown list. If this workspace is outside of the scope of the assignment you must manually grant ''Log Analytics Contributor'' permissions (or similar) to the policy assignment''s principal ID.'
        Metadata    = [ordered]@{ strongType = 'omsWorkspace' }
    }
    Parameter MinimalSeverity @{
        Type          = 'string'
        AllowedValues = @('High', 'Medium', 'Low')
        Default       = 'High'
        DisplayName   = 'Minimal severity'
        Description   = 'Defines the minimal alert severity which will be sent as email notifications'
    }
    Parameter VulnerabilityAssessmentProvider @{
        AllowedValues = @('default', 'mdeTvm')
        Default       = 'mdeTvm'
        DisplayName   = 'Vulnerability assessment provider type'
        Description   = 'Select the vulnerability assessment solution to provision to machines.'
    }

    PolicyDefinition @{
        Id          = '44433aa3-7ec2-4002-93ea-65c65ff0310a'
        ReferenceId = 'defenderForOssDb'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param EnableAscForOssDb)
        }
    }

    PolicyDefinition @{
        Id          = '5eb6d64a-4086-4d7a-92da-ec51aed0332d'
        ReferenceId = 'defenderForVM'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            effect                             = (Param EnableAscForServers)
            isAgentlessVmScanningEnabled       = (Param AscForServersIsAgentlessVmScanningEnabled)
            isMdeDesignatedSubscriptionEnabled = (Param AscForServersIsMdeDesignatedSubscriptionEnabled)
            subPlan                            = (Param AscForServersSubPlan)
        }
    }

    PolicyDefinition @{
        Id          = '13ce0167-8ca6-4048-8e6b-f996402e3c1b'
        ReferenceId = 'defenderForVMVulnerabilityAssessment'
        Version     = '4.*.*'
        Parameters  = [ordered]@{
            effect = (Param EnableAscForServersVulnerabilityAssessments)
            vaType = (Param VulnerabilityAssessmentProvider)
        }
    }

    PolicyDefinition @{
        Id          = '50ea7265-7d8c-429e-9a7d-ca1f410191c3'
        ReferenceId = 'defenderForSqlServerVirtualMachines'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param EnableAscForSqlOnVm)
        }
    }

    PolicyDefinition @{
        Id          = 'b40e7bcd-a1e5-47fe-b9cf-2f534d0bfb7d'
        ReferenceId = 'defenderForAppServices'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param EnableAscForAppServices)
        }
    }

    PolicyDefinition @{
        Id          = 'cfdc5972-75b3-4418-8ae1-7f5c36839390'
        ReferenceId = 'defenderForStorageAccountsV2'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            capGBPerMonthPerStorageAccount   = (Param AscForStorageCapGBPerMonthPerStorageAccount)
            effect                           = (Param EnableAscForStorage)
            isOnUploadMalwareScanningEnabled = (Param AscForStorageIsOnUploadMalwareScanningEnabled)
            isSensitiveDataDiscoveryEnabled  = (Param AscForStorageIsSensitiveDataDiscoveryEnabled)
        }
    }

    PolicyDefinition @{
        Id          = 'c9ddb292-b203-4738-aead-18e2716e858f'
        ReferenceId = 'defenderforContainers'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param EnableAscForContainers)
        }
    }

    PolicyDefinition @{
        Id          = '64def556-fbad-4622-930e-72d1d5589bf5'
        ReferenceId = 'defenderforKubernetes'
        Version     = '4.*.*'
        Parameters  = [ordered]@{
            effect                          = (Param EnableAscForContainers)
            logAnalyticsWorkspaceResourceId = (Param LogAnalytics)
        }
    }

    PolicyDefinition @{
        Id          = 'a8eff44f-8c92-45c3-a3fb-9880802d67a7'
        ReferenceId = 'azurePolicyForKubernetes'
        Version     = '4.*.*'
        Parameters  = @{
            effect = (Param EnableAscForContainers)
        }
    }

    PolicyDefinition @{
        Id          = '1f725891-01c0-420a-9059-4fa46cb770b7'
        ReferenceId = 'defenderForKeyVaults'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            effect  = (Param EnableAscForKeyVault)
            subPlan = (Param AscForKeyVaultSubPlan)
        }
    }

    PolicyDefinition @{
        Id          = 'b7021b2b-08fd-4dc0-9de7-3c6ece09faf9'
        ReferenceId = 'defenderForArm'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            effect  = (Param EnableAscForArm)
            subPlan = (Param AscForArmSubPlan)
        }
    }

    PolicyDefinition @{
        Id          = 'b99b73e7-074b-4089-9395-b7236f094491'
        ReferenceId = 'defenderForSqlPaas'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param EnableAscForSql)
        }
    }

    PolicyDefinition @{
        Id          = '82bf5b87-728b-4a74-ba4d-6123845cf542'
        ReferenceId = 'defenderForCosmosDbs'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param EnableAscForCosmosDbs)
        }
    }

    PolicyDefinition @{
        Id          = '359a48a3-351a-4618-bb32-f1628645694b'
        ReferenceId = 'defenderForAI'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            effect                              = (Param EnableAscForAI)
            isAIPromptEvidenceEnabled           = (Param AscForAIIsAIPromptEvidenceEnabled)
            isAIPromptSharingWithPurviewEnabled = 'false'
        }
    }

    PolicyDefinition @{
        Id          = '72f8cee7-2937-403d-84a1-a4e3e57f3c21'
        ReferenceId = 'defenderForCspm'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            effect                                               = (Param EnableAscForCspm)
            isAgentlessDiscoveryForKubernetesEnabled             = (Param AscForCspmIsAgentlessDiscoveryForKubernetesEnabled)
            isAgentlessVmScanningEnabled                         = (Param AscForCspmIsAgentlessVmScanningEnabled)
            isContainerRegistriesVulnerabilityAssessmentsEnabled = (Param AscForCspmIsContainerRegistriesVulnerabilityAssessmentsEnabled)
            isEntraPermissionsManagementEnabled                  = (Param AscForCspmIsEntraPermissionsManagementEnabled)
            isSensitiveDataDiscoveryEnabled                      = (Param AscForCspmIsSensitiveDataDiscoveryEnabled)
        }
    }

    PolicyDefinition @{
        Id          = '/providers/Microsoft.Management/managementGroups/contoso/providers/Microsoft.Authorization/policyDefinitions/Deploy-ASC-SecurityContacts'
        ReferenceId = 'securityEmailContact'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            attackPathSeverity   = (Param AttackPathSeverity)
            emailSecurityContact = (Param EmailSecurityContact)
            minimalSeverity      = (Param MinimalSeverity)
        }
    }

    PolicyDefinition @{
        Id          = 'ffb6f416-7bd2-4488-8828-56585fef2be9'
        ReferenceId = 'ascExport'
        Version     = '4.*.*'
        Parameters  = [ordered]@{
            createResourceGroup   = (Param CreateResourceGroup)
            resourceGroupLocation = (Param AscExportResourceGroupLocation)
            resourceGroupName     = (Param AscExportResourceGroupName)
            workspaceResourceId   = (Param LogAnalytics)
        }
    }

    PolicyDefinition @{
        Id          = '766e621d-ba95-4e43-a6f2-e945db3d7888'
        ReferenceId = 'migrateToMdeTvm'
        Version     = '1.*.*-preview'
        Parameters  = @{
            effect = (Param EnableTvmCheck)
        }
    }
}
