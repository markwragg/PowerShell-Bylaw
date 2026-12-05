#Requires -Version 7.2
<#
.SYNOPSIS
    Moves the conversion gallery's pinned sources to their latest commits, when they have moved,
    and records what changes (ADR-0050).

.DESCRIPTION
    For each source downloaded from GitHub in build/gallery/sources.psd1, compares its latest
    commit with the pinned one. For each that has moved, it downloads the new commit (which stops
    unless the repository is still MIT licensed), compares its definitions with the pinned
    commit's, and converts only the ones added and changed, at both commits, to show how their
    status moves. Then it pins the new commits in sources.psd1, regenerates the snapshot of the
    built-in policies, src/Data/builtins.json, when the built-ins moved (ADR-0058), and writes a pull
    request description to out/gallery-sync.md.

    The scheduled workflow .github/workflows/gallery-sync.yml runs it and opens one pull request
    for a person to review. It can also be run locally. Sources in this repository, such as the
    ALZ copy, have their own sync (ADR-0042).

    Returns an object with Changed and BodyPath, and the sources that moved. In GitHub Actions it
    also writes Changed and Summary to GITHUB_OUTPUT.

.EXAMPLE
    ./build/gallery/Sync-GallerySources.ps1
#>
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$root = (Resolve-Path (Join-Path $PSScriptRoot '../..')).ProviderPath
$out = Join-Path $root 'out'
$cache = Join-Path $out 'gallery-sources'
$sourcesPath = Join-Path $PSScriptRoot 'sources.psd1'
$utf8 = [System.Text.UTF8Encoding]::new($false)
. (Join-Path $root 'build/Docs.ps1')
. (Join-Path $PSScriptRoot 'Gallery.ps1')
$null = New-Item -ItemType Directory -Path $cache -Force
$null = Import-Module -Name (Join-Path $root 'src/Bylaw.psd1') -Force -PassThru

# A generic client name: GitHub asks API clients for one. GITHUB_TOKEN, if set, raises the rate limit.
$headers = @{ 'User-Agent' = 'bylaw-gallery-sync'; Accept = 'application/vnd.github+json' }
if ($env:GITHUB_TOKEN) {
    $headers['Authorization'] = "Bearer $env:GITHUB_TOKEN"
}

function Get-DefinitionByPath {
    # The shown definitions of a source at a commit: relative path -> definition, with its hash.
    param([hashtable] $Source, [string] $SourceRoot)

    $map = @{}
    foreach ($definition in @(Get-GalleryDefinition -Source $Source -Root $SourceRoot)) {
        if ($definition.Excluded) {
            continue
        }
        $definition | Add-Member -NotePropertyName Hash -NotePropertyValue (Get-FileHash -LiteralPath $definition.Path -Algorithm SHA256).Hash
        $map[$definition.Relative] = $definition
    }
    $map
}

function Get-StatusByPath {
    # Converts definitions and returns their status by relative path.
    param([object[]] $Definition)

    $statuses = @{}
    if (-not $Definition -or $Definition.Count -eq 0) {
        return $statuses
    }
    $results = Invoke-GalleryConversion -Definition $Definition
    foreach ($definition in $Definition) {
        $result = $results[[System.IO.Path]::GetFullPath($definition.Path)]
        $statuses[$definition.Relative] = if ($result) { $result.Status } else { 'Failed' }
    }
    $statuses
}

$rank = @{ Converted = 0; EscapeHatch = 1; Failed = 2 }
$label = @{ Converted = 'Converted'; EscapeHatch = 'Uses Condition'; Failed = "Doesn't convert yet" }
$sourcesText = [System.IO.File]::ReadAllText($sourcesPath)
$moved = [System.Collections.Generic.List[object]]::new()
$body = [System.Collections.Generic.List[string]]::new()

