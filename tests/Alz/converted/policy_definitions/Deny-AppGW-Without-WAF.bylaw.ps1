# Converted from Deny-AppGW-Without-WAF.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Deny-AppGW-Without-WAF' {

    Properties @{
        DisplayName = 'Application Gateway should be deployed with WAF enabled'
        Description = 'This policy enables you to restrict that Application Gateways is always deployed with WAF enabled'
        Category    = 'Network'
        Version     = '1.0.0'
        Mode        = 'Indexed'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter Effect @{
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
        DisplayName   = 'Effect'
        Description   = 'Enable or disable the execution of the policy'
    }

    Resource 'Microsoft.Network/applicationGateways' {

        Require 'Microsoft.Network/applicationGateways/sku.name'' is WAF_v2' {
            Field 'Microsoft.Network/applicationGateways/sku.name' -AllowUnknownAlias | Must -Be 'WAF_v2'
        }
    }

    Effect (Param Effect)
}
