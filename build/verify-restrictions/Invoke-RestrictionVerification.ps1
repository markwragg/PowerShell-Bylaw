#Requires -Version 7.2
#Requires -Modules @{ ModuleName = 'Az.Accounts'; ModuleVersion = '3.0.0' }

<#
.SYNOPSIS
    Spike: does Azure's checkPolicyRestrictions API give the answers a compliance scan gives, for the
    conformance suite's cases?

.DESCRIPTION
    Developer-only script, not part of the Bylaw module. Checking Test-BylawCompliance against Azure
    today means deploying fixtures, assigning the cases, and waiting 15-30 minutes for a compliance
    scan (build/verify-conformance). checkPolicyRestrictions evaluates the assignments at a scope
    against resource content given in the request, so a resource needn't exist. If its answers
    match the scan's, conformance cases could use any resource shape, and record in minutes.

    It needs the conformance suite's assignment: run build/verify-conformance's Deploy first. It then
    asks checkPolicyRestrictions about each fixture twice:

    * Recorded: the fixture as Azure Resource Manager returned it, from the recording
      (tests/Conformance/azure-results.json), with read-only properties such as provisioningState.
    * Request:  the fixture as Deploy's PUT request gives it, with only what an author writes, as an
      undeployed resource would be.

    For each case it compares the two answers with the recorded compliance scan result, and writes
    out/comparison.md, a table of every case, and out/restrictions.json, Azure's responses with
    subscription and tenant ids replaced with zeros. Nothing is written to the repository.

.PARAMETER SubscriptionId
    The sandbox subscription build/verify-conformance deployed to.

.PARAMETER RecordingPath
    The conformance recording to compare with. Default: tests/Conformance/azure-results.json.

.PARAMETER ApiVersion
    checkPolicyRestrictions' API version. Default: 2024-10-01.

.EXAMPLE
    ./build/verify-conformance/Invoke-ConformanceVerification.ps1 -Action Deploy -SubscriptionId <id>
    ./build/verify-restrictions/Invoke-RestrictionVerification.ps1 -SubscriptionId <id>
    ./build/verify-conformance/Invoke-ConformanceVerification.ps1 -Action Remove -SubscriptionId <id>
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [guid] $SubscriptionId,

    [string] $RecordingPath = (Join-Path $PSScriptRoot '../../tests/Conformance/azure-results.json'),

    [string] $ApiVersion = '2024-10-01'
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$InformationPreference = 'Continue'

. (Join-Path $PSScriptRoot '../../tests/Conformance/Cases.ps1')

$resourceGroupName = $script:BylawConformanceResourceGroup
$groupId = "/subscriptions/$SubscriptionId/resourceGroups/$resourceGroupName"
$assignmentName = 'bylaw-conf-assignment'
$outPath = Join-Path $PSScriptRoot 'out'

function Invoke-Arm {
    # A call to Azure Resource Manager, returning its status and JSON as a hashtable.
    param([Parameter(Mandatory)] [string] $Path, [string] $Method = 'GET', [object] $Body)

    $request = @{ Path = $Path; Method = $Method }
    if ($PSBoundParameters.ContainsKey('Body')) { $request.Payload = ConvertTo-Json -InputObject $Body -Depth 40 -Compress }
    $response = Invoke-AzRestMethod @request
    [pscustomobject]@{
        Status  = $response.StatusCode
        Content = if ($response.Content) { $response.Content | ConvertFrom-Json -AsHashtable } else { $null }
    }
}

function Get-RequestContent {
    # A fixture as Deploy's PUT gives it: only what an author writes.
    param([Parameter(Mandatory)] [System.Collections.IDictionary] $Fixture)
    [ordered]@{
        type       = $Fixture.Type
        name       = $Fixture.Name
        location   = $script:Location
        tags       = $Fixture.Tags
        properties = $Fixture.Properties
    }
}

function Get-RecordedContent {
    # A fixture as Azure Resource Manager returned it, with the recording's zeroed ids made real
    # again, so the content sits in the sandbox's resource group.
    param([Parameter(Mandatory)] [System.Collections.IDictionary] $Resource)
    $json = ConvertTo-Json -InputObject $Resource -Depth 40 -Compress
    $json.Replace('00000000-0000-0000-0000-000000000000', $SubscriptionId.ToString()) | ConvertFrom-Json -AsHashtable
}

function Invoke-RestrictionCheck {
    # checkPolicyRestrictions at the resource group, for one resource's content, with Audit
    # included, since the cases are Audit. Returns @{ Status; Content }.
    param([Parameter(Mandatory)] [System.Collections.IDictionary] $Content, [Parameter(Mandatory)] [string] $ResourceApiVersion)
    $body = [ordered]@{
        resourceDetails    = [ordered]@{ resourceContent = $Content; apiVersion = $ResourceApiVersion }
        includeAuditEffect = $true
    }
    Invoke-Arm -Path "$groupId/providers/Microsoft.PolicyInsights/checkPolicyRestrictions?api-version=$ApiVersion" -Method POST -Body $body
}

