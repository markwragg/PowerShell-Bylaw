# Behaviour tests for storage-protect-from-deletion.bylaw.ps1 (ADR-0038): a DenyAction policy, so
# "violates" means Azure denies a request to delete the storage account, and reports it as
# protected. The tests can't check -CascadeBehavior, which acts on the resource group.

BeforeAll {
    # In your own project: Import-Module Bylaw -Force. The examples use this repository's source.
    Import-Module (Join-Path $PSScriptRoot '../../src/Bylaw.psd1') -Force

    $script:Policy = Build-Bylaw (Join-Path $PSScriptRoot 'storage-protect-from-deletion.bylaw.ps1') -PassThru

    function script:New-StorageAccount {
        param([hashtable] $Tags = @{})
        @{ type = 'Microsoft.Storage/storageAccounts'; name = 'sttest'; kind = 'StorageV2'; location = 'uksouth'; tags = $Tags }
    }
}

Describe 'A storage account' {
    It 'can''t be deleted when it is tagged protection=locked' {
        New-StorageAccount -Tags @{ protection = 'locked' } | Should -ViolatePolicy $Policy
    }

    It 'can be deleted when its protection tag is <Value>' -ForEach @(
        @{ Value = 'unlocked' }
        @{ Value = '' }
    ) {
        New-StorageAccount -Tags @{ protection = $Value } | Should -BeCompliantWith $Policy
    }

    It 'can be deleted when it has no protection tag' {
        New-StorageAccount -Tags @{ env = 'prod' } | Should -BeCompliantWith $Policy
    }

    It 'says the effect is DenyAction' {
        (Test-BylawCompliance -Policy $Policy -Resource (New-StorageAccount)).Effect | Should -Be 'DenyAction'
    }
}

Describe 'Another resource tagged protection=locked' {
    It 'is not affected' {
        @{ type = 'Microsoft.KeyVault/vaults'; name = 'kv-test'; location = 'uksouth'; tags = @{ protection = 'locked' } } | Should -NotApplyTo $Policy
    }
}
