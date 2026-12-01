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

    DeployIfNotExists 'Microsoft.Security/securityContacts' -Role 'Security Admin' -ExistenceScope Subscription -Effect (Param Effect) {
        Require 'email, isEnabled, notificationsSources and 3 more are as required' {
            Field email | Must -ContainText (Param EmailSecurityContact)
            Field isEnabled | Must -Be $true
            Count 'notificationsSources[*]' -Where {
                Field sourceType | Must -Be 'Alert'
                Field Alert.minimalSeverity | Must -Be (Param MinimalSeverity)
            } | Must -BeGreaterOrEqual 1
            Count 'notificationsSources[*]' -Where {
                Field sourceType | Must -Be 'AttackPath'
                Field AttackPath.minimalRiskLevel | Must -Be (Param AttackPathSeverity)
            } | Must -BeGreaterOrEqual 1
        }
        Deployment @{
            TemplateFile = './templates/Deploy-ASC-SecurityContacts.json'
            Scope        = 'Subscription'
            Location     = 'northeurope'
            Parameters   = [ordered]@{
                attackPathSeverity   = (Param AttackPathSeverity)
                emailSecurityContact = (Param EmailSecurityContact)
                minimalSeverity      = (Param MinimalSeverity)
            }
        }
    }
}
