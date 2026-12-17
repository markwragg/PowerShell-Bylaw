# Behaviour tests for storage-set-minimum-tls.bylaw.ps1 (ADR-0038, ADR-0069): a Modify policy, so a
# violation is one Azure remediates, and Should -BeRemediatedBy checks the account it produces.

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

    # The operation's condition reads the request's API version.
    $script:Request = @{ apiVersion = '2023-05-01' }
}

Describe 'A storage account' {
    It 'is left alone with TLS 1.2' {
        New-StorageAccount -Tls 'TLS1_2' | Should -BeCompliantWith $Policy -RequestContext $Request
    }

    It 'is remediated with <Tls>' -ForEach @(
        @{ Tls = 'TLS1_0' }
        @{ Tls = 'TLS1_1' }
    ) {
        New-StorageAccount -Tls $Tls | Should -BeRemediatedBy $Policy -RequestContext $Request
    }

    It 'is remediated without a minimum TLS version' {
        New-StorageAccount | Should -BeRemediatedBy $Policy -RequestContext $Request
    }

    It 'is set to TLS 1.2' {
        $result = Test-BylawCompliance -Policy $Policy -Resource (New-StorageAccount -Tls 'TLS1_0') -RequestContext $Request
        $result.Remediated.properties.minimumTlsVersion | Should -Be 'TLS1_2'
    }

    It 'isn''t changed by a request with an API version before 2019-04-01' {
        $result = Test-BylawCompliance -Policy $Policy -Resource (New-StorageAccount -Tls 'TLS1_0') -RequestContext @{ apiVersion = '2018-11-01' }
        $result.Result | Should -Be 'NonCompliant'
        $result.Operations[0].State | Should -Be 'Skipped'
    }

    It 'says the effect is Modify' {
        (Test-BylawCompliance -Policy $Policy -Resource (New-StorageAccount -Tls 'TLS1_0') -RequestContext $Request).Effect | Should -Be 'Modify'
    }

    It 'isn''t remediated when the assignment disables it' {
        New-StorageAccount -Tls 'TLS1_0' | Should -NotApplyTo $Policy -Parameters @{ Effect = 'Disabled' } -RequestContext $Request
    }
}
