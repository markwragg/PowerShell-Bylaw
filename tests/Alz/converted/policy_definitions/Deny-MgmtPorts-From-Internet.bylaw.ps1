# Converted from Deny-MgmtPorts-From-Internet.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Deny-MgmtPorts-From-Internet' {

    Properties @{
        DisplayName = 'Management port access from the Internet should be blocked'
        Description = 'This policy denies any network security rule that allows management port access from the Internet, by default blocking SSH/RDP ports.'
        Category    = 'Network'
        Version     = '2.2.0'
        Mode        = 'All'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); replacesPolicy = 'Deny-RDP-From-Internet'; source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter Effect @{
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
        DisplayName   = 'Effect'
        Description   = 'Enable or disable the execution of the policy'
    }
    Parameter Ports @{
        Type        = 'Array'
        Default     = @('22', '3389')
        DisplayName = 'Ports'
        Description = 'Ports to be blocked'
    }

    Resource * {

        Require 'Requirement 1' {
            AnyOf {
                Field type | Must -Not -Be 'Microsoft.Network/networkSecurityGroups/securityRules' -IfPresent
                AnyOf {
                    Field 'Microsoft.Network/networkSecurityGroups/securityRules/access' -AllowUnknownAlias | Must -Not -Be 'Allow' -IfPresent
                    Field 'Microsoft.Network/networkSecurityGroups/securityRules/direction' -AllowUnknownAlias | Must -Not -Be 'Inbound' -IfPresent
                    AllOf {
                        Field 'Microsoft.Network/networkSecurityGroups/securityRules/destinationPortRange' -AllowUnknownAlias | Must -Not -Be '*' -IfPresent
                        Field 'Microsoft.Network/networkSecurityGroups/securityRules/destinationPortRange' -AllowUnknownAlias | Must -Not -BeIn (Param Ports) -IfPresent
                        Count -Value (Param Ports) -Where {
                            Arm '[if(and(not(empty(field(''Microsoft.Network/networkSecurityGroups/securityRules/destinationPortRange''))), contains(field(''Microsoft.Network/networkSecurityGroups/securityRules/destinationPortRange''),''-'')), and(lessOrEquals(int(first(split(field(''Microsoft.Network/networkSecurityGroups/securityRules/destinationPortRange''), ''-''))),int(current())),greaterOrEquals(int(last(split(field(''Microsoft.Network/networkSecurityGroups/securityRules/destinationPortRange''), ''-''))),int(current()))), ''false'')]' | Must -Be 'true'
                        } | Must -BeLessOrEqual 0
                        Count -Value (Param Ports) -Name ports -Where {
                            Condition '{ "count": { "field": "Microsoft.Network/networkSecurityGroups/securityRules/destinationPortRanges[*]", "where": { "equals": "true", "value": "[if(and(not(empty(current(''Microsoft.Network/networkSecurityGroups/securityRules/destinationPortRanges[*]''))), contains(current(''Microsoft.Network/networkSecurityGroups/securityRules/destinationPortRanges[*]''),''-'')), and(lessOrEquals(int(first(split(current(''Microsoft.Network/networkSecurityGroups/securityRules/destinationPortRanges[*]''), ''-''))),int(current(''ports''))),greaterOrEquals(int(last(split(current(''Microsoft.Network/networkSecurityGroups/securityRules/destinationPortRanges[*]''), ''-''))),int(current(''ports'')))) , ''false'')]" } }, "greater": 0 }'
                        } | Must -BeLessOrEqual 0
                        Condition -Violation '{ "not": { "field": "Microsoft.Network/networkSecurityGroups/securityRules/destinationPortRanges[*]", "notEquals": "*" } }'
                        Condition -Violation '{ "not": { "field": "Microsoft.Network/networkSecurityGroups/securityRules/destinationPortRanges[*]", "notIn": "[parameters(''ports'')]" } }'
                    }
                    AllOf {
                        Field 'Microsoft.Network/networkSecurityGroups/securityRules/sourceAddressPrefix' -AllowUnknownAlias | Must -Not -Be '*' -IfPresent
                        Field 'Microsoft.Network/networkSecurityGroups/securityRules/sourceAddressPrefix' -AllowUnknownAlias | Must -Not -Be 'Internet' -IfPresent
                        Field 'Microsoft.Network/networkSecurityGroups/securityRules/sourceAddressPrefix' -AllowUnknownAlias | Must -Not -Be '0.0.0.0/0' -IfPresent
                        Condition -Violation '{ "not": { "field": "Microsoft.Network/networkSecurityGroups/securityRules/sourceAddressPrefixes[*]", "notEquals": "*" } }'
                        Condition -Violation '{ "not": { "field": "Microsoft.Network/networkSecurityGroups/securityRules/sourceAddressPrefixes[*]", "notEquals": "Internet" } }'
                        Condition -Violation '{ "not": { "field": "Microsoft.Network/networkSecurityGroups/securityRules/sourceAddressPrefixes[*]", "notEquals": "0.0.0.0/0" } }'
                    }
                }
            }
        }

        Require 'Requirement 2' {
            AnyOf {
                Field type | Must -Not -Be 'Microsoft.Network/networkSecurityGroups' -IfPresent
                Count 'Microsoft.Network/networkSecurityGroups/securityRules[*]' -Where {
                    Field access | Must -Be 'Allow'
                    Field direction | Must -Be 'Inbound'
                    AnyOf {
                        Field destinationPortRange | Must -Be '*'
                        Field destinationPortRange | Must -BeIn (Param Ports)
                        Count -Value (Param Ports) -Name ports -Where {
                            Arm '[if(and(not(empty(current(''Microsoft.Network/networkSecurityGroups/securityRules[*].destinationPortRange''))), contains(current(''Microsoft.Network/networkSecurityGroups/securityRules[*].destinationPortRange''),''-'')), and(lessOrEquals(int(first(split(current(''Microsoft.Network/networkSecurityGroups/securityRules[*].destinationPortRange''), ''-''))),int(current(''ports''))),greaterOrEquals(int(last(split(current(''Microsoft.Network/networkSecurityGroups/securityRules[*].destinationPortRange''), ''-''))),int(current(''ports'')))), ''false'')]' | Must -Be 'true'
                        } | Must -BeGreaterThan 0
                        Count -Value (Param Ports) -Name ports -Where {
                            Count 'destinationPortRanges[*]' -Where {
                                Arm '[if(and(not(empty(current(''Microsoft.Network/networkSecurityGroups/securityRules[*].destinationPortRanges[*]''))), contains(current(''Microsoft.Network/networkSecurityGroups/securityRules[*].destinationPortRanges[*]''),''-'')), and(lessOrEquals(int(first(split(current(''Microsoft.Network/networkSecurityGroups/securityRules[*].destinationPortRanges[*]''), ''-''))),int(current(''ports''))),greaterOrEquals(int(last(split(current(''Microsoft.Network/networkSecurityGroups/securityRules[*].destinationPortRanges[*]''), ''-''))),int(current(''ports'')))) , ''false'')]' | Must -Be 'true'
                            } | Must -BeGreaterThan 0
                        } | Must -BeGreaterThan 0
                        Condition '{ "not": { "field": "Microsoft.Network/networkSecurityGroups/securityRules[*].destinationPortRanges[*]", "notEquals": "*" } }'
                        Condition '{ "not": { "field": "Microsoft.Network/networkSecurityGroups/securityRules[*].destinationPortRanges[*]", "notIn": "[parameters(''ports'')]" } }'
                    }
                    AnyOf {
                        Field sourceAddressPrefix | Must -Be '*'
                        Field sourceAddressPrefix | Must -Be 'Internet'
                        Field sourceAddressPrefix | Must -Be '0.0.0.0/0'
                        Condition '{ "not": { "field": "Microsoft.Network/networkSecurityGroups/securityRules[*].sourceAddressPrefixes[*]", "notEquals": "*" } }'
                        Condition '{ "not": { "field": "Microsoft.Network/networkSecurityGroups/securityRules[*].sourceAddressPrefixes[*]", "notEquals": "Internet" } }'
                        Condition '{ "not": { "field": "Microsoft.Network/networkSecurityGroups/securityRules[*].sourceAddressPrefixes[*]", "notEquals": "0.0.0.0/0" } }'
                    }
                } | Must -BeLessOrEqual 0
            }
        }
    }

    Effect (Param Effect)
}
