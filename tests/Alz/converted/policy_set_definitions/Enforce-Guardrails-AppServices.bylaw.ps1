# Converted from Enforce-Guardrails-AppServices.alz_policy_set_definition.json by ConvertTo-Bylaw.
Initiative 'Enforce-Guardrails-AppServices' {

    Properties @{
        DisplayName = 'Enforce recommended guardrails for App Service'
        Description = 'This policy initiative is a group of policies that ensures App Service is compliant per regulated Landing Zones.'
        Category    = 'App Service'
        Version     = '1.1.0'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter AppServiceAppHttps @{
        Type          = 'string'
        AllowedValues = @('Modify', 'Disabled')
        Default       = 'Modify'
    }
    Parameter AppServiceAppModifyPublicNetworkAccess @{
        Type          = 'string'
        AllowedValues = @('Modify', 'Disabled')
        Default       = 'Modify'
    }
    Parameter AppServiceAppSlotsRemoteDebugging @{
        Type          = 'string'
        AllowedValues = @('DeployIfNotExists', 'Disabled')
        Default       = 'DeployIfNotExists'
    }
    Parameter AppServiceAppsModifyPublicNetworkAccess @{
        Type          = 'string'
        AllowedValues = @('Modify', 'Disabled')
        Default       = 'Modify'
    }
    Parameter AppServiceAppsRemoteDebugging @{
        Type          = 'string'
        AllowedValues = @('DeployIfNotExists', 'Disabled')
        Default       = 'DeployIfNotExists'
    }
    Parameter AppServiceAppsRfc @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter AppServiceAppsVnetRouting @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter AppServiceByoc @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter AppServiceDisableLocalAuth @{
        Type          = 'string'
        AllowedValues = @('DeployIfNotExists', 'Disabled')
        Default       = 'DeployIfNotExists'
    }
    Parameter AppServiceDisableLocalAuthFtp @{
        Type          = 'string'
        AllowedValues = @('DeployIfNotExists', 'Disabled')
        Default       = 'DeployIfNotExists'
    }
    Parameter AppServiceEnvLatestVersion @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter AppServiceRfc @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter AppServiceRouting @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter AppServiceScmAuth @{
        Type          = 'string'
        AllowedValues = @('DeployIfNotExists', 'Disabled')
        Default       = 'DeployIfNotExists'
    }
    Parameter AppServiceSkuPl @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter FunctionAppDebugging @{
        Type          = 'string'
        AllowedValues = @('DeployIfNotExists', 'Disabled')
        Default       = 'DeployIfNotExists'
    }
    Parameter FunctionAppSlotsModifyHttps @{
        Type          = 'string'
        AllowedValues = @('Modify', 'Disabled')
        Default       = 'Modify'
    }
    Parameter FunctionAppSlotsModifyPublicNetworkAccess @{
        Type          = 'string'
        AllowedValues = @('Modify', 'Disabled')
        Default       = 'Modify'
    }

    PolicyDefinition @{
        Id          = '/providers/Microsoft.Management/managementGroups/contoso/providers/Microsoft.Authorization/policyDefinitions/Deny-AppService-without-BYOC'
        ReferenceId = 'Deny-AppService-Byoc'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param AppServiceByoc)
        }
    }

    PolicyDefinition @{
        Id          = 'a5e3fe8f-f6cd-4f1d-bbf6-c749754a724b'
        ReferenceId = 'Dine-AppService-Apps-Remote-Debugging'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param AppServiceAppsRemoteDebugging)
        }
    }

    PolicyDefinition @{
        Id          = 'cca5adfe-626b-4cc6-8522-f5b6ed2391bd'
        ReferenceId = 'Deny-AppService-Slots-Remote-Debugging'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param AppServiceAppSlotsRemoteDebugging)
        }
    }

    PolicyDefinition @{
        Id          = 'eb4d34ab-0929-491c-bbf3-61e13da19f9a'
        ReferenceId = 'Deny-AppService-Latest-Version'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param AppServiceEnvLatestVersion)
        }
    }

    PolicyDefinition @{
        Id          = '801543d1-1953-4a90-b8b0-8cf6d41473a5'
        ReferenceId = 'Deny-AppService-Vnet-Routing'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param AppServiceAppsVnetRouting)
        }
    }

    PolicyDefinition @{
        Id          = 'f5c0bfb3-acea-47b1-b477-b0edcdf6edc1'
        ReferenceId = 'Deny-AppService-Rfc'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param AppServiceRfc)
        }
    }

    PolicyDefinition @{
        Id          = 'a691eacb-474d-47e4-b287-b4813ca44222'
        ReferenceId = 'Deny-AppServiceApps-Rfc'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param AppServiceAppsRfc)
        }
    }

    PolicyDefinition @{
        Id          = '70adbb40-e092-42d5-a6f8-71c540a5efdb'
        ReferenceId = 'DINE-FuncApp-Debugging'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param FunctionAppDebugging)
        }
    }

    PolicyDefinition @{
        Id          = '5e97b776-f380-4722-a9a3-e7f0be029e79'
        ReferenceId = 'DINE-AppService-ScmAuth'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param AppServiceScmAuth)
        }
    }

    PolicyDefinition @{
        Id          = '5747353b-1ca9-42c1-a4dd-b874b894f3d4'
        ReferenceId = 'Deny-AppServ-Routing'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param AppServiceRouting)
        }
    }

    PolicyDefinition @{
        Id          = '572e342c-c920-4ef5-be2e-1ed3c6a51dc5'
        ReferenceId = 'Deny-AppServ-FtpAuth'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param AppServiceDisableLocalAuthFtp)
        }
    }

    PolicyDefinition @{
        Id          = '546fe8d2-368d-4029-a418-6af48a7f61e5'
        ReferenceId = 'Deny-AppServ-SkuPl'
        Version     = '4.*.*'
        Parameters  = @{
            effect = (Param AppServiceSkuPl)
        }
    }

    PolicyDefinition @{
        Id          = '2c034a29-2a5f-4857-b120-f800fe5549ae'
        ReferenceId = 'DINE-AppService-LocalAuth'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param AppServiceDisableLocalAuth)
        }
    }

    PolicyDefinition @{
        Id          = '25a5046c-c423-4805-9235-e844ae9ef49b'
        ReferenceId = 'DINE-AppService-Debugging'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param FunctionAppDebugging)
        }
    }

    PolicyDefinition @{
        Id          = '08cf2974-d178-48a0-b26d-f6b8e555748b'
        ReferenceId = 'Modify-Function-Apps-Slots-Https'
        Version     = '2.*.*'
        Parameters  = @{
            effect = (Param FunctionAppSlotsModifyHttps)
        }
    }

    PolicyDefinition @{
        Id          = '0f98368e-36bc-4716-8ac2-8f8067203b63'
        ReferenceId = 'Modify-AppService-Https'
        Version     = '2.*.*'
        Parameters  = @{
            effect = (Param AppServiceAppHttps)
        }
    }

    PolicyDefinition @{
        Id          = '242222f3-4985-4e99-b5ef-086d6a6cb01c'
        ReferenceId = 'Modify-Function-Apps-Slots-Public-Network-Access'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param FunctionAppSlotsModifyPublicNetworkAccess)
        }
    }

    PolicyDefinition @{
        Id          = '2374605e-3e0b-492b-9046-229af202562c'
        ReferenceId = 'Modify-AppService-Apps-Public-Network-Access'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param AppServiceAppsModifyPublicNetworkAccess)
        }
    }

    PolicyDefinition @{
        Id          = 'c6c3e00e-d414-4ca4-914f-406699bb8eee'
        ReferenceId = 'Modify-AppService-App-Public-Network-Access'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param AppServiceAppModifyPublicNetworkAccess)
        }
    }
}
