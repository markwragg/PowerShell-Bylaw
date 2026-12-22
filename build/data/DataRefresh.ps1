# The data refresh's comparisons and checks (ADR-0046), for build/data/Sync-BylawData.ps1 and its
# tests. Dot-source it. The files compared are src/Data/roles.json (built-in role name -> GUID) and
# src/Data/aliases.json (type -> aliases, each with its modifiable flag and data type). Their
# generatedAt is left out: it changes every run, and a refresh with only a new date changes nothing.

function Read-BylawDataFile {
    param([Parameter(Mandatory)] [string] $Path)
    $data = [System.IO.File]::ReadAllText($Path) | ConvertFrom-Json -AsHashtable
    # ConvertFrom-Json reads the date as a DateTime; it's written back as the text it was.
    if ($data['generatedAt'] -is [datetime]) {
        $data['generatedAt'] = $data['generatedAt'].ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ', [cultureinfo]::InvariantCulture)
    }
    $data
}

function Compare-BylawRoleMap {
    # Roles added and removed, by name, and renamed (the same GUID under another name) or re-pointed
    # (the same name with another GUID). Each item has Name, Id and, for a rename or re-point, Was.
    param([Parameter(Mandatory)] [System.Collections.IDictionary] $Old, [Parameter(Mandatory)] [System.Collections.IDictionary] $New)

    $oldById = @{}
    foreach ($name in $Old.Keys) { $oldById[[string] $Old[$name]] = $name }
    $newById = @{}
    foreach ($name in $New.Keys) { $newById[[string] $New[$name]] = $name }

    $result = [pscustomobject]@{ Added = @(); Removed = @(); Renamed = @(); Repointed = @() }
    foreach ($name in @($New.Keys | Sort-Object)) {
        $id = [string] $New[$name]
        if ($Old.Contains($name)) {
            if ([string] $Old[$name] -ne $id) {
                $result.Repointed += [pscustomobject]@{ Name = $name; Id = $id; Was = [string] $Old[$name] }
            }
        }
        elseif ($oldById.ContainsKey($id)) {
            $result.Renamed += [pscustomobject]@{ Name = $name; Id = $id; Was = $oldById[$id] }
        }
        else {
            $result.Added += [pscustomobject]@{ Name = $name; Id = $id; Was = $null }
        }
    }
    foreach ($name in @($Old.Keys | Sort-Object)) {
        $id = [string] $Old[$name]
        if (-not $New.Contains($name) -and -not $newById.ContainsKey($id)) {
            $result.Removed += [pscustomobject]@{ Name = $name; Id = $id; Was = $null }
        }
    }
    $result
}

function Compare-BylawAliasSnapshot {
    # Types added and removed; aliases added and removed within types both have; and aliases whose
    # metadata changed, such as the modifiable flag, with Before and After.
    param([Parameter(Mandatory)] [System.Collections.IDictionary] $Old, [Parameter(Mandatory)] [System.Collections.IDictionary] $New)

    $metadata = {
        param($Value)
        if ($Value -is [System.Collections.IDictionary] -and $Value.Count -gt 0) {
            (@($Value.Keys | Sort-Object | ForEach-Object { "$_=$($Value[$_])" }) -join ', ')
        }
        else { '(none)' }
    }
    $result = [pscustomobject]@{ TypesAdded = @(); TypesRemoved = @(); AliasesAdded = @(); AliasesRemoved = @(); AliasesChanged = @() }
    foreach ($type in @($New.Keys | Sort-Object)) {
        if (-not $Old.Contains($type)) {
            $result.TypesAdded += $type
            continue
        }
        $oldAliases = $Old[$type]['aliases']
        $newAliases = $New[$type]['aliases']
        foreach ($alias in @($newAliases.Keys | Sort-Object)) {
            if (-not $oldAliases.Contains($alias)) {
                $result.AliasesAdded += $alias
            }
            else {
                $before = & $metadata $oldAliases[$alias]
                $after = & $metadata $newAliases[$alias]
                if ($before -ne $after) {
                    $result.AliasesChanged += [pscustomobject]@{ Alias = $alias; Before = $before; After = $after }
                }
            }
        }
        foreach ($alias in @($oldAliases.Keys | Sort-Object)) {
            if (-not $newAliases.Contains($alias)) {
                $result.AliasesRemoved += $alias
            }
        }
    }
    $result.TypesRemoved = @($Old.Keys | Where-Object { -not $New.Contains($_) } | Sort-Object)
    $result
}

