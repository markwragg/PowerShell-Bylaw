# Argument completion for keywords and the alias commands, through TabExpansion2 as an editor calls
# it (ADR-0057).

BeforeAll {
    Import-Module -Name (Join-Path $PSScriptRoot '../../src/Bylaw.psd1') -Force

    $script:snapshotPath = Join-Path $TestDrive 'aliases.json'
    Set-Content -Path $snapshotPath -Encoding utf8NoBOM -Value @'
{
  "schemaVersion": 1,
  "generatedAt": "2026-12-05T00:00:00Z",
  "types": {
    "Microsoft.Compute/virtualMachines": {
      "aliases": { "Microsoft.Compute/imagePublisher": {} }
    },
    "Microsoft.Compute/virtualMachines/extensions": {
      "aliases": {
        "Microsoft.Compute/virtualMachines/extensions/publisher": {},
        "Microsoft.Compute/virtualMachines/extensions/type": {}
      }
    },
    "Microsoft.KeyVault/vaults": {
      "aliases": { "Microsoft.KeyVault/vaults/publicNetworkAccess": {} }
    },
    "Microsoft.Network/networkSecurityGroups": {
      "aliases": {
        "Microsoft.Network/networkSecurityGroups/securityRules[*]": {},
        "Microsoft.Network/networkSecurityGroups/securityRules[*].direction": {},
        "Microsoft.Network/networkSecurityGroups/securityRules[*].sourceAddressPrefixes[*]": {}
      }
    },
    "Microsoft.Storage/storageAccounts": {
      "aliases": {
        "Microsoft.Storage/storageAccounts/minimumTlsVersion": { "modifiable": true },
        "Microsoft.Storage/storageAccounts/publicNetworkAccess": {},
        "Microsoft.Storage/storageAccounts/networkAcls.ipRules": {},
        "Microsoft.Storage/storageAccounts/networkAcls.ipRules[*]": {},
        "Microsoft.Storage/storageAccounts/networkAcls.ipRules[*].action": {},
        "Microsoft.Storage/storageAccounts/networkAcls.ipRules[*].value": {}
      }
    }
  }
}
'@
    $script:rolePath = Join-Path $TestDrive 'roles.json'
    Set-Content -Path $rolePath -Encoding utf8NoBOM -Value @'
{
  "schemaVersion": 1,
  "generatedAt": "2026-12-05T00:00:00Z",
  "roles": {
    "Contributor": "b24988ac-6180-42a0-ab88-20f7382dd24c",
    "Storage Account Contributor": "17d1049b-9a84-46fb-8f53-869881c3d3ab",
    "Tag Contributor": "4a9ae827-6dc8-4573-8ac7-8239d42aa03f"
  }
}
'@
    InModuleScope Bylaw -Parameters @{ Aliases = $snapshotPath; Roles = $rolePath } {
        param($Aliases, $Roles)
        $script:BylawCompletionAliasCachePath = $Aliases
        $script:BylawCompletionRoleCachePath = $Roles
    }

    # What TabExpansion2 offers with the cursor at ^.
    function Get-Completion {
        param([Parameter(Mandatory)] [string] $Text)
        $cursor = $Text.IndexOf('^')
        $script = $Text.Remove($cursor, 1)
        @((TabExpansion2 -inputScript $script -cursorColumn $cursor).CompletionMatches | ForEach-Object CompletionText)
    }

    # From PowerShell 7.7, a completer's empty answer stops the fallback to file names.
    $script:suppressesFiles = $PSVersionTable.PSVersion -ge [version] '7.7'

    # TabExpansion2 offers file names from the current folder when nothing else applies. A folder
    # with a known file, so a test can tell.
    $script:filesFolder = Join-Path $TestDrive 'files'
    $null = New-Item -ItemType Directory -Path $filesFolder
    Set-Content -Path (Join-Path $filesFolder 'not-a-field.txt') -Value ''
    Push-Location $filesFolder
}

AfterAll {
    Pop-Location
    Remove-Module -Name Bylaw -Force -ErrorAction SilentlyContinue
}

