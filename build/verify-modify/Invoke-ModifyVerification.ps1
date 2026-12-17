#Requires -Version 7.2
#Requires -Modules @{ ModuleName = 'Az.Accounts'; ModuleVersion = '3.0.0' }

<#
.SYNOPSIS
    Measures what Azure's Modify and Append effects do where Microsoft Learn doesn't say, for
    ADR-0069.

.DESCRIPTION
    Developer-only script that supports ADR-0069. It is not part of the Bylaw module.

    Each case is a policy definition whose if matches one storage account by name, and whose
    Modify operations or Append details are the case. All of them are in one initiative, assigned
    to a resource group with a managed identity.

    Deploy:  creates the resource group, the definitions, the initiative and its assignment, and
             gives the assignment's identity Storage Account Contributor on the resource group.
    Collect: sends a create request for each case's storage account, with the properties the
             case gives, and reads back what Azure stored, or the error it returned. Writes the
             results as JSON. Control cases, whose answer Learn documents, show whether the
             assignment has taken effect: if one fails, wait and run Collect again.
    Remove:  deletes the storage accounts and resource group, the assignment, its role
             assignment, the initiative and the definitions.

    Modify and Append act on the request, which is what the evaluator simulates, so the cases are
    measured on create requests rather than through remediation tasks.

    Run Deploy, wait 15-30 minutes for the assignment to take effect, then Collect, then Remove.

.PARAMETER Action
    Deploy, Collect or Remove.

.PARAMETER SubscriptionId
    Sandbox subscription to use. Definitions are created at subscription scope.

.PARAMETER ResourceGroupName
    Resource group to create and assign to. Default: rg-bylaw-verify-modify.

.PARAMETER Location
    Azure region. Default: uksouth.

.PARAMETER OutputPath
    File for the results. Default: modify-results.json in the current folder.

.EXAMPLE
    ./Invoke-ModifyVerification.ps1 -Action Deploy -SubscriptionId 00000000-0000-0000-0000-000000000000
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
    [string] $ResourceGroupName = 'rg-bylaw-verify-modify',

    [string] $Location = 'uksouth',

    [string] $OutputPath = (Join-Path (Get-Location).Path 'modify-results.json')
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$script:Storage = 'Microsoft.Storage/storageAccounts'
$script:Contributor = '17d1049b-9a84-46fb-8f53-869881c3d3ab'
$script:SetName = 'bylaw-verify-modify'
$script:Marker = @{ operation = 'addOrReplace'; field = "tags['bylawMarker']"; value = 'applied' }

