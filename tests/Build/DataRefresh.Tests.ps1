# The data refresh's comparisons and privacy check (ADR-0046), without Azure: build/data/DataRefresh.ps1.

BeforeAll {
    Set-StrictMode -Version Latest
    . (Join-Path $PSScriptRoot '../../build/data/DataRefresh.ps1')
}

Describe 'Compare-BylawRoleMap' {
    It 'finds roles added, removed, renamed and re-pointed, by name and GUID' {
        $old = [ordered]@{ Reader = 'acdd72a7'; 'Old Name' = '11111111'; Gone = '22222222'; Moved = '33333333' }
        $new = [ordered]@{ Reader = 'acdd72a7'; 'New Name' = '11111111'; Fresh = '44444444'; Moved = '55555555' }
        $result = Compare-BylawRoleMap -Old $old -New $new
        @($result.Added).Name | Should -Be @('Fresh')
        @($result.Removed).Name | Should -Be @('Gone')
        @($result.Renamed) | ForEach-Object { "$($_.Was) -> $($_.Name)" } | Should -Be @('Old Name -> New Name')
        @($result.Repointed) | ForEach-Object { "$($_.Name): $($_.Was) -> $($_.Id)" } | Should -Be @('Moved: 33333333 -> 55555555')
    }

    It 'finds nothing for the same map' {
        $map = @{ Reader = 'acdd72a7'; Contributor = 'b24988ac' }
        $result = Compare-BylawRoleMap -Old $map -New $map.Clone()
        Test-BylawDataChanged -Roles $result -Aliases (Compare-BylawAliasSnapshot -Old @{} -New @{}) | Should -BeFalse
    }
}

Describe 'Compare-BylawAliasSnapshot' {
    BeforeAll {
        $storage = 'Microsoft.Storage/storageAccounts'
        $oldStorage = @{
            "$storage/kind"              = @{}
            "$storage/minimumTlsVersion" = @{ type = 'String' }
            "$storage/gone"              = @{}
        }
        $newStorage = @{
            "$storage/kind"              = @{}
            "$storage/minimumTlsVersion" = @{ modifiable = $true; type = 'String' }
            "$storage/fresh"             = @{}
        }
        $script:Old = @{
            $storage               = @{ aliases = $oldStorage }
            'Microsoft.Old/things' = @{ aliases = @{ 'Microsoft.Old/things/name' = @{} } }
        }
        $script:New = @{
            $storage               = @{ aliases = $newStorage }
            'Microsoft.New/things' = @{ aliases = @{ 'Microsoft.New/things/name' = @{} } }
        }
    }

    It 'finds types and aliases added and removed, and changed metadata such as the modifiable flag' {
        $result = Compare-BylawAliasSnapshot -Old $Old -New $New
        @($result.TypesAdded) | Should -Be @('Microsoft.New/things')
        @($result.TypesRemoved) | Should -Be @('Microsoft.Old/things')
        @($result.AliasesAdded) | Should -Be @('Microsoft.Storage/storageAccounts/fresh')
        @($result.AliasesRemoved) | Should -Be @('Microsoft.Storage/storageAccounts/gone')
        @($result.AliasesChanged) | ForEach-Object { "$($_.Alias): $($_.Before) -> $($_.After)" } | Should -Be @('Microsoft.Storage/storageAccounts/minimumTlsVersion: type=String -> modifiable=True, type=String')
    }

    It 'leaves out the generation date, which changes every run' {
        $folder = Join-Path $TestDrive 'dates'
        $null = New-Item -ItemType Directory -Path $folder
        $a = Join-Path $folder 'a.json'
        $b = Join-Path $folder 'b.json'
        Set-Content -Path $a -Value '{ "schemaVersion": 1, "generatedAt": "2026-11-01T00:00:00Z", "types": { "A/b": { "aliases": { "A/b/c": {} } } } }'
        Set-Content -Path $b -Value '{ "schemaVersion": 1, "generatedAt": "2026-11-29T00:00:00Z", "types": { "A/b": { "aliases": { "A/b/c": {} } } } }'
        $result = Compare-BylawAliasSnapshot -Old (Read-BylawDataFile $a).types -New (Read-BylawDataFile $b).types
        $roles = Compare-BylawRoleMap -Old @{} -New @{}
        Test-BylawDataChanged -Roles $roles -Aliases $result | Should -BeFalse
    }
}

