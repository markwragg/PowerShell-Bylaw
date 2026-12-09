# Behaviour tests for allowed-skus.bylaw.ps1 (ADR-0038): the file builds one policy for each
# resource type in allowed-skus.psd1, so the tests read the same data and test each policy.

BeforeDiscovery {
    $script:Types = (Import-PowerShellDataFile -Path (Join-Path $PSScriptRoot 'allowed-skus.psd1')).ResourceTypes
}

BeforeAll {
    # In your own project: Import-Module Bylaw -Force. The examples use this repository's source.
    Import-Module (Join-Path $PSScriptRoot '../../src/Bylaw.psd1') -Force

    $script:Policies = Build-Bylaw (Join-Path $PSScriptRoot 'allowed-skus.bylaw.ps1') -PassThru

    # An example resource of each type with a given SKU. Where the SKU is in the resource's JSON
    # differs by type: a Redis cache keeps it under properties, a storage account doesn't.
    $script:Examples = @{
        'virtual-machines' = { param($Sku) @{ type = 'Microsoft.Compute/virtualMachines'; name = 'vm1'; location = 'uksouth'; properties = @{ hardwareProfile = @{ vmSize = $Sku } } } }
        'storage-accounts' = { param($Sku) @{ type = 'Microsoft.Storage/storageAccounts'; name = 'st1'; location = 'uksouth'; kind = 'StorageV2'; sku = @{ name = $Sku }; properties = @{} } }
        'redis-caches'     = { param($Sku) @{ type = 'Microsoft.Cache/Redis'; name = 'redis1'; location = 'uksouth'; properties = @{ sku = @{ name = $Sku; family = 'C'; capacity = 1 } } } }
    }
}

Describe 'allowed-skus-<Name>' -ForEach $Types {
    BeforeAll {
        $script:entry = $_
        $script:policy = $Policies | Where-Object Name -EQ "allowed-skus-$($entry.Name)"
        $script:example = $Examples[$entry.Name]
    }

    It 'has an example resource here' {
        # A type added to allowed-skus.psd1 needs one in $Examples above.
        $example | Should -Not -BeNullOrEmpty
    }

    It 'complies with <Allowed>' {
        foreach ($sku in $entry.Allowed) {
            & $example $sku | Should -BeCompliantWith $policy
        }
    }

    It 'denies a SKU that isn''t allowed' {
        & $example 'Premium_Unlisted' | Should -ViolatePolicy $policy
    }

    It 'complies with a SKU the assignment allows' {
        & $example 'Premium_Unlisted' | Should -BeCompliantWith $policy -Parameters @{ AllowedSkus = @('Premium_Unlisted') }
    }

    It 'isn''t applied to another type' {
        @{ type = 'Microsoft.Web/sites'; name = 'app1'; properties = @{} } | Should -NotApplyTo $policy
    }
}
