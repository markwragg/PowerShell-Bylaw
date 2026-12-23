# The evaluator's values and operators (ADR-0038).
#
# Every answer is one of three states: True, False or Unknown. Unknown means the evaluator can't
# say what Azure would, such as for values of types Azure would compare with an error, and it
# never turns into a guess: allOf, anyOf and not combine the states so that Unknown decides the
# result only when it could change it.
#
# A field's value is read as one of:
#   @{ Kind = 'Value'; Present = $true|$false; Value }       one value, or a missing field
#   @{ Kind = 'Elements'; Present; Items = @(<Value reads>) } a [*] field outside a count
#   @{ Kind = 'Unknown'; Reason }                             what the evaluator can't read

$script:BylawEvaluatorTrue = 'True'
$script:BylawEvaluatorFalse = 'False'
$script:BylawEvaluatorUnknown = 'Unknown'

# The operators, each with its positive form and whether it negates it. A negated operator is
# the exact complement of its positive, on a present value and on a missing field alike, measured
# in a sandbox (ADR-0004). greaterOrEquals and lessOrEquals are "not less" and "not greater".
$script:BylawEvaluatorOperators = @{
    equals                = @{ Positive = 'equals'; Negated = $false }
    notequals             = @{ Positive = 'equals'; Negated = $true }
    in                    = @{ Positive = 'in'; Negated = $false }
    notin                 = @{ Positive = 'in'; Negated = $true }
    like                  = @{ Positive = 'like'; Negated = $false }
    notlike               = @{ Positive = 'like'; Negated = $true }
    match                 = @{ Positive = 'match'; Negated = $false }
    notmatch              = @{ Positive = 'match'; Negated = $true }
    matchinsensitively    = @{ Positive = 'matchInsensitively'; Negated = $false }
    notmatchinsensitively = @{ Positive = 'matchInsensitively'; Negated = $true }
    contains              = @{ Positive = 'contains'; Negated = $false }
    notcontains           = @{ Positive = 'contains'; Negated = $true }
    containskey           = @{ Positive = 'containsKey'; Negated = $false }
    notcontainskey        = @{ Positive = 'containsKey'; Negated = $true }
    less                  = @{ Positive = 'less'; Negated = $false }
    greaterorequals       = @{ Positive = 'less'; Negated = $true }
    greater               = @{ Positive = 'greater'; Negated = $false }
    lessorequals          = @{ Positive = 'greater'; Negated = $true }
    exists                = @{ Positive = 'exists'; Negated = $false }
}