foreach ($source in @(Get-GallerySourceList -Path $sourcesPath | Where-Object { -not $_['Path'] })) {
    $repository = Invoke-RestMethod -Headers $headers -Uri "https://api.github.com/repos/$($source.Repository)"
    $latest = Invoke-RestMethod -Headers $headers -Uri "https://api.github.com/repos/$($source.Repository)/commits/$($repository.default_branch)"
    if ($latest.sha -eq $source.Commit) {
        Write-Information "$($source.Title) is pinned at its latest commit, $($source.Commit.Substring(0, 7))." -InformationAction Continue
        continue
    }
    $date = ([datetime] $latest.commit.committer.date).ToUniversalTime().ToString('yyyy-MM-dd')
    Write-Information "$($source.Title) has moved from $($source.Commit.Substring(0, 7)) to $($latest.sha.Substring(0, 7)) ($date)." -InformationAction Continue

    # Both commits, downloaded; the new one stops here unless it is still MIT licensed.
    $newSource = $source.Clone()
    $newSource.Commit = $latest.sha
    $old = Get-DefinitionByPath -Source $source -SourceRoot (Get-GallerySourceRoot -Source $source -RepositoryRoot $root -CachePath $cache)
    $new = Get-DefinitionByPath -Source $newSource -SourceRoot (Get-GallerySourceRoot -Source $newSource -RepositoryRoot $root -CachePath $cache)
    $added = @($new.Keys | Where-Object { -not $old.ContainsKey($_) } | Sort-Object)
    $removed = @($old.Keys | Where-Object { -not $new.ContainsKey($_) } | Sort-Object)
    $changed = @($new.Keys | Where-Object { $old.ContainsKey($_) -and $old[$_].Hash -ne $new[$_].Hash } | Sort-Object)

    # Only what was added or changed is converted, at both commits.
    $before = Get-StatusByPath -Definition @($changed | ForEach-Object { $old[$_] })
    $after = Get-StatusByPath -Definition @(@($added) + @($changed) | ForEach-Object { $new[$_] })

    # The new pin: the commit and its address, within this source's entry only.
    $entry = [regex]::Match($sourcesText, "(?s)@\{[^@]*?Name\s*=\s*'$([regex]::Escape($source.Name))'.*?\n        \}")
    if (-not $entry.Success) {
        throw "Couldn't find the entry for '$($source.Name)' in $sourcesPath."
    }
    $sourcesText = $sourcesText.Remove($entry.Index, $entry.Length).Insert($entry.Index, $entry.Value.Replace($source.Commit, $latest.sha))

    $compare = "https://github.com/$($source.Repository)/compare/$($source.Commit)...$($latest.sha)"
    $body.Add("## $($source.Title)")
    $body.Add('')
    $body.Add("[$($source.Commit.Substring(0, 7)) &rarr; $($latest.sha.Substring(0, 7))]($compare) ($date): $($added.Count) added, $($removed.Count) removed, $($changed.Count) changed definitions shown in the gallery.")
    $statusChanges = @($changed | Where-Object { $before[$_] -ne $after[$_] } | Sort-Object { - ($rank[$after[$_]] - $rank[$before[$_]]) }, { $_ })
    if ($statusChanges.Count -gt 0) {
        $body.Add('')
        $body.Add('Status changed, worse first:')
        $body.Add('')
        foreach ($path in $statusChanges) {
            $body.Add("- $($label[$before[$path]]) &rarr; **$($label[$after[$path]])**: $($new[$path].DisplayName) (``$path``)")
        }
    }
    if ($added.Count -gt 0) {
        $body.Add('')
        $body.Add('Added:')
        $body.Add('')
        $counts = $added | Group-Object { $after[$_] } | Sort-Object { $rank[$_.Name] }
        $plural = @{ Converted = 'converted'; EscapeHatch = 'use `Condition`'; Failed = "don't convert yet" }
        $body.Add('- ' + (($counts | ForEach-Object { "$($_.Count) $($plural[$_.Name])" }) -join ', '))
        foreach ($path in @($added | Where-Object { $after[$_] -ne 'Converted' } | Select-Object -First 30)) {
            $body.Add("- $($label[$after[$path]]): $($new[$path].DisplayName) (``$path``)")
        }
    }
    if ($removed.Count -gt 0) {
        $body.Add('')
        $names = @($removed | Select-Object -First 30 | ForEach-Object { '`' + $_ + '`' }) -join ', '
        $more = if ($removed.Count -gt 30) { ', &hellip;' } else { '' }
        $body.Add("Removed: $names$more")
    }
    $body.Add('')
    $moved.Add([pscustomobject]@{ Source = $source.Name; Title = $source.Title; From = $source.Commit; To = $latest.sha; Date = $date; Added = $added.Count; Removed = $removed.Count; Changed = $changed.Count })
}

$bodyPath = Join-Path $out 'gallery-sync.md'
if ($moved.Count -gt 0) {
    [System.IO.File]::WriteAllText($sourcesPath, $sourcesText, $utf8)
    # The snapshot of the built-in policies comes from the same pinned commit (ADR-0058), so it
    # moves in the same pull request.
    if (@($moved | Where-Object Source -EQ 'builtin').Count -gt 0) {
        $snapshot = & (Join-Path $root 'build/data/Update-BuiltInSnapshot.ps1')
        $body.Add('## Snapshot of the built-in policies')
        $body.Add('')
        $body.Add("``src/Data/builtins.json``, which checks initiative members by ``-Id`` (ADR-0058), regenerated at the new pin: $($snapshot.Added.Count) added, $($snapshot.Removed.Count) removed, $($snapshot.Changed.Count) changed built-in policies.")
        if ($snapshot.Deprecated.Count -gt 0) {
            $body.Add('')
            $names = @($snapshot.Deprecated | Select-Object -First 30 | ForEach-Object { '`' + $_ + '`' }) -join ', '
            $more = if ($snapshot.Deprecated.Count -gt 30) { ', &hellip;' } else { '' }
            $body.Add("Newly deprecated, so members that include them now warn (BYL3132): $names$more")
        }
        if ($snapshot.Removed.Count -gt 0) {
            $body.Add('')
            $body.Add("Removed, so members that include them now warn (BYL3131): $(@($snapshot.Removed | Select-Object -First 30 | ForEach-Object { '`' + $_ + '`' }) -join ', ')")
        }
        $body.Add('')
    }
    $intro = @(
        'Moves the conversion gallery''s pinned sources to their latest commits (ADR-0050). Opened by the weekly gallery sync; nothing is merged automatically. The gallery is rebuilt from the new pins at the next release.'
        ''
        'Only the definitions added and changed were converted here, at both commits. Every status is from this branch''s `ConvertTo-Bylaw`.'
        ''
    )
    [System.IO.File]::WriteAllText($bodyPath, (($intro + $body) -join "`n") + "`n", $utf8)
}
$summary = ($moved | ForEach-Object { "$($_.Title) to $($_.To.Substring(0, 7))" }) -join ', '
if ($env:GITHUB_OUTPUT) {
    Add-Content -LiteralPath $env:GITHUB_OUTPUT -Value "changed=$(([string] ($moved.Count -gt 0)).ToLowerInvariant())"
    Add-Content -LiteralPath $env:GITHUB_OUTPUT -Value "summary=$summary"
}
[pscustomobject]@{ Changed = $moved.Count -gt 0; Sources = $moved.ToArray(); BodyPath = $bodyPath; Summary = $summary }
