# Converted from Enforce-Guardrails-ContainerInstance.alz_policy_set_definition.json by ConvertTo-Bylaw.
Initiative 'Enforce-Guardrails-ContainerInstance' {

    Properties @{
        DisplayName = 'Enforce recommended guardrails for Container Instance'
        Description = 'This policy initiative is a group of policies that ensures Container Apps is compliant per regulated Landing Zones.'
        Category    = 'Container Instances'
        Version     = '1.1.0'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter ContainerInstanceVnet @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }

    PolicyDefinition @{
        Id          = '8af8f826-edcb-4178-b35f-851ea6fea615'
        ReferenceId = 'Deny-ContainerInstance-Vnet'
        Version     = '2.*.*'
        Parameters  = @{
            effect = (Param ContainerInstanceVnet)
        }
    }
}
