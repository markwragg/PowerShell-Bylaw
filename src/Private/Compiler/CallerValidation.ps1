# Validation of the Caller keyword (ADR-0044): the effects that enforce an identity condition, where
# a claim can be tested, the values of Caller Type, and a note on compliance.

# The effects Azure accepts an identity condition with. It rejects a definition with any other
# when it is created (InvalidRequestContextIdentityExpression), measured on 2026-12-06: modify,
# append, auditIfNotExists, deployIfNotExists and manual, and an effect parameter that allows one.
$script:BylawCallerEffects = @('Deny', 'Audit', 'DenyAction', 'AuditAction', 'Disabled')

function Test-BylawCallerPolicy {
    param(
        [Parameter(Mandatory)] [BylawPolicy] $Policy,
        # The assertions of every Resource block, and those of an existence condition.
        [AllowEmptyCollection()] [object[]] $Assertions = @(),
        [AllowEmptyCollection()] [object[]] $RelatedAssertions = @(),
        [Parameter(Mandatory)] [scriptblock] $Add
    )

    foreach ($assertion in $RelatedAssertions) {
        if ($assertion.Subject -is [BylawCaller]) {
            & $Add 'BYL3171' "$($assertion.Subject) can't be tested in the Require of $(Get-BylawEffectKeyword -Effect $Policy.Effect), which describes the related resource. Azure checks it after the request, so there is no caller to test. Test the caller in the policy's own When or Require (ADR-0044)." $assertion.Location
        }
    }

    # Caller IpAddress has BYL3054, in RuleLimits.ps1, for its effects (ADR-0017).
    $callers = @($Assertions | Where-Object { $_.Subject -is [BylawCaller] -and -not $_.Subject.IsIpAddress })
    if ($callers.Count -eq 0) {
        return
    }
    foreach ($assertion in $callers) {
        Test-BylawCallerTypeValue -Assertion $assertion -Add $Add
    }

    $first = $callers[0]
    Test-BylawCallerEffect -Policy $Policy -Location $first.Location -Add $Add
    & $Add 'BYL3170' "Policy '$($Policy.Name)' tests the caller, which Azure does only when a request is made, so a compliance scan marks it NotApplicable. With Audit or AuditAction, each matching request is recorded in the activity log instead (ADR-0044)." $first.Location ([BylawSeverity]::Information)
}

function Test-BylawCallerEffect {
    # Azure accepts an identity condition only with some effects, and rejects the definition when
    # it is created otherwise, as for IP filtering (BYL3054) (ADR-0044).
    param(
        [Parameter(Mandatory)] [BylawPolicy] $Policy,
        [BylawSourceLocation] $Location,
        [Parameter(Mandatory)] [scriptblock] $Add
    )

    $effect = $Policy.Effect
    if ($null -eq $effect) {
        return
    }
    $allowed = $script:BylawCallerEffects -join ', '
    if ($effect.Value -is [BylawLiteral]) {
        $name = [string] $effect.Value.Value
        if (-not (Get-BylawCanonicalEffect -Effect $name -Supported $script:BylawCallerEffects)) {
            & $Add 'BYL3168' "Policy '$($Policy.Name)' tests the caller with the effect $name, so Azure would reject it when it is created: it accepts requestContext().identity only with $allowed (ADR-0044)." $Location
        }
        return
    }
    if ($effect.Value -isnot [BylawParamRef]) {
        # An Arm expression: can't be checked at compile time.
        return
    }
    $parameter = $Policy.FindParameter($effect.Value.Name)
    if ($null -eq $parameter -or -not $parameter.AllowedValues) {
        return
    }
    $rejected = @($parameter.AllowedValues | Where-Object { -not (Get-BylawCanonicalEffect -Effect ([string] $_) -Supported $script:BylawCallerEffects) })
    if ($rejected.Count -gt 0) {
        & $Add 'BYL3169' "Policy '$($Policy.Name)' tests the caller, but its effect parameter '$($parameter.Name)' allows $($rejected -join ', '), so Azure would reject it when it is created: it accepts requestContext().identity only with $allowed, and an effect parameter that allows only those (ADR-0044)." $parameter.Location
    }
}

