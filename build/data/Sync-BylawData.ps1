#Requires -Version 7.2
<#
.SYNOPSIS
    Refreshes the bundled built-in role map and alias snapshot from Azure, when they have changed,
    and records what that changes (ADR-0046).

.DESCRIPTION
    Runs Update-BylawRoleCache and Update-BylawAliasCache into out/data-refresh, which reads Azure
    with the signed-in account (Reader is enough; nothing is created or changed). It stops if
    either file holds the signed-in tenant or subscription ID. It then compares them with
    src/Data, leaving out the generation date. When something changed, it copies them into
    src/Data, re-converts the pinned Azure Landing Zones Library copy with Get-AlzCoverage.ps1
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
param()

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
Assert-BylawDataPrivate -Path $newRoles, $newAliases -Id $privateIds

$roles = Compare-BylawRoleMap -Old (Read-BylawDataFile (Join-Path $data 'roles.json')).roles -New (Read-BylawDataFile $newRoles).roles
$aliases = Compare-BylawAliasSnapshot -Old (Read-BylawDataFile (Join-Path $data 'aliases.json')).types -New (Read-BylawDataFile $newAliases).types
if (-not (Test-BylawDataChanged -Roles $roles -Aliases $aliases)) {
    Write-Information -InformationAction Continue 'The bundled roles and aliases are up to date.'
    Write-ActionOutput -Values ([ordered]@{ changed = 'false' })
    return [pscustomobject]@{ Changed = $false; Summary = 'no change'; BodyPath = $null }
}

# The new data, and what it does to the converted ALZ policies.
Copy-Item -LiteralPath $newRoles, $newAliases -Destination $data -Force
$oldBaseline = (Get-Content -Raw -LiteralPath (Join-Path $root 'tests/Alz/baseline.json') | ConvertFrom-Json -AsHashtable).definitions
$results = @(& (Join-Path $root 'build/alz/Get-AlzCoverage.ps1') -UpdateBaseline -PassThru -InformationAction SilentlyContinue)
$counts = Get-AlzCoverageCount -Results $results
Update-AlzReadmeTotal -ReadmePath (Join-Path $root 'README.md') -Counts $counts
$statusChanges = @(Get-AlzStatusChange -Results $results -Baseline $oldBaseline)

$roleCount = @($roles.Added).Count + @($roles.Removed).Count + @($roles.Renamed).Count + @($roles.Repointed).Count
$typeCount = @($aliases.TypesAdded).Count + @($aliases.TypesRemoved).Count
$aliasCount = @($aliases.AliasesAdded).Count + @($aliases.AliasesRemoved).Count + @($aliases.AliasesChanged).Count
$summary = "$roleCount role, $typeCount type and $aliasCount alias change(s)"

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
