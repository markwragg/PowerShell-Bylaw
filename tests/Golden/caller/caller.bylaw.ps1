# Caller (ADR-0044): claims of the identity making the request, each test guarded by
# contains(requestContext().identity, ...), in every form the compiler writes.

Policy 'golden-caller' {
    Properties @{ DisplayName = 'Golden: caller'; Category = 'Golden'; Version = '1.0.0' }

    Parameter AllowedClientAppIds -Type Array -Default @()
    Parameter Effect -AllowedValues Deny, Disabled -Default Deny

    Resource * {
        When {
            Caller Type | Must -Be 'user'
            Caller ManagedIdentity | Must -Not -Exist
        }

        Require 'Approved apps, strictly' {
            Caller AppId | Must -BeIn (Param AllowedClientAppIds)
        }

        Require 'Step-up authentication, when the token has it' {
            Caller AuthContext | Must -ContainText 'p1' -IfPresent
        }

        Require 'Known issuer, or a named claim' {
            AnyOf {
                Caller Issuer | Must -BeLike 'https://sts.windows.net/*'
                Caller -Claim 'xms_idrel' | Must -Be '1'
            }
        }
    }

    Effect (Param Effect)
}

Policy 'golden-caller-deny-action' {
    Properties @{ DisplayName = 'Golden: caller with DenyAction'; Category = 'Golden'; Version = '1.0.0' }

    Resource 'Microsoft.Storage/storageAccounts' {
        Require 'Deleted only by a known identity' {
            Caller ObjectId | Must -Be '00000000-0000-0000-0000-000000000000' -IfPresent
        }
    }

    DenyAction Delete
}

Policy 'golden-caller-ip' {
    Properties @{ DisplayName = 'Golden: caller IP address'; Category = 'Golden'; Version = '1.0.0' }

    Parameter AllowedRange -Type String -Description 'Storage accounts are written only from this range, such as 203.0.113.0/24.'
    Parameter Effect -AllowedValues Deny, Disabled -Default Deny

    Resource 'Microsoft.Storage/storageAccounts' {
        Require 'From the allowed range' {
            Caller IpAddress | Must -BeInRange (Param AllowedRange)
        }

        Require 'Not from the blocked ranges' {
            Caller IpAddress | Must -Not -BeInRange '198.51.100.0/24', '2001:db8::/32'
        }
    }

    Effect (Param Effect)
}

Policy 'golden-caller-ip-deny-action' {
    Properties @{ DisplayName = 'Golden: caller IP address with DenyAction'; Category = 'Golden'; Version = '1.0.0' }

    Resource 'Microsoft.Storage/storageAccounts' {
        When {
            Caller IpAddress | Must -Not -BeInRange '10.0.0.0/8', '192.168.0.1-192.168.0.9'
        }
    }

    DenyAction Delete
}
