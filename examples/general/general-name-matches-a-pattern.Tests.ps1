# Behaviour tests for general-name-matches-a-pattern.bylaw.ps1 (ADR-0038): a policy for every
# resource type, whose value count goes through the patterns the assignment gives.

BeforeAll {
    # In your own project: Import-Module Bylaw -Force. The examples use this repository's source.
    Import-Module (Join-Path $PSScriptRoot '../../src/Bylaw.psd1') -Force

    $script:Policy = Build-Bylaw (Join-Path $PSScriptRoot 'general-name-matches-a-pattern.bylaw.ps1') -PassThru

    function script:New-Resource {
        param([string] $Name, [string] $Type = 'Microsoft.Storage/storageAccounts')
        @{ type = $Type; name = $Name; location = 'westeurope'; properties = @{} }
    }
}

Describe 'A resource''s name' {
    It '<Name> matches one of the default patterns' -ForEach @(
        @{ Name = 'stlogs001' }
        @{ Name = 'rg-app' }
    ) {
        New-Resource -Name $Name | Should -BeCompliantWith $Policy
    }

    It '<Name> matches none of them' -ForEach @(
        @{ Name = 'logs001' }
        @{ Name = 'kv-app' }
    ) {
        New-Resource -Name $Name | Should -ViolatePolicy $Policy
    }

    It 'is checked on every resource type' {
        New-Resource -Name 'myvault' -Type 'Microsoft.KeyVault/vaults' | Should -ViolatePolicy $Policy
    }

    It 'matches the patterns the assignment gives instead' {
        $assignment = @{ NamePatterns = @('kv-*', 'vnet-*') }
        New-Resource -Name 'kv-app' -Type 'Microsoft.KeyVault/vaults' | Should -BeCompliantWith $Policy -Parameters $assignment
        New-Resource -Name 'stlogs001' | Should -ViolatePolicy $Policy -Parameters $assignment
    }
}
