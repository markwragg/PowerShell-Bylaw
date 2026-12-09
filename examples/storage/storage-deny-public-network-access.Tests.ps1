# Behaviour tests for storage-deny-public-network-access.bylaw.ps1 (ADR-0038): the kinds it
# applies to, public network access, and Each over the IP rules.

BeforeAll {
    # In your own project: Import-Module Bylaw -Force. The examples use this repository's source.
    Import-Module (Join-Path $PSScriptRoot '../../src/Bylaw.psd1') -Force

    $script:Policy = Build-Bylaw (Join-Path $PSScriptRoot 'storage-deny-public-network-access.bylaw.ps1') -PassThru

    function script:New-StorageAccount {
        # A private StorageV2 account, with the settings given changed.
        param([string] $Kind = 'StorageV2', [string] $Access = 'Disabled', [string[]] $IpRules = @())
        @{
            type       = 'Microsoft.Storage/storageAccounts'
            name       = 'sttest'
            kind       = $Kind
            location   = 'uksouth'
            properties = @{
                publicNetworkAccess = $Access
                networkAcls         = @{ defaultAction = 'Deny'; ipRules = @(foreach ($rule in $IpRules) { @{ value = $rule; action = 'Allow' } }) }
            }
        }
    }
}

Describe 'A <Kind> storage account' -ForEach @(
    @{ Kind = 'StorageV2' }
    @{ Kind = 'BlockBlobStorage' }
) {
    It 'complies with public network access disabled' {
        New-StorageAccount -Kind $Kind | Should -BeCompliantWith $Policy
    }

    It 'complies with IP rules for particular ranges' {
        New-StorageAccount -Kind $Kind -IpRules '203.0.113.0/24', '198.51.100.7' | Should -BeCompliantWith $Policy
    }

    It 'is denied with public network access enabled' {
        New-StorageAccount -Kind $Kind -Access 'Enabled' | Should -ViolatePolicy $Policy
    }

    It 'is denied with an allow-all IP rule' {
        New-StorageAccount -Kind $Kind -IpRules '203.0.113.0/24', '0.0.0.0/0' | Should -ViolatePolicy $Policy
    }
}

Describe 'Another kind of storage account' {
    It 'isn''t checked' {
        New-StorageAccount -Kind 'FileStorage' -Access 'Enabled' | Should -NotApplyTo $Policy
    }
}
