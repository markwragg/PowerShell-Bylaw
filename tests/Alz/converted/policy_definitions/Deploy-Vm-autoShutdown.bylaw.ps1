# Converted from Deploy-Vm-autoShutdown.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Deploy-Vm-autoShutdown' {

    Properties @{
        DisplayName = 'Deploy Virtual Machine Auto Shutdown Schedule'
        Description = 'Deploys an auto shutdown schedule to a virtual machine'
        Category    = 'Compute'
        Version     = '1.0.0'
        Mode        = 'Indexed'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter EnableNotification @{
        Type          = 'string'
        AllowedValues = @('Disabled', 'Enabled')
        Default       = 'Disabled'
        DisplayName   = 'Send Notification before auto-shutdown'
        Description   = 'If notifications are enabled for this schedule (i.e. Enabled, Disabled).'
        JsonName      = 'EnableNotification'
    }
    Parameter NotificationEmailRecipient @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'Email Address'
        Description = 'Email address to be used for notification'
        JsonName    = 'NotificationEmailRecipient'
    }
    Parameter NotificationWebhookUrl @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'Webhook URL'
        Description = 'A notification will be posted to the specified webhook endpoint when the auto-shutdown is about to happen.'
        JsonName    = 'NotificationWebhookUrl'
    }
    Parameter Time @{
        Default     = '0000'
        DisplayName = 'Scheduled Shutdown Time'
        Description = 'Daily Scheduled shutdown time. i.e. 2300 = 11:00 PM'
    }
    Parameter TimeZoneId @{
        Type        = 'string'
        Default     = 'UTC'
        DisplayName = 'Time zone'
        Description = 'The time zone ID (e.g. Pacific Standard time).'
    }

    Resource 'Microsoft.Compute/virtualMachines'

    DeployIfNotExists 'Microsoft.DevTestLab/schedules' -Role 'Virtual Machine Contributor' {
        Require 'Requirement 1' {
            Field 'Microsoft.DevTestLab/schedules/taskType' -AllowUnknownAlias | Must -Be 'ComputeVmShutdownTask'
            Field 'Microsoft.DevTestLab/schedules/targetResourceId' -AllowUnknownAlias | Must -Be (Arm '[concat(resourceGroup().id,''/providers/Microsoft.Compute/virtualMachines/'',field(''name''))]')
        }
        Deployment -TemplateFile './templates/Deploy-Vm-autoShutdown.json' -Parameters ([ordered]@{
                EnableNotification         = (Param EnableNotification)
                NotificationEmailRecipient = (Param NotificationEmailRecipient)
                NotificationWebhookUrl     = (Param NotificationWebhookUrl)
                location                   = (Arm '[field(''location'')]')
                time                       = (Param Time)
                timeZoneId                 = (Param TimeZoneId)
                vmName                     = (Arm '[field(''name'')]')
            })
    }
}