Describe 'Keyword argument completion' {
    Context 'resource types' {
        It 'completes Resource from the snapshot, in quotes' {
            Get-Completion "Policy 'p' { Resource 'Microsoft.Sto^' { } }" | Should -Be @("'Microsoft.Storage/storageAccounts'")
            Get-Completion "Policy 'p' { Resource Microsoft.Key^ { } }" | Should -Be @("'Microsoft.KeyVault/vaults'")
        }

        It 'keeps the double quote an author started with' {
            Get-Completion "Policy 'p' { Resource `"microsoft.key`"^ { } }" | Should -Be @('"Microsoft.KeyVault/vaults"')
        }

        It 'completes the related type of an existence condition' {
            Get-Completion "Policy 'p' { AuditIfNotExists 'Microsoft.Compute/virtualMachines/ext^' { } }" |
                Should -Be @("'Microsoft.Compute/virtualMachines/extensions'")
        }
    }

    Context 'fields' {
        It 'completes the fields of the type in context, inside Require, and the reserved fields' {
            $offered = Get-Completion "Policy 'p' { Resource 'Microsoft.Storage/storageAccounts' { Require { Field ^ } } }"
            $offered | Should -Contain 'minimumTlsVersion'
            $offered | Should -Contain 'networkAcls.ipRules'
            $offered | Should -Contain 'location'
            $offered | Should -Not -Contain 'networkAcls.ipRules[*].value' -Because 'a [*] field outside Each is BYL2005'
            $offered -like '*not-a-field.txt' | Should -BeNullOrEmpty
        }

        It 'completes fields inside When and groups' {
            Get-Completion "Policy 'p' { Resource 'Microsoft.Storage/storageAccounts' { When { AnyOf { Field mini^ } } } }" | Should -Be @('minimumTlsVersion')
        }

        It 'gives a field not prefixed with its type in full' {
            Get-Completion "Policy 'p' { Resource 'Microsoft.Compute/virtualMachines' { Require { Field Microsoft.^ } } }" | Should -Be @('Microsoft.Compute/imagePublisher')
        }

        It 'completes the fields every type of several shares' {
            Get-Completion "Policy 'p' { Resource 'Microsoft.Storage/storageAccounts', 'Microsoft.KeyVault/vaults' { Require { Field p^ } } }" | Should -Be @('publicNetworkAccess')
        }

        It 'completes arrays one level down for Each, and their element fields inside it' {
            Get-Completion "Policy 'p' { Resource 'Microsoft.Storage/storageAccounts' { Require { Each ^ } } }" | Should -Be @('networkAcls.ipRules[*]')
            Get-Completion "Policy 'p' { Resource 'Microsoft.Storage/storageAccounts' { Require { Each networkAcls.ipRules[*] { Field ^ } } } }" | Should -Be @('action', 'value')
        }

        It 'completes nested Each relative to the outer array' {
            Get-Completion "Policy 'p' { Resource 'Microsoft.Network/networkSecurityGroups' { Require { Each securityRules[*] { Each ^ } } } }" |
                Should -Be @('sourceAddressPrefixes[*]')
        }

        It 'completes a field count''s path at any depth, and element fields in its -Where' {
            Get-Completion "Policy 'p' { Resource 'Microsoft.Network/networkSecurityGroups' { Require { Count ^ } } }" |
                Should -Be @('securityRules[*]', 'securityRules[*].sourceAddressPrefixes[*]')
            Get-Completion "Policy 'p' { Resource 'Microsoft.Network/networkSecurityGroups' { Require { Count securityRules[*] -Where { Field d^ } | Must -Be 0 } } }" |
                Should -Be @('direction')
        }

        It 'completes a field of the resource for Field -Resource in a -Where' {
            Get-Completion "Policy 'p' { Resource 'Microsoft.Network/networkSecurityGroups' { Require { Count securityRules[*] -Where { Field -Resource loc^ } | Must -Be 0 } } }" |
                Should -Be @('location')
        }

        It 'completes the related type''s fields inside an existence condition' {
            Get-Completion "Policy 'p' { Resource 'Microsoft.Compute/virtualMachines' { }; AuditIfNotExists 'Microsoft.Compute/virtualMachines/extensions' { Require { Field pub^ } } }" |
                Should -Be @('publisher')
        }

        It 'completes Modify fields against every Resource block''s types' {
            Get-Completion "Policy 'p' { Resource 'Microsoft.Storage/storageAccounts' { }; Modify -Role 'Contributor' { Field minimum^ | AddOrReplace 'TLS1_2' } }" |
                Should -Be @('minimumTlsVersion')
        }

        It 'offers only reserved fields under Resource *' {
            $offered = Get-Completion "Policy 'p' { Resource * { Require { Field ^ } } }"
            $offered | Should -Contain 'location'
            $offered | Should -Not -Contain 'minimumTlsVersion'
        }

        It 'offers no file names where the type is not written out' {
            $offered = Get-Completion "Policy 'p' { Resource `$type { Require { Field ^ } } }"
            $offered | Should -Not -Contain 'minimumTlsVersion'
            if ($suppressesFiles) {
                $offered | Where-Object { $_ } | Should -BeNullOrEmpty
            }
        }
    }

    Context 'values' {
        It 'completes the literal values a keyword takes' {
            Get-Completion "Policy 'p' { Effect ^ }" | Should -Be @('Audit', 'Deny', 'Disabled')
            Get-Completion "Policy 'p' { Manual -DefaultState N^ }" | Should -Be @('NonCompliant')
            Get-Completion "Policy 'p' { DenyAction ^ }" | Should -Be @('Delete')
            Get-Completion "Policy 'p' { DenyAction Delete -CascadeBehavior ^ }" | Should -Be @('Deny', 'Allow')
            Get-Completion "Policy 'p' { Modify -ConflictEffect A^ { } }" | Should -Be @('Audit')
            Get-Completion "Policy 'p' { DeployIfNotExists 'x' -ExistenceScope S^ { } }" | Should -Be @('Subscription')
            Get-Completion "Policy 'p' { Parameter Effect -Type B^ }" | Should -Be @('Boolean')
        }

        It 'completes the claims Caller names, and the claim names Azure accepts in quotes (ADR-0044)' {
            Get-Completion "Policy 'p' { Resource * { Require 'r' { Caller A^ } } }" | Should -Be @('AppId', 'AuthContext', 'AuthMethods')
            Get-Completion "Policy 'p' { Resource * { Require 'r' { Caller -Claim xms_a^ } } }" | Should -Be @("'xms_act_fct'")
        }

        It 'completes the types Caller Type is compared with, and nothing after another claim' {
            Get-Completion "Policy 'p' { Resource * { Require 'r' { Caller Type | Must -Be ^ } } }" | Should -Be @("'user'", "'app'")
            Get-Completion "Policy 'p' { Resource * { Require 'r' { Caller Type | Must -BeIn 'user', a^ } } }" | Should -Be @("'app'")
            Get-Completion "Policy 'p' { Resource * { Require 'r' { Caller AppId | Must -Be ^ } } }" | Should -Not -Contain "'user'"
        }

        It 'completes role names, in quotes' {
            Get-Completion "Policy 'p' { Modify -Role St^ { } }" | Should -Be @("'Storage Account Contributor'")
            Get-Completion "Policy 'p' { DeployIfNotExists 'x' -Role 'T^' { } }" | Should -Be @("'Tag Contributor'")
        }

        It 'completes the parameters the policy declares, in either form' {
            Get-Completion "Policy 'p' { Parameter Effect -Type String; Parameter @{ Name = 'Location' }; Resource * { Require { Field location | Must -Be (Param ^) } } }" |
                Should -Be @('Effect', 'Location')
        }

        It 'completes nothing for a parameter name or a value Bylaw has no list for' {
            if (-not $suppressesFiles) {
                Set-ItResult -Skipped -Because 'PowerShell before 7.7 falls back to file names'
            }
            Get-Completion "Policy 'p' { Resource * { Require { Field location | Must -Be ^ } } }" | Where-Object { $_ } | Should -BeNullOrEmpty
        }
    }

    It 'leaves PowerShell before 7.7 to offer file names, rather than an answer it fails on' {
        # Before 7.7, one empty string fails the whole completion with "completionText is null".
        $saved = InModuleScope Bylaw { $script:BylawCompletionCanSayNothing }
        try {
            InModuleScope Bylaw { $script:BylawCompletionCanSayNothing = $false }
            $offered = Get-Completion "Policy 'p' { Resource `$type { Require { Field ^ } } }"
            $offered -like '*not-a-field.txt' | Should -Not -BeNullOrEmpty
        }
        finally {
            InModuleScope Bylaw -Parameters @{ Saved = $saved } { param($Saved) $script:BylawCompletionCanSayNothing = $Saved }
        }
    }

    It 'never runs the file' {
        $marker = Join-Path $TestDrive 'ran.txt'
        $text = "Set-Content -Path '$marker' -Value 'ran'; Policy 'p' { Resource 'Microsoft.Storage/storageAccounts' { Require { Field mini^ } } }"
        Get-Completion $text | Should -Be @('minimumTlsVersion')
        $marker | Should -Not -Exist
    }

    It 'answers quickly once the snapshot is loaded' {
        # TabExpansion2 adds PowerShell's own command lookup, about 300 ms for any unknown command,
        # so Bylaw's part is timed on its own.
        $time = InModuleScope Bylaw {
            $ast = [System.Management.Automation.Language.Parser]::ParseInput("Policy 'p' { Resource 'Microsoft.Storage/storageAccounts' { Require { Field m } } }", [ref] $null, [ref] $null)
            $field = $ast.Find({ param($node) $node -is [System.Management.Automation.Language.CommandAst] -and $node.GetCommandName() -eq 'Field' }, $true)
            $null = Get-BylawKeywordCompletion -WordToComplete 'm' -CommandAst $field -CursorPosition $field.Extent.EndOffset
            $watch = [System.Diagnostics.Stopwatch]::StartNew()
            $null = Get-BylawKeywordCompletion -WordToComplete 'm' -CommandAst $field -CursorPosition $field.Extent.EndOffset
            $watch.ElapsedMilliseconds
        }
        $time | Should -BeLessThan 250
    }
}

Describe 'Alias command completion' {
    It 'completes Get-BylawAlias -ResourceType' {
        Get-Completion 'Get-BylawAlias Microsoft.Net^' | Should -Be @("'Microsoft.Network/networkSecurityGroups'")
    }

    It 'completes Update-BylawAliasCache -Namespace' {
        Get-Completion 'Update-BylawAliasCache -Namespace Microsoft.C^' | Should -Be @('Microsoft.Compute')
    }
}
