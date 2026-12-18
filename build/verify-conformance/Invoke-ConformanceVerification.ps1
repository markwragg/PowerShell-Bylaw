#Requires -Version 7.2
#Requires -Modules @{ ModuleName = 'Az.Accounts'; ModuleVersion = '3.0.0' }, @{ ModuleName = 'Az.Resources'; ModuleVersion = '7.0.0' }, @{ ModuleName = 'Az.PolicyInsights'; ModuleVersion = '1.6.0' }

<#
.SYNOPSIS
    Records how Azure Policy evaluates the conformance suite's cases, for Test-BylawCompliance's tests.

.DESCRIPTION
    Developer-only script that supports ADR-0038. It is not part of the Bylaw module.

    The cases are in tests/Conformance/Cases.ps1. Each is a policy rule evaluated against one
    fixture: a route table, a network security group with two rules, and one with none, all free.

    Deploy:  creates the resource group rg-bylaw-conf and the fixtures, one policy definition per
             case (bylaw-conf-NNN), an initiative containing them, and an assignment of it to the
             resource group. Definitions Azure refuses are recorded as rejected.
    Collect: triggers an on-demand compliance scan and records, for each case, its fixture's state:
             Compliant, NonCompliant, or NotApplicable when the assignment has states but none for
             the fixture. It also records the fixtures, their child resources, the resource group
             and the subscription as Azure Resource Manager returns them, for the test to evaluate.
             Subscription and tenant ids are replaced with zeros.
    Remove:  deletes the assignment, initiative, definitions and resource group.

    Run Deploy, wait 15-30 minutes for the assignment to take effect, then run Collect (re-run it
    if cases are still missing), check the diff of the recording, and then run Remove.

.PARAMETER Action
    Deploy, Collect or Remove.

.PARAMETER SubscriptionId
    Sandbox subscription to use. Definitions are created at subscription scope.

.PARAMETER Location
    Azure region for the resource group and fixtures. Default: uksouth.

.PARAMETER OutputPath
    The recording to write. Default: tests/Conformance/azure-results.json in this repository.

.EXAMPLE
    ./Invoke-ConformanceVerification.ps1 -Action Deploy -SubscriptionId 00000000-0000-0000-0000-000000000000
#>
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter', '', Justification = 'Parameters are used inside nested functions via script scope; PSSA does not track that.')]
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)]
    [ValidateSet('Deploy', 'Collect', 'Remove')]
    [string] $Action,

    [Parameter(Mandatory)]
    [guid] $SubscriptionId,

    [string] $Location = 'uksouth',

    [string] $OutputPath = (Join-Path $PSScriptRoot '../../tests/Conformance/azure-results.json')
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$InformationPreference = 'Continue'

. (Join-Path $PSScriptRoot '../../tests/Conformance/Cases.ps1')

$prefix = 'bylaw-conf'
$resourceGroupName = $script:BylawConformanceResourceGroup
$setName = "$prefix-set"
$assignmentName = "$prefix-assignment"
$groupId = "/subscriptions/$SubscriptionId/resourceGroups/$resourceGroupName"
# What Deploy hands to Collect: the definitions Azure refused.
$rejectedPath = Join-Path $PSScriptRoot 'out/rejected.json'

function Get-NumberedCase {
    $index = 0
    foreach ($case in Get-BylawConformanceCase) {
        $index++
        [pscustomobject]@{ Case = $case; DefinitionName = '{0}-{1:d3}' -f $prefix, $index; Rule = Get-BylawConformanceRule -Case $case }
    }
}

function Get-FixtureId {
    param([Parameter(Mandatory)] [System.Collections.IDictionary] $Fixture)
    "$groupId/providers/$($Fixture.Type)/$($Fixture.Name)"
}

function Invoke-Arm {
    # A call to Azure Resource Manager, returning its JSON as a hashtable.
    param([Parameter(Mandatory)] [string] $Path, [string] $Method = 'GET', [object] $Body)

    $request = @{ Path = $Path; Method = $Method }
    if ($PSBoundParameters.ContainsKey('Body')) { $request.Payload = ConvertTo-Json -InputObject $Body -Depth 30 -Compress }
    $response = Invoke-AzRestMethod @request
    if ($response.StatusCode -ge 400) {
        throw "$Method $Path returned $($response.StatusCode): $($response.Content)"
    }
    if ($response.Content) { $response.Content | ConvertFrom-Json -AsHashtable }
}