function Get-VerificationCase {
    # Each case: Name, Effect, the operations or details, the request's properties and tags, what
    # it asks, and whether Learn documents the answer (a control).
    $acls = {
        param($Rules)
        $value = @{ defaultAction = 'Allow' }; if ($null -ne $Rules) { $value.ipRules = @($Rules) }; $value }
    $member = @{ value = '198.51.100.1'; action = 'Allow' }
    $added = @{ value = '203.0.113.1'; action = 'Allow' }
    @(
        @{ Name = 'add-tag-same'; Effect = 'Modify'; Operations = @(@{ operation = 'add'; field = "tags['env']"; value = 'prod' }); Tags = @{ env = 'prod' }; Asks = 'add on a tag that already has the same value' }
        @{ Name = 'add-tag-different'; Effect = 'Modify'; Operations = @(@{ operation = 'add'; field = "tags['env']"; value = 'prod' }); Tags = @{ env = 'dev' }; Asks = 'add on a tag that has another value' }
        @{ Name = 'add-tag-different-deny'; Effect = 'Modify'; ConflictEffect = 'deny'; Operations = @(@{ operation = 'add'; field = "tags['env']"; value = 'prod' }); Tags = @{ env = 'dev' }; Asks = 'add on a tag that has another value, with conflictEffect deny' }
        @{ Name = 'add-alias-same'; Effect = 'Modify'; Operations = @(@{ operation = 'add'; field = "$Storage/minimumTlsVersion"; value = 'TLS1_2' }); Properties = @{ minimumTlsVersion = 'TLS1_2' }; Asks = 'add on an alias that already has the same value' }
        @{ Name = 'add-alias-different'; Effect = 'Modify'; Operations = @(@{ operation = 'add'; field = "$Storage/minimumTlsVersion"; value = 'TLS1_2' }); Properties = @{ minimumTlsVersion = 'TLS1_0' }; Asks = 'add on an alias that has another value' }
        @{ Name = 'remove-missing-tag'; Effect = 'Modify'; Operations = @(@{ operation = 'remove'; field = "tags['temp']" }); Tags = @{}; Asks = 'remove of a tag that is not there' }
        @{ Name = 'value-reads-earlier'; Effect = 'Modify'; Operations = @(@{ operation = 'addOrReplace'; field = "tags['first']"; value = 'new' }, @{ operation = 'addOrReplace'; field = "tags['second']"; value = "[field('tags[first]')]" }); Tags = @{ first = 'old' }; Asks = "whether a later operation's value sees an earlier one's change" }
        @{ Name = 'add-star-missing'; Effect = 'Modify'; Operations = @(@{ operation = 'add'; field = "$Storage/networkAcls.ipRules[*]"; value = $added }); Properties = @{ networkAcls = & $acls $null }; Asks = 'add on x[*] with the array missing' }
        @{ Name = 'add-star-empty'; Effect = 'Modify'; Operations = @(@{ operation = 'add'; field = "$Storage/networkAcls.ipRules[*]"; value = $added }); Properties = @{ networkAcls = & $acls @() }; Asks = 'add on x[*] with the array empty' }
        @{ Name = 'add-star-members'; Effect = 'Modify'; Operations = @(@{ operation = 'add'; field = "$Storage/networkAcls.ipRules[*]"; value = $added }); Properties = @{ networkAcls = & $acls @($member) }; Asks = 'add on x[*] with members (control: appends)'; Control = $true }
        @{ Name = 'replace-star-missing'; Effect = 'Modify'; Operations = @(@{ operation = 'addOrReplace'; field = "$Storage/networkAcls.ipRules[*]"; value = $added }); Properties = @{ networkAcls = & $acls $null }; Asks = 'addOrReplace on x[*] with the array missing' }
        @{ Name = 'replace-star-empty'; Effect = 'Modify'; Operations = @(@{ operation = 'addOrReplace'; field = "$Storage/networkAcls.ipRules[*]"; value = $added }); Properties = @{ networkAcls = & $acls @() }; Asks = 'addOrReplace on x[*] with the array empty' }
        @{ Name = 'replace-star-members'; Effect = 'Modify'; Operations = @(@{ operation = 'addOrReplace'; field = "$Storage/networkAcls.ipRules[*]"; value = $added }); Properties = @{ networkAcls = & $acls @($member) }; Asks = 'addOrReplace on x[*] with members (control: replaces each)'; Control = $true }
        @{ Name = 'replace-star-prop-missing'; Effect = 'Modify'; Operations = @(@{ operation = 'addOrReplace'; field = "$Storage/networkAcls.ipRules[*].value"; value = '203.0.113.9' }); Properties = @{ networkAcls = & $acls $null }; Asks = 'addOrReplace on x[*].property with the array missing' }
        @{ Name = 'replace-star-prop-empty'; Effect = 'Modify'; Operations = @(@{ operation = 'addOrReplace'; field = "$Storage/networkAcls.ipRules[*].value"; value = '203.0.113.9' }); Properties = @{ networkAcls = & $acls @() }; Asks = 'addOrReplace on x[*].property with the array empty' }
        @{ Name = 'condition-false'; Effect = 'Modify'; Operations = @(@{ operation = 'addOrReplace'; field = "tags['skipped']"; value = 'yes'; condition = "[equals(requestContext().apiVersion, 'never')]" }); Tags = @{}; Asks = 'an operation whose condition is false (control: skipped)'; Control = $true }
        @{ Name = 'append-star-list'; Effect = 'Append'; Details = @(@{ field = "$Storage/networkAcls.ipRules[*]"; value = @($added, @{ value = '203.0.113.2'; action = 'Allow' }) }); Properties = @{ networkAcls = & $acls @($member) }; Asks = 'Append of a list value to x[*]: one member or each' }
        @{ Name = 'append-star-object'; Effect = 'Append'; Details = @(@{ field = "$Storage/networkAcls.ipRules[*]"; value = $added }); Properties = @{ networkAcls = & $acls @($member) }; Asks = 'Append of an object to x[*] with members (control: appends)'; Control = $true }
        @{ Name = 'append-star-list-missing'; Effect = 'Append'; Details = @(@{ field = "$Storage/networkAcls.ipRules[*]"; value = @($added, @{ value = '203.0.113.2'; action = 'Allow' }) }); Properties = @{ networkAcls = & $acls $null }; Asks = 'Append of a list value to x[*] with the array missing' }
        @{ Name = 'append-star-prop'; Effect = 'Append'; Details = @(@{ field = "$Storage/networkAcls.ipRules[*].value"; value = '203.0.113.7' }); Properties = @{ networkAcls = & $acls @($member) }; Asks = 'Append to x[*].property' }
        @{ Name = 'append-same'; Effect = 'Append'; Details = @(@{ field = "$Storage/supportsHttpsTrafficOnly"; value = $true }); Properties = @{ supportsHttpsTrafficOnly = $true }; Asks = 'Append on a field that already has the same value' }
        @{ Name = 'append-different'; Effect = 'Append'; Details = @(@{ field = "$Storage/supportsHttpsTrafficOnly"; value = $true }); Properties = @{ supportsHttpsTrafficOnly = $false }; Asks = 'Append on a field with another value (control: denied)'; Control = $true }
    )
}