function Get-CaseAnswer {
    # A case's answer from a checkPolicyRestrictions response: the evaluation for its reference
    # in the conformance assignment, or why there is none.
    param([Parameter(Mandatory)] [AllowNull()] [object] $Response, [Parameter(Mandatory)] [string] $CaseId)
    if ($Response.Status -ge 400) {
        return [pscustomobject]@{ Result = "Error $($Response.Status)"; Details = $null }
    }
    $evaluations = @()
    $result = $Response.Content
    if ($result -and $result['contentEvaluationResult'] -and $result['contentEvaluationResult']['policyEvaluations']) {
        $evaluations = @($result['contentEvaluationResult']['policyEvaluations'])
    }
    foreach ($evaluation in $evaluations) {
        $info = $evaluation['policyInfo']
        if ($info -and "$($info['policyAssignmentId'])" -like "*/$assignmentName" -and $info['policyDefinitionReferenceId'] -eq $CaseId) {
            return [pscustomobject]@{ Result = [string] $evaluation['evaluationResult']; Details = $evaluation['evaluationDetails'] }
        }
    }
    [pscustomobject]@{ Result = 'NotListed'; Details = $null }
}

$null = Set-AzContext -Subscription $SubscriptionId.ToString()
if (-not (Test-Path $RecordingPath)) {
    throw "The conformance recording $RecordingPath was not found."
}
$recording = Get-Content -Path $RecordingPath -Raw | ConvertFrom-Json -AsHashtable
$assignment = Invoke-Arm -Path "$groupId/providers/Microsoft.Authorization/policyAssignments/$($assignmentName)?api-version=2023-04-01"
if ($assignment.Status -ne 200) {
    throw "The conformance assignment $assignmentName isn't in $resourceGroupName. Run build/verify-conformance's Deploy first."
}
$script:Location = $recording.resourceGroup.location

# One call per fixture and shape covers every case, since every case is in the one assignment.
$fixtures = Get-BylawConformanceFixture
$responses = [ordered]@{}
foreach ($key in $fixtures.Keys) {
    $fixture = $fixtures[$key]
    $shapes = [ordered]@{ Request = Get-RequestContent -Fixture $fixture }
    if ($recording.resources.Contains($key)) {
        $shapes.Recorded = Get-RecordedContent -Resource $recording.resources[$key]
    }
    foreach ($shape in $shapes.Keys) {
        $started = [Diagnostics.Stopwatch]::StartNew()
        $responses["$key/$shape"] = Invoke-RestrictionCheck -Content $shapes[$shape] -ResourceApiVersion $fixture.ApiVersion
        Write-Information ("{0} ({1}): HTTP {2} in {3:N1}s" -f $fixture.Name, $shape, $responses["$key/$shape"].Status, $started.Elapsed.TotalSeconds)
    }
}

$rows = foreach ($case in Get-BylawConformanceCase) {
    $recorded = $recording.cases[$case.Id]
    $scan = if ($recorded) { [string] $recorded.result } else { 'Unrecorded' }
    $stale = $recorded -and $recorded.rule -ne (Get-BylawConformanceRule -Case $case)
    $request = Get-CaseAnswer -Response $responses["$($case.Fixture)/Request"] -CaseId $case.Id
    $fromRecording = if ($responses.Contains("$($case.Fixture)/Recorded")) { Get-CaseAnswer -Response $responses["$($case.Fixture)/Recorded"] -CaseId $case.Id } else { [pscustomobject]@{ Result = 'NoRecording'; Details = $null } }
    [pscustomobject]@{
        Case          = $case.Id
        Kind          = if ($case.Then) { 'existence' } elseif ($case.If) { 'applicability' } else { 'condition' }
        Scan          = if ($stale) { "$scan (stale)" } else { $scan }
        Recorded      = $fromRecording.Result
        Request       = $request.Result
        Details       = [bool] ($request.Details -or $fromRecording.Details)
        AgreeRecorded = $fromRecording.Result -eq $scan
        AgreeRequest  = $request.Result -eq $scan
    }
}

$null = New-Item -ItemType Directory -Path $outPath -Force
$table = @(
    '| Case | Kind | Compliance scan | Restrictions, as recorded | Restrictions, as requested | Details |'
    '|---|---|---|---|---|---|'
    foreach ($row in $rows) {
        $mark = { param($Answer, $Agree) if ($Agree) { $Answer } else { "**$Answer**" } }
        '| {0} | {1} | {2} | {3} | {4} | {5} |' -f $row.Case, $row.Kind, $row.Scan, (& $mark $row.Recorded $row.AgreeRecorded), (& $mark $row.Request $row.AgreeRequest), $(if ($row.Details) { 'yes' } else { '' })
    }
)
Set-Content -Path (Join-Path $outPath 'comparison.md') -Value $table -Encoding utf8NoBOM

$json = ConvertTo-Json -InputObject ([ordered]@{ apiVersion = $ApiVersion; responses = $responses }) -Depth 50
$zero = '00000000-0000-0000-0000-000000000000'
$json = $json -ireplace [regex]::Escape($SubscriptionId.ToString()), $zero
$tenantId = (Get-AzContext).Tenant.Id
if ($tenantId) { $json = $json -ireplace [regex]::Escape($tenantId), $zero }
Set-Content -Path (Join-Path $outPath 'restrictions.json') -Value $json -Encoding utf8NoBOM

$rows | Group-Object Kind | ForEach-Object {
    $group = @($_.Group)
    Write-Information ("{0,-14} {1,3} cases: as recorded, {2} agree with the scan; as requested, {3} agree; {4} with evaluation details" -f $_.Name, $group.Count, @($group | Where-Object AgreeRecorded).Count, @($group | Where-Object AgreeRequest).Count, @($group | Where-Object Details).Count)
}
Write-Information "Wrote $(Join-Path $outPath 'comparison.md') and restrictions.json. Disagreements are in bold."
