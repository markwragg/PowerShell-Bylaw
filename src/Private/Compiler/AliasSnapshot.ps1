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
    public sealed class AliasSnapshotTypes
    {
        public Dictionary<string, string[]> Types;
        public string[] Modifiable;
    }

    public static class AliasSnapshotReader
    {
        // The alias names of each type, and the aliases marked modifiable, from a snapshot's
        // 'types' object. A type whose value isn't an object with an 'aliases' object has none.
        public static AliasSnapshotTypes ReadTypes(JsonElement types)
        {
            var result = new Dictionary<string, string[]>(StringComparer.Ordinal);
            var modifiable = new List<string>();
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
                    }
                }
                result[type.Name] = names.ToArray();
            }
            return new AliasSnapshotTypes { Types = result, Modifiable = modifiable.ToArray() };
        }
    }
}
'@

function Get-BylawAliasSnapshotReader {
    # Bylaw.AliasSnapshotReader, compiled on first use; $null where it can't be compiled.
    if (-not $script:BylawUseCompiledSnapshotReader) {
        return $null
    }
    $type = 'Bylaw.AliasSnapshotReader' -as [type]
    if ($null -eq $type -and -not $script:BylawSnapshotReaderUnavailable) {
        try {
            # By name, so Add-Type compiles against the reference assemblies; giving the runtime
            # assemblies' paths leaves Dictionary undefined.
            $references = 'System.Text.Json', 'System.Collections', 'System.Runtime', 'System.Memory'
            Add-Type -Language CSharp -TypeDefinition $script:BylawAliasSnapshotReaderSource -ReferencedAssemblies $references -ErrorAction Stop
            $type = 'Bylaw.AliasSnapshotReader' -as [type]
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
    # Parses and checks a snapshot file. Returns plain data (no Bylaw classes), so Build-Bylaw can
    # read the file once and hand it to every file's runspace (ADR-0014):
    #   @{ Path; GeneratedAt; Types = Dictionary[type name -> alias names] }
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

        $reader = Get-BylawAliasSnapshotReader
        if ($null -ne $reader) {
            $walked = $reader::ReadTypes($typesElement)
            $data = @{ Path = $fullPath; GeneratedAt = $generated; Types = $walked.Types; Modifiable = $walked.Modifiable }
            $script:BylawAliasSnapshotDataCache[$fullPath] = @{ Stamp = $stamp; Data = $data }
            return $data
        }

        # The same walk in PowerShell, where the reader can't be compiled.
        $types = [System.Collections.Generic.Dictionary[string, string[]]]::new([System.StringComparer]::Ordinal)
        $modifiable = [System.Collections.Generic.List[string]]::new()
        $flag = [System.Text.Json.JsonElement]::new()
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
                }
            }
            $types[$type.Name] = $names.ToArray()
        }
    }
    finally {
        $document.Dispose()
    }

    $data = @{ Path = $fullPath; GeneratedAt = $generated; Types = $types; Modifiable = $modifiable.ToArray() }
    $script:BylawAliasSnapshotDataCache[$fullPath] = @{ Stamp = $stamp; Data = $data }
    $data
}
function New-BylawAliasSnapshot {
    # A snapshot object from Read-BylawAliasSnapshotData output. The data is only read, never
    # changed, so several runspaces can share it one after another.
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Creates an in-memory object only.')]
    [CmdletBinding()]
    [OutputType([BylawAliasSnapshot])]
    param([Parameter(Mandatory)] [hashtable] $Data)

    $modifiable = if ($Data.Modifiable) { [string[]] $Data.Modifiable } else { [string[]] @() }
    [BylawAliasSnapshot]::new($Data.Path, $Data.GeneratedAt, $Data.Types, $modifiable)
}
