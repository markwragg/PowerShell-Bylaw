#Requires -Version 7.2
#Requires -Modules @{ ModuleName = 'Az.Accounts'; ModuleVersion = '3.0.0' }, @{ ModuleName = 'Az.Resources'; ModuleVersion = '7.0.0' }, @{ ModuleName = 'Az.PolicyInsights'; ModuleVersion = '1.6.0' }

<#
.SYNOPSIS
    Measures how a [*] field condition evaluates on a present, an empty and a missing array, for
    Bylaw's ADRs.

.DESCRIPTION
    Developer-only script that supports ADR-0004, ADR-0041 and ADR-0045. It is not part of the
    Bylaw module.

    Learn says a condition on a [*] field outside a count is true for an empty array. Bylaw also
    relies on it being true for a missing one, and on it being the same as a count of the elements
    that break it, equal to 0. This measures both.

    Deploy:  creates a resource group with two route tables (free), one with a route and one with
             no routes, one Audit policy definition per case, an initiative of them and an
             assignment of it to the resource group.
    Collect: triggers a compliance scan and records, for each case, whether the condition
             evaluated true (NonCompliant), false (Compliant) or something else.
    Remove:  deletes the assignment, initiative, definitions and resource group.

    Each rule is: type equals routeTables AND name equals <route table> AND <case condition>.
#>
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter', '', Justification = 'Parameters are used inside nested functions via script scope; PSSA does not track that.')]
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)]
    [ValidateSet('Deploy', 'Collect', 'Remove')]
    [string] $Action,

    [Parameter(Mandatory)]
    [guid] $SubscriptionId,

    [ValidatePattern('^[A-Za-z0-9._()-]{1,90}$')]
    [string] $ResourceGroupName = 'rg-bylaw-verify-arrays',

    [string] $Location = 'uksouth',

    [string] $OutputPath = (Get-Location).Path
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$InformationPreference = 'Continue'

$prefix = 'bylaw-verify-array'
$setName = "$prefix-set"
$assignmentName = "$prefix-assignment"
$type = 'Microsoft.Network/routeTables'
$withRoute = 'rt-bylaw-one-route'
$withoutRoutes = 'rt-bylaw-no-routes'

# The arrays under test: which route table, and which array alias. A route table with no subnets
# has no subnets property (measured for ADR-0004), so that array is missing; routes: [] may be
# stored as empty or left out, which the exists case shows.
$subjects = [ordered]@{
    present = @{ Table = $withRoute; Array = "$type/routes"; Name = 'r1' }
    empty   = @{ Table = $withoutRoutes; Array = "$type/routes"; Name = 'r1' }
    missing = @{ Table = $withRoute; Array = "$type/subnets"; Name = 'r1' }
}

# Each case is a condition on the array. Expected: what Bylaw relies on, for the present, empty and
# missing arrays, as measured 2026-11-29: on a missing array, a [*] condition is what its operator
# is on a missing field (ADR-0004), while a count is 0 (ADR-0041).
$cases = [ordered]@{
    arrayExistsFalse = @{ Expected = 'false / false / true'; Condition = { param($s) [ordered]@{ field = $s.Array; exists = $false } } }
    countEquals0     = @{ Expected = 'false / true / true'; Condition = { param($s) [ordered]@{ count = [ordered]@{ field = "$($s.Array)[*]" }; equals = 0 } } }
    elementEquals    = @{ Expected = 'true / true / false'; Condition = { param($s) [ordered]@{ field = "$($s.Array)[*].name"; equals = $s.Name } } }
    elementNotEquals = @{ Expected = 'false / true / true'; Condition = { param($s) [ordered]@{ field = "$($s.Array)[*].name"; notEquals = $s.Name } } }
    notElementEquals = @{ Expected = 'false / false / true'; Condition = { param($s) [ordered]@{ not = [ordered]@{ field = "$($s.Array)[*].name"; equals = $s.Name } } } }
    elementIn        = @{ Expected = 'true / true / false'; Condition = { param($s) [ordered]@{ field = "$($s.Array)[*].name"; in = @($s.Name, 'other') } } }
    elementGreaterOrEquals = @{ Expected = 'true / true / true'; Condition = { param($s) [ordered]@{ field = "$($s.Array)[*].name"; greaterOrEquals = 'a' } } }
    elementExistsTrue  = @{ Expected = 'true / true / false'; Condition = { param($s) [ordered]@{ field = "$($s.Array)[*].name"; exists = $true } } }
    elementExistsFalse = @{ Expected = 'false / true / true'; Condition = { param($s) [ordered]@{ field = "$($s.Array)[*].name"; exists = $false } } }
    countBreaking0   = @{ Expected = 'true / true / true'; Condition = { param($s) [ordered]@{ count = [ordered]@{ field = "$($s.Array)[*]"; where = [ordered]@{ field = "$($s.Array)[*].name"; notEquals = $s.Name } }; equals = 0 } } }
    countBreakingGt0 = @{ Expected = 'false / false / false'; Condition = { param($s) [ordered]@{ count = [ordered]@{ field = "$($s.Array)[*]"; where = [ordered]@{ field = "$($s.Array)[*].name"; notEquals = $s.Name } }; greater = 0 } } }
}

