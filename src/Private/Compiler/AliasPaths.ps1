# Alias paths (ADR-0038): where each alias's value is in a resource's JSON, such as
# properties.minimumTlsVersion for Microsoft.Storage/storageAccounts/minimumTlsVersion.
#
# Only the evaluator reads them, so they are kept apart from the alias snapshot that every build
# loads: in a file beside it, named as it is with .paths.json in place of .json, such as
# aliases.paths.json beside aliases.json. Update-BylawAliasCache writes both from the same call.
# Like the snapshot, the file groups aliases by resource type, and a limited cache says what it
# covers, so it is used over the bundled paths as a limited snapshot is (ADR-0008).

$script:BylawAliasPathSchemaVersion = 1
$script:BylawAliasPathFileCache = @{}

function Get-BylawAliasPathFilePath {
    # The paths file that goes with a snapshot: beside it, aliases.paths.json for aliases.json.
    [OutputType([string])]
    param([Parameter(Mandatory)] [string] $SnapshotPath)

    $fullPath = [System.IO.Path]::GetFullPath($SnapshotPath)
    $name = [System.IO.Path]::GetFileName($fullPath)
    $stem = if ($name.EndsWith('.json', [System.StringComparison]::OrdinalIgnoreCase)) { $name.Substring(0, $name.Length - 5) } else { $name }
    [System.IO.Path]::Combine([System.IO.Path]::GetDirectoryName($fullPath), "$stem.paths.json")
}

function Read-BylawAliasPathFile {
    # Parses and checks one paths file: @{ Path; GeneratedAt; Covers; Types = Dictionary[type ->
    # Dictionary[alias -> path]] }. Cached on path and last write time.
    [CmdletBinding()]
    [OutputType([hashtable])]
    param([Parameter(Mandatory)] [string] $Path)

    $fullPath = [System.IO.Path]::GetFullPath($Path)
    $stamp = [System.IO.File]::GetLastWriteTimeUtc($fullPath).Ticks
    $cached = $script:BylawAliasPathFileCache[$fullPath]
    if ($cached -and $cached.Stamp -eq $stamp) {
        return $cached.Data
    }

    $notPaths = "Alias paths file '$fullPath' is not a Bylaw alias paths file (expected schemaVersion $($script:BylawAliasPathSchemaVersion) and a 'types' object). Regenerate it with Update-BylawAliasCache."
    try {
        # From the file's bytes, as the snapshot is read, skipping a UTF-8 byte order mark.
        $bytes = [System.IO.File]::ReadAllBytes($fullPath)
        $start = if ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) { 3 } else { 0 }
        $document = [System.Text.Json.JsonDocument]::Parse([System.ReadOnlyMemory[byte]]::new($bytes, $start, $bytes.Length - $start))
    }
    catch {
        throw [System.IO.InvalidDataException]::new("Alias paths file '$fullPath' is not valid JSON: $($_.Exception.Message)")
    }
    try {
        $root = $document.RootElement
        $schemaVersion = [System.Text.Json.JsonElement]::new()
        $typesElement = [System.Text.Json.JsonElement]::new()
        $generatedAt = [System.Text.Json.JsonElement]::new()
        $version = 0
        if ($root.ValueKind -ne [System.Text.Json.JsonValueKind]::Object -or
            -not $root.TryGetProperty('schemaVersion', [ref] $schemaVersion) -or
            $schemaVersion.ValueKind -ne [System.Text.Json.JsonValueKind]::Number -or
            -not $schemaVersion.TryGetInt32([ref] $version) -or
            $version -ne $script:BylawAliasPathSchemaVersion -or
            -not $root.TryGetProperty('types', [ref] $typesElement) -or
            $typesElement.ValueKind -ne [System.Text.Json.JsonValueKind]::Object) {
            throw [System.IO.InvalidDataException]::new($notPaths)
        }
        $generated = ''
        if ($root.TryGetProperty('generatedAt', [ref] $generatedAt) -and $generatedAt.ValueKind -eq [System.Text.Json.JsonValueKind]::String) {
            $generated = $generatedAt.GetString()
        }
        $covers = Read-BylawAliasSnapshotCoverage -Root $root -NotSnapshot $notPaths

        $ignoreCase = [System.StringComparer]::OrdinalIgnoreCase
        $types = [System.Collections.Generic.Dictionary[string, System.Collections.Generic.Dictionary[string, string]]]::new($ignoreCase)
        foreach ($type in $typesElement.EnumerateObject()) {
            if ($type.Value.ValueKind -ne [System.Text.Json.JsonValueKind]::Object) {
                throw [System.IO.InvalidDataException]::new("$notPaths Each type must be an object of alias names and paths.")
            }
            $paths = [System.Collections.Generic.Dictionary[string, string]]::new($ignoreCase)
            foreach ($alias in $type.Value.EnumerateObject()) {
                if ($alias.Value.ValueKind -ne [System.Text.Json.JsonValueKind]::String) {
                    throw [System.IO.InvalidDataException]::new("$notPaths The path of '$($alias.Name)' must be a string.")
                }
                $paths[$alias.Name] = $alias.Value.GetString()
            }
            $types[$type.Name] = $paths
        }
    }
    finally {
        $document.Dispose()
    }

    $data = @{ Path = $fullPath; GeneratedAt = $generated; Covers = $covers; Types = $types }
    $script:BylawAliasPathFileCache[$fullPath] = @{ Stamp = $stamp; Data = $data }
    $data
}

