# Alias snapshot loading and location (ADR-0008).

$script:BylawAliasSnapshotSchemaVersion = 1
$script:BylawAliasSnapshotCache = @{}
$script:BylawAliasSnapshotDataCache = @{}

# Reading a snapshot walks every alias, about 80,000 in the bundled one. In PowerShell that took
# about 1.3 seconds of a 2-second first load; compiled, it takes a few milliseconds. It is compiled
# once per process, the first time a snapshot is read, and only in the process that reads it: the
# runspaces that compile each file are given the data (ADR-0014). Where Add-Type isn't allowed, as
# in Constrained Language Mode, the walk runs in PowerShell, with the same result.
$script:BylawUseCompiledSnapshotReader = $true
$script:BylawSnapshotReaderUnavailable = $false
$script:BylawAliasSnapshotReaderSource = @'
using System;
using System.Collections.Generic;
using System.Text.Json;

namespace Bylaw
{
    // Version 2 adds AliasTypes. A new name, because a type can't be compiled again in a process
    // that has the old one, as one that imported an earlier Bylaw has.
    public sealed class AliasSnapshotTypes2
    {
        public Dictionary<string, string[]> Types;
        public string[] Modifiable;
        public Dictionary<string, string> AliasTypes;
    }

    public static class AliasSnapshotReader2
    {
        // The alias names of each type, the aliases marked modifiable, and the data type of each
        // alias Azure gives one for, from a snapshot's 'types' object. A type whose value isn't an
        // object with an 'aliases' object has none.
        public static AliasSnapshotTypes2 ReadTypes(JsonElement types)
        {
            var result = new Dictionary<string, string[]>(StringComparer.Ordinal);
            var modifiable = new List<string>();
            var aliasTypes = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
            foreach (JsonProperty type in types.EnumerateObject())
            {
                var names = new List<string>();
                JsonElement aliases;
                if (type.Value.ValueKind == JsonValueKind.Object &&
                    type.Value.TryGetProperty("aliases", out aliases) &&
                    aliases.ValueKind == JsonValueKind.Object)
                {
                    foreach (JsonProperty alias in aliases.EnumerateObject())
                    {
                        names.Add(alias.Name);
                        JsonElement flag;
                        if (alias.Value.ValueKind == JsonValueKind.Object &&
                            alias.Value.TryGetProperty("modifiable", out flag) &&
                            flag.ValueKind == JsonValueKind.True)
                        {
                            modifiable.Add(alias.Name);
                        }
                        JsonElement dataType;
                        if (alias.Value.ValueKind == JsonValueKind.Object &&
                            alias.Value.TryGetProperty("type", out dataType) &&
                            dataType.ValueKind == JsonValueKind.String)
                        {
                            aliasTypes[alias.Name] = dataType.GetString();
                        }
                    }
                }
                result[type.Name] = names.ToArray();
            }
            return new AliasSnapshotTypes2 { Types = result, Modifiable = modifiable.ToArray(), AliasTypes = aliasTypes };
        }
    }
}
'@

function Get-BylawAliasSnapshotReader {
    # Bylaw.AliasSnapshotReader2, compiled on first use; $null where it can't be compiled.
    if (-not $script:BylawUseCompiledSnapshotReader) {
        return $null
    }
    $type = 'Bylaw.AliasSnapshotReader2' -as [type]
    if ($null -eq $type -and -not $script:BylawSnapshotReaderUnavailable) {
        try {
            # By name, so Add-Type compiles against the reference assemblies; giving the runtime
            # assemblies' paths leaves Dictionary undefined.
            $references = 'System.Text.Json', 'System.Collections', 'System.Runtime', 'System.Memory'
            Add-Type -Language CSharp -TypeDefinition $script:BylawAliasSnapshotReaderSource -ReferencedAssemblies $references -ErrorAction Stop
            $type = 'Bylaw.AliasSnapshotReader2' -as [type]
        }
        catch {
            Write-Verbose "Bylaw: reading alias snapshots in PowerShell, because Add-Type failed: $($_.Exception.Message)"
            $script:BylawSnapshotReaderUnavailable = $true
        }
    }
    $type
}

