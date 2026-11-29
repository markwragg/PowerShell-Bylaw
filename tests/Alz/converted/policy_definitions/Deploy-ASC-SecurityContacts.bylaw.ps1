# Converted from Deploy-ASC-SecurityContacts.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Deploy-ASC-SecurityContacts' {

    Properties @{
        DisplayName = 'Deploy Microsoft Defender for Cloud Security Contacts'
        Description = 'Deploy Microsoft Defender for Cloud Security Contacts'
        Category    = 'Security Center'
        Version     = '3.0.0'
        Mode        = 'All'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter AttackPathSeverity @{
        AllowedValues = @('Critical', 'High', 'Medium', 'Low')
        Default       = 'Critical'
        DisplayName   = 'Attack path severity'
        Description   = 'Defines the minimal attack path risk level which will be sent as email notifications'
    }
    Parameter Effect @{
        AllowedValues = @('DeployIfNotExists', 'Disabled')
        Default       = 'DeployIfNotExists'
        DisplayName   = 'Effect'
        Description   = 'Enable or disable the execution of the policy'
    }
    Parameter EmailSecurityContact @{
        Type        = 'String'
        DisplayName = 'Security contacts email address'
        Description = 'Provide email addresses (semi-colon separated) for Defender for Cloud contact details'
    }
    Parameter MinimalSeverity @{
        AllowedValues = @('High', 'Medium', 'Low')
        Default       = 'High'
        DisplayName   = 'Minimal severity'
        Description   = 'Defines the minimal alert severity which will be sent as email notifications'
    }

    Resource 'Microsoft.Resources/subscriptions'

    DeployIfNotExists 'Microsoft.Security/securityContacts' -Role 'fb1c8493-542b-48eb-b624-b4c8fea62acd' -ExistenceScope Subscription -Effect (Param Effect) {
        Require 'Requirement 1' {
            Field 'Microsoft.Security/securityContacts/email' -AllowUnknownAlias | Must -ContainText (Param EmailSecurityContact)
            Field 'Microsoft.Security/securityContacts/isEnabled' -AllowUnknownAlias | Must -Be $true
            Condition -Compliant '{ "count": { "field": "Microsoft.Security/securityContacts/notificationsSources[*]", "where": { "allOf": [ { "equals": "Alert", "field": "Microsoft.Security/securityContacts/notificationsSources[*].sourceType" }, { "equals": "[parameters(''minimalSeverity'')]", "field": "Microsoft.Security/securityContacts/notificationsSources[*].Alert.minimalSeverity" } ] } }, "greaterOrEquals": 1 }'
            Condition -Compliant '{ "count": { "field": "Microsoft.Security/securityContacts/notificationsSources[*]", "where": { "allOf": [ { "equals": "AttackPath", "field": "Microsoft.Security/securityContacts/notificationsSources[*].sourceType" }, { "equals": "[parameters(''attackPathSeverity'')]", "field": "Microsoft.Security/securityContacts/notificationsSources[*].AttackPath.minimalRiskLevel" } ] } }, "greaterOrEquals": 1 }'
        }
        Deployment -TemplateFile './templates/Deploy-ASC-SecurityContacts.json' -Scope Subscription -Location 'northeurope' -Parameters ([ordered]@{
                attackPathSeverity   = (Param AttackPathSeverity)
                emailSecurityContact = (Param EmailSecurityContact)
                minimalSeverity      = (Param MinimalSeverity)
            })
    }
}
