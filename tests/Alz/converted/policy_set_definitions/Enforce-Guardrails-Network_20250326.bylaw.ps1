# Converted from Enforce-Guardrails-Network_20250326.alz_policy_set_definition.json by ConvertTo-Bylaw.
Initiative 'Enforce-Guardrails-Network_20250326' {

    Properties @{
        DisplayName = '[Deprecated]: Enforce recommended guardrails for Network and Networking services'
        Description = 'This policy initiative is a group of policies that ensures Network and Networking services are compliant per regulated Landing Zones. Superseded by https://www.azadvertizer.net/azpolicyinitiativesadvertizer/Enforce-Guardrails-Network_20260714.html'
        Category    = 'Network'
        Deprecated  = $true
        Version     = '2.0.0-deprecated'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); replacesPolicy = 'Enforce-Guardrails-Network'; source = 'https://github.com/Azure/Enterprise-Scale/'; supersededBy = 'Enforce-Guardrails-Network_20260714' }
    }

    Parameter AppGwTlsVersion @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter AppGwWaf @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter DdosPlanResourceId @{
        Type    = 'string'
        Default = ''
    }
    Parameter DenyMgmtFromInternet @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter DenyMgmtFromInternetPorts @{
        Type        = 'Array'
        Default     = @('22', '3389')
        DisplayName = 'Ports'
        Description = 'Ports to be blocked'
    }
    Parameter ModifyNsg @{
        Type          = 'string'
        AllowedValues = @('Modify', 'Disabled')
        Default       = 'Disabled'
    }
    Parameter ModifyNsgRuleAccess @{
        Type          = 'string'
        AllowedValues = @('Allow', 'Deny')
        Default       = 'Deny'
    }
    Parameter ModifyNsgRuleDescription @{
        Type    = 'string'
        Default = 'Deny any outbound traffic to the Internet'
    }
    Parameter ModifyNsgRuleDestinationAddressPrefix @{
        Type    = 'string'
        Default = 'Internet'
    }
    Parameter ModifyNsgRuleDestinationPortRange @{
        Type    = 'string'
        Default = '*'
    }
    Parameter ModifyNsgRuleDirection @{
        Type    = 'string'
        Default = 'Outbound'
    }
    Parameter ModifyNsgRuleName @{
        Type    = 'string'
        Default = 'DenyAnyInternetOutbound'
    }
    Parameter ModifyNsgRulePriority @{
        Type    = 'integer'
        Default = 1000
    }
    Parameter ModifyNsgRuleProtocol @{
        Type    = 'string'
        Default = '*'
    }
    Parameter ModifyNsgRuleSourceAddressPrefix @{
        Type    = 'string'
        Default = '*'
    }
    Parameter ModifyNsgRuleSourcePortRange @{
        Type    = 'string'
        Default = '*'
    }
    Parameter ModifyUdr @{
        Type    = 'string'
        Default = 'Disabled'
    }
    Parameter ModifyUdrAddressPrefix @{
        Type    = 'string'
        Default = '0.0.0.0/0'
    }
    Parameter ModifyUdrNextHopIpAddress @{
        Type    = 'string'
        Default = ''
    }
    Parameter ModifyUdrNextHopType @{
        Type    = 'string'
        Default = 'None'
    }
    Parameter SubnetNsg @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter SubnetServiceEndpoint @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter SubnetUdr @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter VnetModifyDdos @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Modify', 'Disabled')
        Default       = 'Modify'
    }
    Parameter VpnAzureAD @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter WafAfdEnabled @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter WafFwRules @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter WafMode @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter WafModeAppGw @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter WafModeAppGwRequirement @{
        Type    = 'string'
        Default = 'Prevention'
    }
    Parameter WafModeRequirement @{
        Type    = 'string'
        Default = 'Prevention'
    }

    PolicyDefinition -Id '35f9c03a-cc27-418e-9c0c-539ff999d010' -ReferenceId 'Deny-Nsg-GW-subnet' -Version '1.*.*'

    PolicyDefinition @{
        Id          = '21a6bc25-125e-4d13-b82d-2e19b7208ab7'
        ReferenceId = 'Deny-VPN-AzureAD'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param VpnAzureAD)
        }
    }

    PolicyDefinition @{
        Id          = '055aa869-bc98-4af8-bafc-23f1ab6ffe2c'
        ReferenceId = 'Deny-Waf-Afd-Enabled'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param WafAfdEnabled)
        }
    }

    PolicyDefinition @{
        Id          = '12430be1-6cc8-4527-a9a8-e3d38f250096'
        ReferenceId = 'Deny-Waf-AppGw-mode'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            effect          = (Param WafModeAppGw)
            modeRequirement = (Param WafModeAppGwRequirement)
        }
    }

    PolicyDefinition @{
        Id          = '564feb30-bf6a-4854-b4bb-0d2d2d1e6c66'
        ReferenceId = 'Deny-Waf-Fw-rules'
        Version     = '2.*.*'
        Parameters  = @{
            effect = (Param WafFwRules)
        }
    }

    PolicyDefinition @{
        Id          = '425bea59-a659-4cbb-8d31-34499bd030b8'
        ReferenceId = 'Deny-Waf-mode'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            effect          = (Param WafMode)
            modeRequirement = (Param WafModeRequirement)
        }
    }

    PolicyDefinition @{
        Id          = '94de2ad3-e0c1-4caf-ad78-5d47bbc83d3d'
        ReferenceId = 'Modify-vNet-DDoS'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            ddosPlan = (Param DdosPlanResourceId)
            effect   = (Param VnetModifyDdos)
        }
    }

    PolicyDefinition -Id '88c0b9da-ce96-4b03-9635-f29a937e2900' -ReferenceId 'Deny-Ip-Forwarding' -Version '1.*.*'

    PolicyDefinition -Id '83a86a26-fd1f-447c-b59d-e51f44264114' -ReferenceId 'Deny-vNic-Pip' -Version '1.*.*'

    PolicyDefinition @{
        Id          = '564feb30-bf6a-4854-b4bb-0d2d2d1e6c66'
        ReferenceId = 'Deny-AppGw-Without-Waf'
        Version     = '2.*.*'
        Parameters  = @{
            effect = (Param AppGwWaf)
        }
    }

    PolicyDefinition @{
        Id          = '/providers/Microsoft.Management/managementGroups/contoso/providers/Microsoft.Authorization/policyDefinitions/Deny-Subnet-Without-Udr'
        ReferenceId = 'Deny-Subnet-Without-Udr'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param SubnetUdr)
        }
    }

    PolicyDefinition @{
        Id          = '/providers/Microsoft.Management/managementGroups/contoso/providers/Microsoft.Authorization/policyDefinitions/Deny-Subnet-Without-Nsg'
        ReferenceId = 'Deny-Subnet-Without-NSG'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param SubnetNsg)
        }
    }

    PolicyDefinition @{
        Id          = '/providers/Microsoft.Management/managementGroups/contoso/providers/Microsoft.Authorization/policyDefinitions/Deny-Service-Endpoints'
        ReferenceId = 'Deny-Subnet-with-Service-Endpoints'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param SubnetServiceEndpoint)
        }
    }

    PolicyDefinition @{
        Id          = '/providers/Microsoft.Management/managementGroups/contoso/providers/Microsoft.Authorization/policyDefinitions/Deny-MgmtPorts-From-Internet'
        ReferenceId = 'Deny-Mgmt-From-Internet'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            effect = (Param DenyMgmtFromInternet)
            ports  = (Param DenyMgmtFromInternetPorts)
        }
    }

    PolicyDefinition @{
        Id          = '/providers/Microsoft.Management/managementGroups/contoso/providers/Microsoft.Authorization/policyDefinitions/Deny-AppGw-Without-Tls'
        ReferenceId = 'Deny-AppGw-Without-Tls'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param AppGwTlsVersion)
        }
    }

    PolicyDefinition @{
        Id          = '/providers/Microsoft.Management/managementGroups/contoso/providers/Microsoft.Authorization/policyDefinitions/Modify-UDR'
        ReferenceId = 'Modify-Udr'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            addressPrefix    = (Param ModifyUdrAddressPrefix)
            effect           = (Param ModifyUdr)
            nextHopIpAddress = (Param ModifyUdrNextHopIpAddress)
            nextHopType      = (Param ModifyUdrNextHopType)
        }
    }

    PolicyDefinition @{
        Id          = '/providers/Microsoft.Management/managementGroups/contoso/providers/Microsoft.Authorization/policyDefinitions/Modify-NSG'
        ReferenceId = 'Modify-Nsg'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            effect                          = (Param ModifyNsg)
            nsgRuleAccess                   = (Param ModifyNsgRuleAccess)
            nsgRuleDescription              = (Param ModifyNsgRuleDescription)
            nsgRuleDestinationAddressPrefix = (Param ModifyNsgRuleDestinationAddressPrefix)
            nsgRuleDestinationPortRange     = (Param ModifyNsgRuleDestinationPortRange)
            nsgRuleDirection                = (Param ModifyNsgRuleDirection)
            nsgRuleName                     = (Param ModifyNsgRuleName)
            nsgRulePriority                 = (Param ModifyNsgRulePriority)
            nsgRuleProtocol                 = (Param ModifyNsgRuleProtocol)
            nsgRuleSourceAddressPrefix      = (Param ModifyNsgRuleSourceAddressPrefix)
            nsgRuleSourcePortRange          = (Param ModifyNsgRuleSourcePortRange)
        }
    }
}