function Get-BylawBundledAliasPathFilePath {
    Get-BylawAliasPathFilePath -SnapshotPath (Get-BylawBundledAliasSnapshotPath)
}

function Read-BylawAliasPathData {
    # Each alias's path, for the snapshot at SnapshotPath (ADR-0038): a dictionary of resource type
    # to a dictionary of alias name to path, both ignoring case, as Azure does. By type, since an
    # alias that doesn't name its type, such as Microsoft.Compute/imagePublisher, has a different
    # path in each type it applies to. From the paths file beside the snapshot; for a limited
    # cache, its types over the bundled paths, as for the snapshot (ADR-0008); and the bundled paths
    # when there is no file beside it. Empty when there are no paths at all, so the evaluator finds
    # no path for an alias and says its result is inconclusive.
    [CmdletBinding()]
    [OutputType([System.Collections.Generic.Dictionary[string, System.Collections.Generic.Dictionary[string, string]]])]
    param([Parameter(Mandatory)] [string] $SnapshotPath)

    $bundledPath = Get-BylawBundledAliasPathFilePath
    $ownPath = Get-BylawAliasPathFilePath -SnapshotPath $SnapshotPath
    $files = [System.Collections.Generic.List[hashtable]]::new()
    if ([System.IO.File]::Exists($ownPath)) {
        $own = Read-BylawAliasPathFile -Path $ownPath
        if ($null -ne $own.Covers -and $ownPath -ne $bundledPath -and [System.IO.File]::Exists($bundledPath)) {
            $files.Add((Read-BylawAliasPathFile -Path $bundledPath))
        }
        $files.Add($own)
    }
    elseif ([System.IO.File]::Exists($bundledPath)) {
        Write-Verbose "No alias paths beside $SnapshotPath; using the bundled paths, $bundledPath"
        $files.Add((Read-BylawAliasPathFile -Path $bundledPath))
    }

    $ignoreCase = [System.StringComparer]::OrdinalIgnoreCase
    $types = [System.Collections.Generic.Dictionary[string, System.Collections.Generic.Dictionary[string, string]]]::new($ignoreCase)
    foreach ($file in $files) {
        if ($null -ne $file.Covers) {
            # A limited cache decides for what it covers, so a type or alias Azure removed is gone.
            $namespaces = [System.Collections.Generic.HashSet[string]]::new([string[]] @($file.Covers.Namespaces), $ignoreCase)
            $coveredTypes = [System.Collections.Generic.HashSet[string]]::new([string[]] @($file.Covers.ResourceTypes), $ignoreCase)
            foreach ($name in @($types.PSBase.Keys)) {
                if ($namespaces.Contains($name.Split('/')[0]) -or $coveredTypes.Contains($name)) {
                    $null = $types.Remove($name)
                }
            }
        }
        foreach ($entry in $file.Types.GetEnumerator()) {
            $types[$entry.Key] = $entry.Value
        }
    }
    # Whole, rather than unrolled into its entries.
    Write-Output -InputObject $types -NoEnumerate
}
