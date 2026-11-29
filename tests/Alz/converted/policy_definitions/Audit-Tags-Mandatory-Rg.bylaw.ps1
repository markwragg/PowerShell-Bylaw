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

        Require 'tags is as required' {
            Condition -Violation '{ "not": { "count": { "name": "tagcount", "value": "[parameters(''mandatoryTags'')]", "where": { "containsKey": "[current(''tagcount'')]", "field": "tags" } }, "equals": "[length(parameters(''mandatoryTags''))]" } }'
        }

        Require 'Requirement 2' {
            Condition -Violation '{ "not": { "count": { "name": "tagnullcount", "value": "[parameters(''mandatoryTags'')]", "where": { "notMatch": "", "value": "[resourceGroup().tags[current(''tagnullcount'')]]" } }, "equals": "[length(parameters(''mandatoryTags''))]" } }'
        }
    }

    Effect (Param Effect)
}
