# Converted from Audit-Tags-Mandatory.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Audit-Tags-Mandatory' {

    Properties @{
        DisplayName = 'Audit for mandatory tags on resources'
        Description = 'Audits resources to ensure they have required tags based on tag array. Does not apply to resource groups.'
        Category    = 'Tags'
        Version     = '1.0.1'
        Mode        = 'Indexed'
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

    Resource * {

        Require 'tags is as required' {
            Condition -Violation '{ "not": { "count": { "name": "tagcount", "value": "[parameters(''mandatoryTags'')]", "where": { "containsKey": "[current(''tagcount'')]", "field": "tags" } }, "equals": "[length(parameters(''mandatoryTags''))]" } }'
        }
    }

    Effect (Param Effect)
}
