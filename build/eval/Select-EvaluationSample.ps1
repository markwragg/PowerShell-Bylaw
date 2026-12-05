#Requires -Version 7.2
<#
.SYNOPSIS
    Chooses the built-in policies the Agent Skill's evaluation asks an agent to write, and copies
    them into build/eval/sample.

.DESCRIPTION
    Run once, and again only to change the sample: the sample is fixed, so figures from different
    runs can be compared. It reads the built-ins the conversion gallery converted (ADR-0050): the
    pinned source in out/gallery-sources and the gallery's index in out/gallery, both written by
    ./build/build.ps1 -Task Gallery.

    A built-in can be in the sample when:
      - it converted without Condition, so Bylaw's keywords can express it;
      - its mode is All or Indexed, and it isn't preview or deprecated;
      - every parameter has a default, so the comparison can read it with the defaults put in, and
        a different parameter name isn't a miss;
      - its description is a request of 60 characters or more.
    The built-ins are taken in order of their names, GUIDs, so the choice is spread across
    categories, up to a quota for each kind of effect.

.PARAMETER GalleryPath
    The gallery's output, for its index. Default: out/gallery.

.PARAMETER SourcePath
    The pinned built-in source. Default: the builtin folder in out/gallery-sources.
#>
[CmdletBinding()]
param(
    [string] $GalleryPath = (Join-Path $PSScriptRoot '../../out/gallery'),
    [string] $SourcePath = (Get-ChildItem -Path (Join-Path $PSScriptRoot '../../out/gallery-sources') -Directory -Filter 'builtin-*' -ErrorAction SilentlyContinue | Select-Object -First 1 -ExpandProperty FullName)
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# How many of each kind of effect, by the effect the built-in's rule sets or its effect parameter
# allows: 40 in all. Only one Append built-in meets the rules above.
$quotas = [ordered]@{
    AuditOrDeny       = 18
    AuditIfNotExists  = 6
    DeployIfNotExists = 6
    Modify            = 6
    Append            = 1
    DenyAction        = 2
    Manual            = 1
}

if (-not $SourcePath -or -not (Test-Path -LiteralPath $SourcePath)) {
    throw 'The built-in source is not in out/gallery-sources. Run ./build/build.ps1 -Task Gallery first.'
}
$index = Get-Content -LiteralPath (Join-Path $GalleryPath 'index.json') -Raw | ConvertFrom-Json -AsHashtable
$converted = @{}
foreach ($entry in $index['entries']) {
    if ($entry['s'] -eq 'builtin' -and $entry['k'] -eq 'Policy' -and $entry['r'] -eq 'Converted') {
        $converted[$entry['p'].Split('/')[1]] = $entry
    }
}

function Get-EffectKind {
    # The kind of effect a built-in has: the literal effect, or the effects its parameter allows.
    param([System.Collections.IDictionary] $Properties)

    $effect = [string] $Properties['policyRule']['then']['effect']
    $effects = if ($effect -match "^\[parameters\('(?<name>[^']+)'\)\]$") {
        $parameter = $Properties['parameters'][$Matches['name']]
        @($parameter['allowedValues']) + @($parameter['defaultValue'])
    }
    else {
        @($effect)
    }
    $effects = @($effects | Where-Object { $_ } | ForEach-Object { ([string] $_).ToLowerInvariant() })
    switch ($true) {
        { $effects -contains 'deployifnotexists' } { return 'DeployIfNotExists' }
        { $effects -contains 'auditifnotexists' } { return 'AuditIfNotExists' }
        { $effects -contains 'modify' } { return 'Modify' }
        { $effects -contains 'append' } { return 'Append' }
        { $effects -contains 'denyaction' } { return 'DenyAction' }
        { $effects -contains 'manual' } { return 'Manual' }
        { $effects -contains 'audit' -or $effects -contains 'deny' } { return 'AuditOrDeny' }
    }
    $null
}

$candidates = foreach ($file in Get-ChildItem -Path (Join-Path $SourcePath 'built-in-policies/policyDefinitions') -Filter '*.json' -File -Recurse) {
    if ($file.FullName -match '[\\/]Azure Government[\\/]') {
        continue
    }
    $definition = Get-Content -LiteralPath $file.FullName -Raw | ConvertFrom-Json -AsHashtable
    $name = [string] $definition['name']
    if (-not $converted.ContainsKey($name)) {
        continue
    }
    $properties = $definition['properties']
    $metadata = $properties['metadata']
    $description = [string] $properties['description']
    $parameters = if ($properties['parameters']) { $properties['parameters'] } else { @{} }
    $allDefaults = -not @($parameters.Values | Where-Object { -not $_.ContainsKey('defaultValue') }).Count
    if ($properties['mode'] -notin 'All', 'Indexed' -or
        ($metadata -and ($metadata['preview'] -or $metadata['deprecated'])) -or
        -not $allDefaults -or
        $description.Length -lt 60) {
        continue
    }
    $kind = Get-EffectKind -Properties $properties
    if ($kind) {
        [pscustomobject]@{ Name = $name; Kind = $kind; File = $file; DisplayName = [string] $properties['displayName'] }
    }
}

$sampleRoot = Join-Path $PSScriptRoot 'sample'
if (Test-Path -LiteralPath $sampleRoot) {
    Get-ChildItem -Path $sampleRoot -Filter '*.json' -File | Remove-Item
}
$null = New-Item -ItemType Directory -Path $sampleRoot -Force
$chosen = foreach ($kind in $quotas.Keys) {
    $ofKind = @($candidates | Where-Object Kind -EQ $kind | Sort-Object -Property Name -Culture ([cultureinfo]::InvariantCulture))
    if ($ofKind.Count -lt $quotas[$kind]) {
        Write-Warning "Only $($ofKind.Count) built-ins of kind $kind can be in the sample, not $($quotas[$kind])."
    }
    $ofKind | Select-Object -First $quotas[$kind]
}
foreach ($entry in $chosen) {
    Copy-Item -LiteralPath $entry.File.FullName -Destination (Join-Path $sampleRoot "$($entry.Name).json")
}
Copy-Item -LiteralPath (Join-Path $SourcePath 'LICENCE.gallery') -Destination (Join-Path $sampleRoot 'LICENCE') -Force

$lines = [System.Collections.Generic.List[string]]::new()
$lines.Add('# The built-ins the Agent Skill''s evaluation asks an agent to write, chosen by')
$lines.Add('# build/eval/Select-EvaluationSample.ps1 from Azure/azure-policy at the commit the conversion')
$lines.Add('# gallery pins (build/gallery/sources.psd1). Each is <Name>.json beside this file.')
$lines.Add('@{')
$lines.Add('    Cases = @(')
foreach ($entry in $chosen) {
    $lines.Add("        @{ Name = '$($entry.Name)'; Kind = '$($entry.Kind)'; DisplayName = '$($entry.DisplayName.Replace("'", "''"))' }")
}
$lines.Add('    )')
$lines.Add('}')
# LF line endings, as the repository stores every text file (ADR-0009).
[System.IO.File]::WriteAllText((Join-Path $sampleRoot 'sample.psd1'), (($lines -join "`n") + "`n"), [System.Text.UTF8Encoding]::new($false))
Write-Information "Chose $(@($chosen).Count) built-ins into $sampleRoot." -InformationAction Continue
