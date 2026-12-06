# The snapshot of the built-in policies (ADR-0058), for checking initiative members by -Id and
# completing PolicyDefinition -Id.
#
#   { "schemaVersion": 1, "source": "Azure/azure-policy", "commit": "...",
#     "policies": { "<name>": { "displayName", "version", "versions", "mode", "effects",
#                               "preview"?, "deprecated"?, "parameters": { ... } } } }
#
# Bundled only: built-in definitions are the same in every tenant, and a newer snapshot comes with
# a release. ./build/data/Update-BuiltInSnapshot.ps1 writes it from the gallery's pinned commit.

$script:BylawBuiltInSnapshotSchemaVersion = 1
$script:BylawBuiltInPolicyPrefix = '/providers/Microsoft.Authorization/policyDefinitions/'
# Tests point this at a small snapshot of their own.
$script:BylawBuiltInSnapshotPath = $null
$script:BylawBuiltInSnapshotCache = $null

function Get-BylawBuiltInSnapshotPath {
    if ($script:BylawBuiltInSnapshotPath) {
        return $script:BylawBuiltInSnapshotPath
    }
    Join-Path -Path $ExecutionContext.SessionState.Module.ModuleBase -ChildPath 'Data/builtins.json'
}

function Get-BylawBuiltInSnapshot {
    # The snapshot, read once per path: @{ Path; Commit; Policies = Dictionary[name -> entry as
    # parsed], ignoring case }. Get-BylawBuiltInPolicy gives one policy in the form the member checks
    # take. $null, with a warning, when the file can't be read.
    [OutputType([hashtable])]
    param()

    $path = [System.IO.Path]::GetFullPath((Get-BylawBuiltInSnapshotPath))
    if ($script:BylawBuiltInSnapshotCache -and $script:BylawBuiltInSnapshotCache.Path -eq $path) {
        return $script:BylawBuiltInSnapshotCache
    }
    $document = $null
    try {
        # ConvertFrom-Json rather than ConvertFrom-BylawJson, which takes seconds over 3,700
        # policies. The snapshot has no date-like strings for it to turn into dates.
        $document = [System.IO.File]::ReadAllText($path) | ConvertFrom-Json -AsHashtable -Depth 100
    }
    catch {
        Write-Warning "The snapshot of the built-in policies, '$path', couldn't be read, so members by -Id aren't checked: $($_.Exception.Message)"
        return $null
    }
    if ($document -isnot [System.Collections.IDictionary] -or $document['schemaVersion'] -ne $script:BylawBuiltInSnapshotSchemaVersion -or $document['policies'] -isnot [System.Collections.IDictionary]) {
        Write-Warning "'$path' isn't a snapshot of the built-in policies (schemaVersion $($script:BylawBuiltInSnapshotSchemaVersion)), so members by -Id aren't checked."
        return $null
    }
    $policies = [System.Collections.Generic.Dictionary[string, object]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($entry in $document['policies'].GetEnumerator()) {
        # The name as the snapshot writes it, for messages, whatever case it is looked up in.
        $entry.Value['name'] = [string] $entry.Key
        $policies[[string] $entry.Key] = $entry.Value
    }
    $script:BylawBuiltInSnapshotCache = @{
        Path     = $path
        Commit   = [string] $document['commit']
        Policies = $policies
        Plain    = [System.Collections.Generic.Dictionary[string, hashtable]]::new([System.StringComparer]::OrdinalIgnoreCase)
    }
    $script:BylawBuiltInSnapshotCache
}

function Get-BylawBuiltInPolicy {
    # One built-in policy from the snapshot, or $null: Name, DisplayName, Version, Versions, Mode,
    # Effects, Preview, Deprecated, and Parameters in the plain form of
    # ConvertTo-BylawPlainParameterList.
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory)] [hashtable] $Snapshot,
        [Parameter(Mandatory)] [string] $Name
    )

    $plain = $null
    if ($Snapshot.Plain.TryGetValue($Name, [ref] $plain)) {
        return $plain
    }
    $policy = $null
    if (-not $Snapshot.Policies.TryGetValue($Name, [ref] $policy)) {
        return $null
    }
    $parameters = if ($policy['parameters'] -is [System.Collections.IDictionary]) {
        foreach ($parameter in @($policy['parameters'].GetEnumerator())) {
            $declared = $parameter.Value
            @{
                Name          = [string] $parameter.Key
                Type          = [string] $declared['type']
                HasDefault    = $declared.Contains('defaultValue')
                Default       = if ($declared.Contains('defaultValue')) { $declared['defaultValue'] } else { $null }
                AllowedValues = if ($declared.Contains('allowedValues')) { [object[]] @($declared['allowedValues']) } else { $null }
            }
        }
    }

    $plain = @{
        Name        = [string] $policy['name']
        DisplayName = [string] $policy['displayName']
        Version     = [string] $policy['version']
        Versions    = [string[]] @($policy['versions'])
        Mode        = [string] $policy['mode']
        Effects     = [string[]] @($policy['effects'])
        Preview     = $policy['preview'] -eq $true
        Deprecated  = $policy['deprecated'] -eq $true
        Parameters  = [object[]] @($parameters)
    }
    $Snapshot.Plain[$Name] = $plain
    $plain
}
function Get-BylawBuiltInPolicyName {
    # The name in a built-in policy's ID, at the tenant root with no scope, or $null: a definition
    # at a management group or subscription is a custom one.
    [OutputType([string])]
    param([AllowNull()] [AllowEmptyString()] [string] $DefinitionId)

    if ($DefinitionId -match "^(?i:$([regex]::Escape($script:BylawBuiltInPolicyPrefix)))([^/]+)$") {
        return $Matches[1]
    }
    $null
}