function Invoke-Deploy {
    [CmdletBinding(SupportsShouldProcess)]
    param()

    if ($PSCmdlet.ShouldProcess($resourceGroupName, 'Create resource group and fixtures')) {
        $null = New-AzResourceGroup -Name $resourceGroupName -Location $Location -Force
        $fixtures = Get-BylawConformanceFixture
        foreach ($key in $fixtures.Keys) {
            $fixture = $fixtures[$key]
            $body = @{ location = $Location; tags = $fixture.Tags; properties = $fixture.Properties }
            $null = Invoke-Arm -Path "$(Get-FixtureId $fixture)?api-version=$($fixture.ApiVersion)" -Method PUT -Body $body
            Write-Information "Created $($fixture.Name)."
        }
    }

    $members = [System.Collections.Generic.List[object]]::new()
    $rejected = [ordered]@{}
    foreach ($numbered in Get-NumberedCase) {
        if (-not $PSCmdlet.ShouldProcess($numbered.DefinitionName, 'Create policy definition')) {
            continue
        }
        $definition = @{
            Name           = $numbered.DefinitionName
            SubscriptionId = $SubscriptionId
            DisplayName    = "Bylaw conformance: $($numbered.Case.Id)"
            Mode           = 'All'
            Metadata       = '{"category":"Bylaw verification"}'
            Policy         = $numbered.Rule
        }
        try {
            # Az reports a refused request as a non-terminating error, which catch wouldn't see.
            $null = New-AzPolicyDefinition @definition -ErrorAction Stop
            $members.Add([ordered]@{
                    policyDefinitionId          = "/subscriptions/$SubscriptionId/providers/Microsoft.Authorization/policyDefinitions/$($numbered.DefinitionName)"
                    policyDefinitionReferenceId = $numbered.Case.Id
                })
        }
        catch {
            # A rejected definition is itself a result.
            $rejected[$numbered.Case.Id] = $_.Exception.Message
            Write-Warning "Definition $($numbered.DefinitionName) ($($numbered.Case.Id)) was rejected: $($_.Exception.Message)"
        }
    }
    if ($members.Count -eq 0) {
        throw 'No policy definitions were created; nothing to assign.'
    }

    if ($PSCmdlet.ShouldProcess($setName, 'Create initiative and assign it')) {
        $set = @{
            Name             = $setName
            SubscriptionId   = $SubscriptionId
            DisplayName      = 'Bylaw conformance'
            Metadata         = '{"category":"Bylaw verification"}'
            PolicyDefinition = ConvertTo-Json -InputObject $members.ToArray() -Depth 5 -Compress
        }
        $setDefinition = New-AzPolicySetDefinition @set
        $null = New-AzPolicyAssignment -Name $assignmentName -Scope $groupId -DisplayName 'Bylaw conformance' -PolicyDefinition $setDefinition
    }

    # Always written, so Collect can tell "none rejected" from "Deploy output not found".
    $null = New-Item -ItemType Directory -Path (Split-Path $rejectedPath) -Force
    ConvertTo-Json -InputObject $rejected | Set-Content -Path $rejectedPath -Encoding utf8NoBOM
    Write-Information "Deployed $($members.Count) case definitions ($($rejected.Count) rejected, see $rejectedPath)."
    Write-Information 'Wait 15-30 minutes, then run with -Action Collect.'
}