function Get-AccountName {
    param([int] $Index)

    # Storage account names are global: a prefix from the subscription and group, and the case.
    $hash = [System.Security.Cryptography.SHA256]::HashData([System.Text.Encoding]::UTF8.GetBytes("$SubscriptionId/$ResourceGroupName"))
    'bym' + ([System.Convert]::ToHexString($hash).Substring(0, 8).ToLowerInvariant()) + ('{0:d2}' -f $Index)
}

function Invoke-Arm {
    # An ARM request: @{ Status; Content }, with the content parsed.
    param([string] $Method, [string] $Path, [object] $Body)

    $arguments = @{ Method = $Method; Path = $Path }
    if ($null -ne $Body) { $arguments.Payload = $Body | ConvertTo-Json -Depth 20 }
    $response = Invoke-AzRestMethod @arguments
    $content = if ($response.Content) { try { $response.Content | ConvertFrom-Json -AsHashtable } catch { $response.Content } } else { $null }
    [pscustomobject]@{ Status = [int] $response.StatusCode; Content = $content; Headers = $response.Headers }
}

function Assert-Arm {
    param([object] $Response, [string] $What)

    if ($Response.Status -ge 300) { throw "$What failed with $($Response.Status): $($Response.Content | ConvertTo-Json -Depth 10 -Compress)" }
    $Response
}

function Get-DefinitionPath {
    param([string] $Name)
    "/subscriptions/$SubscriptionId/providers/Microsoft.Authorization/policyDefinitions/$Name`?api-version=2023-04-01"
}

function Get-GroupScope { "/subscriptions/$SubscriptionId/resourceGroups/$ResourceGroupName" }

function Get-CaseThen {
    # A case's then block: its Modify operations, with the marker, or its Append details.
    param([hashtable] $Case)

    if ($Case.Effect -eq 'Modify') {
        $conflictEffect = if ($Case.ContainsKey('ConflictEffect')) { $Case.ConflictEffect } else { 'audit' }
        return @{ effect = 'modify'; details = @{ roleDefinitionIds = @("/providers/Microsoft.Authorization/roleDefinitions/$Contributor"); conflictEffect = $conflictEffect; operations = @($Case.Operations) + @($Marker) } }
    }
    @{ effect = 'append'; details = @($Case.Details) }
}

