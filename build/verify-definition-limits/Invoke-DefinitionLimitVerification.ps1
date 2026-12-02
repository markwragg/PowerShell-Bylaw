#Requires -Version 7.2
#Requires -Modules @{ ModuleName = 'Az.Accounts'; ModuleVersion = '3.0.0' }

<#
.SYNOPSIS
    Checks which of the definition limits Bylaw enforces Azure applies to custom definitions (#118).

.DESCRIPTION
    Developer-only script. It is not part of the Bylaw module.

    Built-in definitions go over limits that Learn documents: a display name over 128 characters
    (BYL3002), a description over 512 (BYL3003), a metadata value over 1024 (BYL3007), and Modify
    on an alias the snapshot doesn't mark Modifiable (BYL3064). This script asks Azure whether it
    applies them to a custom definition, by creating one definition per case from raw JSON, since
    Bylaw refuses to build them. Each case below a limit is a control: it must be accepted for a
    rejection above the limit to mean anything.

    Deploy:  creates each case as a policy or initiative definition at subscription scope, records
             whether Azure accepted it and, if so, the length Azure stored, and writes a JSON and
             a Markdown report. A rejected case doesn't stop the others. Definitions cost nothing.
    Remove:  deletes every definition whose name starts with bylaw-verify-limits.

.PARAMETER Action
    Deploy or Remove.

.PARAMETER SubscriptionId
    Sandbox subscription to use.

.PARAMETER OutputPath
    Folder for the reports. Default: ./out under this script's folder.

.EXAMPLE
    ./Invoke-DefinitionLimitVerification.ps1 -Action Deploy -SubscriptionId 00000000-0000-0000-0000-000000000000

.EXAMPLE
    ./Invoke-DefinitionLimitVerification.ps1 -Action Remove -SubscriptionId 00000000-0000-0000-0000-000000000000
#>
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter', '', Justification = 'Parameters are used inside nested functions via script scope; PSSA does not track that.')]
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)]
    [ValidateSet('Deploy', 'Remove')]
    [string] $Action,

    [Parameter(Mandatory)]
    [guid] $SubscriptionId,

    [string] $OutputPath = (Join-Path $PSScriptRoot 'out')
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$InformationPreference = 'Continue'

$prefix = 'bylaw-verify-limits'
$apiVersion = '2023-04-01'
$scope = "/subscriptions/$SubscriptionId"

function Get-Text {
    # Text of exactly the given length, so a stored length shows whether Azure truncated it.
    param([Parameter(Mandatory)] [int] $Length)
    $unit = 'Bylaw limit check. '
    ($unit * ([math]::Ceiling($Length / $unit.Length))).Substring(0, $Length)
}

function Get-PolicyRule {
    # A rule that never matches anything in a sandbox: an audit of a made-up tag value.
    [ordered]@{
        if   = [ordered]@{ field = "tags['bylaw-verify-limits']"; equals = 'never' }
        then = [ordered]@{ effect = 'audit' }
    }
}

function Get-ModifyRule {
    param([Parameter(Mandatory)] [string] $Type, [Parameter(Mandatory)] [string] $Alias, [Parameter(Mandatory)] [object] $Value)
    [ordered]@{
        if   = [ordered]@{ allOf = @(
                [ordered]@{ field = 'type'; equals = $Type }
                [ordered]@{ field = $Alias; notEquals = $Value }
            )
        }
        then = [ordered]@{
            effect  = 'modify'
            details = [ordered]@{
                # Contributor
                roleDefinitionIds = @('/providers/Microsoft.Authorization/roleDefinitions/b24988ac-6180-42a0-ab88-20f7382dd24c')
                operations        = @([ordered]@{ operation = 'addOrReplace'; field = $Alias; value = $Value })
            }
        }
    }
}

