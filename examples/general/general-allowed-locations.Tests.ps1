# Behaviour tests for general-allowed-locations.bylaw.ps1 (ADR-0038): resources in and out of the
# allowed locations, with the default list and an assignment's own.

BeforeAll {
    # In your own project: Import-Module Bylaw -Force. The examples use this repository's source.
    Import-Module (Join-Path $PSScriptRoot '../../src/Bylaw.psd1') -Force

    $script:Policy = Build-Bylaw (Join-Path $PSScriptRoot 'general-allowed-locations.bylaw.ps1') -PassThru

    function script:New-Resource {
        param([string] $Location, [string] $Type = 'Microsoft.Storage/storageAccounts')
        @{ type = $Type; name = 'res1'; location = $Location; properties = @{} }
    }
}

Describe 'A resource' {
    It 'complies in <Location>' -ForEach @(
        @{ Location = 'uksouth' }
        @{ Location = 'ukwest' }
    ) {
        New-Resource -Location $Location | Should -BeCompliantWith $Policy
    }

    It 'is denied in westeurope' {
        New-Resource -Location 'westeurope' | Should -ViolatePolicy $Policy
    }

    It 'of any type is checked' {
        New-Resource -Location 'eastus' -Type 'Microsoft.KeyVault/vaults' | Should -ViolatePolicy $Policy
    }

    It 'complies in westeurope when the assignment allows it' {
        New-Resource -Location 'westeurope' | Should -BeCompliantWith $Policy -Parameters @{ AllowedLocations = @('westeurope') }
    }

    It 'in uksouth is denied when the assignment allows only westeurope' {
        New-Resource -Location 'uksouth' | Should -ViolatePolicy $Policy -Parameters @{ AllowedLocations = @('westeurope') }
    }
}

Describe 'A global resource' {
    It 'isn''t affected' {
        New-Resource -Location 'global' -Type 'Microsoft.Network/frontDoors' | Should -BeCompliantWith $Policy
    }
}
