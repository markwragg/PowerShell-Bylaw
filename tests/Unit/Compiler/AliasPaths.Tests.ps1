# Alias paths (ADR-0038): each alias's path in a resource's JSON, read from the file beside a snapshot,
# for the evaluator.

BeforeAll {
    Import-Module -Name (Join-Path $PSScriptRoot '../../../src/Bylaw.psd1') -Force

    function script:Write-TestPathFile {
        # A paths file, as Update-BylawAliasCache writes it: @{ type = @{ alias = path } }, and what
        # a limited one covers.
        param([string] $Path, [hashtable] $Types, [string[]] $Namespaces, [string[]] $ResourceTypes)
        $file = [ordered]@{ schemaVersion = 1; generatedAt = '2026-12-08T00:00:00Z' }
        if ($Namespaces -or $ResourceTypes) {
            $covers = [ordered]@{}
            if ($Namespaces) { $covers.namespaces = $Namespaces }
            if ($ResourceTypes) { $covers.resourceTypes = $ResourceTypes }
            $file.covers = $covers
        }
        $file.types = $Types
        $null = New-Item -ItemType Directory -Force -Path (Split-Path $Path)
        Set-Content -LiteralPath $Path -Value ($file | ConvertTo-Json -Depth 5) -Encoding utf8NoBOM
    }

    # Stands in for the bundled paths file, with a storage type, its child type and another namespace.
    $script:Bundled = Join-Path $TestDrive 'bundled/aliases.json'
    Write-TestPathFile -Path (Join-Path $TestDrive 'bundled/aliases.paths.json') -Types @{
        'Microsoft.Storage/storageAccounts'              = @{ 'Microsoft.Storage/storageAccounts/minimumTlsVersion' = 'properties.minimumTlsVersion'; 'Microsoft.Storage/storageAccounts/gone' = 'properties.gone' }
        'Microsoft.Storage/storageAccounts/blobServices' = @{ 'Microsoft.Storage/storageAccounts/blobServices/default.x' = 'properties.x' }
        'Microsoft.KeyVault/vaults'                      = @{ 'Microsoft.KeyVault/vaults/enableRbacAuthorization' = 'properties.enableRbacAuthorization' }
    }
}

AfterAll {
    Remove-Module -Name Bylaw -Force -ErrorAction SilentlyContinue
}

Describe 'Get-BylawAliasPathFilePath' {
    It 'names the paths file after the snapshot: <Snapshot> has <Paths>' -ForEach @(
        @{ Snapshot = 'aliases.json'; Paths = 'aliases.paths.json' }
        @{ Snapshot = 'my-cache.JSON'; Paths = 'my-cache.paths.json' }
        @{ Snapshot = 'snapshot'; Paths = 'snapshot.paths.json' }
    ) {
        $folder = Join-Path $TestDrive 'names'
        $result = InModuleScope Bylaw -Parameters @{ Path = (Join-Path $folder $Snapshot) } { param($Path) Get-BylawAliasPathFilePath -SnapshotPath $Path }
        $result | Should -Be (Join-Path $folder $Paths)
    }
}

