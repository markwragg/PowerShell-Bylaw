#Requires -Version 7.2
<#
.SYNOPSIS
    Measures how Azure Policy evaluates requestContext().identity and clientIpAddress at request
    time (ADR-0044).

.DESCRIPTION
    Developer-only, never shipped (ADR-0007). Compliance scans of an identity condition are
    NotApplicable, so this measures at request time instead: one definition per case, each matching
    one route table name, assigned to a resource group. With Deny, creating that route table is
    denied when the case's condition is true, and succeeds when it is false. A DenyAction case does
    the same for a delete, and a Modify case adds a tag to the route table it creates.

    The cases compare against the claims in the caller's own ARM token, decoded first, so present
    claims have known values. With -ServicePrincipal, the script also creates a temporary app
    registration, gives it Network Contributor on the resource group, and measures its cases with
    its own token, without changing your Az context. The app registration is deleted at the end,
    whatever happens.

    See README.md. Everything is removed at the end unless -KeepResources is given.
#>
[CmdletBinding()]
param(
    [string] $ResourceGroupName = 'rg-bylaw-verify-caller',
    [string] $Location = 'uksouth',
    # How long to wait for the assignments to take effect.
    [int] $ActivationTimeoutMinutes = 45,
    # A second pass this long after the first, to tell a false condition from a late assignment.
    [int] $SecondPassDelayMinutes = 10,
    # A claim Azure accepts that the caller's requests don't have. xms_mirid is a managed identity's
    # resource ID, so a user never has it. (On 2026-12-06 the amr claim reached policy under its URI,
    # http://schemas.microsoft.com/claims/authnmethodsreferences, so a claim missing from the token by
    # one name may be there by another: check it with the exists cases.)
    [string] $MissingClaim = 'xms_mirid',
    # How long to wait after the second pass for Audit and AuditAction events to reach the activity
    # log, before reading it.
    [int] $ActivityLogDelayMinutes = 20,
    # Run only the cases whose keys match one of these wildcards; the controls always run.
    [string[]] $Case = @('*'),
    # Skip probing which claim names Azure accepts, and use the names measured on 2026-12-06.
    [switch] $SkipClaimProbe,
    # Also measure as a temporary service principal, created and deleted by this script.
    [switch] $ServicePrincipal,
    # The public IP address your requests come from, for the exact-match IP cases. Without it, they
    # are left out; the other IP cases don't need it.
    [string] $ClientIpAddress,
    [switch] $KeepResources,
    [string] $OutputPath = (Join-Path $PSScriptRoot 'out')
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$context = Get-AzContext
if (-not $context) {
    throw 'Sign in with Connect-AzAccount and select the sandbox subscription first.'
}
$subscriptionId = $context.Subscription.Id
$tenantId = $context.Tenant.Id
$prefix = 'bylaw-caller'
$policyApi = '2023-04-01'
$networkApi = '2023-09-01'
$groupApi = '2021-04-01'
$roleApi = '2022-04-01'
$groupScope = "/subscriptions/$subscriptionId/resourceGroups/$ResourceGroupName"
$networkContributor = '4d97b98b-1d4f-4787-a291-c67834d212e7'
$tagContributor = '4a9ae827-6dc8-4573-8ac7-8239d42aa03f'
$objectIdClaim = 'http://schemas.microsoft.com/identity/claims/objectidentifier'
$authMethodsClaim = 'http://schemas.microsoft.com/claims/authnmethodsreferences'
$measuredClaims = @('acrs', 'appid', 'idtyp', 'iss', 'xms_act_fct', 'xms_idrel', 'xms_mirid', 'xms_sub_fct', $objectIdClaim, $authMethodsClaim)

function ConvertFrom-TokenText([string] $Text) {
    $payload = $Text.Split('.')[1].Replace('-', '+').Replace('_', '/')
    $payload += '=' * ((4 - $payload.Length % 4) % 4)
    [System.Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($payload)) | ConvertFrom-Json -AsHashtable
}

function Get-AzTokenText([string] $Resource) {
    $token = Get-AzAccessToken -ResourceUrl $Resource -WarningAction SilentlyContinue
    if ($token.Token -is [securestring]) { [System.Net.NetworkCredential]::new('', $token.Token).Password } else { [string] $token.Token }
}

function Invoke-Arm {
    # An ARM request as you, through Az, or with -Token as another identity.
    param([string] $Method, [string] $Path, [object] $Body, [string] $Token)
    $payload = if ($null -ne $Body) { ConvertTo-Json -InputObject $Body -Depth 40 -Compress } else { $null }
    if ($Token) {
        $request = @{ Method = $Method; Uri = "https://management.azure.com$Path"; Headers = @{ Authorization = "Bearer $Token" }; SkipHttpErrorCheck = $true }
        if ($null -ne $payload) { $request.Body = $payload; $request.ContentType = 'application/json' }
        $response = Invoke-WebRequest @request
        $status = [int] $response.StatusCode
        $text = [string] $response.Content
    }
    else {
        $request = @{ Method = $Method; Path = $Path }
        if ($null -ne $payload) { $request.Payload = $payload }
        $response = Invoke-AzRestMethod @request
        $status = [int] $response.StatusCode
        $text = [string] $response.Content
    }
    $content = if ($text) { try { $text | ConvertFrom-Json -AsHashtable } catch { @{ raw = $text } } } else { @{} }
    [pscustomobject]@{ Status = $status; Content = $content }
}

function Invoke-Graph {
    param([string] $Method, [string] $Path, [object] $Body)
    $request = @{ Method = $Method; Uri = "https://graph.microsoft.com/v1.0$Path"; Headers = @{ Authorization = "Bearer $(Get-AzTokenText 'https://graph.microsoft.com/')" } }
    if ($null -ne $Body) { $request.Body = ConvertTo-Json -InputObject $Body -Depth 10 -Compress; $request.ContentType = 'application/json' }
    Invoke-RestMethod @request
}

function Get-ArmError {
    param($Response)
    $errorObject = if ($Response.Content -is [System.Collections.IDictionary] -and $Response.Content.Contains('error')) { $Response.Content['error'] } else { $null }
    if ($errorObject) { "$($errorObject['code']): $($errorObject['message'])" } else { "HTTP $($Response.Status)" }
}

function Assert-Success {
    param($Response, [string] $What)
    if ($Response.Status -ge 300) {
        throw "$What failed: $(Get-ArmError $Response)"
    }
}

function Get-RouteTablePath([string] $Name) {
    "$groupScope/providers/Microsoft.Network/routeTables/$($Name)?api-version=$networkApi"
}

function Add-RoleAssignment([string] $PrincipalId, [string] $RoleId, [string] $What) {
    # A new principal takes a while to reach Resource Manager: retry PrincipalNotFound.
    $body = @{ properties = @{ roleDefinitionId = "/subscriptions/$subscriptionId/providers/Microsoft.Authorization/roleDefinitions/$RoleId"; principalId = $PrincipalId; principalType = 'ServicePrincipal' } }
    for ($attempt = 1; $attempt -le 20; $attempt++) {
        $response = Invoke-Arm -Method PUT -Path "$groupScope/providers/Microsoft.Authorization/roleAssignments/$([guid]::NewGuid())?api-version=$roleApi" -Body $body
        if ($response.Status -lt 300) { return }
        if ((Get-ArmError $response) -notlike 'PrincipalNotFound*') { Assert-Success $response $What }
        Start-Sleep -Seconds 15
    }
    throw "$What failed: the principal didn't reach Resource Manager in 5 minutes."
}

# --- The caller's claims -------------------------------------------------------------------------

$claims = ConvertFrom-TokenText (Get-AzTokenText 'https://management.azure.com/')
$appId = [string] $claims['appid']
$objectId = [string] $claims['oid']
$tokenType = if ($claims.Contains('idtyp')) { [string] $claims['idtyp'] } else { $null }
$hasAcrs = $claims.Contains('acrs')
$authMethods = if ($claims.Contains('amr')) { @($claims['amr']) } else { @() }
Write-Information -InformationAction Continue "Token: appid present $([bool] $appId), oid present $([bool] $objectId), idtyp $(if ($null -eq $tokenType) { 'absent' } else { "'$tokenType'" }), acrs $(if ($hasAcrs) { 'present' } else { 'absent' }), amr $($authMethods.Count) values."
if (-not $appId -or -not $objectId) {
    throw 'The token has no appid or oid claim, so the present-claim cases have nothing to compare.'
}

$identity = 'requestContext().identity'
$ip = 'requestContext().clientIpAddress'
function Get-ClaimExpression([string] $Claim) { "[tryGet($identity, '$Claim')]" }

# --- Which claim names Azure accepts -------------------------------------------------------------

# Azure checks a claim name when a definition is created, and rejects one it doesn't support
# (InvalidRequestContextIdentityExpression). Probe the token's claims, common token claims and
# Learn's, in two casings, by creating a definition for each and deleting it at once.
$supported = [System.Collections.Generic.List[string]]::new()
$claimProbe = [System.Collections.Generic.List[object]]::new()
if ($SkipClaimProbe) {
    $supported.AddRange([string[]] $measuredClaims)
}
else {
    $probeNames = @($claims.Keys) + @('azp', 'azpacr', 'roles', 'groups', 'wids', 'xms_mirid', 'xms_cc', 'deviceid', 'ipaddr', 'tid', 'upn', $objectIdClaim, $authMethodsClaim, 'http://schemas.xmlsoap.org/ws/2005/05/identity/claims/upn', 'http://schemas.microsoft.com/identity/claims/tenantid', 'http://schemas.microsoft.com/identity/claims/scope')
    $probeNames = @($probeNames + @($probeNames | ForEach-Object { $_.ToUpperInvariant() }) | Sort-Object -Unique -CaseSensitive)
    foreach ($claimName in $probeNames) {
        $probeName = "$prefix-probe"
        $rule = [ordered]@{ if = [ordered]@{ allOf = @([ordered]@{ field = 'type'; equals = 'Microsoft.Network/routeTables' }, [ordered]@{ value = (Get-ClaimExpression $claimName); equals = 'x' }) }; then = [ordered]@{ effect = 'deny' } }
        $response = Invoke-Arm -Method PUT -Path "/subscriptions/$subscriptionId/providers/Microsoft.Authorization/policyDefinitions/$($probeName)?api-version=$policyApi" -Body @{ properties = [ordered]@{ displayName = $probeName; mode = 'All'; policyRule = $rule } }
        $accepted = $response.Status -lt 300
        if ($accepted) {
            $supported.Add($claimName)
            $null = Invoke-Arm -Method DELETE -Path "/subscriptions/$subscriptionId/providers/Microsoft.Authorization/policyDefinitions/$($probeName)?api-version=$policyApi"
        }
        $claimProbe.Add([pscustomobject]@{ Claim = $claimName; InToken = @($claims.Keys) -ccontains $claimName; Accepted = $accepted; Detail = if ($accepted) { '' } else { Get-ArmError $response } })
    }
}
Write-Information -InformationAction Continue "Claim names Azure accepts: $($supported -join ', ')"

# --- Which effects Azure accepts with an identity condition -----------------------------------------

# On 2026-12-06 Azure rejected modify with an identity condition when the definition was created
# (InvalidRequestContextIdentityExpression), though Learn lists it. Probe each effect, literal and
# in a parameter's allowed values, by creating a definition and deleting it at once.
$templateDeployment = [ordered]@{ properties = [ordered]@{ mode = 'incremental'; template = [ordered]@{ '$schema' = 'https://schema.management.azure.com/schemas/2019-04-01/deploymentTemplate.json#'; contentVersion = '1.0.0.0'; resources = @() } } }
$effectDetails = @{
    denyAction        = [ordered]@{ actionNames = @('delete') }
    auditAction       = [ordered]@{ actionNames = @('delete') }
    modify            = [ordered]@{ roleDefinitionIds = @("/providers/Microsoft.Authorization/roleDefinitions/$tagContributor"); operations = @([ordered]@{ operation = 'addOrReplace'; field = "tags['bylaw']"; value = 'yes' }) }
    append            = @([ordered]@{ field = "tags['bylaw']"; value = 'yes' })
    auditIfNotExists  = [ordered]@{ type = 'Microsoft.Network/routeTables' }
    deployIfNotExists = [ordered]@{ type = 'Microsoft.Network/routeTables'; roleDefinitionIds = @("/providers/Microsoft.Authorization/roleDefinitions/$networkContributor"); deployment = $templateDeployment }
    manual            = [ordered]@{ defaultState = 'Unknown' }
}
$effectProbes = @(
    foreach ($effect in 'deny', 'audit', 'disabled', 'denyAction', 'auditAction', 'modify', 'append', 'auditIfNotExists', 'deployIfNotExists', 'manual') {
        [pscustomobject]@{ Name = $effect; Effect = $effect; Allowed = $null; Details = $effectDetails[$effect] }
    }
    [pscustomobject]@{ Name = 'parameter: Deny, Disabled'; Effect = $null; Allowed = @('Deny', 'Disabled'); Details = $null }
    [pscustomobject]@{ Name = 'parameter: Audit, Deny, Disabled'; Effect = $null; Allowed = @('Audit', 'Deny', 'Disabled'); Details = $null }
    [pscustomobject]@{ Name = 'parameter: Modify, Disabled'; Effect = $null; Allowed = @('Modify', 'Disabled'); Details = $effectDetails['modify'] }
    [pscustomobject]@{ Name = 'parameter: DenyAction, AuditAction, Disabled'; Effect = $null; Allowed = @('DenyAction', 'AuditAction', 'Disabled'); Details = $effectDetails['denyAction'] }
)
$effectProbe = [System.Collections.Generic.List[object]]::new()
foreach ($probe in $effectProbes) {
    $probeName = "$prefix-effect-probe"
    $then = [ordered]@{ effect = $(if ($probe.Effect) { $probe.Effect } else { "[parameters('effect')]" }) }
    if ($null -ne $probe.Details) { $then.details = $probe.Details }
    $properties = [ordered]@{
        displayName = $probeName
        mode        = 'Indexed'
        policyRule  = [ordered]@{ if = [ordered]@{ allOf = @([ordered]@{ field = 'type'; equals = 'Microsoft.Network/routeTables' }, [ordered]@{ value = (Get-ClaimExpression 'appid'); equals = 'x' }) }; then = $then }
    }
    if ($probe.Allowed) {
        $properties.parameters = @{ effect = [ordered]@{ type = 'String'; allowedValues = $probe.Allowed; defaultValue = $probe.Allowed[0] } }
    }
    $response = Invoke-Arm -Method PUT -Path "/subscriptions/$subscriptionId/providers/Microsoft.Authorization/policyDefinitions/$($probeName)?api-version=$policyApi" -Body @{ properties = $properties }
    $accepted = $response.Status -lt 300
    if ($accepted) {
        $null = Invoke-Arm -Method DELETE -Path "/subscriptions/$subscriptionId/providers/Microsoft.Authorization/policyDefinitions/$($probeName)?api-version=$policyApi"
    }
    $effectProbe.Add([pscustomobject]@{ Effect = $probe.Name; Accepted = $accepted; Detail = if ($accepted) { '' } else { Get-ArmError $response } })
}
Write-Information -InformationAction Continue "Effects Azure accepts with an identity condition: $(@($effectProbe | Where-Object Accepted | ForEach-Object Effect) -join '; ')"

# A claim Azure accepts that this token doesn't have: the missing-claim cases use it.
$missingClaim = if ($supported -ccontains $MissingClaim) { $MissingClaim } else { $null }
Write-Information -InformationAction Continue "Missing-claim cases use: $(if ($missingClaim) { $missingClaim } else { 'none: every accepted claim is in the token, so they are skipped' })"

# Each case: Key, what it asks, the condition under test, its effect (Deny, DenyAction or Modify)
# and who it is measured as (User, or App for the service principal). Denied means the condition
# was true; for Modify, Modified means it was true.
$cases = [System.Collections.Generic.List[object]]::new()
function Add-Case {
    param([string] $Key, [string] $Question, [System.Collections.IDictionary] $Condition, [string] $Effect = 'Deny', [string] $As = 'User')
    $cases.Add([pscustomobject]@{ Key = $Key; Question = $Question; Condition = $Condition; Effect = $Effect; As = $As })
}

Add-Case -Key 'control' -Question 'Control: no identity condition, so always denied once the assignment is active' -Condition $null
Add-Case -Key 'appid-equals' -Question 'appid equals the token''s appid' -Condition ([ordered]@{ value = (Get-ClaimExpression 'appid'); equals = $appId })
Add-Case -Key 'appid-not-equals' -Question 'not { appid equals the token''s appid }: a control for not, so allowed' -Condition ([ordered]@{ not = [ordered]@{ value = (Get-ClaimExpression 'appid'); equals = $appId } })
Add-Case -Key 'appid-in' -Question 'appid in a list holding the token''s appid' -Condition ([ordered]@{ value = (Get-ClaimExpression 'appid'); in = @($appId, '00000000-0000-0000-0000-000000000000') })
Add-Case -Key 'idtyp-user' -Question 'idtyp equals ''user''' -Condition ([ordered]@{ value = (Get-ClaimExpression 'idtyp'); equals = 'user' })
Add-Case -Key 'idtyp-exists' -Question 'idtyp exists' -Condition ([ordered]@{ value = (Get-ClaimExpression 'idtyp'); exists = $true })
Add-Case -Key 'oid-uri' -Question 'the object ID claim by its URI equals the token''s oid' -Condition ([ordered]@{ value = (Get-ClaimExpression $objectIdClaim); equals = $objectId })

if ($missingClaim) {
    $missing = Get-ClaimExpression $missingClaim
    $missingInner = $missing.Trim('[', ']')
    $hasMissing = "[contains($identity, '$missingClaim')]"
    Add-Case -Key 'missing-equals' -Question 'a missing claim equals ''x''' -Condition ([ordered]@{ value = $missing; equals = 'x' })
    Add-Case -Key 'missing-notequals' -Question 'a missing claim notEquals ''x''' -Condition ([ordered]@{ value = $missing; notEquals = 'x' })
    Add-Case -Key 'missing-in' -Question 'a missing claim in [''x'']' -Condition ([ordered]@{ value = $missing; in = @('x') })
    Add-Case -Key 'missing-notin' -Question 'a missing claim notIn [''x'']' -Condition ([ordered]@{ value = $missing; notIn = @('x') })
    Add-Case -Key 'missing-equals-empty' -Question 'a missing claim equals ''''' -Condition ([ordered]@{ value = $missing; equals = '' })
    Add-Case -Key 'missing-exists-false' -Question 'a missing claim exists: false' -Condition ([ordered]@{ value = $missing; exists = $false })
    Add-Case -Key 'missing-exists-true' -Question 'a missing claim exists: true' -Condition ([ordered]@{ value = $missing; exists = $true })
    Add-Case -Key 'missing-empty' -Question 'empty() of a missing claim is true' -Condition ([ordered]@{ value = "[empty($missingInner)]"; equals = $true })
    Add-Case -Key 'missing-split-contains' -Question 'split() of a missing claim contains ''p1''' -Condition ([ordered]@{ value = "[split($missingInner, ',')]"; contains = 'p1' })
    Add-Case -Key 'missing-split-notcontains' -Question 'split() of a missing claim notContains ''p1''' -Condition ([ordered]@{ value = "[split($missingInner, ',')]"; notContains = 'p1' })
    Add-Case -Key 'missing-not-equals' -Question 'not { a missing claim equals ''x'' }' -Condition ([ordered]@{ not = [ordered]@{ value = $missing; equals = 'x' } })
    Add-Case -Key 'missing-not-notequals' -Question 'not { a missing claim notEquals ''x'' }' -Condition ([ordered]@{ not = [ordered]@{ value = $missing; notEquals = 'x' } })
    Add-Case -Key 'missing-anyof-false-branch' -Question 'anyOf [ location equals ''nowhere'', a missing claim equals ''x'' ]' -Condition ([ordered]@{ anyOf = @([ordered]@{ field = 'location'; equals = 'nowhere' }, [ordered]@{ value = $missing; equals = 'x' }) })
    Add-Case -Key 'missing-contains-true' -Question 'contains(identity, missing claim) equals true' -Condition ([ordered]@{ value = $hasMissing; equals = $true })
    Add-Case -Key 'missing-contains-false' -Question 'contains(identity, missing claim) equals false' -Condition ([ordered]@{ value = $hasMissing; equals = $false })
    Add-Case -Key 'missing-guarded' -Question 'allOf [ contains(identity, missing claim) equals true, a missing claim equals ''x'' ]: a guard before the claim' -Condition ([ordered]@{ allOf = @([ordered]@{ value = $hasMissing; equals = $true }, [ordered]@{ value = $missing; equals = 'x' }) })
    Add-Case -Key 'missing-guarded-anyof' -Question 'anyOf [ contains(identity, missing claim) equals false, a missing claim equals ''x'' ]: the guard as an -IfPresent exemption' -Condition ([ordered]@{ anyOf = @([ordered]@{ value = $hasMissing; equals = $false }, [ordered]@{ value = $missing; equals = 'x' }) })
    Add-Case -Key 'present-contains-true' -Question 'contains(identity, ''appid'') equals true: a control' -Condition ([ordered]@{ value = "[contains($identity, 'appid')]"; equals = $true })
    Add-Case -Key 'missing-coalesce-split-notcontains' -Question 'split(coalesce(missing claim, ''''), '','') notContains ''p1''' -Condition ([ordered]@{ value = "[split(coalesce($missingInner, ''), ',')]"; notContains = 'p1' })

    # Modify: does Bylaw's guard keep a missing claim from failing closed? Modified means the
    # condition was true and the tag was added; Allowed, that it was false.
    Add-Case -Key 'modify-control' -Question 'Modify control: no identity condition, so the tag is added' -Condition $null -Effect 'Modify'
    Add-Case -Key 'modify-guarded-strict' -Question 'Modify, anyOf [ contains(missing) equals false, missing notEquals ''x'' ]: Bylaw''s strict form, so the tag is added' -Condition ([ordered]@{ anyOf = @([ordered]@{ value = $hasMissing; equals = $false }, [ordered]@{ value = $missing; notEquals = 'x' }) }) -Effect 'Modify'
    Add-Case -Key 'modify-guarded-ifpresent' -Question 'Modify, allOf [ contains(missing) equals true, missing notEquals ''x'' ]: Bylaw''s -IfPresent form, so no tag' -Condition ([ordered]@{ allOf = @([ordered]@{ value = $hasMissing; equals = $true }, [ordered]@{ value = $missing; notEquals = 'x' }) }) -Effect 'Modify'
    Add-Case -Key 'modify-unguarded' -Question 'Modify, a missing claim equals ''x'', unguarded: what failing closed does to Modify' -Condition ([ordered]@{ value = $missing; equals = 'x' }) -Effect 'Modify'
}
Add-Case -Key 'present-exists-true' -Question 'a present claim (appid) exists: true' -Condition ([ordered]@{ value = (Get-ClaimExpression 'appid'); exists = $true })

$acrs = "tryGet($identity, 'acrs')"
Add-Case -Key 'acrs-split-contains' -Question 'split(acrs, '','') contains ''p1''' -Condition ([ordered]@{ value = "[split($acrs, ',')]"; contains = 'p1' })
Add-Case -Key 'acrs-split-notcontains' -Question 'split(acrs, '','') notContains ''p1''' -Condition ([ordered]@{ value = "[split($acrs, ',')]"; notContains = 'p1' })
Add-Case -Key 'acrs-is-array' -Question 'string(acrs) starts with ''['': the claim is an array, not a string' -Condition ([ordered]@{ value = "[startsWith(string($acrs), '[')]"; equals = $true })

# Authentication methods: the token's amr is an array. Is the policy claim a string, as acrs is?
$methods = "tryGet($identity, '$authMethodsClaim')"
Add-Case -Key 'authn-contains-claim' -Question 'contains(identity, authentication methods URI): the claim is there' -Condition ([ordered]@{ value = "[contains($identity, '$authMethodsClaim')]"; equals = $true })
Add-Case -Key 'authn-is-array' -Question 'string(authentication methods) starts with ''['': the claim is an array, not a string' -Condition ([ordered]@{ value = "[startsWith(string($methods), '[')]"; equals = $true })
if ($authMethods.Count -gt 0) {
    $method = [string] $authMethods[0]
    Add-Case -Key 'authn-split-contains' -Question "split(authentication methods, ',') contains '$method', the token's first amr: Bylaw's form" -Condition ([ordered]@{ value = "[split($methods, ',')]"; contains = $method })
    Add-Case -Key 'authn-contains' -Question "authentication methods contains '$method', unsplit" -Condition ([ordered]@{ value = "[$methods]"; contains = $method })
    Add-Case -Key 'authn-equals-joined' -Question "authentication methods equals the token's amr joined with commas: '$($authMethods -join ',')'" -Condition ([ordered]@{ value = "[$methods]"; equals = ($authMethods -join ',') })

    # On 2026-12-06 split(...) contains '<member>' was false, though the claim is 'pwd,mfa'. Which
    # form tests a member of a comma-separated claim?
    $partial = $method.Substring(0, $method.Length - 1)
    Add-Case -Key 'list-contains-function' -Question "contains(split(authentication methods, ','), '$method') equals true: the function on the array" -Condition ([ordered]@{ value = "[contains(split($methods, ','), '$method')]"; equals = $true })
    Add-Case -Key 'list-contains-function-partial' -Question "contains(split(authentication methods, ','), '$partial') equals true: part of a member, so allowed" -Condition ([ordered]@{ value = "[contains(split($methods, ','), '$partial')]"; equals = $true })
    Add-Case -Key 'list-in' -Question "'$method' in split(authentication methods, ',')" -Condition ([ordered]@{ value = $method; in = "[split($methods, ',')]" })
    Add-Case -Key 'list-in-partial' -Question "'$partial' in split(authentication methods, ','): part of a member, so allowed" -Condition ([ordered]@{ value = $partial; in = "[split($methods, ',')]" })
    Add-Case -Key 'list-contains-operator' -Question "split(authentication methods, ',') contains '$method': the form that was false" -Condition ([ordered]@{ value = "[split($methods, ',')]"; contains = $method })
    Add-Case -Key 'list-delimited' -Question "concat(',', authentication methods, ',') contains ',$method,'" -Condition ([ordered]@{ value = "[concat(',', $methods, ',')]"; contains = ",$method," })
    Add-Case -Key 'list-delimited-partial' -Question "concat(',', authentication methods, ',') contains ',$partial,': part of a member, so allowed" -Condition ([ordered]@{ value = "[concat(',', $methods, ',')]"; contains = ",$partial," })
    Add-Case -Key 'list-contains-function-not' -Question "not { contains(split(authentication methods, ','), '$method') equals true }: so allowed" -Condition ([ordered]@{ not = [ordered]@{ value = "[contains(split($methods, ','), '$method')]"; equals = $true } })
}
if ($hasAcrs) {
    $acrsValue = [string] @($claims['acrs'])[0]
    Add-Case -Key 'list-acrs-function' -Question "contains(split(acrs, ','), '$acrsValue'), the token's first acrs, equals true" -Condition ([ordered]@{ value = "[contains(split($acrs, ','), '$acrsValue')]"; equals = $true })
    Add-Case -Key 'list-acrs-equals' -Question "acrs equals '$(@($claims['acrs']) -join ',')', the token's acrs joined with commas" -Condition ([ordered]@{ value = "[$acrs]"; equals = (@($claims['acrs']) -join ',') })
}

# IP filtering, requestContext().clientIpAddress (preview). ipRangeContains fails evaluation when the
# families differ; Learn says a failed evaluation denies. contains(ip, ':') tells IPv6 from IPv4.
$ipv4Any = "[ipRangeContains('0.0.0.0/0', $ip)]"
$ipv6Any = "[ipRangeContains('::/0', $ip)]"
$isIpv6 = "[contains($ip, ':')]"
Add-Case -Key 'ip-v4-true' -Question 'ipRangeContains(0.0.0.0/0, client) equals true' -Condition ([ordered]@{ value = $ipv4Any; equals = $true })
Add-Case -Key 'ip-v4-false' -Question 'ipRangeContains(0.0.0.0/0, client) equals false' -Condition ([ordered]@{ value = $ipv4Any; equals = $false })
Add-Case -Key 'ip-v6-true' -Question 'ipRangeContains(::/0, client) equals true' -Condition ([ordered]@{ value = $ipv6Any; equals = $true })
Add-Case -Key 'ip-v6-false' -Question 'ipRangeContains(::/0, client) equals false' -Condition ([ordered]@{ value = $ipv6Any; equals = $false })
Add-Case -Key 'ip-is-v6' -Question 'contains(client, '':'') equals true: the client is IPv6' -Condition ([ordered]@{ value = $isIpv6; equals = $true })
Add-Case -Key 'ip-allof-guard-v6' -Question 'allOf [ contains(client, '':'') equals true, ipRangeContains(::/0, client) equals true ]: allOf stops at a false family check' -Condition ([ordered]@{ allOf = @([ordered]@{ value = $isIpv6; equals = $true }, [ordered]@{ value = $ipv6Any; equals = $true }) })
Add-Case -Key 'ip-allof-guard-v4' -Question 'allOf [ contains(client, '':'') equals false, ipRangeContains(0.0.0.0/0, client) equals true ]: allOf stops at a false family check' -Condition ([ordered]@{ allOf = @([ordered]@{ value = $isIpv6; equals = $false }, [ordered]@{ value = $ipv4Any; equals = $true }) })
Add-Case -Key 'ip-not-anyof-guard-v6' -Question 'not { anyOf [ contains(client, '':'') equals false, ipRangeContains(::/0, client) equals false ] }: anyOf stops at a true family check' -Condition ([ordered]@{ not = [ordered]@{ anyOf = @([ordered]@{ value = $isIpv6; equals = $false }, [ordered]@{ value = $ipv6Any; equals = $false }) } })
Add-Case -Key 'ip-not-anyof-guard-v4' -Question 'not { anyOf [ contains(client, '':'') equals true, ipRangeContains(0.0.0.0/0, client) equals false ] }: anyOf stops at a true family check' -Condition ([ordered]@{ not = [ordered]@{ anyOf = @([ordered]@{ value = $isIpv6; equals = $true }, [ordered]@{ value = $ipv4Any; equals = $false }) } })
Add-Case -Key 'ip-tryget' -Question 'tryGet(requestContext(), ''clientIpAddress'') exists: a missing-address control' -Condition ([ordered]@{ value = "[tryGet(requestContext(), 'clientIpAddress')]"; exists = $true })
if ($ClientIpAddress) {
    Add-Case -Key 'ip-equals' -Question "client equals $ClientIpAddress, the address given" -Condition ([ordered]@{ value = "[$ip]"; equals = $ClientIpAddress })
    Add-Case -Key 'ip-in-range' -Question "ipRangeContains('$ClientIpAddress', client) equals true: a single address as the range" -Condition ([ordered]@{ value = "[ipRangeContains('$ClientIpAddress', $ip)]"; equals = $true })
}

# DenyAction: a control, one with the appid condition, and one with IP filtering.
Add-Case -Key 'denyaction-control' -Question 'DenyAction control: no identity condition' -Condition $null -Effect 'DenyAction'
Add-Case -Key 'denyaction-appid' -Question 'DenyAction with appid equals the token''s appid' -Condition ([ordered]@{ value = (Get-ClaimExpression 'appid'); equals = $appId }) -Effect 'DenyAction'
Add-Case -Key 'denyaction-ip' -Question 'DenyAction with contains(client, '':'') equals ''<is IPv6>'': true either way unless IP filtering fails' -Condition ([ordered]@{ anyOf = @([ordered]@{ value = $isIpv6; equals = $true }, [ordered]@{ value = $isIpv6; equals = $false }) }) -Effect 'DenyAction'

# Audit and AuditAction let the request through: what do they record? Measured in the activity
# log after the passes. Each has a control, a true identity condition and a false one.
Add-Case -Key 'audit-control' -Question 'Audit control: no identity condition, so logged' -Condition $null -Effect 'Audit'
Add-Case -Key 'audit-appid' -Question 'Audit with appid equals the token''s appid: logged?' -Condition ([ordered]@{ value = (Get-ClaimExpression 'appid'); equals = $appId }) -Effect 'Audit'
Add-Case -Key 'audit-appid-false' -Question 'Audit with appid equals another app: not logged' -Condition ([ordered]@{ value = (Get-ClaimExpression 'appid'); equals = '00000000-0000-0000-0000-000000000000' }) -Effect 'Audit'
Add-Case -Key 'auditaction-control' -Question 'AuditAction control: no identity condition, so the delete is logged' -Condition $null -Effect 'AuditAction'
Add-Case -Key 'auditaction-appid' -Question 'AuditAction with appid equals the token''s appid: the delete is logged?' -Condition ([ordered]@{ value = (Get-ClaimExpression 'appid'); equals = $appId }) -Effect 'AuditAction'
Add-Case -Key 'auditaction-appid-false' -Question 'AuditAction with appid equals another app: not logged' -Condition ([ordered]@{ value = (Get-ClaimExpression 'appid'); equals = '00000000-0000-0000-0000-000000000000' }) -Effect 'AuditAction'

# The service principal's cases are filled in once it exists.
$app = $null

# Keep the cases asked for, and always the controls.
function Select-Case([string[]] $Pattern) {
    $kept = @($cases | Where-Object { $key = $_.Key; $key -like '*control' -or @($Pattern | Where-Object { $key -like $_ }).Count -gt 0 })
    $cases.Clear()
    foreach ($kept1 in $kept) { $cases.Add($kept1) }
}

# --- Deploy --------------------------------------------------------------------------------------

function Get-CaseRule([string] $RouteTable, $Condition, [System.Collections.IDictionary] $Then) {
    $conditions = @(
        [ordered]@{ field = 'type'; equals = 'Microsoft.Network/routeTables' }
        [ordered]@{ field = 'name'; equals = $RouteTable }
    )
    if ($null -ne $Condition) {
        $conditions += $Condition
    }
    [ordered]@{ if = [ordered]@{ allOf = $conditions }; then = $Then }
}

function Get-CaseThen([string] $Effect) {
    switch ($Effect) {
        # cascadeBehaviors allow, so deleting the resource group at the end isn't blocked.
        'DenyAction' { [ordered]@{ effect = 'denyAction'; details = [ordered]@{ actionNames = @('delete'); cascadeBehaviors = [ordered]@{ resourceGroup = 'allow' } } } }
        'AuditAction' { [ordered]@{ effect = 'auditAction'; details = [ordered]@{ actionNames = @('delete') } } }
        'Audit' { [ordered]@{ effect = 'audit' } }
        'Modify' { [ordered]@{ effect = 'modify'; details = [ordered]@{ roleDefinitionIds = @("/providers/Microsoft.Authorization/roleDefinitions/$tagContributor"); operations = @([ordered]@{ operation = 'addOrReplace'; field = "tags['bylaw-modified']"; value = 'yes' }) } } }
        default { [ordered]@{ effect = 'deny' } }
    }
}

$deployed = [System.Collections.Generic.List[string]]::new()
$assignments = [System.Collections.Generic.List[string]]::new()
$results = [System.Collections.Generic.List[object]]::new()
$appToken = $null

try {
    if ($ServicePrincipal) {
        # A temporary app registration with a secret that expires tomorrow, deleted in finally.
        Write-Information -InformationAction Continue 'Creating a temporary service principal.'
        $application = Invoke-Graph -Method POST -Path '/applications' -Body @{ displayName = "$prefix-verify-$(Get-Date -Format 'yyyyMMddHHmmss')"; signInAudience = 'AzureADMyOrg' }
        $app = [pscustomobject]@{ ObjectId = $application.id; AppId = $application.appId; PrincipalId = $null }
        $principal = Invoke-Graph -Method POST -Path '/servicePrincipals' -Body @{ appId = $application.appId }
        $app.PrincipalId = $principal.id
        $secret = Invoke-Graph -Method POST -Path "/applications/$($application.id)/addPassword" -Body @{ passwordCredential = @{ displayName = 'verify'; endDateTime = (Get-Date).ToUniversalTime().AddDays(1).ToString('o') } }

        # Its token, once the new secret works: retry while Entra ID catches up.
        for ($attempt = 1; $attempt -le 20 -and -not $appToken; $attempt++) {
            try {
                $tokenResponse = Invoke-RestMethod -Method POST -Uri "https://login.microsoftonline.com/$tenantId/oauth2/v2.0/token" -Body @{ grant_type = 'client_credentials'; client_id = $application.appId; client_secret = $secret.secretText; scope = 'https://management.azure.com/.default' }
                $appToken = $tokenResponse.access_token
            }
            catch { Start-Sleep -Seconds 15 }
        }
        if (-not $appToken) { throw "The service principal couldn't sign in within 5 minutes." }
        $appClaims = ConvertFrom-TokenText $appToken
        Write-Information -InformationAction Continue "Service principal token: idtyp '$($appClaims['idtyp'])', claims $(@($appClaims.Keys | Sort-Object) -join ', ')."

        Add-Case -Key 'app-idtyp-app' -Question 'As the service principal: idtyp equals ''app''' -Condition ([ordered]@{ value = (Get-ClaimExpression 'idtyp'); equals = 'app' }) -As 'App'
        Add-Case -Key 'app-appid-equals' -Question 'As the service principal: appid equals its appid' -Condition ([ordered]@{ value = (Get-ClaimExpression 'appid'); equals = $application.appId }) -As 'App'
        Add-Case -Key 'app-oid-uri' -Question 'As the service principal: the object ID claim by its URI equals its object ID' -Condition ([ordered]@{ value = (Get-ClaimExpression $objectIdClaim); equals = $principal.id }) -As 'App'
        Add-Case -Key 'app-authn-contains-false' -Question 'As the service principal: contains(identity, authentication methods URI) equals false: an app has none' -Condition ([ordered]@{ value = "[contains($identity, '$authMethodsClaim')]"; equals = $false }) -As 'App'
        Add-Case -Key 'app-acrs-contains-false' -Question 'As the service principal: contains(identity, ''acrs'') equals false' -Condition ([ordered]@{ value = "[contains($identity, 'acrs')]"; equals = $false }) -As 'App'
        Add-Case -Key 'app-guarded-authn' -Question 'As the service principal: anyOf [ contains(authn) equals false, split(authn) notContains ''pwd'' ]: Bylaw''s strict form on a claim an app lacks, so denied' -Condition ([ordered]@{ anyOf = @([ordered]@{ value = "[contains($identity, '$authMethodsClaim')]"; equals = $false }, [ordered]@{ value = "[split($methods, ',')]"; notContains = 'pwd' }) }) -As 'App'
        Add-Case -Key 'app-control' -Question 'As the service principal: no identity condition, so denied' -Condition $null -As 'App'
    }
    Select-Case -Pattern $Case

    Write-Information -InformationAction Continue "Creating $ResourceGroupName in $Location."
    Assert-Success (Invoke-Arm -Method PUT -Path "/subscriptions/$subscriptionId/resourcegroups/$($ResourceGroupName)?api-version=$groupApi" -Body @{ location = $Location }) 'Creating the resource group'
    if ($app) {
        Add-RoleAssignment -PrincipalId $app.PrincipalId -RoleId $networkContributor -What 'Giving the service principal Network Contributor'
    }

    # The DenyAction route tables exist before their assignments do, so they can be created.
    foreach ($item in @($cases | Where-Object Effect -In 'DenyAction', 'AuditAction')) {
        Assert-Success (Invoke-Arm -Method PUT -Path (Get-RouteTablePath "rt-$($item.Key)") @{ location = $Location }) "Creating rt-$($item.Key)"
    }

    foreach ($item in $cases) {
        $name = "$prefix-$($item.Key)"
        $then = Get-CaseThen $item.Effect
        # cascadeBehaviors needs mode Indexed, which route tables support; Modify of tags wants it.
        $mode = if ($item.Effect -in 'Deny', 'Audit') { 'All' } else { 'Indexed' }
        $definition = @{ properties = [ordered]@{
                displayName = "Bylaw caller verification: $($item.Key)"
                mode        = $mode
                policyRule  = Get-CaseRule -RouteTable "rt-$($item.Key)" -Condition $item.Condition -Then $then
            }
        }
        $response = Invoke-Arm -Method PUT -Path "/subscriptions/$subscriptionId/providers/Microsoft.Authorization/policyDefinitions/$($name)?api-version=$policyApi" -Body $definition
        if ($response.Status -ge 300) {
            # Azure may reject a rule when it's created; that is a result too.
            $results.Add([pscustomobject]@{ Key = $item.Key; Question = $item.Question; Pass = 0; Outcome = 'DefinitionRejected'; Detail = Get-ArmError $response })
            continue
        }
        $deployed.Add($name)
        $assignment = @{ properties = @{ displayName = $name; policyDefinitionId = "/subscriptions/$subscriptionId/providers/Microsoft.Authorization/policyDefinitions/$name" } }
        if ($item.Effect -eq 'Modify') {
            $assignment.identity = @{ type = 'SystemAssigned' }
            $assignment.location = $Location
        }
        $response = Invoke-Arm -Method PUT -Path "$groupScope/providers/Microsoft.Authorization/policyAssignments/$($name)?api-version=$policyApi" -Body $assignment
        Assert-Success $response "Assigning $name"
        $assignments.Add($name)
        if ($item.Effect -eq 'Modify') {
            Add-RoleAssignment -PrincipalId $response.Content['identity']['principalId'] -RoleId $tagContributor -What "Giving $name's identity Tag Contributor"
        }
    }
    Write-Information -InformationAction Continue "Deployed $($deployed.Count) definitions and assignments."

    # --- Wait for the control ---------------------------------------------------------------------

    function Test-RouteTableCreate([string] $Name, [string] $Token) {
        $response = Invoke-Arm -Method PUT -Path (Get-RouteTablePath $Name) -Body @{ location = $Location } -Token $Token
        if ($response.Status -lt 300) {
            $tags = if ($response.Content.Contains('tags') -and $response.Content['tags']) { $response.Content['tags'] } else { @{} }
            $null = Invoke-Arm -Method DELETE -Path (Get-RouteTablePath $Name) -Token $Token
            $outcome = if ($tags.Contains('bylaw-modified')) { 'Modified' } else { 'Allowed' }
            return [pscustomobject]@{ Outcome = $outcome; Detail = "HTTP $($response.Status)" }
        }
        $code = if ($response.Content -is [System.Collections.IDictionary] -and $response.Content.Contains('error')) { [string] $response.Content['error']['code'] } else { '' }
        $outcome = if ($code -eq 'RequestDisallowedByPolicy') { 'Denied' } else { 'Error' }
        [pscustomobject]@{ Outcome = $outcome; Detail = Get-ArmError $response }
    }

    $deadline = (Get-Date).AddMinutes($ActivationTimeoutMinutes)
    Write-Information -InformationAction Continue 'Waiting for the control assignment to take effect.'
    # Assignments reach Resource Manager's instances at different times: on 2026-12-06 the control
    # was denied once and then allowed. So wait for 3 denials in a row, a minute apart.
    $denials = 0
    while ($denials -lt 3) {
        $control = Test-RouteTableCreate 'rt-control'
        $denials = if ($control.Outcome -eq 'Denied') { $denials + 1 } else { 0 }
        if ((Get-Date) -gt $deadline) { throw "The control wasn't denied 3 times in a row within $ActivationTimeoutMinutes minutes: $($control.Detail)" }
        if ($denials -lt 3) { Start-Sleep -Seconds 60 }
    }
    Write-Information -InformationAction Continue 'The control is denied; the assignments are active.'

    # --- Measure ----------------------------------------------------------------------------------

    function Invoke-Pass([int] $Pass) {
        foreach ($item in $cases) {
            if ("$prefix-$($item.Key)" -notin $assignments) { continue }
            $token = if ($item.As -eq 'App') { $appToken } else { $null }
            if ($item.Effect -in 'DenyAction', 'AuditAction') {
                $response = Invoke-Arm -Method DELETE -Path (Get-RouteTablePath "rt-$($item.Key)") -Token $token
                $outcome = if ($response.Status -lt 300) { 'Allowed' } elseif ((Get-ArmError $response) -like 'RequestDisallowedByPolicy*') { 'Denied' } else { 'Error' }
                $results.Add([pscustomobject]@{ Key = $item.Key; Question = $item.Question; Pass = $Pass; Outcome = $outcome; Detail = Get-ArmError $response })
                if ($outcome -eq 'Allowed') {
                    # Recreate it for the next pass.
                    $null = Invoke-Arm -Method PUT -Path (Get-RouteTablePath "rt-$($item.Key)") @{ location = $Location }
                }
                continue
            }
            $result = Test-RouteTableCreate "rt-$($item.Key)" -Token $token
            $results.Add([pscustomobject]@{ Key = $item.Key; Question = $item.Question; Pass = $Pass; Outcome = $result.Outcome; Detail = $result.Detail })
        }
    }

    Invoke-Pass 1
    Write-Information -InformationAction Continue "First pass done. Waiting $SecondPassDelayMinutes minutes for the second."
    Start-Sleep -Seconds ($SecondPassDelayMinutes * 60)
    if ($app) {
        # An app token lasts an hour or more, but take a fresh one for the second pass.
        $tokenResponse = Invoke-RestMethod -Method POST -Uri "https://login.microsoftonline.com/$tenantId/oauth2/v2.0/token" -Body @{ grant_type = 'client_credentials'; client_id = $app.AppId; client_secret = $secret.secretText; scope = 'https://management.azure.com/.default' }
        $appToken = $tokenResponse.access_token
    }
    Invoke-Pass 2

    # --- What Audit and AuditAction recorded ---------------------------------------------------------

    $auditCases = @($cases | Where-Object { $_.Effect -in 'Audit', 'AuditAction' -and "$prefix-$($_.Key)" -in $assignments })
    if ($auditCases.Count -gt 0) {
        Write-Information -InformationAction Continue "Waiting $ActivityLogDelayMinutes minutes for the activity log."
        Start-Sleep -Seconds ($ActivityLogDelayMinutes * 60)
        $since = (Get-Date).ToUniversalTime().AddHours(-3).ToString('o')
        $filter = [uri]::EscapeDataString("eventTimestamp ge '$since' and resourceGroupName eq '$ResourceGroupName'")
        $events = [System.Collections.Generic.List[object]]::new()
        $next = "/subscriptions/$subscriptionId/providers/Microsoft.Insights/eventtypes/management/values?api-version=2015-04-01&`$filter=$filter"
        while ($next) {
            $response = Invoke-Arm -Method GET -Path $next
            Assert-Success $response 'Reading the activity log'
            foreach ($entry in @($response.Content['value'])) { $events.Add($entry) }
            $next = if ($response.Content.Contains('nextLink') -and $response.Content['nextLink']) { ([uri] $response.Content['nextLink']).PathAndQuery } else { $null }
        }
        foreach ($item in $auditCases) {
            # Policy events name the policy assignment in their properties; match on it.
            $assignmentName = "$prefix-$($item.Key)"
            $matched = @($events | Where-Object {
                    $_['category']['value'] -eq 'Policy' -and (ConvertTo-Json -InputObject $_['properties'] -Depth 10 -Compress) -like "*$assignmentName*"
                })
            $operations = @($matched | ForEach-Object { "$($_['operationName']['value']) ($($_['status']['value']))" } | Sort-Object -Unique)
            $outcome = if ($matched.Count -gt 0) { 'Logged' } else { 'NotLogged' }
            $results.Add([pscustomobject]@{ Key = $item.Key; Question = $item.Question; Pass = 3; Outcome = $outcome; Detail = "$($matched.Count) policy events: $($operations -join ', ')" })
        }
    }
}
finally {
    $null = New-Item -ItemType Directory -Force -Path $OutputPath
    $file = Join-Path $OutputPath ("caller-identity-{0:yyyyMMdd-HHmmss}.json" -f (Get-Date))
    [ordered]@{
        measuredAt   = (Get-Date).ToUniversalTime().ToString('o')
        location     = $Location
        token        = [ordered]@{ idtyp = $tokenType; acrsPresent = $hasAcrs; amrCount = $authMethods.Count; claimNames = @($claims.Keys | Sort-Object) }
        claimProbe   = $claimProbe
        effectProbe  = $effectProbe
        missingClaim = $missingClaim
        results      = $results
    } | ConvertTo-Json -Depth 10 | Set-Content -Path $file
    Write-Information -InformationAction Continue "Results: $file"

    if (-not $KeepResources) {
        Write-Information -InformationAction Continue 'Removing the assignments, the resource group and the definitions.'
        foreach ($name in $assignments) {
            $null = Invoke-Arm -Method DELETE -Path "$groupScope/providers/Microsoft.Authorization/policyAssignments/$($name)?api-version=$policyApi"
        }
        # The resource group takes its role assignments with it.
        $null = Invoke-Arm -Method DELETE -Path "/subscriptions/$subscriptionId/resourcegroups/$($ResourceGroupName)?api-version=$groupApi"
        foreach ($name in $deployed) {
            $null = Invoke-Arm -Method DELETE -Path "/subscriptions/$subscriptionId/providers/Microsoft.Authorization/policyDefinitions/$($name)?api-version=$policyApi"
        }
    }
    if ($app) {
        # Always, even with -KeepResources: deleting the app registration deletes its service
        # principal, and then it is removed from the deleted items too.
        Write-Information -InformationAction Continue 'Deleting the temporary service principal.'
        try {
            Invoke-Graph -Method DELETE -Path "/applications/$($app.ObjectId)" | Out-Null
            Invoke-Graph -Method DELETE -Path "/directory/deletedItems/$($app.ObjectId)" | Out-Null
        }
        catch {
            Write-Warning "Couldn't delete the app registration $($app.AppId): $($_.Exception.Message). Delete it in Entra ID."
        }
    }
}

$effectProbe | Format-Table Effect, Accepted, Detail -AutoSize -Wrap
$results | Sort-Object Key, Pass | Format-Table Key, Pass, Outcome, Question -AutoSize -Wrap