function Get-VerificationCase {
    $index = 0
    foreach ($subjectKey in $subjects.Keys) {
        foreach ($caseKey in $cases.Keys) {
            $index++
            $subject = $subjects[$subjectKey]
            [pscustomobject]@{
                DefinitionName = '{0}-{1:d2}' -f $prefix, $index
                ReferenceId    = "$subjectKey-$caseKey"
                SubjectKey     = $subjectKey
                CaseKey        = $caseKey
                Table          = $subject.Table
                Condition      = & $cases[$caseKey].Condition $subject
            }
        }
    }
}

function Invoke-Deploy {
    [CmdletBinding(SupportsShouldProcess)]
    param()

    if ($PSCmdlet.ShouldProcess($ResourceGroupName, 'Create resource group and two route tables')) {
        $null = New-AzResourceGroup -Name $ResourceGroupName -Location $Location -Force
        $routes = @{
            $withRoute     = @(@{ name = 'r1'; properties = @{ addressPrefix = '10.0.0.0/24'; nextHopType = 'VnetLocal' } })
            $withoutRoutes = @()
        }
        foreach ($table in $routes.Keys) {
            $resource = @{
                ResourceGroupName = $ResourceGroupName
                ResourceType      = $type
                ResourceName      = $table
                Location          = $Location
                Properties        = @{ routes = $routes[$table] }
                ApiVersion        = '2023-09-01'
                Force             = $true
            }
            $null = New-AzResource @resource
        }
    }

    $members = [System.Collections.Generic.List[object]]::new()
    foreach ($case in Get-VerificationCase) {
        if (-not $PSCmdlet.ShouldProcess($case.DefinitionName, "Create policy definition $($case.ReferenceId)")) {
            continue
        }
        $rule = [ordered]@{
            if   = [ordered]@{ allOf = @([ordered]@{ field = 'type'; equals = $type }, [ordered]@{ field = 'name'; equals = $case.Table }, $case.Condition) }
            then = [ordered]@{ effect = 'audit' }
        }
        $definition = @{
            Name           = $case.DefinitionName
            SubscriptionId = $SubscriptionId
            DisplayName    = "Bylaw verify arrays: $($case.ReferenceId)"
            Mode           = 'All'
            Metadata       = '{"category":"Bylaw verification"}'
            Policy         = $rule | ConvertTo-Json -Depth 20 -Compress
        }
        $null = New-AzPolicyDefinition @definition
        $members.Add([ordered]@{
                policyDefinitionId          = "/subscriptions/$SubscriptionId/providers/Microsoft.Authorization/policyDefinitions/$($case.DefinitionName)"
                policyDefinitionReferenceId = $case.ReferenceId
            })
    }

    if ($members.Count -gt 0 -and $PSCmdlet.ShouldProcess($setName, 'Create initiative and assign it')) {
        $set = @{
            Name             = $setName
            SubscriptionId   = $SubscriptionId
            DisplayName      = 'Bylaw array field verification'
            Metadata         = '{"category":"Bylaw verification"}'
            PolicyDefinition = ConvertTo-Json -InputObject $members.ToArray() -Depth 5 -Compress
        }
        $setDefinition = New-AzPolicySetDefinition @set
        $null = New-AzPolicyAssignment -Name $assignmentName -Scope "/subscriptions/$SubscriptionId/resourceGroups/$ResourceGroupName" -DisplayName 'Bylaw array field verification' -PolicyDefinition $setDefinition
    }
    Write-Information "Deployed $($members.Count) cases. Wait 15-30 minutes, then run with -Action Collect."
}

