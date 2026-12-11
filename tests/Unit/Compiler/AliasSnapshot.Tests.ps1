[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter', '', Justification = 'InModuleScope parameters are used inside Mock and Should -Throw scriptblocks, which PSScriptAnalyzer does not follow.')]
param()

BeforeAll {
    Import-Module -Name (Join-Path $PSScriptRoot '../../../src/Bylaw.psd1') -Force
    # Bylaw's console report (errors as blocks, and the summary) isn't what these tests read (ADR-0037).
    $PSDefaultParameterValues['Build-Bylaw:InformationAction'] = 'Ignore'
    $PSDefaultParameterValues['ConvertTo-Bylaw:InformationAction'] = 'Ignore'
}

AfterAll {
    Remove-Module -Name Bylaw -Force -ErrorAction SilentlyContinue
}

Describe 'Bundled alias snapshot' {
    BeforeAll {
        $script:bundledPath = Join-Path $PSScriptRoot '../../../src/Data/aliases.json'
    }

    It 'loads and contains the aliases the examples use' {
        InModuleScope Bylaw -Parameters @{ Path = $bundledPath } {
            param($Path)
            $snapshot = Get-BylawAliasSnapshot -Path $Path
            $snapshot.GetTypeName('microsoft.storage/storageaccounts') | Should -BeExactly 'Microsoft.Storage/storageAccounts'
            $aliases = $snapshot.GetAliases('Microsoft.Storage/storageAccounts')
            $aliases.ContainsKey('Microsoft.Storage/storageAccounts/publicNetworkAccess') | Should -BeTrue
            $aliases.ContainsKey('Microsoft.Storage/storageAccounts/networkAcls.ipRules[*].value') | Should -BeTrue
            $snapshot.FindAlias('Microsoft.Compute/imagePublisher') | Should -BeExactly 'Microsoft.Compute/imagePublisher'
        }
    }

    It 'knows which aliases are Modifiable, ignoring case (ADR-0024)' {
        InModuleScope Bylaw -Parameters @{ Path = $bundledPath } {
            param($Path)
            $snapshot = Get-BylawAliasSnapshot -Path $Path
            $snapshot.IsModifiable('microsoft.storage/storageaccounts/minimumtlsversion') | Should -BeTrue
            $snapshot.IsModifiable('Microsoft.Storage/storageAccounts/accessTier') | Should -BeFalse
            $snapshot.IsModifiable('Microsoft.Storage/storageAccounts/notAnAlias') | Should -BeFalse
        }
    }

    It 'passes the Modifiable aliases through the plain snapshot data' {
        InModuleScope Bylaw -Parameters @{ Path = $bundledPath } {
            param($Path)
            $data = Read-BylawAliasSnapshotData -Path $Path
            $data.Modifiable | Should -Contain 'Microsoft.Storage/storageAccounts/publicNetworkAccess'
            (New-BylawAliasSnapshot -Data $data).IsModifiable('Microsoft.Storage/storageAccounts/publicNetworkAccess') | Should -BeTrue
        }
    }

    It 'is in canonical form, so a refresh gives minimal diffs' {
        InModuleScope Bylaw -Parameters @{ Path = $bundledPath } {
            param($Path)
            $text = [System.IO.File]::ReadAllText($Path)
            $roundTrip = ConvertTo-BylawJson -InputObject (ConvertFrom-BylawJson -Json $text)
            $roundTrip | Should -BeExactly $text
        }
    }
}

Describe 'Get-BylawAliasSnapshot' {
    It 'rejects <Case>' -ForEach @(
        @{ Case = 'invalid JSON'; Content = '{ not json'; Pattern = '*is not valid JSON*' }
        @{ Case = 'another schema version'; Content = '{ "schemaVersion": 2, "types": {} }'; Pattern = '*is not a Bylaw alias snapshot*' }
        @{ Case = 'a file without types'; Content = '{ "schemaVersion": 1 }'; Pattern = '*is not a Bylaw alias snapshot*' }
    ) {
        $path = Join-Path $TestDrive "bad-$([guid]::NewGuid()).json"
        Set-Content -Path $path -Value $Content -Encoding utf8NoBOM
        InModuleScope Bylaw -Parameters @{ Path = $path; Pattern = $Pattern } {
            param($Path, $Pattern)
            { Get-BylawAliasSnapshot -Path $Path } | Should -Throw $Pattern
        }
    }

    It 'reports a missing file' {
        InModuleScope Bylaw -Parameters @{ Path = (Join-Path $TestDrive 'missing.json') } {
            param($Path)
            { Get-BylawAliasSnapshot -Path $Path } | Should -Throw '*BYL2010*was not found*'
        }
    }

    It 'caches by path until the file changes' {
        $path = Join-Path $TestDrive 'cached.json'
        Set-Content -Path $path -Value '{ "schemaVersion": 1, "types": { "A.B/c": { "aliases": {} } } }' -Encoding utf8NoBOM
        InModuleScope Bylaw -Parameters @{ Path = $path } {
            param($Path)
            $first = Get-BylawAliasSnapshot -Path $Path
            $second = Get-BylawAliasSnapshot -Path $Path
            [object]::ReferenceEquals($first, $second) | Should -BeTrue

            Set-Content -Path $Path -Value '{ "schemaVersion": 1, "types": { "A.B/d": { "aliases": {} } } }' -Encoding utf8NoBOM
            [System.IO.File]::SetLastWriteTimeUtc($Path, [datetime]::UtcNow.AddMinutes(1))
            $third = Get-BylawAliasSnapshot -Path $Path
            $third.GetTypeName('A.B/d') | Should -Be 'A.B/d'
        }
    }
}

Describe 'Read-BylawAliasSnapshotData' {
    BeforeAll {
        # Every shape the reader handles: aliases with and without metadata, a modifiable flag
        # that isn't true, a type with no aliases, and values that aren't objects.
        $script:SampleSnapshot = @'
{
  "schemaVersion": 1,
  "generatedAt": "2026-12-01T00:00:00Z",
  "types": {
    "A.B/c": { "aliases": { "A.B/c/x": {}, "A.B/c/y": { "modifiable": true, "type": "String" }, "A.B/c/z": { "modifiable": false } } },
    "A.B/empty": { "aliases": {} },
    "A.B/notObject": [],
    "A.B/aliasesNotObject": { "aliases": [] },
    "A.B/d": { "aliases": { "A.B/d/w": "not an object", "A.B/d/v": { "modifiable": "true" } } }
  }
}
'@
        function script:Read-SampleData([string] $Path, [bool] $Compiled) {
            InModuleScope Bylaw -Parameters @{ Path = $Path; Compiled = $Compiled } {
                param($Path, $Compiled)
                $script:BylawUseCompiledSnapshotReader = $Compiled
                $script:BylawAliasSnapshotDataCache = @{}
                try {
                    Read-BylawAliasSnapshotData -Path $Path
                }
                finally {
                    $script:BylawUseCompiledSnapshotReader = $true
                }
            }
        }
    }

    It 'reads the same data compiled as in PowerShell, from <Case>' -ForEach @(
        @{ Case = 'a sample with every shape'; File = 'sample' }
        @{ Case = 'the bundled snapshot'; File = 'bundled' }
    ) {
        $path = if ($File -eq 'bundled') { Join-Path $PSScriptRoot '../../../src/Data/aliases.json' } else { Join-Path $TestDrive 'sample.json' }
        if ($File -eq 'sample') {
            Set-Content -Path $path -Value $SampleSnapshot -Encoding utf8NoBOM
        }
        $compiled = Read-SampleData -Path $path -Compiled $true
        $powerShell = Read-SampleData -Path $path -Compiled $false
        InModuleScope Bylaw { ('Bylaw.AliasSnapshotReader' -as [type]) | Should -Not -BeNullOrEmpty -Because 'the reader compiles here' }
        $compiled.Types.Count | Should -Be $powerShell.Types.Count
        foreach ($type in $powerShell.Types.Keys) {
            $compiled.Types[$type] | Should -Be $powerShell.Types[$type] -Because $type
        }
        $compiled.Modifiable | Should -Be $powerShell.Modifiable
        $compiled.AliasTypes.Count | Should -Be $powerShell.AliasTypes.Count
        foreach ($alias in $powerShell.AliasTypes.Keys) {
            $compiled.AliasTypes[$alias] | Should -Be $powerShell.AliasTypes[$alias] -Because $alias
        }
        $compiled.GeneratedAt | Should -Be $powerShell.GeneratedAt
    }

    It 'reads the sample''s aliases and modifiable flags' {
        $path = Join-Path $TestDrive 'sample-values.json'
        Set-Content -Path $path -Value $SampleSnapshot -Encoding utf8NoBOM
        $data = Read-SampleData -Path $path -Compiled $true
        $data.Types['A.B/c'] | Should -Be @('A.B/c/x', 'A.B/c/y', 'A.B/c/z')
        $data.Types['A.B/empty'].Count | Should -Be 0
        $data.Types['A.B/notObject'].Count | Should -Be 0
        $data.Types['A.B/aliasesNotObject'].Count | Should -Be 0
        $data.Types['A.B/d'] | Should -Be @('A.B/d/w', 'A.B/d/v')
        $data.Modifiable | Should -Be @('A.B/c/y')
    }

    It 'reads a file saved as <Encoding>' -ForEach @(
        @{ Encoding = 'UTF-8 with a byte order mark'; Name = 'utf8BOM' }
        @{ Encoding = 'UTF-16'; Name = 'unicode' }
    ) {
        $path = Join-Path $TestDrive "sample-$Name.json"
        Set-Content -Path $path -Value $SampleSnapshot -Encoding $Name
        $data = Read-SampleData -Path $path -Compiled $true
        $data.Types['A.B/c'] | Should -Be @('A.B/c/x', 'A.B/c/y', 'A.B/c/z')
    }
}

Describe 'Resolve-BylawAliasSnapshotPath' {
    BeforeAll {
        $script:explicit = Join-Path $TestDrive 'explicit.json'
        $script:settings = Join-Path $TestDrive 'settings.json'
        $script:user = Join-Path $TestDrive 'user.json'
        foreach ($path in $explicit, $settings, $user) {
            Set-Content -Path $path -Value '{}' -Encoding utf8NoBOM
        }
    }

    It 'prefers -AliasCachePath, then bylaw.json, then the user cache, then the bundled file' {
        InModuleScope Bylaw -Parameters @{ Explicit = $explicit; Settings = $settings; User = $user; Missing = (Join-Path $TestDrive 'no-user.json') } {
            param($Explicit, $Settings, $User, $Missing)
            Mock Get-BylawUserAliasCachePath { $User }
            Resolve-BylawAliasSnapshotPath -AliasCachePath $Explicit -SettingsAliasCache $Settings | Should -Be $Explicit
            Resolve-BylawAliasSnapshotPath -SettingsAliasCache $Settings | Should -Be $Settings
            Resolve-BylawAliasSnapshotPath | Should -Be $User

            Mock Get-BylawUserAliasCachePath { $Missing }
            Resolve-BylawAliasSnapshotPath | Should -Be (Get-BylawBundledAliasSnapshotPath)
        }
    }

    It 'fails when an explicit path does not exist' {
        InModuleScope Bylaw -Parameters @{ Missing = (Join-Path $TestDrive 'nope.json') } {
            param($Missing)
            { Resolve-BylawAliasSnapshotPath -AliasCachePath $Missing } | Should -Throw '*BYL2010*-AliasCachePath*'
            { Resolve-BylawAliasSnapshotPath -SettingsAliasCache $Missing } | Should -Throw "*BYL2010*bylaw.json 'aliasCache'*"
        }
    }
}

Describe 'Update-BylawAliasCache' {
    BeforeAll {
        $script:fakeProviders = @(
            [pscustomobject]@{
                Namespace    = 'Microsoft.Storage'
                ResourceType = 'storageAccounts'
                Aliases      = @(
                    [pscustomobject]@{ Name = 'Microsoft.Storage/storageAccounts/publicNetworkAccess'; DefaultPath = 'properties.publicNetworkAccess'; DefaultMetadata = [pscustomobject]@{ Type = 'String'; Attributes = 'Modifiable' } }
                    [pscustomobject]@{ Name = 'Microsoft.Storage/storageAccounts/kind2'; DefaultMetadata = [pscustomobject]@{ Type = 'NotSpecified'; Attributes = 'None' } }
                    [pscustomobject]@{ Name = 'Microsoft.Storage/storageAccounts/allowSharedKeyAccess'; DefaultPath = 'properties.allowSharedKeyAccess'; DefaultMetadata = $null }
                    # Modifiable only on a path, as Microsoft.MachineLearningServices/workspaces/computes/disableLocalAuth is (#118).
                    [pscustomobject]@{ Name = 'Microsoft.Storage/storageAccounts/pathModifiable'; DefaultMetadata = $null; Paths = @(
                            [pscustomobject]@{ Path = 'properties.pathModifiable'; Metadata = [pscustomobject]@{ Type = 'Boolean'; Attributes = 'Modifiable' } }
                            [pscustomobject]@{ Path = 'properties.pathModifiable'; Metadata = $null }
                        )
                    }
                    [pscustomobject]@{ Name = 'Microsoft.Storage/storageAccounts/pathTypes'; DefaultMetadata = $null; Paths = @(
                            [pscustomobject]@{ Path = 'properties.a'; Metadata = [pscustomobject]@{ Type = 'String'; Attributes = 'None' } }
                            [pscustomobject]@{ Path = 'properties.b'; Metadata = [pscustomobject]@{ Type = 'Integer'; Attributes = 'None' } }
                        )
                    }
                )
            }
            [pscustomobject]@{ Namespace = 'Microsoft.StorageSync'; ResourceType = 'storageSyncServices'; Aliases = @([pscustomobject]@{ Name = 'Microsoft.StorageSync/storageSyncServices/x'; DefaultMetadata = $null }) }
            [pscustomobject]@{ Namespace = 'Microsoft.Storage'; ResourceType = 'storageAccounts/blobServices'; Aliases = @() }
        )
    }

    It 'is exported' {
        Get-Command Update-BylawAliasCache -Module Bylaw | Should -Not -BeNullOrEmpty
    }

    It 'writes a relative -OutputPath, and its paths file, under the current location' {
        $folder = Join-Path $TestDrive 'relative-aliases'
        $null = New-Item -ItemType Directory -Path $folder
        Push-Location -LiteralPath $folder
        try {
            InModuleScope Bylaw -Parameters @{ Providers = $fakeProviders } {
                param($Providers)
                Mock Assert-BylawAzContext {}
                Mock Get-BylawAzPolicyAlias { $Providers }
                $summary = Update-BylawAliasCache -ResourceType 'Microsoft.Storage/storageAccounts' -OutputPath './aliases.json' -PassThru
                $summary.Path | Should -Be (Join-Path (Get-Location).ProviderPath 'aliases.json')
                [System.IO.Path]::GetDirectoryName($summary.PathsFile) | Should -Be (Get-Location).ProviderPath
            }
        }
        finally {
            Pop-Location
        }
        Join-Path $folder 'aliases.json' | Should -Exist
    }

    It 'writes a canonical snapshot for the requested types only' {
        $path = Join-Path $TestDrive 'refreshed.json'
        InModuleScope Bylaw -Parameters @{ Path = $path; Providers = $fakeProviders } {
            param($Path, $Providers)
            Mock Assert-BylawAzContext {}
            Mock Get-BylawAzPolicyAlias { $Providers }

            $summary = Update-BylawAliasCache -ResourceType 'microsoft.storage/storageaccounts' -OutputPath $Path -PassThru
            $summary.TypeCount | Should -Be 1
            $summary.AliasCount | Should -Be 5
            Should -Invoke Get-BylawAzPolicyAlias -Times 1 -ParameterFilter { $NamespaceMatch -eq 'Microsoft.Storage' }

            $data = ConvertFrom-BylawJson -Json (Get-Content -Path $Path -Raw)
            $data.schemaVersion | Should -Be 1
            $data.generatedAt | Should -Match '^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ$'
            @($data.types.Keys) | Should -Be @('Microsoft.Storage/storageAccounts')
            $aliases = $data.types['Microsoft.Storage/storageAccounts'].aliases
            $aliases['Microsoft.Storage/storageAccounts/publicNetworkAccess'].modifiable | Should -BeTrue
            $aliases['Microsoft.Storage/storageAccounts/publicNetworkAccess'].type | Should -Be 'String'
            $aliases['Microsoft.Storage/storageAccounts/kind2'].Count | Should -Be 0
            $aliases['Microsoft.Storage/storageAccounts/allowSharedKeyAccess'].Count | Should -Be 0
            $aliases['Microsoft.Storage/storageAccounts/pathModifiable'].modifiable | Should -BeTrue -Because 'a path marks it Modifiable, and Azure accepts Modify on it'
            $aliases['Microsoft.Storage/storageAccounts/pathModifiable'].type | Should -Be 'Boolean' -Because 'with no default type, the paths agree on one'
            $aliases['Microsoft.Storage/storageAccounts/pathTypes'].Count | Should -Be 0 -Because 'the paths disagree on the type, and none is Modifiable'

            # Loadable by the compiler.
            (Get-BylawAliasSnapshot -Path $Path).GetTypeName('Microsoft.Storage/storageAccounts') | Should -Not -BeNullOrEmpty
        }
    }

    It 'writes each alias''s default path beside the snapshot, with the same header (ADR-0038)' {
        $path = Join-Path $TestDrive 'with-paths.json'
        InModuleScope Bylaw -Parameters @{ Path = $path; Providers = $fakeProviders } {
            param($Path, $Providers)
            Mock Assert-BylawAzContext {}
            Mock Get-BylawAzPolicyAlias { $Providers }

            $summary = Update-BylawAliasCache -Namespace 'Microsoft.Storage' -OutputPath $Path -PassThru
            $pathsFile = Join-Path $TestDrive 'with-paths.paths.json'
            $summary.PathsFile | Should -Be $pathsFile
            $data = ConvertFrom-BylawJson -Json (Get-Content -Path $pathsFile -Raw)
            $data.schemaVersion | Should -Be 1
            $data.generatedAt | Should -Be (ConvertFrom-BylawJson -Json (Get-Content -Path $Path -Raw)).generatedAt
            @($data.covers.namespaces) | Should -Be @('Microsoft.Storage')
            @($data.types.Keys | Sort-Object) | Should -Be @('Microsoft.Storage/storageAccounts', 'Microsoft.Storage/storageAccounts/blobServices')
            $storage = $data.types['Microsoft.Storage/storageAccounts']
            $storage['Microsoft.Storage/storageAccounts/publicNetworkAccess'] | Should -Be 'properties.publicNetworkAccess'
            $storage['Microsoft.Storage/storageAccounts/allowSharedKeyAccess'] | Should -Be 'properties.allowSharedKeyAccess'
            $storage.Contains('Microsoft.Storage/storageAccounts/kind2') | Should -BeFalse -Because 'an alias without a default path is left out, so the evaluator says it can''t read it'
            $data.types['Microsoft.Storage/storageAccounts/blobServices'].Count | Should -Be 0
        }
    }

    It 'filters by namespace exactly' {
        $path = Join-Path $TestDrive 'namespace.json'
        InModuleScope Bylaw -Parameters @{ Path = $path; Providers = $fakeProviders } {
            param($Path, $Providers)
            Mock Assert-BylawAzContext {}
            Mock Get-BylawAzPolicyAlias { $Providers }
            $summary = Update-BylawAliasCache -Namespace 'Microsoft.Storage' -OutputPath $Path -PassThru
            $summary.TypeCount | Should -Be 2 -Because 'Microsoft.StorageSync is not Microsoft.Storage; blobServices has no aliases, but is a resource type'
        }
    }

    It 'keeps resource types with no aliases, and leaves out API endpoints (#80)' {
        $path = Join-Path $TestDrive 'alias-less.json'
        $providers = @(
            foreach ($type in 'subscriptions', 'resourceGroups', 'subscriptions/resourceGroups', 'operations', 'locations', 'locations/deploymentStatuses', 'deployments/operations', 'operationresults', 'checkresourcename', 'checkZonePeers', 'bulkDelete', 'tags') {
                [pscustomobject]@{ Namespace = 'Microsoft.Resources'; ResourceType = $type; Aliases = @() }
            }
            # A type with aliases is kept whatever its name.
            [pscustomobject]@{ Namespace = 'Microsoft.Resources'; ResourceType = 'deployments'; Aliases = @([pscustomobject]@{ Name = 'Microsoft.Resources/deployments/mode'; DefaultMetadata = $null }) }
        )
        InModuleScope Bylaw -Parameters @{ Path = $path; Providers = $providers } {
            param($Path, $Providers)
            Mock Assert-BylawAzContext {}
            Mock Get-BylawAzPolicyAlias { $Providers }
            Update-BylawAliasCache -Namespace 'Microsoft.Resources' -OutputPath $Path

            $data = ConvertFrom-BylawJson -Json (Get-Content -Path $Path -Raw)
            @($data.types.Keys | Sort-Object) | Should -Be @('Microsoft.Resources/bulkDelete', 'Microsoft.Resources/deployments', 'Microsoft.Resources/resourceGroups', 'Microsoft.Resources/subscriptions', 'Microsoft.Resources/subscriptions/resourceGroups', 'Microsoft.Resources/tags')
            $data.types['Microsoft.Resources/subscriptions'].aliases.Count | Should -Be 0

            $snapshot = Get-BylawAliasSnapshot -Path $Path
            $snapshot.GetTypeName('microsoft.resources/subscriptions') | Should -Be 'Microsoft.Resources/subscriptions'
            $snapshot.GetTypeName('Microsoft.Resources/operations') | Should -BeNullOrEmpty
        }
    }

    It 'tells API endpoints from resource types: <Type> is <Endpoint>' -ForEach @(
        @{ Type = 'operations'; Endpoint = $true }
        @{ Type = 'locations/operationStatuses'; Endpoint = $true }
        @{ Type = 'batchOperationResults'; Endpoint = $true }
        @{ Type = 'checkNameAvailability'; Endpoint = $true }
        @{ Type = 'checknameavailability'; Endpoint = $true }
        @{ Type = 'usages'; Endpoint = $true }
        @{ Type = 'subscriptions/resourceGroups'; Endpoint = $false }
        @{ Type = 'checkpoints'; Endpoint = $false }
        @{ Type = 'backupInstances'; Endpoint = $false }
    ) {
        InModuleScope Bylaw -Parameters @{ Type = $Type } { param($Type) Test-BylawAliasEndpointType -ResourceType $Type } | Should -Be $Endpoint
    }

    It 'writes nothing with -WhatIf' {
        $path = Join-Path $TestDrive 'whatif.json'
        InModuleScope Bylaw -Parameters @{ Path = $path; Providers = $fakeProviders } {
            param($Path, $Providers)
            Mock Assert-BylawAzContext {}
            Mock Get-BylawAzPolicyAlias { $Providers }
            Update-BylawAliasCache -OutputPath $Path -WhatIf
            Test-Path -Path $Path | Should -BeFalse
            Test-Path -Path (Get-BylawAliasPathFilePath -SnapshotPath $Path) | Should -BeFalse
        }
    }

    It 'fails without writing when nothing matches' {
        $path = Join-Path $TestDrive 'empty.json'
        InModuleScope Bylaw -Parameters @{ Path = $path; Providers = $fakeProviders } {
            param($Path, $Providers)
            Mock Assert-BylawAzContext {}
            Mock Get-BylawAzPolicyAlias { $Providers }
            { Update-BylawAliasCache -ResourceType 'Microsoft.Nope/things' -OutputPath $Path } | Should -Throw '*returned no resource types*'
            Test-Path -Path $Path | Should -BeFalse
        }
    }

    It 'stops with a clear message when there is no Azure context' {
        InModuleScope Bylaw {
            Mock Assert-BylawAzContext { throw [System.InvalidOperationException]::new('Update-BylawAliasCache needs a signed-in Azure context. Run Connect-AzAccount first.') }
            Mock Get-BylawAzPolicyAlias {}
            { Update-BylawAliasCache -OutputPath (Join-Path $TestDrive 'x.json') } | Should -Throw '*Connect-AzAccount*'
            Should -Invoke Get-BylawAzPolicyAlias -Times 0
        }
    }
}

Describe 'A limited alias cache over the bundled snapshot (ADR-0008)' {
    BeforeAll {
        # A cache of Microsoft.Storage, as Update-BylawAliasCache -Namespace writes it, with one
        # type and two aliases: everything else in the namespace is gone, as if Azure removed it.
        function script:Write-LimitedCache([string] $Path, [string] $Covers) {
            $json = @"
{
  "schemaVersion": 1,
  "generatedAt": "2026-12-03T00:00:00Z",
  "covers": $Covers,
  "types": {
    "Microsoft.Storage/storageAccounts": {
      "aliases": {
        "Microsoft.Storage/storageAccounts/publicNetworkAccess": { "modifiable": true, "type": "String" },
        "Microsoft.Storage/storageAccounts/newSetting": { "type": "String" }
      }
    }
  }
}
"@
            [System.IO.File]::WriteAllText($Path, $json)
            $Path
        }
        $script:namespaceCache = Write-LimitedCache (Join-Path $TestDrive 'storage-namespace.json') '{ "namespaces": [ "Microsoft.Storage" ] }'
        $script:typeCache = Write-LimitedCache (Join-Path $TestDrive 'storage-type.json') '{ "resourceTypes": [ "microsoft.storage/storageaccounts" ] }'
    }

    It 'uses the cache for a namespace it covers, and the bundled snapshot for the rest' {
        InModuleScope Bylaw -Parameters @{ Path = $namespaceCache } {
            param($Path)
            $snapshot = Get-BylawAliasSnapshot -Path $Path
            # Outside what it covers: the bundled snapshot, with its Modifiable flags.
            $snapshot.GetTypeName('Microsoft.KeyVault/vaults') | Should -Be 'Microsoft.KeyVault/vaults'
            $snapshot.IsModifiable('Microsoft.KeyVault/vaults/enableRbacAuthorization') | Should -BeTrue
            # Inside it: only the cache, so an alias or type it lacks is gone, and one it adds is there.
            $snapshot.FindAlias('Microsoft.Storage/storageAccounts/newSetting') | Should -Not -BeNullOrEmpty
            $snapshot.FindAlias('Microsoft.Storage/storageAccounts/minimumTlsVersion') | Should -BeNullOrEmpty
            $snapshot.GetTypeName('Microsoft.Storage/storageAccounts/blobServices') | Should -BeNullOrEmpty
            $snapshot.IsModifiable('Microsoft.Storage/storageAccounts/publicNetworkAccess') | Should -BeTrue
            $snapshot.Description | Should -BeLike "*storage-namespace.json, for Microsoft.Storage, over the bundled snapshot *aliases.json"
        }
    }

    It 'covers only the types it names, ignoring case, when it names types rather than a namespace' {
        InModuleScope Bylaw -Parameters @{ Path = $typeCache } {
            param($Path)
            $snapshot = Get-BylawAliasSnapshot -Path $Path
            $snapshot.FindAlias('Microsoft.Storage/storageAccounts/minimumTlsVersion') | Should -BeNullOrEmpty
            $snapshot.GetTypeName('Microsoft.Storage/storageAccounts/blobServices') | Should -Be 'Microsoft.Storage/storageAccounts/blobServices'
        }
    }

    It 'uses a cache without covers on its own, as a complete one' {
        $path = Join-Path $TestDrive 'complete.json'
        [System.IO.File]::WriteAllText($path, '{ "schemaVersion": 1, "generatedAt": "2026-12-03T00:00:00Z", "types": { "Microsoft.Storage/storageAccounts": { "aliases": {} } } }')
        InModuleScope Bylaw -Parameters @{ Path = $path } {
            param($Path)
            $snapshot = Get-BylawAliasSnapshot -Path $Path
            $snapshot.GetTypeName('Microsoft.KeyVault/vaults') | Should -BeNullOrEmpty
            $snapshot.Description | Should -Be $snapshot.Path
        }
    }

    It 'rejects covers that are <Case>' -ForEach @(
        @{ Case = 'not an object'; Covers = '[ "Microsoft.Storage" ]'; Message = '*covers must be an object*' }
        @{ Case = 'a list of something other than names'; Covers = '{ "namespaces": [ 1 ] }'; Message = '*covers.namespaces must be a list of names*' }
        @{ Case = 'empty'; Covers = '{ }'; Message = '*covers names no namespace or resource type*' }
    ) {
        $path = Write-LimitedCache (Join-Path $TestDrive "bad-$([guid]::NewGuid().ToString('n')).json") $Covers
        InModuleScope Bylaw -Parameters @{ Path = $path; Message = $Message } {
            param($Path, $Message)
            { Read-BylawAliasSnapshotData -Path $Path } | Should -Throw -ExpectedMessage "BYL2010*$Message"
        }
    }

    It 'builds a policy outside what the cache covers, and names both files for a type it lacks' {
        $policies = Join-Path $TestDrive 'limited-build'
        $null = New-Item -ItemType Directory -Path $policies -Force
        Set-Content -Path (Join-Path $policies 'vault.bylaw.ps1') -Value "Policy 'vault-rbac' { Properties @{ DisplayName = 'Vaults use RBAC' }; Resource 'Microsoft.KeyVault/vaults' { Require 'RBAC' { Field enableRbacAuthorization | Must -Be `$true } }; Effect Deny }"
        $built = Build-Bylaw -Path $policies -AliasCachePath $namespaceCache -PassThru
        $built.Name | Should -Be 'vault-rbac'

        Set-Content -Path (Join-Path $policies 'blob.bylaw.ps1') -Value "Policy 'blob' { Properties @{ DisplayName = 'Blob' }; Resource 'Microsoft.Storage/storageAccounts/blobServices' { Require 'x' { Field name | Must -Be 'default' } }; Effect Deny }"
        $failure = { Build-Bylaw -Path $policies -AliasCachePath $namespaceCache -PassThru -ErrorAction Stop } | Should -Throw -PassThru
        "$($failure.Exception.Message)" | Should -BeLike '*BYL2003*storage-namespace.json, for Microsoft.Storage, over the bundled snapshot*'
    }

    It 'writes covers for a limited refresh, and none for a complete one' {
        $providers = @(
            [pscustomobject]@{ Namespace = 'Microsoft.Storage'; ResourceType = 'storageAccounts'; Aliases = @([pscustomobject]@{ Name = 'Microsoft.Storage/storageAccounts/kind2'; DefaultMetadata = $null }) }
            [pscustomobject]@{ Namespace = 'Microsoft.KeyVault'; ResourceType = 'vaults'; Aliases = @([pscustomobject]@{ Name = 'Microsoft.KeyVault/vaults/sku.name'; DefaultMetadata = $null }) }
        )
        InModuleScope Bylaw -Parameters @{ Folder = $TestDrive; Providers = $providers } {
            param($Folder, $Providers)
            Mock Assert-BylawAzContext {}
            Mock Get-BylawAzPolicyAlias { $Providers }

            $limited = Join-Path $Folder 'refresh-limited.json'
            Update-BylawAliasCache -Namespace 'Microsoft.Storage' -ResourceType 'Microsoft.KeyVault/vaults' -OutputPath $limited
            $data = ConvertFrom-BylawJson -Json (Get-Content -Path $limited -Raw)
            @($data.Keys) | Should -Be @('schemaVersion', 'generatedAt', 'covers', 'types')
            @($data.covers.namespaces) | Should -Be @('Microsoft.Storage')
            @($data.covers.resourceTypes) | Should -Be @('Microsoft.KeyVault/vaults')

            $complete = Join-Path $Folder 'refresh-complete.json'
            Update-BylawAliasCache -OutputPath $complete
            (ConvertFrom-BylawJson -Json (Get-Content -Path $complete -Raw)).Contains('covers') | Should -BeFalse
        }
    }
}