function Merge-BylawRoleMap {
    # The roles of both maps, by name, in the role cache's order (ADR-0046): a role the new map
    # lacks is kept, and a name with another GUID keeps its old one. Only additions are applied, as
    # Azure's regions can be at different points of a rollout. A rename keeps both names, which
    # resolve to the same GUID.
    param([Parameter(Mandatory)] [System.Collections.IDictionary] $Old, [Parameter(Mandatory)] [System.Collections.IDictionary] $New)

    $merged = @{}
    foreach ($name in $New.Keys) { $merged[$name] = [string] $New[$name] }
    foreach ($name in $Old.Keys) { $merged[$name] = [string] $Old[$name] }
    $sorted = [ordered]@{}
    foreach ($name in ($merged.Keys | Sort-Object -Culture ([cultureinfo]::InvariantCulture))) {
        $sorted[$name] = $merged[$name]
    }
    $sorted
}

function Merge-BylawAliasSnapshot {
    # The types and aliases of both snapshots: a type or alias the new one lacks is kept, and an
    # alias's metadata is the old one's overlaid with the new one's, so a flag such as modifiable
    # is gained but not lost (ADR-0046). Plain hashtables, which the JSON writer sorts as the alias
    # cache's own file is.
    param([Parameter(Mandatory)] [System.Collections.IDictionary] $Old, [Parameter(Mandatory)] [System.Collections.IDictionary] $New)

    $types = @{}
    foreach ($type in @($Old.Keys) + @($New.Keys)) {
        if ($types.ContainsKey($type)) {
            continue
        }
        $aliases = @{}
        foreach ($source in $Old, $New) {
            if (-not $source.Contains($type)) {
                continue
            }
            foreach ($alias in $source[$type]['aliases'].Keys) {
                if (-not $aliases.ContainsKey($alias)) {
                    $aliases[$alias] = @{}
                }
                $metadata = $source[$type]['aliases'][$alias]
                if ($metadata -is [System.Collections.IDictionary]) {
                    foreach ($key in $metadata.Keys) {
                        $aliases[$alias][$key] = $metadata[$key]
                    }
                }
            }
        }
        $types[$type] = @{ aliases = $aliases }
    }
    $types
}

function Merge-BylawAliasPathSet {
    # The alias paths of both files, by type (ADR-0038): a path Azure no longer returns is kept, as
    # an alias is (ADR-0046), and a path Azure now gives differently is the new one, since the
    # evaluator must read where Azure does.
    param([Parameter(Mandatory)] [System.Collections.IDictionary] $Old, [Parameter(Mandatory)] [System.Collections.IDictionary] $New)

    $types = @{}
    foreach ($source in $Old, $New) {
        foreach ($type in $source.Keys) {
            if (-not $types.ContainsKey($type)) {
                $types[$type] = @{}
            }
            foreach ($alias in $source[$type].Keys) {
                $types[$type][$alias] = [string] $source[$type][$alias]
            }
        }
    }
    $types
}

