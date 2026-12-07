# Applications, as opposed to people, can create and change resources only if their app ID is on the
# approved list. Caller tests the identity making the request, so Azure checks it only at request
# time: a compliance scan marks the policy NotApplicable, which Bylaw notes when it builds.

Policy 'general-allowed-client-apps' {

    Properties @{
        DisplayName = 'Only approved applications can create or change resources'
        Description = 'Denies create and update requests from an application whose app ID is not in the approved list. Requests from people are not affected.'
        Category    = 'General'
        Version     = '1.0.0'
    }

    Parameter AllowedClientAppIds -Type Array -DisplayName 'Allowed client app IDs' -Description 'The app IDs of the applications that may create or change resources.'
    # Azure accepts an identity condition only with Deny, Audit, DenyAction, AuditAction and Disabled.
    Parameter Effect -AllowedValues Deny, Audit, Disabled -Default Deny

    Resource * {
        When {
            Caller Type | Must -Be 'app'
        }

        Require 'An approved application' {
            Caller AppId | Must -BeIn (Param AllowedClientAppIds)
        }
    }

    Effect (Param Effect)
}
