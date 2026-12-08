#Requires -Version 7.2
<#
.SYNOPSIS
    Refreshes the bundled built-in role map and alias snapshot from Azure, when they have changed,
    and records what that changes (ADR-0046).

.DESCRIPTION
    Runs Update-BylawRoleCache and Update-BylawAliasCache into out/data-refresh, which reads Azure
    with the signed-in account (Reader is enough; nothing is created or changed). It stops if
    either file holds the signed-in tenant or subscription ID. It then compares them with
    src/Data, leaving out the generation date. When Azure has added anything, it writes src/Data
    with the additions only: what Azure no longer returns is kept and listed, unless
    -AllowRemoval, since Azure's regions can be at different points of a rollout. It re-converts the pinned Azure Landing Zones Library copy with Get-AlzCoverage.ps1
    -UpdateBaseline so the effect on real policies shows, updates the README's coverage totals, and
    writes a pull request description to out/data-refresh.md.

    The scheduled workflow .github/workflows/data-refresh.yml runs it, signed in to the
    maintainer's sandbox by OIDC, and opens a pull request for a person to review. It can also be
    run locally after Connect-AzAccount.

    Returns an object with Changed, Summary and BodyPath. In GitHub Actions it also writes them to
    GITHUB_OUTPUT.

.EXAMPLE
    Connect-AzAccount; ./build/data/Sync-BylawData.ps1
