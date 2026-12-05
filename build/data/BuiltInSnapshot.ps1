# The snapshot of the built-in policies (ADR-0058), for build/data/Update-BuiltInSnapshot.ps1, the
# gallery sync and their tests. Dot-source it.
#
# src/Data/builtins.json holds each public cloud built-in policy, by name: display name, version,
# versions, mode, effects, preview and deprecated, and its parameters' types, defaults and allowed
# values. One policy per line, sorted by name, so a refresh's diff shows the policies that changed.

$script:BuiltInSnapshotEffectNames = @('Audit', 'AuditIfNotExists', 'Append', 'Deny', 'DenyAction', 'DeployIfNotExists', 'Disabled', 'Manual', 'Modify')

function ConvertTo-BuiltInSnapshotEntry {
    # One built-in definition, as parsed JSON, as its snapshot entry: an ordered dictionary.
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param([Parameter(Mandatory)] [System.Collections.IDictionary] $Definition)

    $properties = $Definition['properties']
    $metadata = if ($properties['metadata'] -is [System.Collections.IDictionary]) { $properties['metadata'] } else { @{} }
    $version = if ($properties['version']) { [string] $properties['version'] } elseif ($metadata['version']) { ([string] $metadata['version']) -replace '-deprecated$', '' } else { '1.0.0' }
    $versions = if ($properties['versions']) { [string[]] @($properties['versions']) } else { [string[]] @($version) }

    $parameters = [ordered]@{}
    if ($properties['parameters'] -is [System.Collections.IDictionary]) {
        foreach ($name in @($properties['parameters'].Keys)) {
            $declared = $properties['parameters'][$name]
            $entry = [ordered]@{ type = [string] $declared['type'] }
            if ($declared.Contains('defaultValue')) {
                $entry['defaultValue'] = $declared['defaultValue']
            }
            if ($declared.Contains('allowedValues')) {
                $entry['allowedValues'] = [object[]] @($declared['allowedValues'])
            }
            $parameters[[string] $name] = $entry
        }
    }

    $result = [ordered]@{
        displayName = [string] $properties['displayName']
        version     = $version
        versions    = [string[]] @($versions)
        mode        = [string] $properties['mode']
        effects     = [string[]] @(Get-BuiltInSnapshotEffect -Properties $properties)
    }
    if ($metadata['preview'] -eq $true) {
        $result['preview'] = $true
    }
    if ($metadata['deprecated'] -eq $true) {
        $result['deprecated'] = $true
    }
    $result['parameters'] = $parameters
    $result
}

function Get-BuiltInSnapshotEffect {
    # The effects a policy can have: its literal effect, or the values its effect parameter allows,
    # or else its default.
    param([Parameter(Mandatory)] [System.Collections.IDictionary] $Properties)

    $rule = $Properties['policyRule']
    if ($rule -isnot [System.Collections.IDictionary] -or $rule['then'] -isnot [System.Collections.IDictionary]) {
        return
    }
    $effect = [string] $rule['then']['effect']
    $values = @($effect)
    if ($effect -match "^\[parameters\('([^']+)'\)\]$") {
        $name = $Matches[1]
        $parameter = $null
        if ($Properties['parameters'] -is [System.Collections.IDictionary]) {
            foreach ($key in @($Properties['parameters'].Keys)) {
                if ($key -ieq $name) { $parameter = $Properties['parameters'][$key] }
            }
        }
        $values = if ($parameter -and $parameter['allowedValues']) { @($parameter['allowedValues']) } elseif ($parameter) { @($parameter['defaultValue']) } else { @() }
    }
    @($values | ForEach-Object { $value = "$_"; $script:BuiltInSnapshotEffectNames | Where-Object { $_ -ieq $value } } | Sort-Object -Unique)
}

function ConvertTo-BuiltInSnapshotText {
    # The snapshot file's text: its header, then one policy per line, sorted by name.
    [OutputType([string])]
    param(
        [Parameter(Mandatory)] [string] $Source,
        [Parameter(Mandatory)] [string] $Commit,
        [Parameter(Mandatory)] [System.Collections.IDictionary] $Policies
    )

    $lines = [System.Collections.Generic.List[string]]::new()
    $lines.Add('{')
    $lines.Add('  "schemaVersion": 1,')
    $lines.Add("  ""source"": $(ConvertTo-Json -InputObject $Source),")
    $lines.Add("  ""commit"": $(ConvertTo-Json -InputObject $Commit),")
    $lines.Add('  "policies": {')
    $names = [string[]] @($Policies.Keys)
    [System.Array]::Sort($names, [System.StringComparer]::Ordinal)
    for ($index = 0; $index -lt $names.Count; $index++) {
        $comma = if ($index -lt $names.Count - 1) { ',' } else { '' }
        $entry = ConvertTo-Json -InputObject $Policies[$names[$index]] -Depth 20 -Compress
        $lines.Add("    $(ConvertTo-Json -InputObject $names[$index]): $entry$comma")
    }
    $lines.Add('  }')
    $lines.Add('}')
    ($lines -join "`n") + "`n"
}

function Read-BuiltInSnapshotDefinition {
    # The public cloud built-in policies under a source's downloaded folder, as snapshot entries
    # by name. Azure Government copies are left out, as in the gallery.
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param([Parameter(Mandatory)] [string] $Path)

    $policies = [ordered]@{}
    foreach ($file in @(Get-ChildItem -LiteralPath $Path -Recurse -File -Filter '*.json' | Sort-Object FullName)) {
        $relative = [System.IO.Path]::GetRelativePath($Path, $file.FullName).Replace('\', '/')
        if ("/$relative" -match '/Azure Government/') {
            continue
        }
        $definition = [System.IO.File]::ReadAllText($file.FullName) | ConvertFrom-Json -AsHashtable -Depth 100
        if ($definition -isnot [System.Collections.IDictionary] -or -not $definition['name'] -or $definition['properties'] -isnot [System.Collections.IDictionary]) {
            throw "$relative isn't a policy definition with a name and properties. Has the repository's layout changed?"
        }
        $policies[[string] $definition['name']] = ConvertTo-BuiltInSnapshotEntry -Definition $definition
    }
    $policies
}

function Compare-BuiltInSnapshot {
    # What changed between two snapshots' policies: Added, Removed and Changed names, and Deprecated,
    # the names deprecated in the new one and not in the old.
    param(
        [Parameter(Mandatory)] [System.Collections.IDictionary] $Old,
        [Parameter(Mandatory)] [System.Collections.IDictionary] $New
    )

    $text = { param($Entry) ConvertTo-Json -InputObject $Entry -Depth 20 -Compress }
    [pscustomobject]@{
        Added      = [string[]] @($New.Keys | Where-Object { -not $Old.Contains($_) } | Sort-Object)
        Removed    = [string[]] @($Old.Keys | Where-Object { -not $New.Contains($_) } | Sort-Object)
        Changed    = [string[]] @($New.Keys | Where-Object { $Old.Contains($_) -and (& $text $Old[$_]) -cne (& $text $New[$_]) } | Sort-Object)
        Deprecated = [string[]] @($New.Keys | Where-Object { $New[$_]['deprecated'] -eq $true -and -not ($Old.Contains($_) -and $Old[$_]['deprecated'] -eq $true) } | Sort-Object)
    }
}