function Test-BylawCallerTypeValue {
    # Caller Type is user or app, as Learn documents; another literal is likely a mistake, though
    # Azure may add types (ADR-0044).
    param(
        [Parameter(Mandatory)] [BylawAssertion] $Assertion,
        [Parameter(Mandatory)] [scriptblock] $Add
    )

    if ($Assertion.Subject.Claim -cne 'idtyp' -or $Assertion.DslOperator -notin 'Be', 'BeIn' -or $Assertion.Value -isnot [BylawLiteral]) {
        return
    }
    foreach ($item in @($Assertion.Value.Value)) {
        if ($item -is [string] -and $script:BylawCallerTypes -notcontains $item) {
            & $Add 'BYL3172' "Caller Type is '$($script:BylawCallerTypes -join "' or '")', so '$item' would never match (ADR-0044)." $Assertion.Location ([BylawSeverity]::Warning)
        }
    }
}

function Test-BylawIpRangeAssertion {
    # Caller IpAddress | Must -BeInRange (ADR-0044): each literal range must be one ipRangeContains
    # takes, and a parameter must be a declared String, since ipRangeContains takes one range.
    param(
        [Parameter(Mandatory)] [BylawAssertion] $Assertion,
        [Parameter(Mandatory)] [BylawPolicy] $Policy,
        [Parameter(Mandatory)] [scriptblock] $Add
    )

    $value = $Assertion.Value
    if ($value -is [BylawParamRef]) {
        $parameter = $Policy.FindParameter($value.Name)
        if ($null -eq $parameter) {
            & $Add 'BYL3020' "Parameter '$($value.Name)' is used but not declared. Add: Parameter $($value.Name) -Type String." $value.Location
        }
        elseif ($parameter.Type -ne 'String') {
            & $Add 'BYL3174' "-BeInRange takes one range from a parameter, so Parameter '$($parameter.Name)' must be a String (it is $($parameter.Type)). ipRangeContains takes one range, and a list of ranges of both IP families would fail evaluation, which denies. Use a parameter for each range, or list the ranges themselves (ADR-0044)." $value.Location
        }
        return
    }
    if ($value -isnot [BylawLiteral]) {
        & $Add 'BYL3173' "-BeInRange takes ranges, such as '203.0.113.0/24', or a String parameter (ADR-0044)." $Assertion.Location
        return
    }
    foreach ($item in @($value.Value)) {
        $problem = Get-BylawIpRangeProblem -Range $item
        if ($problem) {
            & $Add 'BYL3173' "-BeInRange range '$item' $problem An address, a CIDR range such as '203.0.113.0/24' or '2001:db8::/32', or start-end of one family, such as '192.168.0.1-192.168.0.9' (ADR-0044)." $Assertion.Location
        }
    }
}

function Get-BylawIpRangeProblem {
    # What is wrong with a range for ipRangeContains, or $null: an IPv4 or IPv6 address, a CIDR
    # range, or start-end of one family.
    param([AllowNull()] [object] $Range)

    if ($Range -isnot [string] -or $Range -eq '') {
        return 'is not a range.'
    }
    if ($Range.Contains('-')) {
        $parts = $Range.Split('-')
        $families = @($parts | ForEach-Object { Get-BylawIpFamily -Address $_ })
        if ($parts.Count -ne 2 -or $families -contains $null) {
            return 'is not a start and end address.'
        }
        if ($families[0] -ne $families[1]) {
            return 'starts and ends in different IP families.'
        }
        return $null
    }
    if ($Range.Contains('/')) {
        $address, $prefix = $Range.Split('/', 2)
        $family = Get-BylawIpFamily -Address $address
        $length = 0
        $maximum = if ($family -eq 'IPv6') { 128 } else { 32 }
        if ($null -eq $family -or -not [int]::TryParse($prefix, [ref] $length) -or $prefix -notmatch '^\d+$' -or $length -gt $maximum) {
            return 'is not a CIDR range.'
        }
        return $null
    }
    if ($null -eq (Get-BylawIpFamily -Address $Range)) {
        return 'is not an IP address or range.'
    }
    $null
}

function Get-BylawIpFamily {
    # 'IPv4' or 'IPv6' for an address, or $null. IPv4 needs all four parts: .NET reads '10' as an
    # address, and ipRangeContains wouldn't.
    param([string] $Address)

    $parsed = $null
    if ($Address -match '^\d{1,3}(\.\d{1,3}){3}$' -and [System.Net.IPAddress]::TryParse($Address, [ref] $parsed)) {
        return 'IPv4'
    }
    if ($Address.Contains(':') -and [System.Net.IPAddress]::TryParse($Address, [ref] $parsed)) {
        return 'IPv6'
    }
    $null
}
