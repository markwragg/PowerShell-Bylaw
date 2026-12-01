# Converted from Enforce-ALZ-Decomm.alz_policy_set_definition.json by ConvertTo-Bylaw.
Initiative 'Enforce-ALZ-Decomm' {

    Properties @{
        DisplayName = 'Enforce policies in the Decommissioned Landing Zone'
        Description = 'Enforce policies in the Decommissioned Landing Zone.'
        Category    = 'Decommissioned'
        Version     = '1.1.0'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter ListOfResourceTypesAllowed @{
        Type        = 'Array'
        Default     = @()
        DisplayName = 'Allowed resource types in the Decommissioned landing zone'
        Description = 'Allowed resource types in the Decommissioned landing zone, default is none.'
        Metadata    = [ordered]@{ strongType = 'resourceTypes' }
    }

    PolicyDefinition @{
        Id          = 'a08ec900-254a-4555-9bf5-e42af04b5c5c'
        ReferenceId = 'DecomDenyResources'
        Version     = '1.*.*'
        Parameters  = @{
            listOfResourceTypesAllowed = (Param ListOfResourceTypesAllowed)
        }
    }

    PolicyDefinition @{
        Id          = '/providers/Microsoft.Management/managementGroups/contoso/providers/Microsoft.Authorization/policyDefinitions/Deploy-Vm-autoShutdown'
        ReferenceId = 'DecomShutdownMachines'
        Version     = '1.*.*'
    }
}
