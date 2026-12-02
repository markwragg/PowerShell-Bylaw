# Each -Where: a requirement on some elements of an array. -Where selects the inbound rules that
# allow traffic, as written; the block says what those rules must be (ADR-0049).
# Rules can also be created or changed as separate Microsoft.Network/networkSecurityGroups/securityRules
# resources, which a policy on the security group doesn't see. Each policy has one resource type,
# so the second Policy checks those rules on their own.
Policy 'network-deny-inbound-from-internet' {

    Properties @{
        DisplayName = 'Network security groups should not allow inbound traffic from the internet'
        Description = 'Denies network security groups with a rule that allows inbound traffic from any address or the Internet service tag.'
        Category    = 'Network'
        Version     = '1.0.0'
        Mode        = 'Indexed'
    }

    Parameter Effect -AllowedValues Audit, Deny, Disabled -Default Deny

    Resource 'Microsoft.Network/networkSecurityGroups' {

        Require 'No rule allows inbound traffic from the internet' {
            Each securityRules[*] -Where {
                Field direction | Must -Be 'Inbound'
                Field access | Must -Be 'Allow'
            } {
                Field sourceAddressPrefix | Must -Not -BeIn '*', 'Internet'
                Each sourceAddressPrefixes[*] {
                    Element | Must -Not -BeIn '*', 'Internet'
                }
            }
        }
    }

    Effect (Param Effect)
}

Policy 'network-deny-inbound-from-internet-rules' {

    Properties @{
        DisplayName = 'Network security group rules should not allow inbound traffic from the internet'
        Description = 'Denies network security group rules, created on their own, that allow inbound traffic from any address or the Internet service tag.'
        Category    = 'Network'
        Version     = '1.0.0'
        Mode        = 'All'
    }

    Parameter Effect -AllowedValues Audit, Deny, Disabled -Default Deny

    Resource 'Microsoft.Network/networkSecurityGroups/securityRules' {

        When {
            Field direction | Must -Be 'Inbound'
            Field access | Must -Be 'Allow'
        }

        # A rule has sourceAddressPrefix or sourceAddressPrefixes, so -IfPresent lets the other be missing.
        Require 'The rule does not allow inbound traffic from the internet' {
            Field sourceAddressPrefix | Must -Not -BeIn '*', 'Internet' -IfPresent
            Each sourceAddressPrefixes[*] {
                Element | Must -Not -BeIn '*', 'Internet'
            }
        }
    }

    Effect (Param Effect)
}
