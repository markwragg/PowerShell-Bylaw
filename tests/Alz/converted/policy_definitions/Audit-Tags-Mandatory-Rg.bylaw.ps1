# Converted from Audit-Tags-Mandatory-Rg.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Audit-Tags-Mandatory-Rg' {

    Properties @{
        DisplayName = 'Audit for mandatory tags on resource groups'
        Description = 'Audits resource groups to ensure they have required tags based on tag array.'
        Category    = 'Tags'
        Version     = '1.1.0'
        Mode        = 'All'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter Effect @{
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Audit'
        DisplayName   = 'Effect'
        Description   = 'Enable or disable the execution of the policy'
    }
    Parameter MandatoryTags @{
        Type        = 'Array'
        Default     = @('owner', 'costcenter')
        DisplayName = 'Array of mandatory tags'
        Description = 'Array of mandatory tags that must be present on the resource group. The array should contain semicolon separated list of the tag names.'
    }

    Resource 'Microsoft.Resources/subscriptions/resourceGroups' {

        Require 'tags are as required' {
            Count -Value (Param MandatoryTags) -Name tagcount -Where {
                Field tags | Must -ContainKey (Current tagcount)
            } | Must -Be (Param MandatoryTags -Length)
        }

        Require 'resource group tags are as required' {
            Count -Value (Param MandatoryTags) -Name tagnullcount -Where {
                ResourceGroupTag (Current tagnullcount) | Must -Not -MatchCase ''
            } | Must -Be (Param MandatoryTags -Length)
        }
    }

    Effect (Param Effect)
}
