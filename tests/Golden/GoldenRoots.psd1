# Golden folders, relative to the repository root, and the format each is built in (ADR-0009).
# DefinitionScope, when set, is passed to Build-Bylaw for plain JSON initiatives (ADR-0035);
# examples sets its own in examples/bylaw.json, as a project would.
# Read by tests/Golden/Golden.Tests.ps1 and by ./build/build.ps1 -Task UpdateGolden.
@{
    Roots = @(
        @{ Path = 'examples'; Format = 'PlainJson' }
        @{ Path = 'tests/Golden'; Format = 'Epac' }
        @{ Path = 'tests/GoldenPlainJson'; Format = 'PlainJson'; DefinitionScope = '/providers/Microsoft.Management/managementGroups/golden' }
        # Bicep files (ADR-0064), whose initiatives need no definition scope.
        @{ Path = 'tests/GoldenBicep'; Format = 'Bicep' }
    )
}