function Invoke-Deploy {
    [CmdletBinding(SupportsShouldProcess)]
    param()

    $cases = Get-VerificationCase
    if (-not $PSCmdlet.ShouldProcess("$ResourceGroupName and $($cases.Count) policy definitions", 'Create')) { return }
    $null = Assert-Arm -Response (Invoke-Arm -Method PUT -Path "$(Get-GroupScope)?api-version=2021-04-01" -Body @{ location = $Location }) -What 'Creating the resource group'
    $references = for ($index = 0; $index -lt $cases.Count; $index++) {
        $case = $cases[$index]
        $then = Get-CaseThen -Case $case
        $definition = @{ properties = @{
                displayName = "Bylaw verify modify: $($case.Name)"; mode = 'Indexed'; policyType = 'Custom'
                policyRule  = @{ if = @{ allOf = @(@{ field = 'type'; equals = $Storage }, @{ field = 'name'; equals = (Get-AccountName -Index $index) }) }; then = $then }
            }
        }
        $name = "bylaw-verify-modify-$($case.Name)"
        $null = Assert-Arm -Response (Invoke-Arm -Method PUT -Path (Get-DefinitionPath -Name $name) -Body $definition) -What "Creating $name"
        @{ policyDefinitionId = "/subscriptions/$SubscriptionId/providers/Microsoft.Authorization/policyDefinitions/$name"; policyDefinitionReferenceId = $case.Name }
    }
    $set = @{ properties = @{ displayName = 'Bylaw verify modify'; policyType = 'Custom'; policyDefinitions = @($references) } }
    $null = Assert-Arm -Response (Invoke-Arm -Method PUT -Path "/subscriptions/$SubscriptionId/providers/Microsoft.Authorization/policySetDefinitions/$SetName`?api-version=2023-04-01" -Body $set) -What 'Creating the initiative'
    $assignment = @{ location = $Location; identity = @{ type = 'SystemAssigned' }; properties = @{ displayName = 'Bylaw verify modify'; policyDefinitionId = "/subscriptions/$SubscriptionId/providers/Microsoft.Authorization/policySetDefinitions/$SetName" } }
    $created = Assert-Arm -Response (Invoke-Arm -Method PUT -Path "$(Get-GroupScope)/providers/Microsoft.Authorization/policyAssignments/$SetName`?api-version=2023-04-01" -Body $assignment) -What 'Assigning the initiative'
    $principal = $created.Content.identity.principalId
    # The identity takes a moment to replicate before a role can be given to it.
    for ($attempt = 1; $attempt -le 10; $attempt++) {
        $role = @{ properties = @{ roleDefinitionId = "/subscriptions/$SubscriptionId/providers/Microsoft.Authorization/roleDefinitions/$Contributor"; principalId = $principal; principalType = 'ServicePrincipal' } }
        $response = Invoke-Arm -Method PUT -Path "$(Get-GroupScope)/providers/Microsoft.Authorization/roleAssignments/$([guid]::NewGuid())?api-version=2022-04-01" -Body $role
        if ($response.Status -lt 300 -or $response.Status -eq 409) { break }
        Start-Sleep -Seconds 10
    }
    Write-Information "Deployed $($cases.Count) cases. Wait 15-30 minutes, then run Collect." -InformationAction Continue
}

