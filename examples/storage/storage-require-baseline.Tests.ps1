# Behaviour tests for storage-require-baseline.bylaw.ps1 (ADR-0038): the policy's requirements come
# from a list in the file, and a storage account breaking any one of them is denied.

BeforeAll {
    # In your own project: Import-Module Bylaw -Force. The examples use this repository's source.
    Import-Module (Join-Path $PSScriptRoot '../../src/Bylaw.psd1') -Force

    $script:Policy = Build-Bylaw (Join-Path $PSScriptRoot 'storage-require-baseline.bylaw.ps1') -PassThru

    function script:New-StorageAccount {
        # A storage account that meets the baseline, with the properties given changed.
        param([hashtable] $Properties = @{})
        $settings = @{ minimumTlsVersion = 'TLS1_2'; supportsHttpsTrafficOnly = $true; allowBlobPublicAccess = $false }
        foreach ($key in $Properties.Keys) { $settings[$key] = $Properties[$key] }
        @{ type = 'Microsoft.Storage/storageAccounts'; name = 'sttest'; kind = 'StorageV2'; location = 'uksouth'; properties = $settings }
    }
}

Describe 'A storage account' {
    It 'complies with the baseline' {
        New-StorageAccount | Should -BeCompliantWith $Policy
    }

    It 'is denied when <Because>' -ForEach @(
        @{ Because = 'it allows TLS 1.0'; Properties = @{ minimumTlsVersion = 'TLS1_0' } }
        @{ Because = 'it allows HTTP'; Properties = @{ supportsHttpsTrafficOnly = $false } }
        @{ Because = 'blobs can be made public'; Properties = @{ allowBlobPublicAccess = $true } }
    ) {
        New-StorageAccount -Properties $Properties | Should -ViolatePolicy $Policy -Because $Because
    }

    It 'is denied with TLS 1.3, since the baseline names TLS 1.2 exactly' {
        New-StorageAccount -Properties @{ minimumTlsVersion = 'TLS1_3' } | Should -ViolatePolicy $Policy
    }
}