function Get-Case {
    # Each case: a name, the check it tests, the length or alias under test, whether it's a control,
    # and the definition's properties.
    $cases = [System.Collections.Generic.List[object]]::new()
    $add = {
        param($Name, $Check, $Kind, $Subject, $Control, $Properties)
        $cases.Add([pscustomobject]@{ Name = "$prefix-$Name"; Check = $Check; Kind = $Kind; Subject = $Subject; Control = $Control; Properties = $Properties })
    }
    $policyBase = { [ordered]@{ displayName = "$prefix policy"; mode = 'All'; policyRule = (Get-PolicyRule) } }

    foreach ($length in 128, 129, 256, 257, 1024) {
        $p = & $policyBase; $p.displayName = Get-Text $length
        & $add "dn-policy-$length" 'BYL3002' 'policy' "displayName $length" ($length -le 128) $p
    }
    foreach ($length in 512, 513, 1024, 4096, 65536) {
        $p = & $policyBase; $p['description'] = Get-Text $length
        & $add "desc-policy-$length" 'BYL3003' 'policy' "description $length" ($length -le 512) $p
    }
    foreach ($length in 1024, 1025, 4096, 65536) {
        $p = & $policyBase; $p['metadata'] = [ordered]@{ category = 'Bylaw'; notes = (Get-Text $length) }
        & $add "meta-string-$length" 'BYL3007' 'policy' "metadata string $length" ($length -le 1024) $p
    }
    # The limit Azure does apply is on the whole metadata, in UTF-16 bytes: twice the length of its
    # JSON. These cases put it either side of 65536 bytes.
    foreach ($length in 32768, 32769) {
        $p = & $policyBase
        $metadata = [ordered]@{ category = 'Bylaw'; notes = '' }
        $overhead = (ConvertTo-Json -InputObject $metadata -Compress).Length
        $metadata.notes = Get-Text ($length - $overhead)
        $p['metadata'] = $metadata
        & $add "meta-total-$length" 'BYL3007' 'policy' "metadata JSON $length in all" ($length -le 32768) $p
    }
    # An object value, as Guest Configuration's guestConfiguration is, sized by its JSON.
    foreach ($length in 1024, 4096) {
        $p = & $policyBase
        $inner = [ordered]@{ name = 'bylaw'; text = '' }
        $overhead = (ConvertTo-Json -InputObject $inner -Compress).Length
        $inner.text = Get-Text ($length - $overhead)
        $p['metadata'] = [ordered]@{ category = 'Bylaw'; guestConfiguration = $inner }
        & $add "meta-object-$length" 'BYL3007' 'policy' "metadata object $length (JSON)" ($length -le 1024) $p
    }

    # Initiatives: display name, description and metadata, with one member.
    $member = { @([ordered]@{ policyDefinitionId = "$scope/providers/Microsoft.Authorization/policyDefinitions/$prefix-dn-policy-128"; policyDefinitionReferenceId = 'member' }) }
    # @( ) keeps the one member an array, which PowerShell would otherwise unroll.
    $setBase = { [ordered]@{ displayName = "$prefix initiative"; policyDefinitions = @(& $member) } }
    foreach ($length in 128, 129, 256, 257) {
        $p = & $setBase; $p.displayName = Get-Text $length
        & $add "dn-set-$length" 'BYL3002' 'initiative' "displayName $length" ($length -le 128) $p
    }
    foreach ($length in 512, 513, 4096) {
        $p = & $setBase; $p['description'] = Get-Text $length
        & $add "desc-set-$length" 'BYL3003' 'initiative' "description $length" ($length -le 512) $p
    }
    foreach ($length in 1024, 1025, 4096) {
        $p = & $setBase; $p['metadata'] = [ordered]@{ category = 'Bylaw'; notes = (Get-Text $length) }
        & $add "meta-set-$length" 'BYL3007' 'initiative' "metadata string $length" ($length -le 1024) $p
    }

    # Modify: an alias Azure marks Modifiable by default (control), one it marks Modifiable only on
    # a path for some API versions (the built-in DisableLocalAuth_Modify's), and one it doesn't mark
    # at all.
    $modify = @(
        @{ Name = 'modify-default'; Type = 'Microsoft.Storage/storageAccounts'; Alias = 'Microsoft.Storage/storageAccounts/allowBlobPublicAccess'; Value = $false; Control = $true }
        @{ Name = 'modify-path'; Type = 'Microsoft.MachineLearningServices/workspaces/computes'; Alias = 'Microsoft.MachineLearningServices/workspaces/computes/disableLocalAuth'; Value = $true; Control = $false }
        @{ Name = 'modify-none'; Type = 'Microsoft.Storage/storageAccounts'; Alias = 'Microsoft.Storage/storageAccounts/primaryEndpoints.blob'; Value = 'https://example.invalid/'; Control = $false }
    )
    foreach ($case in $modify) {
        $p = [ordered]@{ displayName = "$prefix $($case.Name)"; mode = 'Indexed'; policyRule = (Get-ModifyRule -Type $case.Type -Alias $case.Alias -Value $case.Value) }
        & $add $case.Name 'BYL3064' 'policy' $case.Alias $case.Control $p
    }
    $cases
}

function Get-StoredLength {
    # The lengths Azure stored for the properties under test, from the definition it returns.
    param([Parameter(Mandatory)] [object] $Properties)
    $metadata = $Properties.PSObject.Properties['metadata']
    $metadataLengths = if ($metadata -and $metadata.Value) {
        @($metadata.Value.PSObject.Properties | Where-Object Name -NE 'category' | ForEach-Object {
                $json = if ($_.Value -is [string]) { $_.Value.Length } else { (ConvertTo-Json -InputObject $_.Value -Depth 20 -Compress).Length }
                "$($_.Name)=$json"
            }) -join ', '
    }
    $description = $Properties.PSObject.Properties['description']
    [ordered]@{
        displayName = $Properties.displayName.Length
        description = if ($description -and $description.Value) { $description.Value.Length } else { 0 }
        metadata    = $metadataLengths
    }
}

