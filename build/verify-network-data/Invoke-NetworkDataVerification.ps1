#Requires -Version 7.2
#Requires -Modules @{ ModuleName = 'Az.Accounts'; ModuleVersion = '3.0.0' }, @{ ModuleName = 'Az.Resources'; ModuleVersion = '6.0.0' }

<#
.SYNOPSIS
    Checks what Azure accepts in a Microsoft.Network.Data policy definition, and that it accepts
    what Bylaw builds (#152, ADR-0056).

.DESCRIPTION
    Developer-only script. It is not part of the Bylaw module.

    Azure checks a definition's mode, effect, details and fields when the definition is created,
    and for addToNetworkGroup it also checks that the caller can join the network group. So this
    script creates a Virtual Network Manager with one empty network group, then creates one policy
    definition per case from raw JSON, records whether Azure accepted it, and deletes it straight
    away. It then builds examples/network/network-avnm-production-group.bylaw.ps1 with Bylaw, in
    both formats, pointed at the real network group, and creates those definitions the same way.

    Deploy:  creates the resource group, network manager and network group, runs every case, and
             writes a JSON and a Markdown report. Definitions are deleted as soon as they're made.
             The network manager manages no virtual networks.
    Remove:  deletes the resource group, with the network manager and group, and any definition
             whose name starts with bylaw-verify-nwdata.

.PARAMETER Action
    Deploy or Remove.

.PARAMETER SubscriptionId
    Sandbox subscription to use.

.PARAMETER Location
    Region for the network manager. Default: uksouth.

.PARAMETER ResourceGroupName
    Resource group for the network manager. Default: rg-bylaw-verify-nwdata.

.PARAMETER OutputPath
    Folder for the reports. Default: ./out under this script's folder.

.EXAMPLE
    ./Invoke-NetworkDataVerification.ps1 -Action Deploy -SubscriptionId 00000000-0000-0000-0000-000000000000

.EXAMPLE
    ./Invoke-NetworkDataVerification.ps1 -Action Remove -SubscriptionId 00000000-0000-0000-0000-000000000000
#>
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter', '', Justification = 'Parameters are used inside nested functions via script scope; PSSA does not track that.')]
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)]
    [ValidateSet('Deploy', 'Remove')]
    [string] $Action,

    [Parameter(Mandatory)]
    [guid] $SubscriptionId,

    [string] $Location = 'uksouth',

    [string] $ResourceGroupName = 'rg-bylaw-verify-nwdata',

    [string] $OutputPath = (Join-Path $PSScriptRoot 'out')
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$InformationPreference = 'Continue'

$prefix = 'bylaw-verify-nwdata'
$policyApi = '2023-04-01'
$networkApi = '2024-05-01'
$scope = "/subscriptions/$SubscriptionId"
$managerPath = "$scope/resourceGroups/$ResourceGroupName/providers/Microsoft.Network/networkManagers/nm-$prefix"
$groupId = "$managerPath/networkGroups/ng-$prefix"
$mode = 'Microsoft.Network.Data'

function Invoke-Rest {
    # Invoke-AzRestMethod, returning the status and Azure's error code and message.
    param([string] $Method, [string] $Path, [object] $Body)

    $request = @{ Method = $Method; Path = $Path }
    if ($null -ne $Body) {
        $request.Payload = $Body | ConvertTo-Json -Depth 50
    }
    $response = Invoke-AzRestMethod @request
    $failure = if ($response.StatusCode -ge 300 -and $response.Content) {
        $problem = ($response.Content | ConvertFrom-Json -AsHashtable)['error']
        if ($problem) { "$($problem['code']): $($problem['message'])" } else { $response.Content }
    }
    [pscustomobject]@{ Status = $response.StatusCode; Failure = $failure }
}

function Get-CaseRecord {
    param([string] $Name, [string] $Mode = $script:mode, [object] $If, [object] $Then, [object] $Parameters, [string] $Expect)
    [pscustomobject]@{ Name = $Name; Mode = $Mode; If = $If; Then = $Then; Parameters = $Parameters; Expect = $Expect }
}

