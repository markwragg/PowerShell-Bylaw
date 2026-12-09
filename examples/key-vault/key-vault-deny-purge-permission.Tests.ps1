# Behaviour tests for key-vault-deny-purge-permission.bylaw.ps1 (ADR-0038): key vaults whose access
# policies grant purge on keys, secrets or certificates, read with nested Each.

BeforeAll {
    # In your own project: Import-Module Bylaw -Force. The examples use this repository's source.
    Import-Module (Join-Path $PSScriptRoot '../../src/Bylaw.psd1') -Force

    $script:Policy = Build-Bylaw (Join-Path $PSScriptRoot 'key-vault-deny-purge-permission.bylaw.ps1') -PassThru

    function script:New-AccessPolicy {
        param([string[]] $Keys = @('get', 'list'), [string[]] $Secrets = @('get', 'list'), [string[]] $Certificates = @('get'))
        @{
            tenantId    = '00000000-0000-0000-0000-000000000000'
            objectId    = '11111111-1111-1111-1111-111111111111'
            permissions = @{ keys = $Keys; secrets = $Secrets; certificates = $Certificates }
        }
    }

    function script:New-KeyVault {
        param([object[]] $AccessPolicies = @((New-AccessPolicy)))
        @{ type = 'Microsoft.KeyVault/vaults'; name = 'kv-app'; location = 'uksouth'; properties = @{ accessPolicies = $AccessPolicies } }
    }
}

Describe 'A key vault' {
    It 'complies when no access policy grants purge' {
        New-KeyVault | Should -BeCompliantWith $Policy
    }

    It 'is denied when an access policy grants purge on <What>' -ForEach @(
        @{ What = 'keys'; Grant = @{ Keys = @('get', 'purge') } }
        @{ What = 'secrets'; Grant = @{ Secrets = @('get', 'purge') } }
        @{ What = 'certificates'; Grant = @{ Certificates = @('purge') } }
    ) {
        New-KeyVault -AccessPolicies (New-AccessPolicy), (New-AccessPolicy @Grant) | Should -ViolatePolicy $Policy
    }

    It 'complies with no access policies, such as one that uses Azure RBAC' {
        New-KeyVault -AccessPolicies @() | Should -BeCompliantWith $Policy
    }

    It 'complies with access policies that leave a permission list out' {
        $accessPolicy = New-AccessPolicy
        $accessPolicy.permissions.Remove('certificates')
        New-KeyVault -AccessPolicies $accessPolicy | Should -BeCompliantWith $Policy
    }
}