Describe 'Merging, which applies only additions (ADR-0046)' {
    It 'keeps a role Azure no longer returns, and a name''s old GUID, and adds the new ones' {
        $old = @{ Reader = 'acdd72a7'; Gone = '22222222'; Moved = '33333333'; 'Old Name' = '11111111' }
        $new = @{ Reader = 'acdd72a7'; Fresh = '44444444'; Moved = '55555555'; 'New Name' = '11111111' }
        $merged = Merge-BylawRoleMap -Old $old -New $new
        @($merged.Keys) | Should -Be @('Fresh', 'Gone', 'Moved', 'New Name', 'Old Name', 'Reader')
        $merged['Moved'] | Should -Be '33333333'
        $applied = Compare-BylawRoleMap -Old $old -New $merged
        @($applied.Added).Name | Should -Be @('Fresh')
        # New Name has Old Name's GUID, so it reads as a rename; both names are kept.
        @($applied.Renamed).Name | Should -Be @('New Name')
        @($applied.Removed).Count + @($applied.Repointed).Count | Should -Be 0
        $withheld = Compare-BylawRoleMap -Old $merged -New $new
        @($withheld.Repointed).Name | Should -Be @('Moved')
    }

    It 'keeps a type, an alias and a flag Azure no longer returns, and adds the new ones' {
        $old = @{
            'A/b'   = @{ aliases = @{ 'A/b/kept' = @{ modifiable = $true; type = 'String' }; 'A/b/gone' = @{} } }
            'A/old' = @{ aliases = @{ 'A/old/x' = @{} } }
        }
        $new = @{
            'A/b'   = @{ aliases = @{ 'A/b/kept' = @{}; 'A/b/fresh' = @{ modifiable = $true } } }
            'A/new' = @{ aliases = @{ 'A/new/x' = @{} } }
        }
        $merged = Merge-BylawAliasSnapshot -Old $old -New $new
        @($merged.Keys | Sort-Object) | Should -Be @('A/b', 'A/new', 'A/old')
        @($merged['A/b']['aliases'].Keys | Sort-Object) | Should -Be @('A/b/fresh', 'A/b/gone', 'A/b/kept')
        $merged['A/b']['aliases']['A/b/kept']['modifiable'] | Should -BeTrue
        $applied = Compare-BylawAliasSnapshot -Old $old -New $merged
        @($applied.TypesAdded) | Should -Be @('A/new')
        @($applied.AliasesAdded) | Should -Be @('A/b/fresh')
        @($applied.TypesRemoved).Count + @($applied.AliasesRemoved).Count + @($applied.AliasesChanged).Count | Should -Be 0
        $withheld = Compare-BylawAliasSnapshot -Old $merged -New $new
        @($withheld.TypesRemoved) | Should -Be @('A/old')
        @($withheld.AliasesRemoved) | Should -Be @('A/b/gone')
        @($withheld.AliasesChanged).Alias | Should -Be @('A/b/kept')
    }

    It 'writes a merged file exactly as the commands write it: <_>' -ForEach @('roles.json', 'aliases.json') {
        # A file merged with itself and written as Sync-BylawData.ps1 writes it is byte for byte the same.
        $path = Join-Path $PSScriptRoot "../../src/Data/$_"
        $data = Read-BylawDataFile $path
        $module = Import-Module -Name (Join-Path $PSScriptRoot '../../src/Bylaw.psd1') -Force -PassThru
        $document = if ($_ -eq 'roles.json') {
            [ordered]@{ schemaVersion = $data.schemaVersion; generatedAt = $data.generatedAt; roles = (Merge-BylawRoleMap -Old $data.roles -New $data.roles) }
        }
        else {
            [ordered]@{ schemaVersion = $data.schemaVersion; generatedAt = $data.generatedAt; types = (Merge-BylawAliasSnapshot -Old $data.types -New $data.types) }
        }
        $out = Join-Path $TestDrive $_
        & $module { param($Path, $Value) Write-BylawJsonFile -Path $Path -InputObject $Value -Confirm:$false } $out $document
        (Get-FileHash -LiteralPath $out).Hash | Should -Be (Get-FileHash -LiteralPath $path).Hash
    }
}