Describe 'Read-BylawAliasPathData' {
    BeforeEach {
        Mock -ModuleName Bylaw Get-BylawBundledAliasSnapshotPath { $Bundled }
    }

    It 'reads the bundled paths for the bundled snapshot, by type, ignoring case' {
        $paths = InModuleScope Bylaw -Parameters @{ Path = $Bundled } { param($Path) Read-BylawAliasPathData -SnapshotPath $Path }
        $paths.Count | Should -Be 3
        $paths['microsoft.storage/storageaccounts']['microsoft.storage/storageaccounts/minimumtlsversion'] | Should -Be 'properties.minimumTlsVersion'
    }

    It 'reads a complete snapshot''s own paths, on their own' {
        $own = Join-Path $TestDrive 'complete/aliases.json'
        Write-TestPathFile -Path (Join-Path $TestDrive 'complete/aliases.paths.json') -Types @{ 'Microsoft.Storage/storageAccounts' = @{ 'Microsoft.Storage/storageAccounts/minimumTlsVersion' = 'properties.tls' } }
        $paths = InModuleScope Bylaw -Parameters @{ Path = $own } { param($Path) Read-BylawAliasPathData -SnapshotPath $Path }
        $paths.Count | Should -Be 1
        $paths['Microsoft.Storage/storageAccounts']['Microsoft.Storage/storageAccounts/minimumTlsVersion'] | Should -Be 'properties.tls'
    }

    It 'reads a limited cache''s paths over the bundled ones, deciding for what it covers, as the snapshot does (ADR-0008)' {
        $own = Join-Path $TestDrive 'limited/aliases.json'
        Write-TestPathFile -Path (Join-Path $TestDrive 'limited/aliases.paths.json') -ResourceTypes 'Microsoft.Storage/storageAccounts' -Types @{
            'Microsoft.Storage/storageAccounts' = @{ 'Microsoft.Storage/storageAccounts/minimumTlsVersion' = 'properties.tls' }
        }
        $paths = InModuleScope Bylaw -Parameters @{ Path = $own } { param($Path) Read-BylawAliasPathData -SnapshotPath $Path }
        $paths['Microsoft.Storage/storageAccounts']['Microsoft.Storage/storageAccounts/minimumTlsVersion'] | Should -Be 'properties.tls'
        $paths['Microsoft.Storage/storageAccounts'].ContainsKey('Microsoft.Storage/storageAccounts/gone') | Should -BeFalse -Because 'the cache covers the type, so an alias it lacks is gone'
        $paths['Microsoft.Storage/storageAccounts/blobServices']['Microsoft.Storage/storageAccounts/blobServices/default.x'] | Should -Be 'properties.x' -Because 'a child type isn''t the type the cache covers'
        $paths['Microsoft.KeyVault/vaults']['Microsoft.KeyVault/vaults/enableRbacAuthorization'] | Should -Be 'properties.enableRbacAuthorization'
    }

    It 'drops every bundled type in a namespace a limited cache covers' {
        $own = Join-Path $TestDrive 'namespace/aliases.json'
        Write-TestPathFile -Path (Join-Path $TestDrive 'namespace/aliases.paths.json') -Namespaces 'Microsoft.Storage' -Types @{
            'Microsoft.Storage/storageAccounts' = @{ 'Microsoft.Storage/storageAccounts/minimumTlsVersion' = 'properties.tls' }
        }
        $paths = InModuleScope Bylaw -Parameters @{ Path = $own } { param($Path) Read-BylawAliasPathData -SnapshotPath $Path }
        @($paths.Keys | Sort-Object) | Should -Be @('Microsoft.KeyVault/vaults', 'Microsoft.Storage/storageAccounts')
    }

    It 'uses the bundled paths for a snapshot with none beside it' {
        $own = Join-Path $TestDrive 'nopaths/aliases.json'
        $paths = InModuleScope Bylaw -Parameters @{ Path = $own } { param($Path) Read-BylawAliasPathData -SnapshotPath $Path }
        $paths.Count | Should -Be 3
    }

    It 'returns no paths when there is no paths file at all, so the evaluator says it can''t read the alias' {
        Mock -ModuleName Bylaw Get-BylawBundledAliasSnapshotPath { Join-Path $TestDrive 'missing/aliases.json' }
        $paths = InModuleScope Bylaw -Parameters @{ Path = (Join-Path $TestDrive 'missing/aliases.json') } { param($Path) Read-BylawAliasPathData -SnapshotPath $Path }
        $paths.GetType().Name | Should -Be 'Dictionary`2'
        $paths.Count | Should -Be 0
    }

    It 'fails clearly for a file that isn''t a paths file' {
        $own = Join-Path $TestDrive 'bad/aliases.json'
        $null = New-Item -ItemType Directory -Force -Path (Split-Path $own)
        Set-Content -LiteralPath (Join-Path $TestDrive 'bad/aliases.paths.json') -Value '{ "schemaVersion": 2, "types": {} }'
        { InModuleScope Bylaw -Parameters @{ Path = $own } { param($Path) Read-BylawAliasPathData -SnapshotPath $Path } } | Should -Throw '*is not a Bylaw alias paths file*Update-BylawAliasCache*'
    }

    It 'fails clearly for a path that isn''t a string' {
        $own = Join-Path $TestDrive 'badpath/aliases.json'
        $null = New-Item -ItemType Directory -Force -Path (Split-Path $own)
        Set-Content -LiteralPath (Join-Path $TestDrive 'badpath/aliases.paths.json') -Value '{ "schemaVersion": 1, "types": { "A/b": { "A/b/c": 1 } } }'
        { InModuleScope Bylaw -Parameters @{ Path = $own } { param($Path) Read-BylawAliasPathData -SnapshotPath $Path } } | Should -Throw "*The path of 'A/b/c' must be a string*"
    }
}