function Invoke-Collect {
    Write-Information "Starting compliance scan of $ResourceGroupName (this can take several minutes)."
    Start-AzPolicyComplianceScan -ResourceGroupName $ResourceGroupName

    $states = @{}
    foreach ($state in @(Get-AzPolicyState -SubscriptionId $SubscriptionId -ResourceGroupName $ResourceGroupName -PolicyAssignmentName $assignmentName -Filter "ResourceType eq '$type'")) {
        $states[$state.PolicyDefinitionReferenceId] = [string] $state.ComplianceState
    }
    $result = @{}
    foreach ($case in Get-VerificationCase) {
        $result[$case.ReferenceId] = switch ($states[$case.ReferenceId]) {
            'NonCompliant' { 'true' }
            'Compliant' { 'false' }
            $null { 'missing' }
            default { $_ }
        }
    }

    $lines = [System.Collections.Generic.List[string]]::new()
    $lines.Add('# Array field verification')
    $lines.Add('')
    $lines.Add("Collected $((Get-Date).ToUniversalTime().ToString('yyyy-MM-dd HH:mm')) UTC. Cell = whether the condition evaluated true (NonCompliant).")
    $lines.Add('')
    $lines.Add('- **present**: `routes` with one route, `r1`.')
    $lines.Add('- **empty**: `routes` deployed as `[]`. `arrayExistsFalse` shows whether Azure keeps it as empty (`false`) or leaves it out (`true`).')
    $lines.Add('- **missing**: `subnets` on a route table with no subnets.')
    $lines.Add('')
    $lines.Add('| Case | Bylaw relies on (present / empty / missing) | present | empty | missing |')
    $lines.Add('|---|---|---|---|---|')
    foreach ($caseKey in $cases.Keys) {
        $cells = foreach ($subjectKey in $subjects.Keys) { $result["$subjectKey-$caseKey"] }
        $lines.Add("| $caseKey | $($cases[$caseKey].Expected) | $($cells -join ' | ') |")
    }
    $path = Join-Path $OutputPath 'array-field-results.md'
    ($lines -join "`n") + "`n" | Set-Content -Path $path -Encoding utf8NoBOM -NoNewline
    Write-Information "Wrote $path."
    $pending = @($result.Values | Where-Object { $_ -eq 'missing' }).Count
    if ($pending -gt 0) {
        Write-Warning "$pending cases have no compliance state yet. Wait and run -Action Collect again."
    }
}

function Invoke-Remove {
    [CmdletBinding(SupportsShouldProcess)]
    param()

    if ($PSCmdlet.ShouldProcess($assignmentName, 'Remove policy assignment')) {
        Remove-AzPolicyAssignment -Name $assignmentName -Scope "/subscriptions/$SubscriptionId/resourceGroups/$ResourceGroupName" -ErrorAction SilentlyContinue
    }
    if ($PSCmdlet.ShouldProcess($setName, 'Remove initiative')) {
        Remove-AzPolicySetDefinition -Name $setName -SubscriptionId $SubscriptionId -Force -ErrorAction SilentlyContinue
    }
    foreach ($case in Get-VerificationCase) {
        if ($PSCmdlet.ShouldProcess($case.DefinitionName, 'Remove policy definition')) {
            Remove-AzPolicyDefinition -Name $case.DefinitionName -SubscriptionId $SubscriptionId -Force -ErrorAction SilentlyContinue
        }
    }
    if ($PSCmdlet.ShouldProcess($ResourceGroupName, 'Remove resource group')) {
        $null = Remove-AzResourceGroup -Name $ResourceGroupName -Force -ErrorAction SilentlyContinue
    }
    Write-Information 'Removed verification resources.'
}

$null = Set-AzContext -Subscription $SubscriptionId.ToString() -WhatIf:$false
if (-not (Test-Path $OutputPath)) {
    $null = New-Item -ItemType Directory -Path $OutputPath
}
switch ($Action) {
    'Deploy' { Invoke-Deploy }
    'Collect' { Invoke-Collect }
    'Remove' { Invoke-Remove }
}