Describe 'Alias paths in the data refresh (ADR-0038)' {
    BeforeAll {
        $script:OldPaths = @{
            'Microsoft.Storage/storageAccounts' = @{ 'Microsoft.Storage/storageAccounts/minimumTlsVersion' = 'properties.minimumTlsVersion'; 'Microsoft.Storage/storageAccounts/gone' = 'properties.gone'; 'Microsoft.Storage/storageAccounts/moved' = 'properties.old' }
            'Microsoft.Old/things'              = @{ 'Microsoft.Old/things/x' = 'properties.x' }
        }
        $script:NewPaths = @{
            'Microsoft.Storage/storageAccounts' = @{ 'Microsoft.Storage/storageAccounts/minimumTlsVersion' = 'properties.minimumTlsVersion'; 'Microsoft.Storage/storageAccounts/moved' = 'properties.new'; 'Microsoft.Storage/storageAccounts/fresh' = 'properties.fresh' }
        }
    }

    It 'finds paths added, removed and changed, by alias' {
        $result = Compare-BylawAliasPathSet -Old $OldPaths -New $NewPaths
        $result.PathsAdded | Should -Be @('Microsoft.Storage/storageAccounts/fresh')
        $result.PathsRemoved | Should -Be @('Microsoft.Old/things/x', 'Microsoft.Storage/storageAccounts/gone')
        $result.PathsChanged.Count | Should -Be 1
        $result.PathsChanged[0].Alias | Should -Be 'Microsoft.Storage/storageAccounts/moved'
        $result.PathsChanged[0].Before | Should -Be 'properties.old'
        $result.PathsChanged[0].After | Should -Be 'properties.new'
    }

    It 'compares an alias several types share on each type, whatever order the types are in' {
        $vm = 'Microsoft.Compute/virtualMachines'
        $vmss = 'Microsoft.Compute/virtualMachineScaleSets'
        $shared = 'Microsoft.Compute/imagePublisher'
        $old = [ordered]@{ $vm = @{ $shared = 'properties.vm' }; $vmss = @{ $shared = 'properties.vmss' } }

        $reordered = [ordered]@{ $vmss = @{ $shared = 'properties.vmss' }; $vm = @{ $shared = 'properties.vm' } }
        $same = Compare-BylawAliasPathSet -Old $old -New $reordered
        @($same.PathsAdded) + @($same.PathsRemoved) + @($same.PathsChanged) | Should -BeNullOrEmpty

        # The type read last is unchanged, so it doesn't hide the change on the first.
        $moved = [ordered]@{ $vm = @{ $shared = 'properties.new' }; $vmss = @{ $shared = 'properties.vmss' } }
        $result = Compare-BylawAliasPathSet -Old $old -New $moved
        $result.PathsChanged.Count | Should -Be 1
        $result.PathsChanged[0].Alias | Should -Be "$shared ($vm)"
        $result.PathsChanged[0].Before | Should -Be 'properties.vm'
        $result.PathsChanged[0].After | Should -Be 'properties.new'

        $result = Compare-BylawAliasPathSet -Old $old -New ([ordered]@{ $vmss = @{ $shared = 'properties.vmss' } })
        $result.PathsRemoved | Should -Be @("$shared ($vm)")
    }

    It 'keeps a path Azure no longer returns, and takes a changed path from Azure' {
        $merged = Merge-BylawAliasPathSet -Old $OldPaths -New $NewPaths
        $merged['Microsoft.Old/things']['Microsoft.Old/things/x'] | Should -Be 'properties.x'
        $merged['Microsoft.Storage/storageAccounts']['Microsoft.Storage/storageAccounts/gone'] | Should -Be 'properties.gone'
        $merged['Microsoft.Storage/storageAccounts']['Microsoft.Storage/storageAccounts/moved'] | Should -Be 'properties.new' -Because 'the evaluator must read where Azure does'
        $merged['Microsoft.Storage/storageAccounts']['Microsoft.Storage/storageAccounts/fresh'] | Should -Be 'properties.fresh'
    }

    It 'counts path changes as a change, alone' {
        $none = [pscustomobject]@{ Added = @(); Removed = @(); Renamed = @(); Repointed = @(); TypesAdded = @(); TypesRemoved = @(); AliasesAdded = @(); AliasesRemoved = @(); AliasesChanged = @() }
        Test-BylawDataChanged -Roles $none -Aliases $none | Should -BeFalse
        Test-BylawDataChanged -Roles $none -Aliases $none -Paths (Compare-BylawAliasPathSet -Old $OldPaths -New $OldPaths) | Should -BeFalse
        Test-BylawDataChanged -Roles $none -Aliases $none -Paths (Compare-BylawAliasPathSet -Old $OldPaths -New $NewPaths) | Should -BeTrue
    }

    It 'finds every path added the first time, from no paths file' {
        @((Compare-BylawAliasPathSet -Old @{} -New $NewPaths).PathsAdded).Count | Should -Be 3
    }
}

Describe 'Assert-BylawDataPrivate' {
    BeforeAll {
        $script:File = Join-Path $TestDrive 'roles.json'
        Set-Content -Path $File -Value '{ "roles": { "Reader": "acdd72a7-3385-48ef-bd42-f606fba81ae7" } }'
    }

    It 'passes a file without the IDs' {
        { Assert-BylawDataPrivate -Path $File -Id '00000000-1111-2222-3333-444444444444' } | Should -Not -Throw
    }

    It 'fails for a file with one, ignoring case, without repeating the ID' {
        $id = 'ACDD72A7-3385-48EF-BD42-F606FBA81AE7'
        $thrown = { Assert-BylawDataPrivate -Path $File -Id $id } | Should -Throw -PassThru
        $thrown.Exception.Message | Should -BeLike '*roles.json contains the signed-in tenant or subscription ID*'
        $thrown.Exception.Message | Should -Not -BeLike "*$id*"
    }

    It 'ignores empty IDs' {
        { Assert-BylawDataPrivate -Path $File -Id @('', $null) } | Should -Not -Throw
    }
}
