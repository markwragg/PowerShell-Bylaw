# Behaviour tests for key-vault-deploy-diagnostics.bylaw.ps1 (ADR-0038): a DeployIfNotExists
# policy, so each test gives the vault's related resources, its diagnostic settings, with -Related.

BeforeAll {
    # In your own project: Import-Module Bylaw -Force. The examples use this repository's source.
    Import-Module (Join-Path $PSScriptRoot '../../src/Bylaw.psd1') -Force

    $script:Policy = Build-Bylaw (Join-Path $PSScriptRoot 'key-vault-deploy-diagnostics.bylaw.ps1') -PassThru
    $script:Workspace = '/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-logs/providers/Microsoft.OperationalInsights/workspaces/law-audit'
    # The policy's WorkspaceId parameter has no default, so every test gives it.
    $script:Assignment = @{ WorkspaceId = $Workspace }

    $script:VaultId = '/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-app/providers/Microsoft.KeyVault/vaults/kv-app'
    $script:Vault = @{ type = 'Microsoft.KeyVault/vaults'; name = 'kv-app'; location = 'westeurope'; id = $VaultId; properties = @{ enableRbacAuthorization = $true } }

    function script:New-DiagnosticSetting {
        # A diagnostic setting on a vault: an extension resource, whose id is under the vault's.
        param([string] $On = $VaultId, [string] $WorkspaceId = $Workspace, [string] $CategoryGroup = 'audit', [bool] $Enabled = $true)
        @{
            type       = 'Microsoft.Insights/diagnosticSettings'
            name       = 'send-to-law'
            id         = "$On/providers/Microsoft.Insights/diagnosticSettings/send-to-law"
            properties = @{ workspaceId = $WorkspaceId; logs = @(@{ categoryGroup = $CategoryGroup; enabled = $Enabled }) }
        }
    }
}

Describe 'A key vault' {
    It 'complies when a diagnostic setting sends audit logs to the workspace' {
        $Vault | Should -BeCompliantWith $Policy -Parameters $Assignment -Related (New-DiagnosticSetting)
    }

    It 'complies when the setting sends allLogs, which includes audit' {
        $Vault | Should -BeCompliantWith $Policy -Parameters $Assignment -Related (New-DiagnosticSetting -CategoryGroup 'allLogs')
    }

    It 'gets a deployment when it has no diagnostic settings' {
        $Vault | Should -ViolatePolicy $Policy -Parameters $Assignment -Related @()
    }

    It 'gets a deployment when its setting sends to another workspace' {
        $Vault | Should -ViolatePolicy $Policy -Parameters $Assignment -Related (New-DiagnosticSetting -WorkspaceId "$Workspace-old")
    }

    It 'gets a deployment when its setting has audit logs turned off' {
        $Vault | Should -ViolatePolicy $Policy -Parameters $Assignment -Related (New-DiagnosticSetting -Enabled $false)
    }

    It 'gets a deployment when only another vault has the setting' {
        $other = $VaultId.Replace('kv-app', 'kv-other')
        $Vault | Should -ViolatePolicy $Policy -Parameters $Assignment -Related (New-DiagnosticSetting -On $other)
    }

    It 'complies when one of several settings is right' {
        $settings = (New-DiagnosticSetting -WorkspaceId "$Workspace-old"), (New-DiagnosticSetting)
        $Vault | Should -BeCompliantWith $Policy -Parameters $Assignment -Related $settings
    }

    It 'is only reported, not deployed to, when the assignment chooses AuditIfNotExists' {
        $result = Test-BylawCompliance -Policy $Policy -Resource $Vault -Parameters @{ WorkspaceId = $Workspace; Effect = 'AuditIfNotExists' } -Related @()
        $result.Result | Should -Be 'NonCompliant'
        $result.Reason | Should -BeLike '*reports the resource as non-compliant*'
    }

    It 'can''t be decided without its related resources' {
        (Test-BylawCompliance -Policy $Policy -Resource $Vault -Parameters $Assignment).Result | Should -Be 'Inconclusive'
    }
}