function Invoke-Collect {
    Write-Information "Starting compliance scan of $resourceGroupName (this can take several minutes)."
    Start-AzPolicyComplianceScan -ResourceGroupName $resourceGroupName

    $states = @(Get-AzPolicyState -SubscriptionId $SubscriptionId -ResourceGroupName $resourceGroupName -PolicyAssignmentName $assignmentName)
    $rejected = @{}
    if (Test-Path $rejectedPath) {
        $rejected = Get-Content -Path $rejectedPath -Raw | ConvertFrom-Json -AsHashtable
    }
    else {
        Write-Warning "$rejectedPath not found: rejected definitions will be recorded as missing."
    }

    $fixtures = Get-BylawConformanceFixture
    $resources = [ordered]@{}
    $related = [System.Collections.Generic.List[object]]::new()
    foreach ($key in $fixtures.Keys) {
        $fixture = $fixtures[$key]
        $id = Get-FixtureId $fixture
        $resources[$key] = Invoke-Arm -Path "$($id)?api-version=$($fixture.ApiVersion)"
        $related.Add($resources[$key])
        foreach ($child in $fixture.Children.Keys) {
            foreach ($item in @((Invoke-Arm -Path "$id/$($child)?api-version=$($fixture.ApiVersion)").value)) {
                $related.Add($item)
            }
        }
    }

    $cases = [ordered]@{}
    foreach ($numbered in Get-NumberedCase) {
        $id = $numbered.Case.Id
        $fixtureId = Get-FixtureId $fixtures[$numbered.Case.Fixture]
        $result = if ($rejected.ContainsKey($id)) {
            'Rejected'
        }
        else {
            $state = @($states | Where-Object { $_.PolicyDefinitionReferenceId -eq $id -and $_.ResourceId -eq $fixtureId } | Select-Object -First 1)
            if ($state.Count) { [string] $state[0].ComplianceState } elseif ($states.Count) { 'NotApplicable' } else { 'Missing' }
        }
        $cases[$id] = [ordered]@{ rule = $numbered.Rule; result = $result }
        if ($result -eq 'Rejected') { $cases[$id].error = $rejected[$id] }
    }

    $recording = [ordered]@{
        collected     = (Get-Date).ToUniversalTime().ToString('yyyy-MM-dd')
        resourceGroup = Invoke-Arm -Path "$($groupId)?api-version=2021-04-01"
        subscription  = Invoke-Arm -Path "/subscriptions/$($SubscriptionId)?api-version=2022-12-01"
        resources     = $resources
        related       = $related.ToArray()
        cases         = $cases
    }
    $json = ConvertTo-Json -InputObject $recording -Depth 40
    # No real ids in the repository: the subscription's and the tenant's become zeros, and its name a placeholder.
    $zero = '00000000-0000-0000-0000-000000000000'
    $json = $json -ireplace [regex]::Escape($SubscriptionId.ToString()), $zero
    $tenantId = $recording.subscription['tenantId']
    if ($tenantId) { $json = $json -ireplace [regex]::Escape($tenantId), $zero }
    $displayName = $recording.subscription['displayName']
    if ($displayName) { $json = $json.Replace((ConvertTo-Json -InputObject $displayName), '"Sandbox"') }
    # Text is stored with LF (ADR-0009).
    ($json -replace "`r`n", "`n") + "`n" | Set-Content -Path $OutputPath -Encoding utf8NoBOM -NoNewline

    $missing = @($cases.Values | Where-Object { $_.result -eq 'Missing' }).Count
    Write-Information "Wrote $OutputPath."
    if ($missing -gt 0) {
        Write-Warning "$missing cases have no compliance state yet. Wait and run -Action Collect again."
    }
}

function Invoke-Remove {
    [CmdletBinding(SupportsShouldProcess)]
    param()

    if ($PSCmdlet.ShouldProcess($assignmentName, 'Remove policy assignment')) {
        Remove-AzPolicyAssignment -Name $assignmentName -Scope $groupId -ErrorAction SilentlyContinue
    }
    if ($PSCmdlet.ShouldProcess($setName, 'Remove initiative')) {
        Remove-AzPolicySetDefinition -Name $setName -SubscriptionId $SubscriptionId -Force -ErrorAction SilentlyContinue
    }
    foreach ($numbered in Get-NumberedCase) {
        if ($PSCmdlet.ShouldProcess($numbered.DefinitionName, 'Remove policy definition')) {
            Remove-AzPolicyDefinition -Name $numbered.DefinitionName -SubscriptionId $SubscriptionId -Force -ErrorAction SilentlyContinue
        }
    }
    if ($PSCmdlet.ShouldProcess($resourceGroupName, 'Remove resource group')) {
        $null = Remove-AzResourceGroup -Name $resourceGroupName -Force -ErrorAction SilentlyContinue
    }
    Write-Information 'Removed conformance resources.'
}

$null = Set-AzContext -Subscription $SubscriptionId.ToString()

switch ($Action) {
    'Deploy' { Invoke-Deploy }
    'Collect' { Invoke-Collect }
    'Remove' { Invoke-Remove }
}
