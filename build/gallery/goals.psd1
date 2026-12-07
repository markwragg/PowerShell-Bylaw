# The conversion gallery's protection goals and use-case presets (ADR-0050, #203).
#
# A goal says what a definition protects; Azure's category already says which service it is for. An
# entry's goals are those its display name matches. When its name matches none, they are those its
# description matches, of the goals with Description = $true: a description says more than the
# policy does, such as the private endpoints a policy that closes public access recommends, so it is
# read only when the name says nothing. An entry can have several goals, or none.
#
# A goal matches text that one of its Match patterns finds and none of its NotMatch patterns does.
# Patterns are .NET regular expressions, matched without regard to case. Links are removed from a
# description first.
#
# The coverage page counts each goal's entries, so a change here can be checked against the whole
# gallery. tests/Build/GalleryGoals.Tests.ps1 checks the goals of a sample of real definitions.
#
#   Id           The goal's id, in index.json and in the index's address (?goal=<Id>).
#   Label        How the gallery names it.
#   Match        Patterns, any of which matches.
#   NotMatch     Patterns, any of which stops a match.
#   Description  Whether a description is read, when the name matches no goal. Off where measuring
#                showed descriptions mention the goal in passing, such as the managed identity the
#                Guest Configuration prerequisites deploy.
#
# A preset is a goal and the effects that achieve it, such as public access with Deny. An entry is
# in a preset when it has the goal and can have one of the effects.
#
#   Id           The preset's id, in the index's address (?preset=<Id>).
#   Label        The preset's button.
#   Goal         A goal's Id.
#   Effects      The effects, by Azure's name.
@{
    Goals   = @(
        @{
            Id          = 'public-access'
            Label       = 'Public access'
            Match       = @('public network access', 'public(ly)? access', 'publicly (accessible|exposed)', 'public (IP|endpoint|network)', 'from the internet', 'internet[- ]facing', 'anonymous (access|read|pull)', 'blob public access')
            # Diagnostic settings policies name their resource type, such as Public IP addresses,
            # and cost policies find unused ones.
            NotMatch    = @('logging by category group for', 'unused public IP')
            Description = $true
        }
        @{
            Id          = 'private-link'
            Label       = 'Private Link'
            Match       = @('private ?link', 'private endpoints?', 'private DNS')
            NotMatch    = @()
            Description = $true
        }
        @{
            Id          = 'local-auth'
            Label       = 'Local authentication'
            Match       = @('local auth', 'local (admin(istrator)?|user) accounts?', 'shared key', 'access keys?', 'key[- ]based auth', '\bSAS\b', 'admin user', 'basic auth', 'username and password')
            NotMatch    = @()
            Description = $true
        }
        @{
            Id          = 'identity'
            Label       = 'Entra ID and managed identity'
            Match       = @('managed identit', 'Microsoft Entra', 'Azure Active Directory', '\bAAD\b', '\bEntra\b', 'Azure AD\b', '\bRBAC\b')
            NotMatch    = @('logging by category group for')
            Description = $false
        }
        @{
            Id          = 'encryption'
            Label       = 'Customer-managed keys'
            Match       = @('customer[- ]managed keys?', '\bCMKs?\b', 'double encryption', 'infrastructure encryption', 'encryption at host', 'encryption at rest', 'disk encryption', 'transparent data encryption', '\bTDE\b', 'your own key', '\bBYOK\b')
            NotMatch    = @()
            Description = $true
        }
        @{
            Id          = 'tls'
            Label       = 'TLS and HTTPS'
            Match       = @('\bTLS\b', '\bHTTPS\b', 'secure transfer', '\bSSL\b', '\bFTPS\b', 'in transit', 'secure (connections|transport)', 'SMB3? (channel )?encryption')
            NotMatch    = @()
            Description = $true
        }
        @{
            Id          = 'logging'
            Label       = 'Logging and diagnostics'
            Match       = @('diagnostic settings?', 'diagnostic logs?', 'resource logs?', 'Log Analytics', 'activity log', 'auditing', 'audit logs?', 'flow logs?', 'logging', 'log (connections|disconnections|checkpoints|duration)')
            NotMatch    = @()
            Description = $false
        }
        @{
            Id          = 'defender'
            Label       = 'Microsoft Defender'
            Match       = @('\bDefender\b', 'Advanced Threat Protection', 'vulnerability assessment', 'Security Center')
            NotMatch    = @()
            Description = $false
        }
        @{
            Id          = 'resilience'
            Label       = 'Backup and resilience'
            Match       = @('backup', 'geo[- ]redundan', 'zone[- ]redundan', 'zone resilient', 'availability zones?', 'soft[- ]?delete', 'purge protection', 'deletion protection', 'immutab', 'site recovery', 'disaster recovery', 'resource lock', 'delete lock')
            NotMatch    = @()
            Description = $true
        }
        @{
            Id          = 'allowed-values'
            Label       = 'Allowed locations, types and SKUs'
            Match       = @('allowed (\w+ ){0,3}(locations?|regions?|types?|SKUs?|sizes?|images?|publishers?|versions?)', 'not allowed (\w+ ){0,3}(locations?|types?|SKUs?)', 'locations? (is|are) (allowed|restricted)', 'restrict (the )?(locations?|regions?|SKUs?|sizes?)', '(in|outside( of)?) (the |an? )?allow ?list', 'allow ?listed (\w+ ){0,2}locations?')
            NotMatch    = @()
            Description = $true
        }
        @{
            Id          = 'tags'
            Label       = 'Tags'
            Match       = @('\btags?\b')
            # A tag that chooses which resources a policy applies to isn't what it is about.
            NotMatch    = @('(with|without) (a|the) (given|selected|specified) tag', 'tagged', 'based on (a )?tag', 'image tag')
            Description = $false
        }
    )
    Presets = @(
        @{ Id = 'close-public-access'; Label = 'Close public access'; Goal = 'public-access'; Effects = @('Deny', 'Modify', 'Audit') }
        @{ Id = 'turn-off-local-auth'; Label = 'Turn off keys and local accounts'; Goal = 'local-auth'; Effects = @('Deny', 'Modify', 'Audit') }
        @{ Id = 'require-tls'; Label = 'Require TLS'; Goal = 'tls'; Effects = @('Deny', 'Modify', 'Append', 'Audit') }
        @{ Id = 'deploy-private-endpoints'; Label = 'Deploy private endpoints and DNS'; Goal = 'private-link'; Effects = @('DeployIfNotExists') }
        @{ Id = 'deploy-diagnostic-settings'; Label = 'Deploy diagnostic settings'; Goal = 'logging'; Effects = @('DeployIfNotExists') }
        @{ Id = 'enable-defender'; Label = 'Enable Defender plans'; Goal = 'defender'; Effects = @('DeployIfNotExists') }
        @{ Id = 'add-tags'; Label = 'Add or inherit tags'; Goal = 'tags'; Effects = @('Modify', 'Append') }
    )
}
