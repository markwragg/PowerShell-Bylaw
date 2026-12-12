# The conversion gallery's sources (ADR-0050), converted by ./build/build.ps1 -Task Gallery.
#
# Each is a repository at a pinned commit, and the folders read from it, relative to its root. A
# remote source is downloaded as one archive of that commit and checked to be MIT licensed before
# anything is read. Moving a pin is a reviewed change to this file.
#
#   Name         The source's id: its entries are at /gallery/<Name>/<entry>/.
#   Title        How pages name it.
#   Repository   owner/repo on GitHub.
#   Commit       The pinned commit, in full.
#   Path         For a source already in this repository, its folder; no download.
#   Folders      The folders to read, relative to the repository's root.
#   Layout       How definitions are laid out: Files (one definition per .json file) or Folders
#                (Community Policy's azurepolicy.json and azurepolicyset.json, a folder each).
#   Exclude      Paths, relative to the root, left out of the gallery, as regular expressions.
#   Url          The address of a definition's source, with {path} for its path from the root.
#   Tests        $true to write behaviour tests for each policy with New-BylawTest, run them, and
#                show them on its page. About a second a policy, on each processor.
@{
    Sources = @(
        @{
            Name       = 'builtin'
            Title      = 'Azure built-in policies'
            Repository = 'Azure/azure-policy'
            Commit     = 'f00a11fea9d0ed9db48f9eed7d1fa04ff7a9810e'
            Folders    = @('built-in-policies/policyDefinitions', 'built-in-policies/policySetDefinitions')
            Layout     = 'Files'
            # Copies for Azure Government; the gallery shows the public cloud.
            Exclude    = @('/Azure Government/')
            Url        = 'https://github.com/Azure/azure-policy/blob/f00a11fea9d0ed9db48f9eed7d1fa04ff7a9810e/{path}'
            Tests      = $true
        }
        @{
            Name       = 'community'
            Title      = 'Azure Community Policy'
            Repository = 'Azure/Community-Policy'
            Commit     = 'ca750913f24f33a50e285a2a294e682ca4e1c679'
            Folders    = @('policyDefinitions', 'policySetDefinitions')
            Layout     = 'Folders'
            Exclude    = @()
            Url        = 'https://github.com/Azure/Community-Policy/blob/ca750913f24f33a50e285a2a294e682ca4e1c679/{path}'
            Tests      = $true
        }
        @{
            Name       = 'alz'
            Title      = 'Azure Landing Zones Library'
            Repository = 'Azure/Azure-Landing-Zones-Library'
            Commit     = '3ac1ed6753a709b90b9c29b40262d60ae11d6bf3'
            # The pinned copy in tests/Alz (ADR-0042), so the commit is the one its notice records.
            Path       = 'tests/Alz'
            Folders    = @('policy_definitions', 'policy_set_definitions')
            Layout     = 'Files'
            Exclude    = @()
            Url        = 'https://github.com/Azure/Azure-Landing-Zones-Library/blob/3ac1ed6753a709b90b9c29b40262d60ae11d6bf3/platform/alz/{path}'
            Tests      = $true
        }
        @{
            Name       = 'azpolicyfactory'
            Title      = 'AzPolicyFactory'
            Repository = 'Azure/AzPolicyFactory'
            Commit     = '12ca5a90a26cf667fa34ce9bb26252c1755e037b'
            # One definition per file, named pol-* and polset-*. Its initiatives name their members
            # with a {policyLocationResourceId} token its pipeline replaces, read as their definition
            # scope (BYL6017).
            Folders    = @('policyDefinitions', 'policyInitiatives')
            Layout     = 'Files'
            Exclude    = @()
            Url        = 'https://github.com/Azure/AzPolicyFactory/blob/12ca5a90a26cf667fa34ce9bb26252c1755e037b/{path}'
            Tests      = $true
        }
    )
}