function Get-Case {
    # Each case and what Azure was measured to do with it on 2026-12-03.
    $vnet = @{ field = 'type'; equals = 'Microsoft.Network/virtualNetworks' }
    $add = @{ effect = 'addToNetworkGroup'; details = @{ networkGroupId = $groupId } }
    $with = { param($Condition) @{ allOf = @($vnet, $Condition) } }
    $effectParameter = { param([string[]] $Allowed, [string] $Default) @{ effect = @{ type = 'String'; allowedValues = $Allowed; defaultValue = $Default } } }
    $byParameter = @{ effect = "[parameters('effect')]"; details = @{ networkGroupId = $groupId } }

    Get-CaseRecord 'add-vnet' -If (& $with @{ field = 'name'; contains = 'prod' }) -Then $add -Expect 'Accepted'
    Get-CaseRecord 'add-casing' -If $vnet -Then @{ effect = 'AddToNetworkGroup'; details = @{ networkGroupId = $groupId } } -Expect 'Accepted'
    Get-CaseRecord 'mode-casing' -Mode 'microsoft.network.data' -If $vnet -Then $add -Expect 'Accepted'
    Get-CaseRecord 'disabled' -If $vnet -Then @{ effect = 'disabled' } -Expect 'Accepted'
    Get-CaseRecord 'disabled-with-details' -If $vnet -Then @{ effect = 'disabled'; details = @{ networkGroupId = $groupId } } -Expect 'Accepted'
    Get-CaseRecord 'audit' -If $vnet -Then @{ effect = 'audit' } -Expect 'InvalidPolicyRuleDataEffect'
    Get-CaseRecord 'deny' -If $vnet -Then @{ effect = 'deny' } -Expect 'InvalidPolicyRuleDataEffect'
    Get-CaseRecord 'modify' -If $vnet -Then @{ effect = 'modify'; details = @{ roleDefinitionIds = @('/providers/Microsoft.Authorization/roleDefinitions/4d97b98b-1d4f-4787-a291-c67834d212e7'); operations = @(@{ operation = 'addOrReplace'; field = 'tags[x]'; value = 'y' }) } } -Expect 'InvalidPolicyRuleDataEffect'
    Get-CaseRecord 'add-in-mode-all' -Mode 'All' -If $vnet -Then $add -Expect 'InvalidPolicyRuleEffect'
    Get-CaseRecord 'add-in-mode-indexed' -Mode 'Indexed' -If $vnet -Then $add -Expect 'InvalidPolicyRuleEffect'
    Get-CaseRecord 'no-details' -If $vnet -Then @{ effect = 'addToNetworkGroup' } -Expect 'InvalidPolicyRuleEffectDetails'
    Get-CaseRecord 'extra-detail' -If $vnet -Then @{ effect = 'addToNetworkGroup'; details = @{ networkGroupId = $groupId; other = 'x' } } -Expect 'InvalidPolicyRuleEffectDetails'
    Get-CaseRecord 'group-not-an-id' -If $vnet -Then @{ effect = 'addToNetworkGroup'; details = @{ networkGroupId = 'not-an-id' } } -Expect 'InvalidPolicyRuleEffectDetails'
    Get-CaseRecord 'group-parameter' -If $vnet -Then @{ effect = 'addToNetworkGroup'; details = @{ networkGroupId = "[parameters('networkGroupId')]" } } -Parameters @{ networkGroupId = @{ type = 'String' } } -Expect 'InvalidPolicyRuleEffectDetails'
    Get-CaseRecord 'group-missing' -If $vnet -Then @{ effect = 'addToNetworkGroup'; details = @{ networkGroupId = "$scope/resourceGroups/rg-none/providers/Microsoft.Network/networkManagers/nm-none/networkGroups/ng-none" } } -Expect 'LinkedAuthorizationFailed'
    Get-CaseRecord 'effect-parameter' -If $vnet -Then $byParameter -Parameters (& $effectParameter 'addToNetworkGroup', 'Disabled' 'addToNetworkGroup') -Expect 'Accepted'
    Get-CaseRecord 'effect-parameter-audit' -If $vnet -Then $byParameter -Parameters (& $effectParameter 'addToNetworkGroup', 'Audit' 'Audit') -Expect 'Accepted'
    foreach ($field in 'id', 'name', 'location', 'tags', 'tags.env', "tags['env']") {
        Get-CaseRecord "field-$field" -If (& $with @{ field = $field; exists = 'true' }) -Then $add -Expect 'Accepted'
    }
    foreach ($field in 'fullName', 'kind', 'identity.type') {
        Get-CaseRecord "field-$field" -If (& $with @{ field = $field; exists = 'true' }) -Then $add -Expect 'InvalidPolicyAliasFormat'
    }
    Get-CaseRecord 'field-alias' -If (& $with @{ field = 'Microsoft.Network/virtualNetworks/addressSpace.addressPrefixes[*]'; like = '10.*' }) -Then $add -Expect 'InvalidPolicyDataAlias'
    Get-CaseRecord 'value-resource-group' -If (& $with @{ value = '[resourceGroup().name]'; like = 'rg-prod*' }) -Then $add -Expect 'Accepted'
    Get-CaseRecord 'value-count' -If (& $with @{ count = @{ value = @('a', 'b'); name = 'n'; where = @{ field = 'name'; contains = "[current('n')]" } }; greater = 0 }) -Then $add -Expect 'Accepted'
    foreach ($type in 'Microsoft.Network/virtualNetworks/subnets', 'Microsoft.Network/networkSecurityGroups', 'Microsoft.Storage/storageAccounts') {
        Get-CaseRecord "type-$($type.Split('/')[-1])" -If @{ field = 'type'; equals = $type } -Then $add -Expect 'Accepted'
    }
}