function Compare-BylawAliasPathSet {
    # Paths added, removed and changed, with Before and After for a change. Compared by type and
    # alias: an alias that doesn't start with its type, such as Microsoft.Compute/imagePublisher, has
    # a different path in each type it applies to, so it is reported with the type after it.
    param([Parameter(Mandatory)] [System.Collections.IDictionary] $Old, [Parameter(Mandatory)] [System.Collections.IDictionary] $New)

    $flatten = {
        param($Types)
        $paths = @{}
        foreach ($type in $Types.Keys) {
            foreach ($alias in $Types[$type].Keys) {
                $label = if ($alias.StartsWith("$type/", [System.StringComparison]::OrdinalIgnoreCase)) { $alias } else { "$alias ($type)" }
                $paths[$label] = [string] $Types[$type][$alias]
            }
        }
        $paths
    }
    $before = & $flatten $Old
    $after = & $flatten $New
    $result = [pscustomobject]@{ PathsAdded = @(); PathsRemoved = @(); PathsChanged = @() }
    foreach ($alias in @($after.Keys | Sort-Object)) {
        if (-not $before.ContainsKey($alias)) {
            $result.PathsAdded += $alias
        }
        elseif ($before[$alias] -cne $after[$alias]) {
            $result.PathsChanged += [pscustomobject]@{ Alias = $alias; Before = $before[$alias]; After = $after[$alias] }
        }
    }
    $result.PathsRemoved = @($before.Keys | Where-Object { -not $after.ContainsKey($_) } | Sort-Object)
    $result
}

function Test-BylawDataChanged {
    # True when any comparison found anything.
    param([Parameter(Mandatory)] [object] $Roles, [Parameter(Mandatory)] [object] $Aliases, [object] $Paths)
    $pathLists = if ($Paths) { @($Paths.PathsAdded, $Paths.PathsRemoved, $Paths.PathsChanged) } else { @() }
    foreach ($list in @($Roles.Added, $Roles.Removed, $Roles.Renamed, $Roles.Repointed, $Aliases.TypesAdded, $Aliases.TypesRemoved, $Aliases.AliasesAdded, $Aliases.AliasesRemoved, $Aliases.AliasesChanged) + $pathLists) {
        if (@($list).Count -gt 0) {
            return $true
        }
    }
    $false
}

function Assert-BylawDataPrivate {
    # Throws when a file holds any of the given IDs, such as the sandbox's tenant and subscription.
    # The data is the same in every tenant, so one of them in it means something went wrong, and
    # the refresh stops before anything is committed.
    param([Parameter(Mandatory)] [string[]] $Path, [Parameter(Mandatory)] [AllowEmptyCollection()] [AllowEmptyString()] [AllowNull()] [string[]] $Id)

    $ids = @($Id | Where-Object { $_ -and $_.Trim() } | Sort-Object -Unique)
    foreach ($file in $Path) {
        $text = [System.IO.File]::ReadAllText($file)
        foreach ($value in $ids) {
            if ($text.IndexOf($value, [System.StringComparison]::OrdinalIgnoreCase) -ge 0) {
                # The ID itself isn't repeated, so it can't reach a log.
                throw "$([System.IO.Path]::GetFileName($file)) contains the signed-in tenant or subscription ID. Nothing was written to src/Data."
            }
        }
    }
}

function Add-BylawDataList {
    # A bulleted list under a heading, at most $Limit items, with 'and N more'.
    param(
        # The description has blank lines, which a mandatory string list would refuse.
        [Parameter(Mandatory)] [AllowEmptyString()] [AllowEmptyCollection()] [System.Collections.Generic.List[string]] $Lines,
        [Parameter(Mandatory)] [string] $Heading,
        [AllowEmptyCollection()] [object[]] $Items = @(),
        [scriptblock] $Format = { "``$_``" },
        [int] $Limit = 50
    )
    $all = @($Items)
    if ($all.Count -eq 0) {
        return
    }
    $Lines.Add('')
    $Lines.Add("$Heading ($($all.Count)):")
    $Lines.Add('')
    foreach ($item in $all | Select-Object -First $Limit) {
        $Lines.Add("- $($item | ForEach-Object $Format)")
    }
    if ($all.Count -gt $Limit) {
        $Lines.Add("- and $($all.Count - $Limit) more")
    }
}