#>
[CmdletBinding()]
param(
    # Apply what Azure no longer returns too: removed roles, types and aliases, and lost metadata
    # such as the modifiable flag. Without it they are listed, and left as they are, since Azure's
    # regions can be at different points of a rollout (ADR-0046).
    [switch] $AllowRemoval
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$root = (Resolve-Path (Join-Path $PSScriptRoot '../..')).ProviderPath
. (Join-Path $root 'build/alz/AlzCoverage.Common.ps1')
. (Join-Path $PSScriptRoot 'DataRefresh.ps1')
$data = Join-Path $root 'src/Data'
$scratch = Join-Path $root 'out/data-refresh'
$utf8 = [System.Text.UTF8Encoding]::new($false)

$context = Get-AzContext
if (-not $context) {
    throw 'Not signed in to Azure. Run Connect-AzAccount (locally) or azure/login (in Actions) first.'
}
# The IDs the files must not contain: the context's, and the workflow's secrets when they're set.
$privateIds = @($context.Tenant.Id, $context.Subscription.Id, $context.Subscription.TenantId, $env:AZURE_TENANT_ID, $env:AZURE_SUBSCRIPTION_ID) | Where-Object { $_ }

Import-Module -Name (Join-Path $root 'src/Bylaw.psd1') -Force
$null = New-Item -ItemType Directory -Path $scratch -Force
$newRoles = Join-Path $scratch 'roles.json'
$newAliases = Join-Path $scratch 'aliases.json'
Update-BylawRoleCache -OutputPath $newRoles -Confirm:$false
Update-BylawAliasCache -OutputPath $newAliases -Confirm:$false
# Written beside the snapshot by Update-BylawAliasCache: each alias's path, for the evaluator (ADR-0038).
$newPaths = Join-Path $scratch 'aliases.paths.json'
Assert-BylawDataPrivate -Path $newRoles, $newAliases, $newPaths -Id $privateIds

$oldRoleMap = Read-BylawDataFile (Join-Path $data 'roles.json')
$oldSnapshot = Read-BylawDataFile (Join-Path $data 'aliases.json')
$newRoleMap = Read-BylawDataFile $newRoles
$newSnapshot = Read-BylawDataFile $newAliases
$newPathFile = Read-BylawDataFile $newPaths
# None the first time, before src/Data had a paths file.
$oldPathsFile = Join-Path $data 'aliases.paths.json'
$oldPathTypes = if (Test-Path -LiteralPath $oldPathsFile) { (Read-BylawDataFile $oldPathsFile).types } else { @{} }

# What is applied: everything Azure returned, and, unless -AllowRemoval, what it no longer returns
# kept as it was. What is withheld is what this run alone would remove.
$roleMap = if ($AllowRemoval) { $newRoleMap.roles } else { Merge-BylawRoleMap -Old $oldRoleMap.roles -New $newRoleMap.roles }
$types = if ($AllowRemoval) { $newSnapshot.types } else { Merge-BylawAliasSnapshot -Old $oldSnapshot.types -New $newSnapshot.types }
$roles = Compare-BylawRoleMap -Old $oldRoleMap.roles -New $roleMap
$aliases = Compare-BylawAliasSnapshot -Old $oldSnapshot.types -New $types
$pathTypes = if ($AllowRemoval) { $newPathFile.types } else { Merge-BylawAliasPathSet -Old $oldPathTypes -New $newPathFile.types }
$paths = Compare-BylawAliasPathSet -Old $oldPathTypes -New $pathTypes
$withheldPaths = Compare-BylawAliasPathSet -Old $pathTypes -New $newPathFile.types
$withheldRoles = Compare-BylawRoleMap -Old $roleMap -New $newRoleMap.roles
$withheldAliases = Compare-BylawAliasSnapshot -Old $types -New $newSnapshot.types
$withheld = Test-BylawDataChanged -Roles $withheldRoles -Aliases $withheldAliases -Paths $withheldPaths
if (-not (Test-BylawDataChanged -Roles $roles -Aliases $aliases -Paths $paths)) {
    if ($withheld) {
        Write-Warning 'Azure no longer returns some of the bundled roles or aliases, or their metadata. Nothing was added, so no pull request; run with -AllowRemoval to apply the removals after checking them.'
    }
    Write-Information -InformationAction Continue 'The bundled roles and aliases are up to date.'
    Write-ActionOutput -Values ([ordered]@{ changed = 'false' })
    return [pscustomobject]@{ Changed = $false; Summary = 'no change'; BodyPath = $null }
}

# The new data, as the commands write it, and what it does to the converted ALZ policies.
$module = Get-Module -Name Bylaw
& $module { param($Path, $Value) Write-BylawJsonFile -Path $Path -InputObject $Value -Confirm:$false } (Join-Path $data 'roles.json') ([ordered]@{ schemaVersion = $newRoleMap.schemaVersion; generatedAt = $newRoleMap.generatedAt; roles = $roleMap })
& $module { param($Path, $Value) Write-BylawJsonFile -Path $Path -InputObject $Value -Confirm:$false } (Join-Path $data 'aliases.json') ([ordered]@{ schemaVersion = $newSnapshot.schemaVersion; generatedAt = $newSnapshot.generatedAt; types = $types })
& $module { param($Path, $Value) Write-BylawJsonFile -Path $Path -InputObject $Value -Confirm:$false } $oldPathsFile ([ordered]@{ schemaVersion = $newPathFile.schemaVersion; generatedAt = $newPathFile.generatedAt; types = $pathTypes })
$oldBaseline = (Get-Content -Raw -LiteralPath (Join-Path $root 'tests/Alz/baseline.json') | ConvertFrom-Json -AsHashtable).definitions
$results = @(& (Join-Path $root 'build/alz/Get-AlzCoverage.ps1') -UpdateBaseline -PassThru -InformationAction SilentlyContinue)
$counts = Get-AlzCoverageCount -Results $results
Update-AlzReadmeTotal -ReadmePath (Join-Path $root 'README.md') -Counts $counts
$statusChanges = @(Get-AlzStatusChange -Results $results -Baseline $oldBaseline)

$roleCount = @($roles.Added).Count + @($roles.Removed).Count + @($roles.Renamed).Count + @($roles.Repointed).Count
$typeCount = @($aliases.TypesAdded).Count + @($aliases.TypesRemoved).Count
$aliasCount = @($aliases.AliasesAdded).Count + @($aliases.AliasesRemoved).Count + @($aliases.AliasesChanged).Count
$pathCount = @($paths.PathsAdded).Count + @($paths.PathsRemoved).Count + @($paths.PathsChanged).Count
$summary = "$roleCount role, $typeCount type, $aliasCount alias and $pathCount alias path change(s)"

$lines = [System.Collections.Generic.List[string]]::new()
$lines.Add("Refreshes the bundled built-in role map and alias snapshot from Azure: $summary. Opened by the weekly data refresh (ADR-0046).")
$lines.Add('')
$lines.Add('## Roles')
Add-BylawDataList -Lines $lines -Heading 'Added' -Items $roles.Added -Format { "$($_.Name) (``$($_.Id)``)" }
Add-BylawDataList -Lines $lines -Heading 'Removed' -Items $roles.Removed -Format { "$($_.Name) (``$($_.Id)``)" }
Add-BylawDataList -Lines $lines -Heading 'Renamed' -Items $roles.Renamed -Format { "$($_.Was) is now $($_.Name) (``$($_.Id)``)" }
Add-BylawDataList -Lines $lines -Heading 'Same name, another GUID' -Items $roles.Repointed -Format { "$($_.Name): ``$($_.Was)`` is now ``$($_.Id)``" }
if ($roleCount -eq 0) { $lines.Add(''); $lines.Add('No change.') }
$lines.Add('')
$lines.Add('## Resource types and aliases')
Add-BylawDataList -Lines $lines -Heading 'Types added' -Items $aliases.TypesAdded
Add-BylawDataList -Lines $lines -Heading 'Types removed' -Items $aliases.TypesRemoved
Add-BylawDataList -Lines $lines -Heading 'Aliases added' -Items $aliases.AliasesAdded
Add-BylawDataList -Lines $lines -Heading 'Aliases removed' -Items $aliases.AliasesRemoved
Add-BylawDataList -Lines $lines -Heading 'Aliases changed' -Items $aliases.AliasesChanged -Format { "``$($_.Alias)``: $($_.Before) is now $($_.After)" }
if ($typeCount + $aliasCount -eq 0) { $lines.Add(''); $lines.Add('No change.') }
$lines.Add('')
$lines.Add('## Alias paths')
$lines.Add('')
$lines.Add('Where each alias is in a resource''s JSON, which the evaluator reads (ADR-0038).')
Add-BylawDataList -Lines $lines -Heading 'Paths added' -Items $paths.PathsAdded
Add-BylawDataList -Lines $lines -Heading 'Paths removed' -Items $paths.PathsRemoved
Add-BylawDataList -Lines $lines -Heading 'Paths changed' -Items $paths.PathsChanged -Format { "``$($_.Alias)``: ``$($_.Before)`` is now ``$($_.After)``" }
if ($pathCount -eq 0) { $lines.Add(''); $lines.Add('No change.') }
if ($withheld) {
    $lines.Add('')
    $lines.Add('## Not applied')
    $lines.Add('')
    $lines.Add('This run no longer saw these, but Azure''s regions can be at different points of a rollout, so they are left as they are. Check them, then run `./build/data/Sync-BylawData.ps1 -AllowRemoval` to apply them.')
    Add-BylawDataList -Lines $lines -Heading 'Roles removed' -Items $withheldRoles.Removed -Format { "$($_.Name) (``$($_.Id)``)" }
    Add-BylawDataList -Lines $lines -Heading 'Roles given another GUID' -Items $withheldRoles.Repointed -Format { "$($_.Name): ``$($_.Was)`` would be ``$($_.Id)``" }
    Add-BylawDataList -Lines $lines -Heading 'Types removed' -Items $withheldAliases.TypesRemoved
    Add-BylawDataList -Lines $lines -Heading 'Aliases removed' -Items $withheldAliases.AliasesRemoved
    Add-BylawDataList -Lines $lines -Heading 'Alias paths removed' -Items $withheldPaths.PathsRemoved
    Add-BylawDataList -Lines $lines -Heading 'Aliases losing metadata' -Items $withheldAliases.AliasesChanged -Format { "``$($_.Alias)``: $($_.Before) would be $($_.After)" }
}
$lines.Add('')
$lines.Add('## Azure Landing Zones Library coverage')
$lines.Add('')
$lines.Add((Format-AlzTotalLine -Count $counts['Policy'] -Noun 'policy definitions'))
$lines.Add((Format-AlzTotalLine -Count $counts['Initiative'] -Noun 'initiatives'))
Add-AlzStatusChangeSection -Lines $lines -Changes $statusChanges
$lines.Add('')
$lines.Add('## Before merging')
$lines.Add('')
$lines.Add('- [ ] A removed role or alias isn''t one the docs, examples or golden tests rely on. CI shows a broken one.')
$lines.Add('- [ ] Review the converted files in `tests/Alz/converted`, and any status that got worse.')
$lines.Add('- [ ] CI passed. Pull requests opened by the workflow token don''t start CI themselves, so the workflow starts it on the branch; the results show here.')

$bodyPath = Join-Path $root 'out/data-refresh.md'
[System.IO.File]::WriteAllText($bodyPath, ($lines -join "`n") + "`n", $utf8)
Write-Information -InformationAction Continue "Refreshed src/Data: $summary; $($statusChanges.Count) ALZ status change(s). Description: $bodyPath"
Write-ActionOutput -Values ([ordered]@{ changed = 'true'; summary = $summary; body = $bodyPath })
[pscustomobject]@{ Changed = $true; Summary = $summary; BodyPath = $bodyPath }
