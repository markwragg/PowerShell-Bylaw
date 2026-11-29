# Converted from Enforce-Guardrails-ContainerApps.alz_policy_set_definition.json by ConvertTo-Bylaw.
Initiative 'Enforce-Guardrails-ContainerApps' {

    Properties @{
        DisplayName = 'Enforce recommended guardrails for Container Apps'
        Description = 'This policy initiative is a group of policies that ensures Container Apps is compliant per regulated Landing Zones.'
        Category    = 'Container Apps'
        Version     = '1.1.0'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter ContainerAppsManagedIdentity @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter ContainerAppsVnetInjection @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }

    $denyContainerAppVnetInjection = @{
        Id          = '8b346db6-85af-419b-8557-92cee2c0f9bb'
        ReferenceId = 'Deny-ContainerApp-Vnet-Injection'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param ContainerAppsVnetInjection)
        }
    }
    PolicyDefinition @denyContainerAppVnetInjection

    $denyContainerAppsManagedIdentity = @{
        Id          = 'b874ab2d-72dd-47f1-8cb5-4a306478a4e7'
        ReferenceId = 'Deny-ContainerApps-Managed-Identity'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param ContainerAppsManagedIdentity)
        }
    }
    PolicyDefinition @denyContainerAppsManagedIdentity
}
