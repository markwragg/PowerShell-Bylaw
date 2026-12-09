# Behaviour tests for public-network-access.bylaw.ps1 (ADR-0038): the file builds one policy for
# each service, and an initiative of them. The tests run the same cases against each policy.

BeforeAll {
    # In your own project: Import-Module Bylaw -Force. The examples use this repository's source.
    Import-Module (Join-Path $PSScriptRoot '../../src/Bylaw.psd1') -Force

    $script:Results = Build-Bylaw (Join-Path $PSScriptRoot 'public-network-access.bylaw.ps1') -PassThru
}

Describe 'public-network-access-<Name>' -ForEach @(
    @{ Name = 'key-vault'; Type = 'Microsoft.KeyVault/vaults' }
    @{ Name = 'sql-server'; Type = 'Microsoft.Sql/servers' }
    @{ Name = 'cosmos-db'; Type = 'Microsoft.DocumentDB/databaseAccounts' }
    @{ Name = 'container-registry'; Type = 'Microsoft.ContainerRegistry/registries' }
) {
    BeforeAll {
        $script:policy = $Results | Where-Object Name -EQ "public-network-access-$Name"
        $script:resource = { param($Access) @{ type = $Type; name = 'res1'; location = 'uksouth'; properties = @{ publicNetworkAccess = $Access } } }
    }

    It 'complies with public network access disabled' {
        & $resource 'Disabled' | Should -BeCompliantWith $policy
    }

    It 'is denied with public network access enabled' {
        & $resource 'Enabled' | Should -ViolatePolicy $policy
    }

    It 'is denied when public network access isn''t set, as the service then allows it' {
        @{ type = $Type; name = 'res1'; location = 'uksouth'; properties = @{} } | Should -ViolatePolicy $policy
    }

    It 'isn''t checked when the assignment disables it' {
        & $resource 'Enabled' | Should -NotApplyTo $policy -Parameters @{ Effect = 'Disabled' }
    }
}