function Invoke-Collect {
    $cases = Get-VerificationCase
    # Create every account at once, then wait for each.
    $pending = for ($index = 0; $index -lt $cases.Count; $index++) {
        $case = $cases[$index]
        $name = Get-AccountName -Index $index
        $properties = @{ allowBlobPublicAccess = $false }
        if ($case.ContainsKey('Properties')) { foreach ($key in $case.Properties.Keys) { $properties[$key] = $case.Properties[$key] } }
        $tags = if ($case.ContainsKey('Tags')) { $case.Tags } else { @{} }
        $request = @{ location = $Location; kind = 'StorageV2'; sku = @{ name = 'Standard_LRS' }; tags = $tags; properties = $properties }
        $path = "$(Get-GroupScope)/providers/$Storage/$name`?api-version=2023-05-01"
        # A request that would leave an account from an earlier run starts from a clean one.
        $null = Invoke-Arm -Method DELETE -Path $path
        $response = Invoke-Arm -Method PUT -Path $path -Body $request
        @{ Case = $case; Name = $name; Path = $path; Request = $request; Response = $response }
    }
    $results = foreach ($item in $pending) {
        $case = $item.Case
        $outcome = [ordered]@{ Name = $case.Name; Effect = $case.Effect; Asks = $case.Asks; Control = [bool] $(if ($case.ContainsKey('Control')) { $case.Control }) }
        $outcome.Then = Get-CaseThen -Case $case
        $outcome.Request = @{ tags = $item.Request.tags; properties = $item.Request.properties }
        $outcome.Status = $item.Response.Status
        if ($item.Response.Status -ge 300) {
            $outcome.Error = $item.Response.Content
        }
        else {
            $stored = $null
            for ($attempt = 1; $attempt -le 60; $attempt++) {
                $stored = Invoke-Arm -Method GET -Path $item.Path
                if ($stored.Status -eq 200 -and $stored.Content.properties.provisioningState -eq 'Succeeded') { break }
                Start-Sleep -Seconds 5
            }
            $outcome.Stored = @{
                tags                     = $stored.Content.tags
                minimumTlsVersion        = $stored.Content.properties.minimumTlsVersion
                supportsHttpsTrafficOnly = $stored.Content.properties.supportsHttpsTrafficOnly
                ipRules                  = @(if ($stored.Content.properties.networkAcls) { $stored.Content.properties.networkAcls.ipRules })
            }
        }
        [pscustomobject] $outcome
    }
    $document = [ordered]@{ measured = (Get-Date).ToUniversalTime().ToString('yyyy-MM-dd'); location = $Location; adr = '0069'; cases = @($results) }
    # The subscription is left out of the errors Azure returned, as the results are committed.
    ($document | ConvertTo-Json -Depth 20).Replace([string] $SubscriptionId, [guid]::Empty.ToString()) | Set-Content -LiteralPath $OutputPath -Encoding utf8NoBOM
    foreach ($result in $results) {
        $summary = if ($result.PSObject.Properties['Error']) { "error $($result.Status): $($result.Error.error.code)" } else { "stored tags=$($result.Stored.tags | ConvertTo-Json -Compress) ipRules=$($result.Stored.ipRules | ConvertTo-Json -Compress -Depth 5) tls=$($result.Stored.minimumTlsVersion) https=$($result.Stored.supportsHttpsTrafficOnly)" }
        Write-Information "$($result.Name): $summary" -InformationAction Continue
    }
    Write-Information "Wrote $OutputPath" -InformationAction Continue
}

function Invoke-Remove {
    [CmdletBinding(SupportsShouldProcess)]
    param()

    $cases = Get-VerificationCase
    if (-not $PSCmdlet.ShouldProcess("$ResourceGroupName, the assignment, initiative and $($cases.Count) definitions", 'Delete')) { return }
    $assignmentPath = "$(Get-GroupScope)/providers/Microsoft.Authorization/policyAssignments/$SetName`?api-version=2023-04-01"
    $assignment = Invoke-Arm -Method GET -Path $assignmentPath
    if ($assignment.Status -eq 200) {
        $principal = $assignment.Content.identity.principalId
        $roles = Invoke-Arm -Method GET -Path "$(Get-GroupScope)/providers/Microsoft.Authorization/roleAssignments?api-version=2022-04-01&`$filter=principalId eq '$principal'"
        foreach ($role in @($roles.Content.value)) { $null = Invoke-Arm -Method DELETE -Path "$($role.id)?api-version=2022-04-01" }
        $null = Invoke-Arm -Method DELETE -Path $assignmentPath
    }
    $null = Invoke-Arm -Method DELETE -Path "/subscriptions/$SubscriptionId/providers/Microsoft.Authorization/policySetDefinitions/$SetName`?api-version=2023-04-01"
    foreach ($case in $cases) { $null = Invoke-Arm -Method DELETE -Path (Get-DefinitionPath -Name "bylaw-verify-modify-$($case.Name)") }
    $null = Invoke-Arm -Method DELETE -Path "$(Get-GroupScope)?api-version=2021-04-01"
    Write-Information 'Removed. The resource group is deleted in the background.' -InformationAction Continue
}

$null = Set-AzContext -SubscriptionId $SubscriptionId
switch ($Action) {
    'Deploy' { Invoke-Deploy }
    'Collect' { Invoke-Collect }
    'Remove' { Invoke-Remove }
}
