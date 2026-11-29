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

        Require 'type, access, direction and 4 more are as required' {
            AnyOf {
                Field type | Must -Not -Be 'Microsoft.Network/networkSecurityGroups/securityRules' -IfPresent
                AnyOf {
                    Field 'Microsoft.Network/networkSecurityGroups/securityRules/access' | Must -Not -Be 'Allow' -IfPresent
                    Field 'Microsoft.Network/networkSecurityGroups/securityRules/direction' | Must -Not -Be 'Inbound' -IfPresent
                    AllOf {
                        Field 'Microsoft.Network/networkSecurityGroups/securityRules/destinationPortRange' | Must -Not -Be '*' -IfPresent
                        Field 'Microsoft.Network/networkSecurityGroups/securityRules/destinationPortRange' | Must -Not -BeIn (Param Ports) -IfPresent
                        Count -Value (Param Ports) -Where {
                            Arm '[if(and(not(empty(field(''Microsoft.Network/networkSecurityGroups/securityRules/destinationPortRange''))), contains(field(''Microsoft.Network/networkSecurityGroups/securityRules/destinationPortRange''),''-'')), and(lessOrEquals(int(first(split(field(''Microsoft.Network/networkSecurityGroups/securityRules/destinationPortRange''), ''-''))),int(current())),greaterOrEquals(int(last(split(field(''Microsoft.Network/networkSecurityGroups/securityRules/destinationPortRange''), ''-''))),int(current()))), ''false'')]' | Must -Be 'true'
                        } | Must -BeLessOrEqual 0
                        Count -Value (Param Ports) -Name ports -Where {
                            Count 'Microsoft.Network/networkSecurityGroups/securityRules/destinationPortRanges[*]' -Where {
                                Arm '[if(and(not(empty(current(''Microsoft.Network/networkSecurityGroups/securityRules/destinationPortRanges[*]''))), contains(current(''Microsoft.Network/networkSecurityGroups/securityRules/destinationPortRanges[*]''),''-'')), and(lessOrEquals(int(first(split(current(''Microsoft.Network/networkSecurityGroups/securityRules/destinationPortRanges[*]''), ''-''))),int(current(''ports''))),greaterOrEquals(int(last(split(current(''Microsoft.Network/networkSecurityGroups/securityRules/destinationPortRanges[*]''), ''-''))),int(current(''ports'')))) , ''false'')]' | Must -Be 'true'
                            } | Must -BeGreaterThan 0
                        } | Must -BeLessOrEqual 0
                        Each 'Microsoft.Network/networkSecurityGroups/securityRules/destinationPortRanges[*]' {
                            Element | Must -Not -Be '*'
                        }
                        Each 'Microsoft.Network/networkSecurityGroups/securityRules/destinationPortRanges[*]' {
                            Element | Must -Not -BeIn (Param Ports)
                        }
                    }
                    AllOf {
                        Field 'Microsoft.Network/networkSecurityGroups/securityRules/sourceAddressPrefix' | Must -Not -Be '*' -IfPresent
                        Field 'Microsoft.Network/networkSecurityGroups/securityRules/sourceAddressPrefix' | Must -Not -Be 'Internet' -IfPresent
                        Field 'Microsoft.Network/networkSecurityGroups/securityRules/sourceAddressPrefix' | Must -Not -Be '0.0.0.0/0' -IfPresent
                        Each 'Microsoft.Network/networkSecurityGroups/securityRules/sourceAddressPrefixes[*]' {
                            Element | Must -Not -Be '*'
                        }
                        Each 'Microsoft.Network/networkSecurityGroups/securityRules/sourceAddressPrefixes[*]' {
                            Element | Must -Not -Be 'Internet'
                        }
                        Each 'Microsoft.Network/networkSecurityGroups/securityRules/sourceAddressPrefixes[*]' {
                            Element | Must -Not -Be '0.0.0.0/0'
                        }
                    }
                }
            }
        }

        Require 'type, securityRules, access and 5 more are as required' {
            AnyOf {
                Field type | Must -Not -Be 'Microsoft.Network/networkSecurityGroups' -IfPresent
                Each 'Microsoft.Network/networkSecurityGroups/securityRules[*]' {
                    AnyOf {
                        Field access | Must -Not -Be 'Allow'
                        Field direction | Must -Not -Be 'Inbound'
                        AllOf {
                            Field destinationPortRange | Must -Not -Be '*'
                            Field destinationPortRange | Must -Not -BeIn (Param Ports)
                            Count -Value (Param Ports) -Name ports -Where {
                                Arm '[if(and(not(empty(current(''Microsoft.Network/networkSecurityGroups/securityRules[*].destinationPortRange''))), contains(current(''Microsoft.Network/networkSecurityGroups/securityRules[*].destinationPortRange''),''-'')), and(lessOrEquals(int(first(split(current(''Microsoft.Network/networkSecurityGroups/securityRules[*].destinationPortRange''), ''-''))),int(current(''ports''))),greaterOrEquals(int(last(split(current(''Microsoft.Network/networkSecurityGroups/securityRules[*].destinationPortRange''), ''-''))),int(current(''ports'')))), ''false'')]' | Must -Be 'true'
                            } | Must -BeLessOrEqual 0
                            Count -Value (Param Ports) -Name ports -Where {
                                Count 'destinationPortRanges[*]' -Where {
                                    Arm '[if(and(not(empty(current(''Microsoft.Network/networkSecurityGroups/securityRules[*].destinationPortRanges[*]''))), contains(current(''Microsoft.Network/networkSecurityGroups/securityRules[*].destinationPortRanges[*]''),''-'')), and(lessOrEquals(int(first(split(current(''Microsoft.Network/networkSecurityGroups/securityRules[*].destinationPortRanges[*]''), ''-''))),int(current(''ports''))),greaterOrEquals(int(last(split(current(''Microsoft.Network/networkSecurityGroups/securityRules[*].destinationPortRanges[*]''), ''-''))),int(current(''ports'')))) , ''false'')]' | Must -Be 'true'
                                } | Must -BeGreaterThan 0
                            } | Must -BeLessOrEqual 0
                            Each 'destinationPortRanges[*]' {
                                Element | Must -Not -Be '*'
                            }
                            Each 'destinationPortRanges[*]' {
                                Element | Must -Not -BeIn (Param Ports)
                            }
                        }
                        AllOf {
                            Field sourceAddressPrefix | Must -Not -Be '*'
                            Field sourceAddressPrefix | Must -Not -Be 'Internet'
                            Field sourceAddressPrefix | Must -Not -Be '0.0.0.0/0'
                            Each 'sourceAddressPrefixes[*]' {
                                Element | Must -Not -Be '*'
                            }
                            Each 'sourceAddressPrefixes[*]' {
                                Element | Must -Not -Be 'Internet'
                            }
                            Each 'sourceAddressPrefixes[*]' {
                                Element | Must -Not -Be '0.0.0.0/0'
                            }
                        }
                    }
                }
            }
        }
    }

    Effect (Param Effect)
}
