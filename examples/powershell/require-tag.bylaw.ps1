# Tag policies built with a helper function from another file, with if choosing what each policy
# checks and which resources it leaves out. Add-TagRequirement, in tag-rules.ps1, writes the Require
# block, so every tag policy checks its tag the same way.
. (Join-Path $PSScriptRoot 'tag-rules.ps1')

$tags = @(
    # Network watchers are created by Azure, not by people, so they don't get a cost center.
    @{ Name = 'CostCenter'; Effect = 'Deny'; Exempt = @('Microsoft.Network/networkWatchers') }
    @{ Name = 'Environment'; Effect = 'Deny'; AllowedValues = @('Production', 'Test', 'Development') }
    @{ Name = 'Owner'; Effect = 'Audit' }
)

foreach ($tag in $tags) {
    $verb = if ($tag.Effect -eq 'Deny') { 'Denies' } else { 'Audits' }

    Policy "require-tag-$($tag.Name.ToLowerInvariant())" {

        Properties @{
            DisplayName = "Resources should have a valid $($tag.Name) tag"
            Description = "$verb resources without a valid $($tag.Name) tag."
            Category    = 'Tags'
            Version     = '1.0.0'
            Mode        = 'Indexed'
        }

        Resource * {
            # Only a tag with exempt types gets a When; the others apply to every resource.
            if ($tag.Exempt) {
                When {
                    Field type | Must -Not -BeIn $tag.Exempt
                }
            }

            Add-TagRequirement -Tag $tag
        }

        Effect $tag.Effect
    }
}
