# Get-BylawAlias: searching the alias snapshot offline.

BeforeAll {
    Import-Module -Name (Join-Path $PSScriptRoot '../../../src/Bylaw.psd1') -Force

    $script:snapshotPath = Join-Path $TestDrive 'aliases.json'
    Set-Content -Path $snapshotPath -Encoding utf8NoBOM -Value @'
{
  "schemaVersion": 1,
  "generatedAt": "2026-12-01T00:00:00Z",
  "types": {
    "Microsoft.Compute/virtualMachines": {
      "aliases": {
        "Microsoft.Compute/imagePublisher": {},
        "Microsoft.Compute/virtualMachines/storageProfile.osDisk.osType": {}
      }
    },
    "Microsoft.KeyVault/managedHSMs": {
      "aliases": { "Microsoft.KeyVault/managedHSMs/publicNetworkAccess": {} }
    },
    "Microsoft.KeyVault/vaults": {
      "aliases": {
        "Microsoft.KeyVault/vaults/publicNetworkAccess": { "modifiable": true },
        "Microsoft.KeyVault/vaults/enableSoftDelete": {}
      }
    },
    "Microsoft.Resources/subscriptions": { "aliases": {} },
    "Microsoft.Storage/storageAccounts": {
      "aliases": {
        "Microsoft.Storage/storageAccounts/minimumTlsVersion": { "modifiable": true },
        "Microsoft.Storage/storageAccounts/accessTier": {}
      }
    }
  }
}
'@
    $PSDefaultParameterValues['Get-BylawAlias:AliasCachePath'] = $snapshotPath
}

AfterAll {
    $PSDefaultParameterValues.Remove('Get-BylawAlias:AliasCachePath')
    Remove-Module -Name Bylaw -Force -ErrorAction SilentlyContinue
}

Describe 'Get-BylawAlias' {
    It 'lists a type''s aliases, sorted, with the name Field takes' {
        $result = @(Get-BylawAlias Microsoft.Storage/storageAccounts)
        $result.Field | Should -Be @('accessTier', 'minimumTlsVersion')
        $result[1].ResourceType | Should -BeExactly 'Microsoft.Storage/storageAccounts'
        $result[1].Alias | Should -BeExactly 'Microsoft.Storage/storageAccounts/minimumTlsVersion'
        $result[1].Modifiable | Should -BeTrue
        $result[0].Modifiable | Should -BeFalse
        $result[0].PSObject.TypeNames | Should -Contain 'Bylaw.Alias'
    }

    It 'ignores the case of the type and gives it as the snapshot spells it' {
        (Get-BylawAlias microsoft.storage/storageaccounts minimumtlsversion).ResourceType | Should -BeExactly 'Microsoft.Storage/storageAccounts'
    }

    It 'gives an alias not prefixed with its type in full' {
        $result = Get-BylawAlias Microsoft.Compute/virtualMachines *imagePublisher
        $result.Field | Should -BeExactly 'Microsoft.Compute/imagePublisher'
    }

    It 'matches -Name against the Field name or the full alias' {
        (Get-BylawAlias Microsoft.Storage/storageAccounts *tls*).Field | Should -BeExactly 'minimumTlsVersion'
        (Get-BylawAlias Microsoft.Storage/storageAccounts 'Microsoft.Storage/storageAccounts/accessTier').Field | Should -BeExactly 'accessTier'
        Get-BylawAlias Microsoft.Storage/storageAccounts nothing | Should -BeNullOrEmpty
    }

    It 'reads [*] in -Name as an array''s elements, as Field writes it, not as a wildcard set' {
        $arrays = Join-Path $TestDrive 'arrays.json'
        $nsg = 'Microsoft.Network/networkSecurityGroups'
        Set-Content -Path $arrays -Encoding utf8NoBOM -Value (@{
                schemaVersion = 1
                types         = @{ $nsg = @{ aliases = @{ "$nsg/securityRules[*]" = @{}; "$nsg/securityRules[*].access" = @{}; "$nsg/securityRules[*].direction" = @{} } } }
            } | ConvertTo-Json -Depth 5)
        (Get-BylawAlias $nsg 'securityRules[*].access' -AliasCachePath $arrays).Field | Should -BeExactly 'securityRules[*].access'
        (Get-BylawAlias $nsg "$nsg/securityRules[*].access" -AliasCachePath $arrays).Field | Should -BeExactly 'securityRules[*].access'
        (Get-BylawAlias $nsg 'securityRules[*].*' -AliasCachePath $arrays).Field | Should -Be @('securityRules[*].access', 'securityRules[*].direction')
    }

    It 'takes wildcards in -ResourceType' {
        $result = @(Get-BylawAlias 'Microsoft.KeyVault/*' -Name publicNetworkAccess)
        $result.ResourceType | Should -Be @('Microsoft.KeyVault/managedHSMs', 'Microsoft.KeyVault/vaults')
    }

    It 'lists every type by default, each once' {
        @(Get-BylawAlias).Count | Should -Be 7
        @(Get-BylawAlias '*', 'Microsoft.KeyVault/*').Count | Should -Be 7
    }

    It 'lists only Modifiable aliases with -Modifiable' {
        (Get-BylawAlias -Modifiable).Alias | Should -Be @('Microsoft.KeyVault/vaults/publicNetworkAccess', 'Microsoft.Storage/storageAccounts/minimumTlsVersion')
    }

    It 'takes types from the pipeline' {
        $result = @('Microsoft.KeyVault/vaults', 'Microsoft.Storage/storageAccounts' | Get-BylawAlias -Modifiable)
        $result.Count | Should -Be 2
    }

    It 'returns nothing for a known type with no aliases' {
        Get-BylawAlias Microsoft.Resources/subscriptions -ErrorVariable errors | Should -BeNullOrEmpty
        $errors | Should -BeNullOrEmpty
    }

    It 'reports an unknown type, with the closest one, and carries on' {
        $result = @(Get-BylawAlias Microsoft.Storage/storageAcounts, Microsoft.KeyVault/vaults -ErrorVariable errors -ErrorAction SilentlyContinue)
        $result.Count | Should -Be 2
        $errors.Count | Should -Be 1
        $errors[0].FullyQualifiedErrorId | Should -BeLike 'BylawResourceTypeNotFound*'
        $errors[0].Exception.Message | Should -BeLike "*'Microsoft.Storage/storageAcounts' is not in the alias snapshot*Did you mean 'Microsoft.Storage/storageAccounts'?*Update-BylawAliasCache*"
    }

    It 'returns nothing, without an error, for a wildcard that matches no type' {
        Get-BylawAlias 'Contoso.*' -ErrorVariable errors | Should -BeNullOrEmpty
        $errors | Should -BeNullOrEmpty
    }

    It 'reports a missing -AliasCachePath' {
        { Get-BylawAlias -AliasCachePath (Join-Path $TestDrive 'missing.json') } | Should -Throw '*BYL2010*was not found*'
    }
}
