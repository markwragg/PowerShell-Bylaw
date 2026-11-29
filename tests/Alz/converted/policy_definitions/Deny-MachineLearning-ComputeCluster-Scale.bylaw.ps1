# Converted from Deny-MachineLearning-ComputeCluster-Scale.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Deny-MachineLearning-ComputeCluster-Scale' {

    Properties @{
        DisplayName = 'Enforce scale settings for Azure Machine Learning compute clusters'
        Description = 'Enforce scale settings for Azure Machine Learning compute clusters.'
        Category    = 'Budget'
        Version     = '1.0.0'
        Mode        = 'Indexed'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter Effect @{
        AllowedValues = @('Audit', 'Disabled', 'Deny')
        Default       = 'Deny'
        DisplayName   = 'Effect'
        Description   = 'Enable or disable the execution of the policy'
    }
    Parameter MaxNodeCount @{
        Type        = 'Integer'
        Default     = 10
        DisplayName = 'Maximum Node Count'
        Description = 'Specifies the maximum node count of AML Clusters'
    }
    Parameter MaxNodeIdleTimeInSecondsBeforeScaleDown @{
        Type        = 'Integer'
        Default     = 900
        DisplayName = 'Maximum Node Idle Time in Seconds Before Scaledown'
        Description = 'Specifies the maximum node idle time in seconds before scaledown'
    }
    Parameter MinNodeCount @{
        Type        = 'Integer'
        Default     = 0
        DisplayName = 'Minimum Node Count'
        Description = 'Specifies the minimum node count of AML Clusters'
    }

    Resource 'Microsoft.MachineLearningServices/workspaces/computes' {

        When {
            Field 'Microsoft.MachineLearningServices/workspaces/computes/computeType' -AllowUnknownAlias | Must -Be 'AmlCompute'
        }

        Require 'Requirement 1' {
            Field 'Microsoft.MachineLearningServices/workspaces/computes/scaleSettings.maxNodeCount' -AllowUnknownAlias | Must -BeLessOrEqual (Param MaxNodeCount) -IfPresent
        }

        Require 'Requirement 2' {
            Field 'Microsoft.MachineLearningServices/workspaces/computes/scaleSettings.minNodeCount' -AllowUnknownAlias | Must -BeLessOrEqual (Param MinNodeCount) -IfPresent
        }

        Require 'Requirement 3' {
            Arm '[int(last(split(replace(replace(replace(replace(replace(replace(replace(field(''Microsoft.MachineLearningServices/workspaces/computes/scaleSettings.nodeIdleTimeBeforeScaleDown''), ''P'', ''/''), ''Y'', ''/''), ''M'', ''/''), ''D'', ''/''), ''T'', ''/''), ''H'', ''/''), ''S'', ''''), ''/'')))]' | Must -BeLessOrEqual (Param MaxNodeIdleTimeInSecondsBeforeScaleDown)
        }
    }

    Effect (Param Effect)
}