function Get-BylawUserAliasCachePath {
    Join-Path -Path $HOME -ChildPath '.bylaw/aliases.json'
}

function Get-BylawBundledAliasSnapshotPath {
    Join-Path -Path $ExecutionContext.SessionState.Module.ModuleBase -ChildPath 'Data/aliases.json'
}

function Resolve-BylawAliasSnapshotPath {
    # First match wins: -AliasCachePath, bylaw.json 'aliasCache', the user cache, the bundled file.
    # An explicitly given path that does not exist is an error rather than a silent fallback.
    param(
        [string] $AliasCachePath,
        [string] $SettingsAliasCache
    )
    foreach ($explicit in @(
            @{ Path = $AliasCachePath; Source = '-AliasCachePath' }
            @{ Path = $SettingsAliasCache; Source = "bylaw.json 'aliasCache'" }
        )) {
        if ($explicit.Path) {
            if (-not (Test-Path -LiteralPath $explicit.Path -PathType Leaf)) {
                throw [System.IO.FileNotFoundException]::new("BYL2010: Alias snapshot '$($explicit.Path)' from $($explicit.Source) was not found.")
            }
            return (Resolve-Path -LiteralPath $explicit.Path).ProviderPath
        }
    }
    $userCache = Get-BylawUserAliasCachePath
    if (Test-Path -LiteralPath $userCache -PathType Leaf) {
        return $userCache
    }
    Get-BylawBundledAliasSnapshotPath
}

function Get-BylawAliasSnapshot {
    # Loads and caches a snapshot file. The cache is keyed on path and last write time, so a
    # refreshed file is picked up without restarting the session.
    param([Parameter(Mandatory)] [string] $Path)

    $fullPath = [System.IO.Path]::GetFullPath($Path)
    if (-not [System.IO.File]::Exists($fullPath)) {
        throw [System.IO.FileNotFoundException]::new("BYL2010: Alias snapshot '$fullPath' was not found.")
    }
    $stamp = [System.IO.File]::GetLastWriteTimeUtc($fullPath).Ticks
    $cached = $script:BylawAliasSnapshotCache[$fullPath]
    if ($cached -and $cached.Stamp -eq $stamp) {
        return $cached.Snapshot
    }

    $snapshot = New-BylawAliasSnapshot -Data (Read-BylawAliasSnapshotData -Path $fullPath)
    $script:BylawAliasSnapshotCache[$fullPath] = @{ Stamp = $stamp; Snapshot = $snapshot }
    $snapshot
}

function Read-BylawAliasSnapshotData {
    # The snapshot a build uses, from the file at Path: the file itself, or, when it is a limited
    # cache, which says what it covers, the cache over the bundled snapshot (ADR-0008). Plain data
    # (no Bylaw classes), so Build-Bylaw can read it once and hand it to every file's runspace
    # (ADR-0014): @{ Path; Description; GeneratedAt; Types; Modifiable; AliasTypes; Covers }.
    [CmdletBinding()]
    [OutputType([hashtable])]
    param([Parameter(Mandatory)] [string] $Path)

    $data = Read-BylawAliasSnapshotFile -Path $Path
    if ($null -eq $data.Covers) {
        return $data
    }
    $bundled = Read-BylawAliasSnapshotFile -Path (Get-BylawBundledAliasSnapshotPath)
    Merge-BylawAliasSnapshotData -Base $bundled -Cache $data
}

