# Behaviour tests for storage-set-minimum-tls.bylaw.ps1 (ADR-0038): a Modify policy, so "violates"
# means Azure would remediate the account. The tests can't check the account Modify produces.

BeforeAll {
    # In your own project: Import-Module Bylaw -Force. The examples use this repository's source.
    Import-Module (Join-Path $PSScriptRoot '../../src/Bylaw.psd1') -Force

    $script:Policy = Build-Bylaw (Join-Path $PSScriptRoot 'storage-set-minimum-tls.bylaw.ps1') -PassThru

    function script:New-StorageAccount {
        param([string] $Tls)
        $properties = @{}
        if ($Tls) { $properties.minimumTlsVersion = $Tls }
        @{ type = 'Microsoft.Storage/storageAccounts'; name = 'sttest'; kind = 'StorageV2'; location = 'uksouth'; properties = $properties }
    }
}

Describe 'A storage account' {
    It 'is left alone with TLS 1.2' {
        New-StorageAccount -Tls 'TLS1_2' | Should -BeCompliantWith $Policy
    }

    It 'is remediated with <Tls>' -ForEach @(
        @{ Tls = 'TLS1_0' }
        @{ Tls = 'TLS1_1' }
    ) {
        New-StorageAccount -Tls $Tls | Should -ViolatePolicy $Policy
    }

    It 'is remediated without a minimum TLS version' {
        New-StorageAccount | Should -ViolatePolicy $Policy
    }

    It 'says the effect is Modify' {
        (Test-BylawCompliance -Policy $Policy -Resource (New-StorageAccount -Tls 'TLS1_0')).Effect | Should -Be 'Modify'
    }

    It 'isn''t remediated when the assignment disables it' {
        New-StorageAccount -Tls 'TLS1_0' | Should -NotApplyTo $Policy -Parameters @{ Effect = 'Disabled' }
    }
}
