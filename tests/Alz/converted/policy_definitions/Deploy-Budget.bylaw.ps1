# Converted from Deploy-Budget.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Deploy-Budget' {

    Properties @{
        DisplayName = 'Deploy a default budget on all subscriptions under the assigned scope'
        Description = 'Deploy a default budget on all subscriptions under the assigned scope'
        Category    = 'Budget'
        Version     = '1.1.0'
        Mode        = 'All'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter Amount @{
        Default     = '1000'
        Description = 'The total amount of cost or usage to track with the budget'
    }
    Parameter BudgetName @{
        Default     = 'budget-set-by-policy'
        Description = 'The name for the budget to be created'
    }
    Parameter ContactEmails @{
        Type        = 'Array'
        Default     = @()
        Description = 'The list of email addresses, in an array, to send the budget notification to when the threshold is exceeded.'
    }
    Parameter ContactGroups @{
        Type        = 'Array'
        Default     = @()
        Description = 'The list of action groups, in an array, to send the budget notification to when the threshold is exceeded. It accepts array of strings.'
    }
    Parameter ContactRoles @{
        Type        = 'Array'
        Default     = @('Owner', 'Contributor')
        Description = 'The list of contact RBAC roles, in an array, to send the budget notification to when the threshold is exceeded.'
    }
    Parameter Effect @{
        AllowedValues = @('DeployIfNotExists', 'AuditIfNotExists', 'Disabled')
        Default       = 'DeployIfNotExists'
        Description   = 'Enable or disable the execution of the policy'
    }
    Parameter FirstThreshold @{
        Default     = '90'
        Description = 'Threshold value associated with a notification. Notification is sent when the cost exceeded the threshold. It is always percent and has to be between 0 and 1000.'
    }
    Parameter SecondThreshold @{
        Default     = '100'
        Description = 'Threshold value associated with a notification. Notification is sent when the cost exceeded the threshold. It is always percent and has to be between 0 and 1000.'
    }
    Parameter TimeGrain @{
        AllowedValues = @('Monthly', 'Quarterly', 'Annually', 'BillingMonth', 'BillingQuarter', 'BillingAnnual')
        Default       = 'Monthly'
        Description   = 'The time covered by a budget. Tracking of the amount will be reset based on the time grain.'
    }

    Resource 'Microsoft.Resources/subscriptions'

    DeployIfNotExists 'Microsoft.Consumption/budgets' -Role 'Contributor' -ExistenceScope Subscription -Effect (Param Effect) {
        Require 'amount is the Amount parameter, timeGrain is the TimeGrain parameter and category is Cost' {
            Field amount | Must -Be (Param Amount)
            Field timeGrain | Must -Be (Param TimeGrain)
            Field category | Must -Be 'Cost'
        }
        Deployment @{
            TemplateFile = './templates/Deploy-Budget.json'
            Scope        = 'Subscription'
            Location     = 'northeurope'
            Parameters   = [ordered]@{
                amount          = (Param Amount)
                budgetName      = (Param BudgetName)
                contactEmails   = (Param ContactEmails)
                contactGroups   = (Param ContactGroups)
                contactRoles    = (Param ContactRoles)
                firstThreshold  = (Param FirstThreshold)
                secondThreshold = (Param SecondThreshold)
                timeGrain       = (Param TimeGrain)
            }
        }
    }
}
