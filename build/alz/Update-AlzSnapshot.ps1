#Requires -Version 7.2
<#
.SYNOPSIS
    Replaces the pinned copy of the Azure Landing Zones Library's policy definitions (ADR-0042).

.DESCRIPTION
    Copies the policy definitions and policy set definitions in the library's platform/alz folder,
    as they are, at one commit, into tests/Alz, and rewrites THIRD-PARTY-NOTICES.md with the
    licence and the commit. It reads the commit through the GitHub API, without cloning, and stops
    if the repository's licence at that commit isn't MIT.

    Run Get-AlzCoverage.ps1 -UpdateBaseline afterwards to record the new results.

.PARAMETER Commit
    The commit to copy, as a full SHA, or a branch or tag, which is resolved to its SHA.

.PARAMETER Destination
    Where to copy to. Defaults to tests/Alz. Get-AlzCoverage.ps1 -Latest copies into out/alz-latest.

.PARAMETER Repository
    The library's GitHub repository.

.EXAMPLE
    ./build/alz/Update-AlzSnapshot.ps1 -Commit main
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)]
    [string] $Commit,

    [string] $Destination = (Join-Path $PSScriptRoot '../../tests/Alz'),

    [string] $Repository = 'Azure/Azure-Landing-Zones-Library'
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

# A generic client name: GitHub asks API clients for one. GITHUB_TOKEN, if set, raises the rate limit.
$headers = @{ 'User-Agent' = 'bylaw-alz-snapshot'; Accept = 'application/vnd.github+json' }
if ($env:GITHUB_TOKEN) {
    $headers['Authorization'] = "Bearer $env:GITHUB_TOKEN"
}
$api = "https://api.github.com/repos/$Repository"
$folders = 'policy_definitions', 'policy_set_definitions'

$resolved = Invoke-RestMethod -Headers $headers -Uri "$api/commits/$Commit"
$sha = $resolved.sha
$date = ([datetime] $resolved.commit.committer.date).ToUniversalTime().ToString('yyyy-MM-dd')

# The licence at that commit: the copy is allowed only under MIT.
$licence = Invoke-RestMethod -Headers $headers -Uri "$api/license?ref=$sha"
if ($licence.license.spdx_id -ne 'MIT') {
    throw "The repository's licence at $sha is $($licence.license.spdx_id), not MIT, so it can't be copied under ADR-0042. Check the new licence before changing the ADR."
}
$licenceText = [System.Text.Encoding]::UTF8.GetString([System.Convert]::FromBase64String($licence.content)).Replace("`r`n", "`n").TrimEnd()
$copyright = @($licenceText -split "`n" | Where-Object { $_ -match '^\s*Copyright' }) | Select-Object -First 1
if (-not $copyright) {
    throw "The licence at $sha has no copyright line to keep in the notice."
}

$tree = Invoke-RestMethod -Headers $headers -Uri "$api/git/trees/$sha`?recursive=1"
if ($tree.truncated) {
    throw 'The repository tree is too large to list in one request.'
}
$files = @($tree.tree | Where-Object {
        $_.type -eq 'blob' -and $_.path -match "^platform/alz/($($folders -join '|'))/[^/]+\.json$"
    })
if ($files.Count -eq 0) {
    throw "No definitions under platform/alz at $sha. Has the library's layout changed?"
}

if (-not $PSCmdlet.ShouldProcess($Destination, "Replace the ALZ copy with $Repository at $sha ($($files.Count) files)")) {
    return
}
foreach ($folder in $folders) {
    $path = Join-Path $Destination $folder
    if (Test-Path -LiteralPath $path) {
        Remove-Item -LiteralPath $path -Recurse -Force
    }
    $null = New-Item -ItemType Directory -Path $path -Force
}
# Raw files as they are, byte for byte; raw.githubusercontent.com doesn't count against the API limit.
foreach ($file in $files) {
    $relative = $file.path.Substring('platform/alz/'.Length)
    $target = Join-Path $Destination $relative
    Invoke-WebRequest -Headers @{ 'User-Agent' = $headers['User-Agent'] } -Uri "https://raw.githubusercontent.com/$Repository/$sha/$($file.path)" -OutFile $target
}

$notice = @"
# Third-party notices

The files in this folder, except this notice, ``baseline.json`` and ``snapshot.json``, are copied from
the Azure Landing Zones Library, as they are, for testing only (ADR-0042). They aren't part of the
published module.

- Source: https://github.com/$Repository, folders ``platform/alz/policy_definitions`` and ``platform/alz/policy_set_definitions``
- Commit: [$sha](https://github.com/$Repository/tree/$sha) ($date)
- Licence: MIT

## Licence

``````text
$licenceText
``````
"@
[System.IO.File]::WriteAllText((Join-Path $Destination 'THIRD-PARTY-NOTICES.md'), $notice.Replace("`r`n", "`n") + "`n", [System.Text.UTF8Encoding]::new($false))
$snapshot = [ordered]@{
    repository           = $Repository
    commit               = $sha
    date                 = $date
    policyDefinitions    = @($files | Where-Object path -Like '*/policy_definitions/*').Count
    policySetDefinitions = @($files | Where-Object path -Like '*/policy_set_definitions/*').Count
}
[System.IO.File]::WriteAllText((Join-Path $Destination 'snapshot.json'), (($snapshot | ConvertTo-Json) -replace "`r`n", "`n") + "`n", [System.Text.UTF8Encoding]::new($false))

# The gallery shows this copy, and links each entry's source at the commit its alz entry names, so
# a new copy of tests/Alz moves that commit too. A copy anywhere else (-Latest) leaves it alone.
$root = (Resolve-Path (Join-Path $PSScriptRoot '../..')).ProviderPath
if ([System.IO.Path]::GetFullPath($Destination).TrimEnd('\', '/') -eq [System.IO.Path]::GetFullPath((Join-Path $root 'tests/Alz'))) {
    $sourcesPath = Join-Path $root 'build/gallery/sources.psd1'
    $sourcesText = [System.IO.File]::ReadAllText($sourcesPath)
    $entry = [regex]::Match($sourcesText, "(?s)@\{[^@]*?Name\s*=\s*'alz'.*?\n        \}")
    $pinned = [regex]::Match($entry.Value, "Commit\s*=\s*'([0-9a-f]{40})'")
    if (-not $pinned.Success) {
        throw "Couldn't find the alz entry's commit in $sourcesPath."
    }
    $sourcesText = $sourcesText.Remove($entry.Index, $entry.Length).Insert($entry.Index, $entry.Value.Replace($pinned.Groups[1].Value, $sha))
    [System.IO.File]::WriteAllText($sourcesPath, $sourcesText, [System.Text.UTF8Encoding]::new($false))
}
Write-Information -InformationAction Continue "Copied $($snapshot.policyDefinitions) policy definitions and $($snapshot.policySetDefinitions) policy set definitions from $Repository at $sha ($date) to $Destination."
