# Behaviour tests for storage-require-secure-transfer.bylaw.ps1 (ADR-0038): example storage
# accounts against the policy, with its default parameters and with an assignment's own.

BeforeAll {
    # In your own project: Import-Module Bylaw -Force. The examples use this repository's source.
    Import-Module (Join-Path $PSScriptRoot '../../src/Bylaw.psd1') -Force

    $script:Policy = Build-Bylaw (Join-Path $PSScriptRoot 'storage-require-secure-transfer.bylaw.ps1') -PassThru

    function script:New-StorageAccount {
        # A storage account that meets the policy, with the properties given changed.
        param([hashtable] $Properties = @{})
        $settings = @{ supportsHttpsTrafficOnly = $true; minimumTlsVersion = 'TLS1_2'; allowBlobPublicAccess = $false }
        foreach ($key in $Properties.Keys) { $settings[$key] = $Properties[$key] }
        @{ type = 'Microsoft.Storage/storageAccounts'; name = 'sttest'; kind = 'StorageV2'; location = 'westeurope'; properties = $settings }
    }
}

Describe 'A storage account' {
    It 'complies with HTTPS only, TLS 1.2 and no anonymous blob access' {
        New-StorageAccount | Should -BeCompliantWith $Policy
    }

    It 'is audited when it allows HTTP' {
        New-StorageAccount -Properties @{ supportsHttpsTrafficOnly = $false } | Should -ViolatePolicy $Policy
    }

    It 'is audited with TLS <Version>' -ForEach @(
        @{ Version = 'TLS1_0' }
        @{ Version = 'TLS1_1' }
    ) {
        New-StorageAccount -Properties @{ minimumTlsVersion = $Version } | Should -ViolatePolicy $Policy
    }

    It 'is audited when it allows anonymous blob access' {
        New-StorageAccount -Properties @{ allowBlobPublicAccess = $true } | Should -ViolatePolicy $Policy
    }

    It 'complies without allowBlobPublicAccess, as -IfPresent lets it be missing' {
        $account = New-StorageAccount
        $account.properties.Remove('allowBlobPublicAccess')
        $account | Should -BeCompliantWith $Policy
    }

    It 'is audited without a minimum TLS version, since the policy requires one from the list' {
        $account = New-StorageAccount
        $account.properties.Remove('minimumTlsVersion')
        $account | Should -ViolatePolicy $Policy
    }

    It 'is audited with TLS 1.2 when the assignment allows only TLS 1.3' {
        New-StorageAccount | Should -ViolatePolicy $Policy -Parameters @{ AllowedTlsVersions = @('TLS1_3') }
    }

    It 'shows which condition failed, and the value it read' {
        $result = Test-BylawCompliance -Policy $Policy -Resource (New-StorageAccount -Properties @{ minimumTlsVersion = 'TLS1_0' })
        $result.Result | Should -Be 'NonCompliant'
        $failed = @($result.Trace | Where-Object { $_.State -eq 'True' -and $_.Condition -like '*minimumTlsVersion*' })
        $failed[0].Value | Should -Be "'TLS1_0'"
    }

    It 'isn''t checked when the assignment disables the policy' {
        New-StorageAccount -Properties @{ supportsHttpsTrafficOnly = $false } | Should -NotApplyTo $Policy -Parameters @{ Effect = 'Disabled' }
    }

    It 'is the only type the policy applies to' {
        @{ type = 'Microsoft.KeyVault/vaults'; name = 'kv-test'; properties = @{} } | Should -NotApplyTo $Policy
    }
}