function ConvertTo-BylawEvaluatorValue {
    # A value the evaluator can read: objects become dictionaries whose keys ignore case, as
    # Azure's property names do; lists become arrays; numbers become decimals, or doubles when
    # too large; dates become ISO 8601 strings, as they are in the JSON Azure returns. Accepts
    # hashtables, PSCustomObjects from ConvertFrom-Json, and other objects, such as Get-AzResource's,
    # by their public properties.
    param([AllowNull()] [object] $InputObject, [int] $Depth = 0)

    if ($null -eq $InputObject) {
        return $null
    }
    if ($InputObject -is [System.Management.Automation.PSObject] -and $InputObject.psobject.BaseObject -isnot [System.Management.Automation.PSCustomObject]) {
        $InputObject = $InputObject.psobject.BaseObject
    }
    if ($InputObject -is [string] -or $InputObject -is [char]) {
        return [string] $InputObject
    }
    if ($InputObject -is [bool]) {
        return $InputObject
    }
    if ($InputObject -is [datetime]) {
        return $InputObject.ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ss.FFFFFFFZ', [cultureinfo]::InvariantCulture)
    }
    if ($InputObject -is [datetimeoffset]) {
        return $InputObject.UtcDateTime.ToString('yyyy-MM-ddTHH:mm:ss.FFFFFFFZ', [cultureinfo]::InvariantCulture)
    }
    if ($InputObject -is [byte] -or $InputObject -is [int16] -or $InputObject -is [int] -or $InputObject -is [long] -or $InputObject -is [decimal] -or
        $InputObject -is [uint16] -or $InputObject -is [uint32] -or $InputObject -is [uint64] -or $InputObject -is [sbyte]) {
        return [decimal] $InputObject
    }
    if ($InputObject -is [double] -or $InputObject -is [single]) {
        $double = [double] $InputObject
        if ([double]::IsNaN($double) -or [double]::IsInfinity($double) -or [Math]::Abs($double) -gt 7.9e28) {
            return $double
        }
        return [decimal] $double
    }
    if ($InputObject -is [System.Collections.IDictionary]) {
        $result = [System.Collections.Generic.Dictionary[string, object]]::new([System.StringComparer]::OrdinalIgnoreCase)
        foreach ($key in $InputObject.PSBase.Keys) {
            $result[[string] $key] = ConvertTo-BylawEvaluatorValue -InputObject $InputObject[$key] -Depth ($Depth + 1)
        }
        return $result
    }
    if ($InputObject -is [System.Management.Automation.PSCustomObject] -or ($InputObject -is [System.Management.Automation.PSObject])) {
        $result = [System.Collections.Generic.Dictionary[string, object]]::new([System.StringComparer]::OrdinalIgnoreCase)
        foreach ($property in $InputObject.PSObject.Properties) {
            $result[$property.Name] = ConvertTo-BylawEvaluatorValue -InputObject $property.Value -Depth ($Depth + 1)
        }
        return $result
    }
    if ($InputObject -is [System.Collections.IEnumerable]) {
        $items = [System.Collections.Generic.List[object]]::new()
        foreach ($item in $InputObject) {
            $items.Add((ConvertTo-BylawEvaluatorValue -InputObject $item -Depth ($Depth + 1)))
        }
        return , $items.ToArray()
    }
    # A value of a simple type, such as an enum or a GUID, as its text.
    $type = $InputObject.GetType()
    if ($type.IsPrimitive -or $type.IsEnum -or $InputObject -is [guid] -or $InputObject -is [timespan] -or $InputObject -is [uri] -or
        $InputObject -is [version] -or $InputObject -is [type] -or $Depth -ge 64) {
        return [string] $InputObject
    }
    # Any other object, such as the PSResource Get-AzResource returns, or its Sku and Identity: its
    # public properties, as an object. 64 levels deep at most, in case its properties lead back to it.
    $result = [System.Collections.Generic.Dictionary[string, object]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($property in $type.GetProperties([System.Reflection.BindingFlags]::Public -bor [System.Reflection.BindingFlags]::Instance)) {
        if ($property.GetIndexParameters().Count) {
            continue
        }
        try {
            $value = $property.GetValue($InputObject)
        }
        catch {
            continue
        }
        $result[$property.Name] = ConvertTo-BylawEvaluatorValue -InputObject $value -Depth ($Depth + 1)
    }
    $result
}

function Get-BylawEvaluatorKind {
    # The JSON kind of an evaluator value: String, Number, Boolean, Array, Object or Null.
    [OutputType([string])]
    param([AllowNull()] [object] $Value)

    if ($null -eq $Value) { return 'Null' }
    if ($Value -is [string]) { return 'String' }
    if ($Value -is [bool]) { return 'Boolean' }
    if ($Value -is [decimal] -or $Value -is [double]) { return 'Number' }
    if ($Value -is [System.Collections.IDictionary]) { return 'Object' }
    if ($Value -is [array]) { return 'Array' }
    'String'
}

function Format-BylawEvaluatorValue {
    # A value as the trace shows it: JSON, short.
    [OutputType([string])]
    param([AllowNull()] [object] $Value)

    $kind = Get-BylawEvaluatorKind -Value $Value
    $text = switch ($kind) {
        'Null' { 'null' }
        'String' { "'" + $Value.Replace("'", "''") + "'" }
        'Boolean' { if ($Value) { 'true' } else { 'false' } }
        # A double is a number too large for a decimal, such as 1e30.
        'Number' { $Value.ToString([cultureinfo]::InvariantCulture) }
        default { ConvertTo-Json -InputObject $Value -Depth 10 -Compress }
    }
    if ($text.Length -gt 120) {
        $text = $text.Substring(0, 117) + '...'
    }
    $text
}

function Get-BylawEvaluatorNot {
    param([Parameter(Mandatory)] [string] $State)
    switch ($State) {
        'True' { 'False' }
        'False' { 'True' }
        default { 'Unknown' }
    }
}

function Join-BylawEvaluatorState {
    # allOf (-All) or anyOf over states: allOf is False when any is False, anyOf True when any is
    # True; otherwise Unknown when any is Unknown. An empty allOf is True, an empty anyOf False.
    [OutputType([string])]
    param([AllowEmptyCollection()] [string[]] $States, [switch] $All)

    $decisive = if ($All) { 'False' } else { 'True' }
    $default = if ($All) { 'True' } else { 'False' }
    $unknown = $false
    foreach ($state in $States) {
        if ($state -eq $decisive) {
            return $decisive
        }
        if ($state -eq 'Unknown') {
            $unknown = $true
        }
    }
    if ($unknown) { 'Unknown' } else { $default }
}

function Test-BylawEvaluatorEqual {
    # Whether two present values are equal, as Azure's equals compares them: strings ignoring case,
    # numbers by value, and a boolean with the string 'true' or 'false', which built-in policies
    # often compare it with. Values of other kinds, or arrays and objects, are Unknown, since Azure
    # either reports an error or compares them in ways not yet measured.
    [OutputType([string])]
    param([AllowNull()] [object] $Left, [AllowNull()] [object] $Right)

    $leftKind = Get-BylawEvaluatorKind -Value $Left
    $rightKind = Get-BylawEvaluatorKind -Value $Right
    if ($leftKind -eq 'String' -and $rightKind -eq 'String') {
        return $(if ([string]::Equals($Left, $Right, [System.StringComparison]::OrdinalIgnoreCase)) { 'True' } else { 'False' })
    }
    if ($leftKind -eq 'Number' -and $rightKind -eq 'Number') {
        return $(if ([double] $Left -eq [double] $Right) { 'True' } else { 'False' })
    }
    if ($leftKind -eq 'Boolean' -and $rightKind -eq 'Boolean') {
        return $(if ($Left -eq $Right) { 'True' } else { 'False' })
    }
    $boolean, $text = if ($leftKind -eq 'Boolean' -and $rightKind -eq 'String') { $Left, $Right } elseif ($leftKind -eq 'String' -and $rightKind -eq 'Boolean') { $Right, $Left } else { $null, $null }
    if ($null -ne $boolean -and $text -in 'true', 'false') {
        return $(if ($boolean -eq ($text -eq 'true')) { 'True' } else { 'False' })
    }
    'Unknown'
}

function ConvertTo-BylawEvaluatorPattern {
    # A .NET regular expression for like (* any characters) or match (# a digit, ? a letter, . any
    # character, anything else itself), matching the whole value.
    [OutputType([string])]
    param([Parameter(Mandatory)] [AllowEmptyString()] [string] $Pattern, [Parameter(Mandatory)] [ValidateSet('like', 'match')] [string] $Kind)

    $builder = [System.Text.StringBuilder]::new('^')
    foreach ($character in $Pattern.ToCharArray()) {
        $text = [string] $character
        $null = $builder.Append($(
                if ($Kind -eq 'like' -and $text -eq '*') { '.*' }
                elseif ($Kind -eq 'match' -and $text -eq '#') { '[0-9]' }
                elseif ($Kind -eq 'match' -and $text -eq '?') { '[a-zA-Z]' }
                elseif ($Kind -eq 'match' -and $text -eq '.') { '.' }
                else { [regex]::Escape($text) }
            ))
    }
    $null = $builder.Append('$')
    $builder.ToString()
}

function Test-BylawEvaluatorOperator {
    # The result of a positive operator on one read: a value or a missing field. Operand is the
    # condition's value, already evaluated. Returns @{ State; Reason }, Reason saying why when
    # Unknown.
    param(
        [Parameter(Mandatory)] [string] $Operator,
        [Parameter(Mandatory)] [hashtable] $Read,
        [AllowNull()] [object] $Operand
    )

    $result = { param($State, $Reason) @{ State = $State; Reason = $Reason } }
    if ($Operator -eq 'exists') {
        $expected = if ($Operand -is [bool]) { $Operand } elseif ($Operand -is [string] -and $Operand -in 'true', 'false') { $Operand -eq 'true' } else { $null }
        if ($null -eq $expected) {
            return (& $result 'Unknown' "exists needs true or false, not $(Format-BylawEvaluatorValue $Operand).")
        }
        return (& $result $(if ($Read.Present -eq $expected) { 'True' } else { 'False' }) $null)
    }
    # Every positive operator is false on a missing field (ADR-0004).
    if (-not $Read.Present) {
        return (& $result 'False' $null)
    }
    $value = $Read.Value
    $valueKind = Get-BylawEvaluatorKind -Value $value
    $operandKind = Get-BylawEvaluatorKind -Value $Operand
    switch ($Operator) {
        'equals' {
            $state = Test-BylawEvaluatorEqual -Left $value -Right $Operand
            return (& $result $state $(if ($state -eq 'Unknown') { "equals can't compare a $valueKind with a $operandKind." }))
        }
        'in' {
            if ($operandKind -ne 'Array') {
                return (& $result 'Unknown' "in needs a list, not a $operandKind.")
            }
            $states = @(foreach ($item in $Operand) { Test-BylawEvaluatorEqual -Left $value -Right $item })
            $state = Join-BylawEvaluatorState -States $states
            return (& $result $state $(if ($state -eq 'Unknown') { "in can't compare a $valueKind with every value in the list." }))
        }
        { $_ -in 'like', 'match', 'matchInsensitively' } {
            if ($valueKind -ne 'String' -or $operandKind -ne 'String') {
                return (& $result 'Unknown' "$Operator compares text, not a $valueKind with a $operandKind.")
            }
            $kind = if ($Operator -eq 'like') { 'like' } else { 'match' }
            $options = if ($Operator -eq 'match') { [System.Text.RegularExpressions.RegexOptions]::None } else { [System.Text.RegularExpressions.RegexOptions]::IgnoreCase }
            $isMatch = [regex]::IsMatch($value, (ConvertTo-BylawEvaluatorPattern -Pattern $Operand -Kind $kind), $options -bor [System.Text.RegularExpressions.RegexOptions]::CultureInvariant)
            return (& $result $(if ($isMatch) { 'True' } else { 'False' }) $null)
        }
        'contains' {
            if ($valueKind -eq 'String' -and $operandKind -eq 'String') {
                return (& $result $(if ($value.IndexOf($Operand, [System.StringComparison]::OrdinalIgnoreCase) -ge 0) { 'True' } else { 'False' }) $null)
            }
            if ($valueKind -eq 'Array') {
                $states = @(foreach ($item in $value) { Test-BylawEvaluatorEqual -Left $item -Right $Operand })
                $state = Join-BylawEvaluatorState -States $states
                return (& $result $state $(if ($state -eq 'Unknown') { "contains can't compare every item of the list with a $operandKind." }))
            }
            return (& $result 'Unknown' "contains looks in text or a list, not a $valueKind for a $operandKind.")
        }
        'containsKey' {
            # Azure answers false for text, which has no names (measured 2026-11-26, build/verify-missing-field).
            if ($valueKind -eq 'String' -and $operandKind -eq 'String') {
                return (& $result 'False' $null)
            }
            if ($valueKind -ne 'Object' -or $operandKind -ne 'String') {
                return (& $result 'Unknown' "containsKey looks for a name in an object, not a $operandKind in a $valueKind.")
            }
            return (& $result $(if ($value.ContainsKey($Operand)) { 'True' } else { 'False' }) $null)
        }
        { $_ -in 'less', 'greater' } {
            $order = $null
            if ($valueKind -eq 'Number' -and $operandKind -eq 'Number') {
                $order = ([double] $value).CompareTo([double] $Operand)
            }
            elseif ($valueKind -eq 'String' -and $operandKind -eq 'String') {
                $order = [string]::Compare($value, $Operand, [System.StringComparison]::OrdinalIgnoreCase)
            }
            if ($null -eq $order) {
                return (& $result 'Unknown' "$Operator can't order a $valueKind and a $operandKind, which Azure reports as an error.")
            }
            $holds = if ($Operator -eq 'less') { $order -lt 0 } else { $order -gt 0 }
            return (& $result $(if ($holds) { 'True' } else { 'False' }) $null)
        }
    }
    & $result 'Unknown' "The operator $Operator isn't one the evaluator knows."
}

function Test-BylawEvaluatorCondition {
    # The result of an operator, positive or negated, on a field's read: one value, a missing
    # field, or the elements of a [*] field outside a count. Returns @{ State; Reason }.
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter', 'Operand', Justification = 'Used in the script block that tests each read.')]
    param(
        [Parameter(Mandatory)] [string] $Operator,
        [Parameter(Mandatory)] [hashtable] $Read,
        [AllowNull()] [object] $Operand
    )

    $definition = $script:BylawEvaluatorOperators[$Operator.ToLowerInvariant()]
    if ($null -eq $definition) {
        return @{ State = 'Unknown'; Reason = "The operator $Operator isn't one the evaluator knows." }
    }
    if ($Read.Kind -eq 'Unknown') {
        return @{ State = 'Unknown'; Reason = $Read.Reason }
    }
    $one = {
        param($ItemRead)
        $positive = Test-BylawEvaluatorOperator -Operator $definition.Positive -Read $ItemRead -Operand $Operand
        if ($definition.Negated) {
            $positive.State = Get-BylawEvaluatorNot -State $positive.State
        }
        $positive
    }
    if ($Read.Kind -eq 'Value') {
        return (& $one $Read)
    }
    # A [*] field outside a count: true when every element passes, and for an empty array; on a
    # missing array, as the operator is on a missing field (ADR-0041).
    if (-not $Read.Present) {
        return (& $one @{ Kind = 'Value'; Present = $false; Value = $null })
    }
    $reasons = [System.Collections.Generic.List[string]]::new()
    $states = @(foreach ($item in $Read.Items) {
            $itemResult = & $one $item
            if ($itemResult.Reason) { $reasons.Add($itemResult.Reason) }
            $itemResult.State
        })
    $state = Join-BylawEvaluatorState -States $states -All
    @{ State = $state; Reason = $(if ($state -eq 'Unknown' -and $reasons.Count) { $reasons[0] }) }
}
