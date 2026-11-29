# Converted from Modify-NSG.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Modify-NSG' {

    Properties @{
        DisplayName = 'Enforce specific configuration of Network Security Groups (NSG)'
        Description = 'This policy enforces the configuration of Network Security Groups (NSG).'
        Category    = 'Network'
        Version     = '1.0.0'
        Mode        = 'All'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter Effect @{
        AllowedValues = @('Modify', 'Disabled')
        Default       = 'Modify'
        DisplayName   = 'Effect'
        Description   = 'Enable or disable the execution of the policy'
    }
    Parameter NsgRuleAccess @{
        Type          = 'string'
        AllowedValues = @('Allow', 'Deny')
        Default       = 'Deny'
    }
    Parameter NsgRuleDescription @{
        Type    = 'string'
        Default = 'Deny any outbound traffic to the Internet'
    }
    Parameter NsgRuleDestinationAddressPrefix @{
        Type    = 'string'
        Default = 'Internet'
    }
    Parameter NsgRuleDestinationPortRange @{
        Type    = 'string'
        Default = '*'
    }
    Parameter NsgRuleDirection @{
        Type          = 'string'
        AllowedValues = @('Inbound', 'Outbound')
        Default       = 'Outbound'
    }
    Parameter NsgRuleName @{
        Type    = 'string'
        Default = 'DenyAnyInternetOutbound'
    }
    Parameter NsgRulePriority @{
        Type    = 'integer'
        Default = 1000
    }
    Parameter NsgRuleProtocol @{
        Type    = 'string'
        Default = '*'
    }
    Parameter NsgRuleSourceAddressPrefix @{
        Type    = 'string'
        Default = '*'
    }
    Parameter NsgRuleSourcePortRange @{
        Type    = 'string'
        Default = '*'
    }

    Resource 'Microsoft.Network/networkSecurityGroups' {

        Require 'securityRules is as required' {
            Count 'securityRules[*]' | Must -Not -Be 0
        }
    }

    Modify -Role 'Network Contributor' -ConflictEffect Audit -Effect (Param Effect) {
        Field 'securityRules[*]' | Add ([ordered]@{ name = '[parameters(''nsgRuleName'')]'; properties = [ordered]@{ access = '[parameters(''nsgRuleAccess'')]'; description = '[parameters(''nsgRuleDescription'')]'; destinationAddressPrefix = '[parameters(''nsgRuleDestinationAddressPrefix'')]'; destinationPortRange = '[parameters(''nsgRuleDestinationPortRange'')]'; direction = '[parameters(''nsgRuleDirection'')]'; priority = '[parameters(''nsgRulePriority'')]'; protocol = '[parameters(''nsgRuleProtocol'')]'; sourceAddressPrefix = '[parameters(''nsgRuleSourceAddressPrefix'')]'; sourcePortRange = '[parameters(''nsgRuleSourcePortRange'')]' } })
    }
}
