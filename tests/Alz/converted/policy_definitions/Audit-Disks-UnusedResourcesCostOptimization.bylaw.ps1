# Converted from Audit-Disks-UnusedResourcesCostOptimization.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Audit-Disks-UnusedResourcesCostOptimization' {

    Properties @{
        DisplayName = 'Unused Disks driving cost should be avoided'
        Description = 'Optimize cost by detecting unused but chargeable resources. Leverage this Policy definition as a cost control to reveal orphaned Disks that are driving cost.'
        Category    = 'Cost Optimization'
        Version     = '1.0.0'
        Mode        = 'All'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter Effect @{
        AllowedValues = @('Audit', 'Disabled')
        Default       = 'Audit'
        DisplayName   = 'Effect'
        Description   = 'Enable or disable the execution of the policy'
    }

    Resource 'Microsoft.Compute/disks' {

        When {
            Field 'Microsoft.Compute/disks/diskState' -AllowUnknownAlias | Must -Be 'Unattached'
            Field name | Must -Not -BeLike '*-ASRReplica'
            Field name | Must -Not -BeLike 'ms-asr-*'
        }

        Require 'name is like asrseeddisk-*' {
            Field name | Must -BeLike 'asrseeddisk-*'
        }
    }

    Effect (Param Effect)
}
