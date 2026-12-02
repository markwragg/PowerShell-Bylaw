# A security rule created on its own, as a Microsoft.Network/networkSecurityGroups/securityRules
# resource. The other golden policies check rules through the security group's securityRules[*], so
# this is the other way in, and the build has both (BYL3145, #77).

Policy 'golden-network-security-rule' {
    Properties @{ DisplayName = 'Golden: a security rule on its own'; Category = 'Golden'; Version = '1.0.0'; Mode = 'All' }

    Resource 'Microsoft.Network/networkSecurityGroups/securityRules' {
        When {
            Field direction | Must -Be 'Inbound'
            Field access | Must -Be 'Allow'
        }

        Require 'Not from the internet' {
            Field sourceAddressPrefix | Must -Not -BeIn '*', 'Internet' -IfPresent
        }
    }

    Effect Deny
}
