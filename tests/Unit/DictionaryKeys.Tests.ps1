# Hashtables with a key named keys, values or count. In PowerShell, $hashtable.Keys reads such a key
# in place of the hashtable's own Keys, so Bylaw reads a dictionary's keys with .PSBase.Keys.
# A Key Vault access policy's permissions have keys, and a policy may name a parameter Keys.

BeforeAll {
    Import-Module -Name (Join-Path $PSScriptRoot '../../src/Bylaw.psd1') -Force
}

AfterAll {
    Remove-Module -Name Bylaw -Force -ErrorAction SilentlyContinue
}

Describe 'A key named keys, values or count' {
    It 'builds in a parameter name and metadata' {
        $file = Join-Path $TestDrive 'named.bylaw.ps1'
        @'
Policy 'named' {
    Properties @{ DisplayName = 'named'; Mode = 'Indexed'; Metadata = @{ keys = 'a'; values = 'b'; count = 'c'; other = 'd' } }
    Parameter Keys -Type String -Default 'TLS1_2'
    Parameter Values -Type Array -Default uksouth, ukwest
    Resource 'Microsoft.Storage/storageAccounts' {
        Require 'x' {
            Field minimumTlsVersion | Must -Be (Param Keys)
            Field location | Must -BeIn (Param Values)
        }
    }
    Effect Audit
}
'@ | Set-Content -LiteralPath $file
        $result = Build-Bylaw $file -PassThru -Format PlainJson -InformationAction SilentlyContinue
        $json = $result.Json | ConvertFrom-Json -AsHashtable
        @($json.properties.metadata.PSBase.Keys | Sort-Object) | Should -Be @('count', 'keys', 'other', 'values')
        @($json.properties.parameters.PSBase.Keys | Sort-Object) | Should -Be @('keys', 'values')
    }

    It 'converts in parameter names and metadata' {
        $file = Join-Path $TestDrive 'named.json'
        @{
            name       = 'named'
            properties = @{
                displayName = 'named'
                mode        = 'Indexed'
                metadata    = @{ keys = 'a'; values = 'b'; count = 'c' }
                parameters  = @{
                    keys   = @{ type = 'String'; defaultValue = 'TLS1_2' }
                    values = @{ type = 'String'; allowedValues = @('Audit', 'Disabled'); defaultValue = 'Audit' }
                    count  = @{ type = 'Array'; defaultValue = @('uksouth') }
                }
                policyRule  = @{
                    if   = @{ allOf = @(
                            @{ field = 'type'; equals = 'Microsoft.Storage/storageAccounts' }
                            @{ field = 'Microsoft.Storage/storageAccounts/minimumTlsVersion'; notEquals = "[parameters('keys')]" }
                            @{ field = 'location'; notIn = "[parameters('count')]" }
                        )
                    }
                    then = @{ effect = "[parameters('values')]" }
                }
            }
        } | ConvertTo-Json -Depth 20 | Set-Content -LiteralPath $file
        $result = ConvertTo-Bylaw -Path $file
        $result.Status | Should -Be 'Converted'
        $result.Script | Should -Match 'Parameter Keys'
        $result.Script | Should -Match 'Parameter Count'
    }

    It 'is counted by length() and empty() in the evaluator as one of the object''s keys' {
        $policy = @{
            name       = 'named'
            properties = @{
                mode       = 'Indexed'
                policyRule = @{
                    if   = @{ allOf = @(
                            @{ field = 'type'; equals = 'Microsoft.Storage/storageAccounts' }
                            @{ value = "[length(field('Microsoft.Storage/storageAccounts/networkAcls'))]"; equals = 2 }
                            @{ value = "[empty(field('Microsoft.Storage/storageAccounts/networkAcls'))]"; equals = $false }
                        )
                    }
                    then = @{ effect = 'audit' }
                }
            }
        }
        $account = @{ type = 'Microsoft.Storage/storageAccounts'; name = 'st1'; properties = @{ networkAcls = @{ count = 7; keys = @() } } }
        (Test-BylawCompliance -Policy $policy -Resource $account).Result | Should -Be 'NonCompliant'
    }
}
