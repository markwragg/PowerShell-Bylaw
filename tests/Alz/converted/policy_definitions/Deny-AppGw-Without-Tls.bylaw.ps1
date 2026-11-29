# Converted from Deny-AppGw-Without-Tls.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Deny-AppGw-Without-Tls' {

    Properties @{
        DisplayName = 'Application Gateway should be deployed with predefined Microsoft policy that is using TLS version 1.2'
        Description = 'This policy enables you to restrict that Application Gateways is always deployed with predefined Microsoft policy that is using TLS version 1.2'
        Category    = 'Network'
        Version     = '1.0.0'
        Mode        = 'All'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter Effect @{
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
        DisplayName   = 'Effect'
        Description   = 'Enable or disable the execution of the policy'
    }
    Parameter PredefinedPolicyName @{
        Type        = 'array'
        Default     = @('AppGwSslPolicy20220101', 'AppGwSslPolicy20170401S', 'AppGwSslPolicy20220101S')
        DisplayName = 'Predefined policy name'
        Description = 'Predefined policy name'
    }

    Resource 'Microsoft.Network/applicationGateways' {

        Require 'Microsoft.Network/applicationGateways/sslPolicy.policyType'' is Predefined' {
            Field 'Microsoft.Network/applicationGateways/sslPolicy.policyType' -AllowUnknownAlias | Must -Be 'Predefined'
        }

        Require 'Microsoft.Network/applicationGateways/sslPolicy.policyType'' exists' {
            Field 'Microsoft.Network/applicationGateways/sslPolicy.policyType' -AllowUnknownAlias | Must -Exist
        }

        Require 'Microsoft.Network/applicationGateways/sslPolicy.policyName'' is one of (Param PredefinedPolicyName)' {
            Field 'Microsoft.Network/applicationGateways/sslPolicy.policyName' -AllowUnknownAlias | Must -BeIn (Param PredefinedPolicyName)
        }
    }

    Effect (Param Effect)
}
