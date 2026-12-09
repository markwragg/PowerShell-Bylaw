# Behaviour tests for storage-append-secure-transfer.bylaw.ps1 (ADR-0038): an Append policy, so
# "violates" means Azure would add the field. The tests can't check the resource Append produces.

BeforeAll {
    # In your own project: Import-Module Bylaw -Force. The examples use this repository's source.
    Import-Module (Join-Path $PSScriptRoot '../../src/Bylaw.psd1') -Force

    $script:Policy = Build-Bylaw (Join-Path $PSScriptRoot 'storage-append-secure-transfer.bylaw.ps1') -PassThru

    function script:New-StorageAccount {
        param([hashtable] $Properties = @{})
        @{ type = 'Microsoft.Storage/storageAccounts'; name = 'sttest'; kind = 'StorageV2'; location = 'uksouth'; properties = $Properties }
    }
}

Describe 'A storage account' {
    It 'is left alone when it requires secure transfer' {
        New-StorageAccount -Properties @{ supportsHttpsTrafficOnly = $true } | Should -BeCompliantWith $Policy
    }

    It 'has secure transfer added when it allows HTTP' {
        New-StorageAccount -Properties @{ supportsHttpsTrafficOnly = $false } | Should -ViolatePolicy $Policy
    }

    It 'has secure transfer added when the request leaves it out' {
        New-StorageAccount | Should -ViolatePolicy $Policy
    }

    It 'says the effect is Append' {
        (Test-BylawCompliance -Policy $Policy -Resource (New-StorageAccount)).Effect | Should -Be 'Append'
    }
}
