# Behaviour tests for key-vault-require-recovery.bylaw.ps1 (ADR-0038): purge protection, and the
# retention days, which -IfPresent lets a vault leave out.

BeforeAll {
    # In your own project: Import-Module Bylaw -Force. The examples use this repository's source.
    Import-Module (Join-Path $PSScriptRoot '../../src/Bylaw.psd1') -Force

    $script:Policy = Build-Bylaw (Join-Path $PSScriptRoot 'key-vault-require-recovery.bylaw.ps1') -PassThru

    function script:New-KeyVault {
        # A key vault with purge protection and 90 days' retention, with the properties given changed.
        param([hashtable] $Properties = @{})
        $settings = @{ enablePurgeProtection = $true; enableSoftDelete = $true; softDeleteRetentionInDays = 90 }
        foreach ($key in $Properties.Keys) { $settings[$key] = $Properties[$key] }
        @{ type = 'Microsoft.KeyVault/vaults'; name = 'kv-app'; location = 'uksouth'; properties = $settings }
    }
}

Describe 'A key vault' {
    It 'complies with purge protection and 90 days'' retention' {
        New-KeyVault | Should -BeCompliantWith $Policy
    }

    It 'is audited without purge protection' {
        New-KeyVault -Properties @{ enablePurgeProtection = $false } | Should -ViolatePolicy $Policy
    }

    It 'is audited when purge protection isn''t set at all' {
        $vault = New-KeyVault
        $vault.properties.Remove('enablePurgeProtection')
        $vault | Should -ViolatePolicy $Policy
    }

    It 'is audited when it keeps deleted vaults for 7 days' {
        New-KeyVault -Properties @{ softDeleteRetentionInDays = 7 } | Should -ViolatePolicy $Policy
    }

    It 'complies without a retention period, which Azure then sets to 90 days' {
        $vault = New-KeyVault
        $vault.properties.Remove('softDeleteRetentionInDays')
        $vault | Should -BeCompliantWith $Policy
    }

    It 'is audited with 90 days when the assignment asks for more' {
        New-KeyVault | Should -ViolatePolicy $Policy -Parameters @{ MinimumRetentionDays = 180 }
    }
}
