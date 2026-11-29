# Converted from Audit-UnusedResourcesCostOptimization.alz_policy_set_definition.json by ConvertTo-Bylaw.
Initiative 'Audit-UnusedResourcesCostOptimization' {

    Properties @{
        DisplayName = 'Unused resources driving cost should be avoided'
        Description = 'Optimize cost by detecting unused but chargeable resources. Leverage this Azure Policy Initiative as a cost control tool to reveal orphaned resources that are contributing cost.'
        Category    = 'Cost Optimization'
        Version     = '2.1.0'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter EffectDisks @{
        AllowedValues = @('Audit', 'Disabled')
        Default       = 'Audit'
        DisplayName   = 'Disks Effect'
        Description   = 'Enable or disable the execution of the policy for Microsoft.Compute/disks'
    }
    Parameter EffectPublicIpAddresses @{
        AllowedValues = @('Audit', 'Disabled')
        Default       = 'Audit'
        DisplayName   = 'PublicIpAddresses Effect'
        Description   = 'Enable or disable the execution of the policy for Microsoft.Network/publicIpAddresses'
    }
    Parameter EffectServerFarms @{
        AllowedValues = @('Audit', 'Disabled')
        Default       = 'Audit'
        DisplayName   = 'ServerFarms Effect'
        Description   = 'Enable or disable the execution of the policy for Microsoft.Web/serverfarms'
    }

    $auditDisksUnusedResourcesCostOptimization = @{
        Id          = '/providers/Microsoft.Management/managementGroups/contoso/providers/Microsoft.Authorization/policyDefinitions/Audit-Disks-UnusedResourcesCostOptimization'
        ReferenceId = 'AuditDisksUnusedResourcesCostOptimization'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param EffectDisks)
        }
    }
    PolicyDefinition @auditDisksUnusedResourcesCostOptimization

    $auditPublicIpAddressesUnusedResourcesCostOptimization = @{
        Id          = '/providers/Microsoft.Management/managementGroups/contoso/providers/Microsoft.Authorization/policyDefinitions/Audit-PublicIpAddresses-UnusedResourcesCostOptimization'
        ReferenceId = 'AuditPublicIpAddressesUnusedResourcesCostOptimization'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param EffectPublicIpAddresses)
        }
    }
    PolicyDefinition @auditPublicIpAddressesUnusedResourcesCostOptimization

    $auditServerFarmsUnusedResourcesCostOptimization = @{
        Id          = '/providers/Microsoft.Management/managementGroups/contoso/providers/Microsoft.Authorization/policyDefinitions/Audit-ServerFarms-UnusedResourcesCostOptimization'
        ReferenceId = 'AuditServerFarmsUnusedResourcesCostOptimization'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param EffectServerFarms)
        }
    }
    PolicyDefinition @auditServerFarmsUnusedResourcesCostOptimization

    $auditAzureHybridBenefitUnusedResourcesCostOptimization = @{
        Id          = '/providers/Microsoft.Management/managementGroups/contoso/providers/Microsoft.Authorization/policyDefinitions/Audit-AzureHybridBenefit'
        ReferenceId = 'AuditAzureHybridBenefitUnusedResourcesCostOptimization'
        Version     = '1.*.*'
        Parameters  = @{
            effect = 'Audit'
        }
    }
    PolicyDefinition @auditAzureHybridBenefitUnusedResourcesCostOptimization
}
