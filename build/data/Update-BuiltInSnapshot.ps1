#Requires -Version 7.2
<#
.SYNOPSIS
    Writes src/Data/builtins.json, the snapshot of the built-in policies, from the conversion
    gallery's pinned Azure/azure-policy commit (ADR-0058).

.DESCRIPTION
    Reads the 'builtin' source in build/gallery/sources.psd1, downloads its pinned commit with the
    gallery's own code, which stops unless the repository is still MIT licensed, and writes each
    public cloud built-in policy's display name, versions, mode, effects, state and parameters to
    the snapshot. No Azure sign-in is needed.

    The gallery sync runs it when it moves the pin, so the pull request that moves the gallery
    moves the snapshot too. Returns what changed: Added, Removed, Changed and newly Deprecated
    policy names, and Commit.

.PARAMETER SourcesPath
    The gallery's sources file. Default: build/gallery/sources.psd1.

.PARAMETER OutputPath
    Where to write the snapshot. Default: src/Data/builtins.json.

.EXAMPLE
    ./build/data/Update-BuiltInSnapshot.ps1
#>
[CmdletBinding()]
param(
    [string] $SourcesPath,
    [string] $OutputPath
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$root = (Resolve-Path (Join-Path $PSScriptRoot '../..')).ProviderPath
if (-not $SourcesPath) { $SourcesPath = Join-Path $root 'build/gallery/sources.psd1' }
if (-not $OutputPath) { $OutputPath = Join-Path $root 'src/Data/builtins.json' }
. (Join-Path $PSScriptRoot 'BuiltInSnapshot.ps1')
. (Join-Path $root 'build/gallery/Gallery.ps1')

$source = @(Get-GallerySourceList -Path $SourcesPath | Where-Object { $_.Name -eq 'builtin' })[0]
if (-not $source) {
    throw "$SourcesPath has no 'builtin' source."
}
$cache = Join-Path $root 'out/gallery-sources'
$null = New-Item -ItemType Directory -Path $cache -Force
$sourceRoot = Get-GallerySourceRoot -Source $source -RepositoryRoot $root -CachePath $cache
$folder = @($source.Folders | Where-Object { $_ -like '*policyDefinitions' })[0]
$policies = Read-BuiltInSnapshotDefinition -Path (Join-Path $sourceRoot $folder)

$old = if (Test-Path -LiteralPath $OutputPath) { ([System.IO.File]::ReadAllText($OutputPath) | ConvertFrom-Json -AsHashtable -Depth 100)['policies'] } else { @{} }
$text = ConvertTo-BuiltInSnapshotText -Source $source.Repository -Commit $source.Commit -Policies $policies
[System.IO.File]::WriteAllText($OutputPath, $text, [System.Text.UTF8Encoding]::new($false))
# Compared as read back from the file, so both sides have the same types.
$new = ($text | ConvertFrom-Json -AsHashtable -Depth 100)['policies']
$change = Compare-BuiltInSnapshot -Old $old -New $new
Write-Information "Wrote $($policies.Count) built-in policies at $($source.Commit.Substring(0, 7)) to $OutputPath`: $($change.Added.Count) added, $($change.Removed.Count) removed, $($change.Changed.Count) changed." -InformationAction Continue
$change | Add-Member -NotePropertyName Commit -NotePropertyValue $source.Commit -PassThru