function Invoke-Case {
    param([Parameter(Mandatory)] [object] $Case)

    $resource = if ($Case.Kind -eq 'initiative') { 'policySetDefinitions' } else { 'policyDefinitions' }
    $path = "$scope/providers/Microsoft.Authorization/$resource/$($Case.Name)?api-version=$apiVersion"
    $body = ConvertTo-Json -InputObject ([ordered]@{ properties = $Case.Properties }) -Depth 30 -Compress
    $response = Invoke-AzRestMethod -Method PUT -Path $path -Payload $body
    $result = [ordered]@{
        Name     = $Case.Name
        Check    = $Case.Check
        Kind     = $Case.Kind
        Subject  = $Case.Subject
        Control  = $Case.Control
        Status   = $response.StatusCode
        Result   = if ($response.StatusCode -in 200, 201) { 'accepted' } else { 'rejected' }
        Error    = ''
        Stored   = $null
    }
    $content = if ($response.Content) { $response.Content | ConvertFrom-Json } else { $null }
    if ($result.Result -eq 'accepted') {
        $result.Stored = Get-StoredLength -Properties $content.properties
    }
    elseif ($content -and $content.PSObject.Properties['error']) {
        $result.Error = "$($content.error.code): $($content.error.message)"
    }
    else {
        $result.Error = "HTTP $($response.StatusCode)"
    }
    [pscustomobject] $result
}

function Invoke-Deploy {
    [CmdletBinding(SupportsShouldProcess)]
    param()

    $null = Set-AzContext -Subscription $SubscriptionId
    $cases = @(Get-Case)
    # Policies first: the initiatives use dn-policy-128 as their member.
    $ordered = @($cases | Where-Object Kind -EQ 'policy') + @($cases | Where-Object Kind -EQ 'initiative')
    $results = foreach ($case in $ordered) {
        if (-not $PSCmdlet.ShouldProcess($case.Name, "Create $($case.Kind) definition ($($case.Subject))")) {
            continue
        }
        $result = Invoke-Case -Case $case
        Write-Information "$($result.Result.PadRight(8)) $($case.Name): $($result.Error)"
        $result
    }
    if (-not $results) {
        return
    }

    $null = New-Item -ItemType Directory -Path $OutputPath -Force
    $report = [ordered]@{ RunAt = [datetime]::UtcNow.ToString('yyyy-MM-ddTHH:mm:ssZ'); Subscription = "$SubscriptionId"; ApiVersion = $apiVersion; Results = @($results) }
    $report | ConvertTo-Json -Depth 8 | Set-Content -Path (Join-Path $OutputPath 'limit-results.json') -Encoding utf8NoBOM

    $lines = [System.Collections.Generic.List[string]]::new()
    $lines.Add("# Definition limit results ($($report.RunAt), API $apiVersion)")
    $lines.Add('')
    $lines.Add('| Check | Kind | Case | Control | Result | Stored | Azure''s message |')
    $lines.Add('|---|---|---|---|---|---|---|')
    foreach ($r in $results) {
        $stored = if ($r.Stored) { "name $($r.Stored.displayName), description $($r.Stored.description)$(if ($r.Stored.metadata) { ", metadata $($r.Stored.metadata)" })" } else { '' }
        $lines.Add("| $($r.Check) | $($r.Kind) | $($r.Subject) | $(if ($r.Control) { 'yes' } else { '' }) | $($r.Result) | $stored | $($r.Error -replace '\|', '/') |")
    }
    ($lines -join "`n") + "`n" | Set-Content -Path (Join-Path $OutputPath 'limit-results.md') -Encoding utf8NoBOM -NoNewline
    Write-Information "Reports written to $OutputPath."
}

function Invoke-Remove {
    [CmdletBinding(SupportsShouldProcess)]
    param()

    $null = Set-AzContext -Subscription $SubscriptionId
    # Initiatives first, since they reference a policy.
    foreach ($resource in 'policySetDefinitions', 'policyDefinitions') {
        $list = Invoke-AzRestMethod -Method GET -Path "$scope/providers/Microsoft.Authorization/$resource`?api-version=$apiVersion&`$filter=policyType eq 'Custom'"
        $names = @(($list.Content | ConvertFrom-Json).value | Where-Object { $_.name -like "$prefix-*" } | ForEach-Object name)
        foreach ($name in $names) {
            if ($PSCmdlet.ShouldProcess($name, "Delete $resource")) {
                $response = Invoke-AzRestMethod -Method DELETE -Path "$scope/providers/Microsoft.Authorization/$resource/$name`?api-version=$apiVersion"
                Write-Information "Deleted $name ($($response.StatusCode))."
            }
        }
    }
}

if ($Action -eq 'Deploy') { Invoke-Deploy } else { Invoke-Remove }
