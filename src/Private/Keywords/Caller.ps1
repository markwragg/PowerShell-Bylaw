# The claims of the caller that Bylaw names (ADR-0044): DSL name -> the claim Azure reads, and
# whether it is a comma-separated list.
$script:BylawCallerClaims = [ordered]@{
    Type            = @{ Claim = 'idtyp'; IsList = $false }
    AppId           = @{ Claim = 'appid'; IsList = $false }
    ObjectId        = @{ Claim = 'http://schemas.microsoft.com/identity/claims/objectidentifier'; IsList = $false }
    Issuer          = @{ Claim = 'iss'; IsList = $false }
    AuthContext     = @{ Claim = 'acrs'; IsList = $true }
    AuthMethods     = @{ Claim = 'http://schemas.microsoft.com/claims/authnmethodsreferences'; IsList = $true }
    ManagedIdentity = @{ Claim = 'xms_mirid'; IsList = $false }
}

# The claim names Azure accepted in requestContext().identity, measured on 2026-12-06 by
# build/verify-caller-identity. Case-sensitive: Azure rejects a definition that reads any other
# name, or one of these in another casing, when it is created (ADR-0044).
$script:BylawCallerAcceptedClaims = @(
    'acrs'
    'appid'
    'idtyp'
    'iss'
    'xms_act_fct'
    'xms_idrel'
    'xms_mirid'
    'xms_sub_fct'
    'http://schemas.microsoft.com/identity/claims/objectidentifier'
    'http://schemas.microsoft.com/claims/authnmethodsreferences'
)

# The names Caller takes: the claims, and IpAddress, requestContext().clientIpAddress (ADR-0044).
$script:BylawCallerNames = @($script:BylawCallerClaims.Keys) + 'IpAddress'

# The values of Caller Type that Azure documents (ADR-0044).
$script:BylawCallerTypes = @('user', 'app')

function Caller {
    <#
    .SYNOPSIS
        A claim of the identity making the request, tested at request time (ADR-0044). Pipe it to
        Must in Require or When.

    .DESCRIPTION
        Caller emits [tryGet(requestContext().identity, '<claim>')], and Bylaw guards each test with
        [contains(requestContext().identity, '<claim>')], so a request without the claim does what
        the source says: in Require it is a violation, unless the Must has -IfPresent, and in When
        the policy doesn't apply to it. Must -Exist tests whether the claim is there.

        Azure accepts an identity condition only with Deny, Audit, DenyAction, AuditAction and
        Disabled, and tests it only when a request is made. A compliance scan marks the policy
        NotApplicable.

        Caller IpAddress is the IP address the request came from, in preview, tested with
        Must -BeInRange. Azure allows it only with Deny, DenyAction and AuditAction.

    .EXAMPLE
        Caller AppId | Must -BeIn (Param AllowedClientAppIds)

    .EXAMPLE
        Caller AuthContext | Must -ContainText 'p1'

    .EXAMPLE
        When { Caller Type | Must -Be 'user' }

    .EXAMPLE
        Caller IpAddress | Must -BeInRange '203.0.113.0/24', '2001:db8::/32'
    #>
    [CmdletBinding(DefaultParameterSetName = 'Name')]
    param(
        # The claim: Type, AppId, ObjectId, Issuer, AuthContext, AuthMethods or ManagedIdentity, or
        # IpAddress for the address the request came from.
        [Parameter(Mandatory, Position = 0, ParameterSetName = 'Name')]
        [string] $Name,

        # Any other claim, by the exact name Azure reads, such as xms_idrel.
        [Parameter(Mandatory, ParameterSetName = 'Claim')]
        [string] $Claim
    )

    $location = [BylawSourceLocation]::FromInvocation($MyInvocation, 'Caller')
    $frame = Test-BylawParent -Keyword 'Caller' -Allowed 'When', 'Require', 'AnyOf', 'AllOf' -Location $location
    if ($null -eq $frame) {
        return
    }
    if (-not (Test-BylawConditionContext -Keyword 'Caller' -Allowed 'When', 'Require' -Location $location)) {
        return
    }

    if ($PSCmdlet.ParameterSetName -eq 'Name') {
        $known = $script:BylawCallerNames | Where-Object { $_ -eq $Name } | Select-Object -First 1
        if (-not $known) {
            Add-BylawDiagnostic -Severity Error -Code 'BYL1073' -Location $location -Message (
                "Caller has no claim named '$Name'. Use one of $($script:BylawCallerNames -join ', '), or Caller -Claim '<name>' for another claim Azure reads."
            )
            return
        }
        if ($known -eq 'IpAddress') {
            $value = [BylawCaller]::new($known, '', $false)
            $value.IsIpAddress = $true
        }
        else {
            $entry = $script:BylawCallerClaims[$known]
            $value = [BylawCaller]::new($known, $entry.Claim, $entry.IsList)
        }
    }
    else {
        if ($script:BylawCallerAcceptedClaims -cnotcontains $Claim) {
            Add-BylawDiagnostic -Severity Warning -Code 'BYL1074' -Location $location -Message (
                "Azure didn't accept the claim '$Claim' when last measured, so it would reject the definition when it is created. It accepts only these names, in this casing: $($script:BylawCallerAcceptedClaims -join ', ')."
            )
        }
        $value = [BylawCaller]::new('', $Claim, $false)
    }
    $value.Location = $location
    # Must takes it from here; anything else that is given it leaves it to be reported.
    $frame.PendingFields.Add($value)
    $value
}
