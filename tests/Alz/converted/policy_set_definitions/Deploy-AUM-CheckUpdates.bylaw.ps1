# Converted from Deploy-AUM-CheckUpdates.alz_policy_set_definition.json by ConvertTo-Bylaw.
Initiative 'Deploy-AUM-CheckUpdates' {

    Properties @{
        DisplayName = 'Configure periodic checking for missing system updates on azure virtual machines and Arc-enabled virtual machines'
        Description = 'Configure auto-assessment (every 24 hours) for OS updates. You can control the scope of assignment according to machine subscription, resource group, location or tag. Learn more about this for Windows: https://aka.ms/computevm-windowspatchassessmentmode, for Linux: https://aka.ms/computevm-linuxpatchassessmentmode.'
        Category    = 'Security Center'
        Version     = '1.1.0'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter AssessmentMode @{
        AllowedValues = @('ImageDefault', 'AutomaticByPlatform')
        Default       = 'AutomaticByPlatform'
        DisplayName   = 'Assessment mode'
        Description   = 'Assessment mode for the machines.'
    }
    Parameter Locations @{
        Type        = 'Array'
        Default     = @()
        DisplayName = 'Machines locations'
        Description = 'The list of locations from which machines need to be targeted.'
        Metadata    = [ordered]@{ strongType = 'location' }
    }
    Parameter TagOperator @{
        AllowedValues = @('All', 'Any')
        Default       = 'Any'
        DisplayName   = 'Tag operator'
        Description   = 'Matching condition for resource tags'
    }
    Parameter TagValues @{
        Type        = 'Object'
        Default     = [ordered]@{  }
        DisplayName = 'Tags on machines'
        Description = 'The list of tags that need to matched for getting target machines.'
    }

    $azureUpdateManagerVmCheckUpdateWindows = @{
        Id          = '59efceea-0c96-497e-a4a1-4eb2290dac15'
        ReferenceId = 'azureUpdateManagerVmCheckUpdateWindows'
        Version     = '4.*.*'
        Parameters  = [ordered]@{
            assessmentMode = (Param AssessmentMode)
            locations      = (Param Locations)
            osType         = 'Windows'
            tagOperator    = (Param TagOperator)
            tagValues      = (Param TagValues)
        }
    }
    PolicyDefinition @azureUpdateManagerVmCheckUpdateWindows

    $azureUpdateManagerVmCheckUpdateLinux = @{
        Id          = '59efceea-0c96-497e-a4a1-4eb2290dac15'
        ReferenceId = 'azureUpdateManagerVmCheckUpdateLinux'
        Version     = '4.*.*'
        Parameters  = [ordered]@{
            assessmentMode = (Param AssessmentMode)
            locations      = (Param Locations)
            osType         = 'Linux'
            tagOperator    = (Param TagOperator)
            tagValues      = (Param TagValues)
        }
    }
    PolicyDefinition @azureUpdateManagerVmCheckUpdateLinux

    $azureUpdateManagerVmArcCheckUpdateWindows = @{
        Id          = 'bfea026e-043f-4ff4-9d1b-bf301ca7ff46'
        ReferenceId = 'azureUpdateManagerVmArcCheckUpdateWindows'
        Version     = '2.*.*'
        Parameters  = [ordered]@{
            assessmentMode = (Param AssessmentMode)
            locations      = (Param Locations)
            osType         = 'Windows'
            tagOperator    = (Param TagOperator)
            tagValues      = (Param TagValues)
        }
    }
    PolicyDefinition @azureUpdateManagerVmArcCheckUpdateWindows

    $azureUpdateManagerVmArcCheckUpdateLinux = @{
        Id          = 'bfea026e-043f-4ff4-9d1b-bf301ca7ff46'
        ReferenceId = 'azureUpdateManagerVmArcCheckUpdateLinux'
        Version     = '2.*.*'
        Parameters  = [ordered]@{
            assessmentMode = (Param AssessmentMode)
            locations      = (Param Locations)
            osType         = 'Linux'
            tagOperator    = (Param TagOperator)
            tagValues      = (Param TagValues)
        }
    }
    PolicyDefinition @azureUpdateManagerVmArcCheckUpdateLinux
}
