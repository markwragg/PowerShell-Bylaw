# Behaviour tests for storage-delete-from-trusted-network.bylaw.ps1 (ADR-0038, ADR-0044): a
# DenyAction policy, so "violates" means Azure denies a request to delete the storage account. The
# address the request comes from is given with -RequestContext.

BeforeAll {
    # In your own project: Import-Module Bylaw -Force. The examples use this repository's source.
    Import-Module (Join-Path $PSScriptRoot '../../src/Bylaw.psd1') -Force

    $script:Policy = Build-Bylaw (Join-Path $PSScriptRoot 'storage-delete-from-trusted-network.bylaw.ps1') -PassThru
    $script:Account = @{ type = 'Microsoft.Storage/storageAccounts'; name = 'sttest'; kind = 'StorageV2'; location = 'uksouth' }
}

Describe 'Deleting a storage account' {
    It 'is allowed from <Address>, in <Range>' -ForEach @(
        @{ Address = '203.0.113.5'; Range = '203.0.113.0/24' }
        @{ Address = '198.51.100.10'; Range = 'the first address of 198.51.100.10-198.51.100.20' }
        @{ Address = '198.51.100.20'; Range = 'the last address of 198.51.100.10-198.51.100.20' }
        @{ Address = '2001:db8:1::5'; Range = '2001:db8::/32' }
    ) {
        $Account | Should -BeCompliantWith $Policy -RequestContext @{ clientIpAddress = $Address }
    }

    It 'is denied from <Address>, outside every range' -ForEach @(
        @{ Address = '203.0.114.1' }
        @{ Address = '198.51.100.21' }
        @{ Address = '2001:db9::1' }
    ) {
        $Account | Should -ViolatePolicy $Policy -RequestContext @{ clientIpAddress = $Address }
    }

    It 'says the effect is DenyAction' {
        (Test-BylawCompliance -Policy $Policy -Resource $Account -RequestContext @{ clientIpAddress = '192.0.2.1' }).Effect | Should -Be 'DenyAction'
    }
}

Describe 'Deleting another resource' {
    It 'is not affected' {
        @{ type = 'Microsoft.KeyVault/vaults'; name = 'kv-test'; location = 'uksouth' } |
            Should -NotApplyTo $Policy -RequestContext @{ clientIpAddress = '192.0.2.1' }
    }
}