function Test-Definition {
    # Creates a definition from its properties, records the outcome, and deletes it again.
    param([string] $Name, [hashtable] $Properties)

    $path = "$scope/providers/Microsoft.Authorization/policyDefinitions/$($Name)?api-version=$policyApi"
    $created = Invoke-Rest -Method PUT -Path $path -Body @{ properties = $Properties }
    if ($created.Status -lt 300) {
        $null = Invoke-Rest -Method DELETE -Path $path
        return 'Accepted', $null
    }
    ($created.Failure -split ':')[0], $created.Failure
}

function Invoke-Deploy {
    [CmdletBinding(SupportsShouldProcess)]
    param()

    if (-not $PSCmdlet.ShouldProcess($managerPath, 'Create a network manager and group, and test policy definitions')) {
        return
    }
    $null = Invoke-Rest -Method PUT -Path "$scope/resourcegroups/$($ResourceGroupName)?api-version=2021-04-01" -Body @{ location = $Location }
    $manager = Invoke-Rest -Method PUT -Path "$($managerPath)?api-version=$networkApi" -Body @{ location = $Location; properties = @{ networkManagerScopes = @{ subscriptions = @($scope); managementGroups = @() }; networkManagerScopeAccesses = @('Connectivity') } }
    $group = Invoke-Rest -Method PUT -Path "$($groupId)?api-version=$networkApi" -Body @{ properties = @{ description = 'Bylaw verification'; memberType = 'VirtualNetwork' } }
    if ($manager.Status -ge 300 -or $group.Status -ge 300) {
        throw "Couldn't create the network manager or group: $($manager.Failure) $($group.Failure)"
    }

    $results = [System.Collections.Generic.List[object]]::new()
    foreach ($case in Get-Case) {
        $properties = [ordered]@{ displayName = "$prefix-$($case.Name)"; mode = $case.Mode; policyRule = @{ if = $case.If; then = $case.Then } }
        if ($case.Parameters) {
            $properties.parameters = $case.Parameters
        }
        $outcome, $message = Test-Definition -Name "$prefix-$($case.Name)" -Properties $properties
        $results.Add([pscustomobject]@{ Case = $case.Name; Expected = $case.Expect; Outcome = $outcome; Matches = $outcome -eq $case.Expect; Message = $message })
        Write-Information "$($case.Name): $outcome"
    }

    # What Bylaw builds, pointed at the real network group, in both formats.
    Import-Module (Join-Path $PSScriptRoot '../../src/Bylaw.psd1') -Force
    $source = Join-Path $PSScriptRoot '../../examples/network/network-avnm-production-group.bylaw.ps1'
    $work = Join-Path ([System.IO.Path]::GetTempPath()) "$prefix-$([guid]::NewGuid().ToString('n'))"
    $null = New-Item -ItemType Directory -Path (Join-Path $work '.git') -Force
    try {
        $text = [System.IO.File]::ReadAllText($source) -replace "-NetworkGroupId '[^']+'", "-NetworkGroupId '$groupId'"
        [System.IO.File]::WriteAllText((Join-Path $work 'example.bylaw.ps1'), $text)
        foreach ($format in 'PlainJson', 'Epac') {
            $built = Build-Bylaw -Path $work -PassThru -Format $format -Restricted -InformationAction Ignore
            $properties = ($built.Json | ConvertFrom-Json -AsHashtable)['properties']
            $outcome, $message = Test-Definition -Name "$prefix-bylaw-$($format.ToLowerInvariant())" -Properties $properties
            $results.Add([pscustomobject]@{ Case = "bylaw-example-$format"; Expected = 'Accepted'; Outcome = $outcome; Matches = $outcome -eq 'Accepted'; Message = $message })
            Write-Information "bylaw-example-$($format): $outcome"
        }
    }
    finally {
        Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
    }

    $null = New-Item -ItemType Directory -Path $OutputPath -Force
    $results | ConvertTo-Json -Depth 5 | Set-Content -Path (Join-Path $OutputPath 'network-data-results.json') -Encoding utf8NoBOM
    $lines = @('| Case | Expected | Outcome | Message |', '|---|---|---|---|')
    $lines += $results | ForEach-Object { "| $($_.Case) | $($_.Expected) | $($_.Outcome) | $(([string] $_.Message) -replace '\|', '/' -replace '\r?\n', ' ') |" }
    $lines | Set-Content -Path (Join-Path $OutputPath 'network-data-results.md') -Encoding utf8NoBOM
    $unexpected = @($results | Where-Object { -not $_.Matches })
    Write-Information "$($results.Count) cases, $($unexpected.Count) not as recorded. Reports in $OutputPath. Run -Action Remove to delete the network manager."
}

function Invoke-Remove {
    [CmdletBinding(SupportsShouldProcess)]
    param()

    foreach ($definition in @(Get-AzPolicyDefinition -Custom -SubscriptionId $SubscriptionId | Where-Object Name -Like "$prefix*")) {
        if ($PSCmdlet.ShouldProcess($definition.Name, 'Remove policy definition')) {
            $null = Invoke-Rest -Method DELETE -Path "$scope/providers/Microsoft.Authorization/policyDefinitions/$($definition.Name)?api-version=$policyApi"
        }
    }
    if ($PSCmdlet.ShouldProcess($ResourceGroupName, 'Remove resource group, with the network manager and group')) {
        $null = Invoke-Rest -Method DELETE -Path "$($groupId)?api-version=$networkApi"
        $null = Invoke-Rest -Method DELETE -Path "$($managerPath)?api-version=$networkApi"
        Remove-AzResourceGroup -Name $ResourceGroupName -Force -ErrorAction SilentlyContinue | Out-Null
    }
}

$null = Set-AzContext -Subscription $SubscriptionId
if ($Action -eq 'Deploy') { Invoke-Deploy } else { Invoke-Remove }