function Merge-BylawAliasSnapshotData {
    # A limited cache over the bundled snapshot (ADR-0008): the bundled types, less every type in a
    # namespace the cache covers and every type it covers, plus the cache's types. Within what it
    # covers the cache decides, so a type Azure removed is gone; outside it, the bundled snapshot
    # does. Neither input is changed, since both are cached.
    param([Parameter(Mandatory)] [hashtable] $Base, [Parameter(Mandatory)] [hashtable] $Cache)

    $ignoreCase = [System.StringComparer]::OrdinalIgnoreCase
    $namespaces = [System.Collections.Generic.HashSet[string]]::new([string[]] @($Cache.Covers.Namespaces), $ignoreCase)
    $coveredTypes = [System.Collections.Generic.HashSet[string]]::new([string[]] @($Cache.Covers.ResourceTypes), $ignoreCase)
    $types = [System.Collections.Generic.Dictionary[string, string[]]]::new([System.StringComparer]::Ordinal)
    $removed = [System.Collections.Generic.HashSet[string]]::new($ignoreCase)
    foreach ($entry in $Base.Types.GetEnumerator()) {
        if ($namespaces.Contains($entry.Key.Split('/')[0]) -or $coveredTypes.Contains($entry.Key)) {
            $removed.UnionWith([string[]] @($entry.Value))
            continue
        }
        $types[$entry.Key] = $entry.Value
    }
    foreach ($entry in $Cache.Types.GetEnumerator()) {
        $types[$entry.Key] = $entry.Value
    }
    $modifiable = @(@($Base.Modifiable | Where-Object { -not $removed.Contains($_) }) + @($Cache.Modifiable) | Where-Object { $_ })
    $aliasTypes = [System.Collections.Generic.Dictionary[string, string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($entry in $Base.AliasTypes.GetEnumerator()) {
        if (-not $removed.Contains($entry.Key)) { $aliasTypes[$entry.Key] = $entry.Value }
    }
    foreach ($entry in $Cache.AliasTypes.GetEnumerator()) {
        $aliasTypes[$entry.Key] = $entry.Value
    }
    $covered = (@($Cache.Covers.Namespaces) + @($Cache.Covers.ResourceTypes) | Where-Object { $_ }) -join ', '
    @{
        Path        = $Cache.Path
        Description = "$($Cache.Path), for $covered, over the bundled snapshot $($Base.Path)"
        GeneratedAt = $Cache.GeneratedAt
        Types       = $types
        Modifiable  = [string[]] $modifiable
        AliasTypes  = $aliasTypes
        Covers      = $Cache.Covers
    }
}

function Read-BylawAliasSnapshotFile {
    # Parses and checks one snapshot file, with what it covers when it is a limited cache:
    #   @{ Path; Description; GeneratedAt; Types = Dictionary[type name -> alias names]; Modifiable;
    #      Covers = @{ Namespaces; ResourceTypes } or $null }
    # Only alias names are kept; walking the JSON directly is much faster than converting it all.
    # Cached on path and last write time.
    [CmdletBinding()]
    [OutputType([hashtable])]
    param([Parameter(Mandatory)] [string] $Path)

    $fullPath = [System.IO.Path]::GetFullPath($Path)
    if (-not [System.IO.File]::Exists($fullPath)) {
        throw [System.IO.FileNotFoundException]::new("BYL2010: Alias snapshot '$fullPath' was not found.")
    }
    $stamp = [System.IO.File]::GetLastWriteTimeUtc($fullPath).Ticks
    $cached = $script:BylawAliasSnapshotDataCache[$fullPath]
    if ($cached -and $cached.Stamp -eq $stamp) {
        return $cached.Data
    }

    $notSnapshot = "BYL2010: Alias snapshot '$fullPath' is not a Bylaw alias snapshot (expected schemaVersion $($script:BylawAliasSnapshotSchemaVersion) and a 'types' object). Regenerate it with Update-BylawAliasCache."
    try {
        # Parsed from the file's bytes, which takes a tenth of the time of parsing it as text: a
        # string makes .NET convert 9 MB to UTF-16 and back. A UTF-8 byte order mark is skipped;
        # a UTF-16 file, from an editor, is read as text.
        $bytes = [System.IO.File]::ReadAllBytes($fullPath)
        $isUtf16 = $bytes.Length -ge 2 -and (($bytes[0] -eq 0xFF -and $bytes[1] -eq 0xFE) -or ($bytes[0] -eq 0xFE -and $bytes[1] -eq 0xFF))
        if ($isUtf16) {
            $document = [System.Text.Json.JsonDocument]::Parse([System.IO.File]::ReadAllText($fullPath))
        }
        else {
            $start = if ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) { 3 } else { 0 }
            $document = [System.Text.Json.JsonDocument]::Parse([System.ReadOnlyMemory[byte]]::new($bytes, $start, $bytes.Length - $start))
        }
    }
    catch {
        throw [System.IO.InvalidDataException]::new("BYL2010: Alias snapshot '$fullPath' is not valid JSON: $($_.Exception.Message)")
    }
    try {
        $root = $document.RootElement
        # TryGetProperty's out parameter needs JsonElement variables, not $null.
        $schemaVersion = [System.Text.Json.JsonElement]::new()
        $typesElement = [System.Text.Json.JsonElement]::new()
        $generatedAt = [System.Text.Json.JsonElement]::new()
        $version = 0
        if ($root.ValueKind -ne [System.Text.Json.JsonValueKind]::Object -or
            -not $root.TryGetProperty('schemaVersion', [ref] $schemaVersion) -or
            $schemaVersion.ValueKind -ne [System.Text.Json.JsonValueKind]::Number -or
            -not $schemaVersion.TryGetInt32([ref] $version) -or
            $version -ne $script:BylawAliasSnapshotSchemaVersion -or
            -not $root.TryGetProperty('types', [ref] $typesElement) -or
            $typesElement.ValueKind -ne [System.Text.Json.JsonValueKind]::Object) {
            throw [System.IO.InvalidDataException]::new($notSnapshot)
        }
        $generated = ''
        if ($root.TryGetProperty('generatedAt', [ref] $generatedAt) -and $generatedAt.ValueKind -eq [System.Text.Json.JsonValueKind]::String) {
            $generated = $generatedAt.GetString()
        }
        $covers = Read-BylawAliasSnapshotCoverage -Root $root -NotSnapshot $notSnapshot

        $reader = Get-BylawAliasSnapshotReader
        if ($null -ne $reader) {
            $walked = $reader::ReadTypes($typesElement)
            $data = @{ Path = $fullPath; Description = $fullPath; GeneratedAt = $generated; Types = $walked.Types; Modifiable = $walked.Modifiable; AliasTypes = $walked.AliasTypes; Covers = $covers }
            $script:BylawAliasSnapshotDataCache[$fullPath] = @{ Stamp = $stamp; Data = $data }
            return $data
        }

        # The same walk in PowerShell, where the reader can't be compiled.
        $types = [System.Collections.Generic.Dictionary[string, string[]]]::new([System.StringComparer]::Ordinal)
        $modifiable = [System.Collections.Generic.List[string]]::new()
        $aliasTypes = [System.Collections.Generic.Dictionary[string, string]]::new([System.StringComparer]::OrdinalIgnoreCase)
        $flag = [System.Text.Json.JsonElement]::new()
        $dataType = [System.Text.Json.JsonElement]::new()
        foreach ($type in $typesElement.EnumerateObject()) {
            $names = [System.Collections.Generic.List[string]]::new()
            $aliases = [System.Text.Json.JsonElement]::new()
            if ($type.Value.ValueKind -eq [System.Text.Json.JsonValueKind]::Object -and
                $type.Value.TryGetProperty('aliases', [ref] $aliases) -and
                $aliases.ValueKind -eq [System.Text.Json.JsonValueKind]::Object) {
                foreach ($alias in $aliases.EnumerateObject()) {
                    $names.Add($alias.Name)
                    if ($alias.Value.ValueKind -eq [System.Text.Json.JsonValueKind]::Object -and
                        $alias.Value.TryGetProperty('modifiable', [ref] $flag) -and
                        $flag.ValueKind -eq [System.Text.Json.JsonValueKind]::True) {
                        $modifiable.Add($alias.Name)
                    }
                    if ($alias.Value.ValueKind -eq [System.Text.Json.JsonValueKind]::Object -and
                        $alias.Value.TryGetProperty('type', [ref] $dataType) -and
                        $dataType.ValueKind -eq [System.Text.Json.JsonValueKind]::String) {
                        $aliasTypes[$alias.Name] = $dataType.GetString()
                    }
                }
            }
            $types[$type.Name] = $names.ToArray()
        }
    }
    finally {
        $document.Dispose()
    }

    $data = @{ Path = $fullPath; Description = $fullPath; GeneratedAt = $generated; Types = $types; Modifiable = $modifiable.ToArray(); AliasTypes = $aliasTypes; Covers = $covers }
    $script:BylawAliasSnapshotDataCache[$fullPath] = @{ Stamp = $stamp; Data = $data }
    $data
}
function Read-BylawAliasSnapshotCoverage {
    # What a limited cache covers, from its covers object: @{ Namespaces; ResourceTypes }, or $null
    # for a complete snapshot, which has none (ADR-0008).
    param([Parameter(Mandatory)] [System.Text.Json.JsonElement] $Root, [Parameter(Mandatory)] [string] $NotSnapshot)

    $coversElement = [System.Text.Json.JsonElement]::new()
    if (-not $Root.TryGetProperty('covers', [ref] $coversElement)) {
        return $null
    }
    if ($coversElement.ValueKind -ne [System.Text.Json.JsonValueKind]::Object) {
        throw [System.IO.InvalidDataException]::new("$NotSnapshot Its covers must be an object with namespaces and resourceTypes.")
    }
    $lists = @{}
    foreach ($key in 'namespaces', 'resourceTypes') {
        $list = [System.Text.Json.JsonElement]::new()
        $names = [System.Collections.Generic.List[string]]::new()
        if ($coversElement.TryGetProperty($key, [ref] $list)) {
            if ($list.ValueKind -ne [System.Text.Json.JsonValueKind]::Array) {
                throw [System.IO.InvalidDataException]::new("$NotSnapshot Its covers.$key must be a list of names.")
            }
            foreach ($item in $list.EnumerateArray()) {
                if ($item.ValueKind -ne [System.Text.Json.JsonValueKind]::String -or -not $item.GetString()) {
                    throw [System.IO.InvalidDataException]::new("$NotSnapshot Its covers.$key must be a list of names.")
                }
                $names.Add($item.GetString())
            }
        }
        $lists[$key] = $names.ToArray()
    }
    if ($lists.namespaces.Count + $lists.resourceTypes.Count -eq 0) {
        throw [System.IO.InvalidDataException]::new("$NotSnapshot Its covers names no namespace or resource type.")
    }
    @{ Namespaces = $lists.namespaces; ResourceTypes = $lists.resourceTypes }
}

function New-BylawAliasSnapshot {
    # A snapshot object from Read-BylawAliasSnapshotData output. The data is only read, never
    # changed, so several runspaces can share it one after another.
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Creates an in-memory object only.')]
    [CmdletBinding()]
    [OutputType([BylawAliasSnapshot])]
    param([Parameter(Mandatory)] [hashtable] $Data)

    $modifiable = if ($Data.Modifiable) { [string[]] $Data.Modifiable } else { [string[]] @() }
    $snapshot = [BylawAliasSnapshot]::new($Data.Path, $Data.GeneratedAt, $Data.Types, $modifiable)
    # Each alias's data type, where Azure gives one (#78).
    if ($Data.ContainsKey('AliasTypes') -and $Data.AliasTypes) {
        $snapshot.SetAliasTypes($Data.AliasTypes)
    }
    # Where it came from, for messages: the file, or a limited cache over the bundled snapshot.
    if ($Data.ContainsKey('Description') -and $Data.Description) {
        $snapshot.Description = $Data.Description
    }
    $snapshot
}
