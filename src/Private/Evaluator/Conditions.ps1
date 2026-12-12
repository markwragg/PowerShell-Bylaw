# The evaluator's conditions (ADR-0038): allOf, anyOf and not; field and value conditions; and
# count, over a field's [*] array or a value's list, with where, current() and count ranges.
#
# Each condition evaluates to True, False or Unknown (Operators.ps1), and adds an entry to the
# context's trace: where it is in the rule, what it checks, the value it read, its state, and why
# it is Unknown when it is.

# Whether the evaluator is in quick mode, for New-BylawTest's searches (New-BylawEvaluatorContext).
$script:BylawEvaluatorQuick = $false

function New-BylawEvaluatorContext {
    # What a policy rule is evaluated against. Resource is the resource's JSON, as Azure returns it,
    # a hashtable or PSCustomObject. AliasPaths is Read-BylawAliasPathData's dictionary of type to
    # alias to path. Parameters are the values each parameter has, already defaulted.
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Creates an in-memory object only.')]
    param(
        [AllowNull()] [object] $Resource,
        [AllowNull()] [System.Collections.IDictionary] $Parameters,
        [AllowNull()] [System.Collections.IDictionary] $AliasPaths,
        [AllowNull()] [object] $ResourceGroup,
        [AllowNull()] [object] $Subscription,
        # The request, for requestContext(): identity, clientIpAddress and apiVersion (ADR-0044).
        [AllowNull()] [object] $RequestContext
    )

    $resourceValue = ConvertTo-BylawEvaluatorValue -InputObject $Resource
    $resourceType = $null
    if ($resourceValue -is [System.Collections.IDictionary] -and $resourceValue.ContainsKey('type') -and $resourceValue['type'] -is [string]) {
        $resourceType = $resourceValue['type']
    }
    $parameterValues = [System.Collections.Generic.Dictionary[string, object]]::new([System.StringComparer]::OrdinalIgnoreCase)
    if ($Parameters) {
        foreach ($key in $Parameters.PSBase.Keys) {
            $parameterValues[[string] $key] = ConvertTo-BylawEvaluatorValue -InputObject $Parameters[$key]
        }
    }
    @{
        Resource       = $resourceValue
        ResourceType   = $resourceType
        AliasPaths     = $AliasPaths
        KnownAliases   = $null
        Parameters     = $parameterValues
        resourceGroup  = ConvertTo-BylawEvaluatorValue -InputObject $ResourceGroup
        subscription   = ConvertTo-BylawEvaluatorValue -InputObject $Subscription
        requestContext = ConvertTo-BylawEvaluatorValue -InputObject $RequestContext
        # The counts being evaluated, innermost last: @{ Kind = 'Field'; Alias; Tokens; Value } or
        # @{ Kind = 'Value'; Name; Value }.
        Scopes         = [System.Collections.Generic.List[hashtable]]::new()
        Trace          = [System.Collections.Generic.List[hashtable]]::new()
        # Quick, for New-BylawTest's searches, which read only each result: an allOf or anyOf stops
        # at the first condition that decides it, as Join-BylawEvaluatorState does, and only Unknown
        # conditions are traced, for the reason an Inconclusive result gives. The result is the same.
        Quick          = [bool] $script:BylawEvaluatorQuick
    }
}

function Split-BylawEvaluatorPath {
    # A path in a resource's JSON, such as properties.securityRules[*].properties.access or
    # tags['cost center'], as tokens: @{ Kind = 'Name'; Name } | @{ Kind = 'Index'; Index } |
    # @{ Kind = 'All' } for [*].
    param([Parameter(Mandatory)] [string] $Path)

    $tokens = [System.Collections.Generic.List[hashtable]]::new()
    $buffer = [System.Text.StringBuilder]::new()
    $flush = {
        if ($buffer.Length) {
            $tokens.Add(@{ Kind = 'Name'; Name = $buffer.ToString() })
            $null = $buffer.Clear()
        }
    }
    $position = 0
    while ($position -lt $Path.Length) {
        $character = $Path[$position]
        if ($character -eq '.') {
            . $flush
            $position++
        }
        elseif ($character -eq '[') {
            . $flush
            if ($Path.Substring($position).StartsWith('[*]')) {
                $tokens.Add(@{ Kind = 'All' })
                $position += 3
            }
            elseif ($position + 1 -lt $Path.Length -and $Path[$position + 1] -eq "'") {
                $key = [System.Text.StringBuilder]::new()
                $position += 2
                while ($position -lt $Path.Length) {
                    if ($Path[$position] -eq "'") {
                        if ($position + 1 -lt $Path.Length -and $Path[$position + 1] -eq "'") {
                            $null = $key.Append("'")
                            $position += 2
                            continue
                        }
                        break
                    }
                    $null = $key.Append($Path[$position])
                    $position++
                }
                # Past the closing quote and bracket.
                $position += 2
                $tokens.Add(@{ Kind = 'Name'; Name = $key.ToString() })
            }
            else {
                $close = $Path.IndexOf(']', $position)
                if ($close -lt 0) { $close = $Path.Length }
                $inner = $Path.Substring($position + 1, $close - $position - 1)
                $index = 0
                if ([int]::TryParse($inner, [System.Globalization.NumberStyles]::None, [cultureinfo]::InvariantCulture, [ref] $index)) {
                    $tokens.Add(@{ Kind = 'Index'; Index = $index })
                }
                else {
                    $tokens.Add(@{ Kind = 'Name'; Name = $inner })
                }
                $position = $close + 1
            }
        }
        else {
            $null = $buffer.Append($character)
            $position++
        }
    }
    . $flush
    , $tokens.ToArray()
}

function Read-BylawEvaluatorPath {
    # Reads tokens, from Start, in a value: a Value read, or an Elements read for a path with [*],
    # whose items are each element's Value read. A null is a missing field, as Azure treats it.
    param([AllowNull()] [object] $Value, [Parameter(Mandatory)] [AllowEmptyCollection()] [hashtable[]] $Tokens, [int] $Start = 0)

    $current = $Value
    for ($index = $Start; $index -lt $Tokens.Count; $index++) {
        $token = $Tokens[$index]
        if ($token.Kind -eq 'All') {
            if ($null -eq $current) {
                return @{ Kind = 'Elements'; Present = $false; Items = @() }
            }
            if ($current -isnot [array]) {
                return @{ Kind = 'Unknown'; Reason = "[*] reads a list, and this is a $(Get-BylawEvaluatorKind $current)." }
            }
            $items = [System.Collections.Generic.List[hashtable]]::new()
            foreach ($element in $current) {
                $read = Read-BylawEvaluatorPath -Value $element -Tokens $Tokens -Start ($index + 1)
                if ($read.Kind -eq 'Unknown') {
                    return $read
                }
                if ($read.Kind -eq 'Elements') {
                    if (-not $read.Present) {
                        return @{ Kind = 'Unknown'; Reason = "An element has no list where the path's second [*] reads one, and how Azure counts that isn't measured." }
                    }
                    $items.AddRange([hashtable[]] $read.Items)
                }
                else {
                    $items.Add($read)
                }
            }
            return @{ Kind = 'Elements'; Present = $true; Items = $items.ToArray() }
        }
        if ($null -eq $current) {
            break
        }
        if ($token.Kind -eq 'Name') {
            $next = $null
            if ($current -is [System.Collections.Generic.Dictionary[string, object]]) {
                $null = $current.TryGetValue($token.Name, [ref] $next)
            }
            elseif ($current -is [System.Collections.IDictionary]) {
                $next = $current[$token.Name]
            }
            $current = $next
        }
        else {
            $current = if ($current -is [array] -and $token.Index -lt $current.Count) { $current[$token.Index] } else { $null }
        }
    }
    if ($null -eq $current) {
        # A missing array read with [*] further on is a missing array, not a missing value.
        for ($rest = $index + 1; $rest -lt $Tokens.Count; $rest++) {
            if ($Tokens[$rest].Kind -eq 'All') {
                return @{ Kind = 'Elements'; Present = $false; Items = @() }
            }
        }
        return @{ Kind = 'Value'; Present = $false; Value = $null }
    }
    @{ Kind = 'Value'; Present = $true; Value = $current }
}

function Resolve-BylawEvaluatorFieldPath {
    # Where a field is in the resource: @{ Tokens } for a path, or @{ Read } for a read made here,
    # for name, an alias of another type (missing), or what the evaluator can't read (Unknown).
    param([Parameter(Mandatory)] [string] $Field, [Parameter(Mandatory)] [hashtable] $Context)

    $lower = $Field.ToLowerInvariant()
    $resource = $Context.Resource
    switch ($lower) {
        'name' {
            $read = Read-BylawEvaluatorPath -Value $resource -Tokens @(@{ Kind = 'Name'; Name = 'name' })
            if ($read.Present -and $read.Value -is [string]) {
                $read.Value = @($read.Value.Split('/'))[-1]
            }
            return @{ Read = $read }
        }
        'fullname' {
            $id = Read-BylawEvaluatorPath -Value $resource -Tokens @(@{ Kind = 'Name'; Name = 'id' })
            if ($id.Present -and $id.Value -is [string] -and $id.Value -match '.*/providers/[^/]+/(.+)$') {
                # Every other segment after the namespace: the names of the resource and its parents.
                $segments = $Matches[1].Split('/')
                $names = for ($segment = 1; $segment -lt $segments.Count; $segment += 2) { $segments[$segment] }
                return @{ Read = @{ Kind = 'Value'; Present = $true; Value = ($names -join '/') } }
            }
            return @{ Tokens = @(@{ Kind = 'Name'; Name = 'name' }) }
        }
        { $_ -in 'type', 'location', 'kind', 'id', 'tags' } {
            return @{ Tokens = @(@{ Kind = 'Name'; Name = $lower }) }
        }
    }
    if ($lower.StartsWith('tags[') -and $lower.EndsWith(']')) {
        $key = $Field.Substring(5, $Field.Length - 6)
        if ($key.Length -ge 2 -and $key.StartsWith("'") -and $key.EndsWith("'")) {
            $key = $key.Substring(1, $key.Length - 2).Replace("''", "'")
        }
        return @{ Tokens = @(@{ Kind = 'Name'; Name = 'tags' }, @{ Kind = 'Name'; Name = $key }) }
    }
    if ($lower.StartsWith('tags.')) {
        return @{ Tokens = @(@{ Kind = 'Name'; Name = 'tags' }, @{ Kind = 'Name'; Name = $Field.Substring(5) }) }
    }
    if ($lower -eq 'identity' -or $lower.StartsWith('identity.') -or $lower -eq 'extendedlocation' -or $lower.StartsWith('extendedlocation.')) {
        return @{ Tokens = (Split-BylawEvaluatorPath -Path $Field) }
    }

    # An alias, by the resource's type: an alias that doesn't name its type, such as
    # Microsoft.Compute/imagePublisher, has a different path in each type it applies to.
    if (-not $Context.ResourceType) {
        return @{ Read = @{ Kind = 'Unknown'; Reason = "The resource has no type, so the evaluator can't tell where the alias $Field is." } }
    }
    $paths = $Context.AliasPaths
    if ($paths -and $paths.ContainsKey($Context.ResourceType) -and $paths[$Context.ResourceType].ContainsKey($Field)) {
        return @{ Tokens = (Split-BylawEvaluatorPath -Path $paths[$Context.ResourceType][$Field]) }
    }
    if ($null -eq $Context.KnownAliases) {
        $known = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
        if ($paths) {
            foreach ($typePaths in $paths.PSBase.Values) {
                $known.UnionWith([string[]] @($typePaths.PSBase.Keys))
            }
        }
        $Context.KnownAliases = $known
    }
    if ($Context.KnownAliases.Contains($Field)) {
        # An alias of other types: Azure reads it as a missing field on this one.
        return @{ Read = @{ Kind = 'Value'; Present = $false; Value = $null } }
    }
    @{ Read = @{ Kind = 'Unknown'; Reason = "$Field isn't an alias the evaluator has a path for: it may be misspelt, or newer than the alias snapshot (Update-BylawAliasCache)." } }
}

function Read-BylawEvaluatorField {
    # A field's read, from the element of the field count it is in, or from the resource.
    param([Parameter(Mandatory)] [string] $Field, [Parameter(Mandatory)] [hashtable] $Context)

    $where = Resolve-BylawEvaluatorFieldPath -Field $Field -Context $Context
    if ($where.ContainsKey('Read')) {
        return $where.Read
    }
    $tokens = [hashtable[]] $where.Tokens
    for ($scopeIndex = $Context.Scopes.Count - 1; $scopeIndex -ge 0; $scopeIndex--) {
        $scope = $Context.Scopes[$scopeIndex]
        if ($scope.Kind -ne 'Field' -or $tokens.Count -lt $scope.Tokens.Count) {
            continue
        }
        $inScope = $true
        for ($index = 0; $index -lt $scope.Tokens.Count; $index++) {
            $mine = $tokens[$index]
            $theirs = $scope.Tokens[$index]
            if ($mine.Kind -ne $theirs.Kind -or
                ($mine.Kind -eq 'Name' -and -not [string]::Equals($mine.Name, $theirs.Name, [System.StringComparison]::OrdinalIgnoreCase)) -or
                ($mine.Kind -eq 'Index' -and $mine.Index -ne $theirs.Index)) {
                $inScope = $false
                break
            }
        }
        if ($inScope) {
            return (Read-BylawEvaluatorPath -Value $scope.Value -Tokens $tokens -Start $scope.Tokens.Count)
        }
    }
    Read-BylawEvaluatorPath -Value $Context.Resource -Tokens $tokens
}

function Get-BylawEvaluatorCurrent {
    # current(): the element of the innermost count, or of the count named, by its name or by the
    # [*] field it counts. With -Accessed, for current() followed by a property or index, which Azure
    # allows only for a value count: it refuses the definition for a field count (measured
    # 2026-12-08, build/verify-conformance).
    param([AllowNull()] [string] $Name, [Parameter(Mandatory)] [hashtable] $Context, [Parameter(Mandatory)] [string] $Expression, [switch] $Accessed)

    for ($index = $Context.Scopes.Count - 1; $index -ge 0; $index--) {
        $scope = $Context.Scopes[$index]
        $scopeName = if ($scope.Kind -eq 'Value') { $scope.Name } else { $scope.Alias }
        if (-not $Name -or [string]::Equals($scopeName, $Name, [System.StringComparison]::OrdinalIgnoreCase)) {
            if ($Accessed -and $scope.Kind -ne 'Value') {
                throw [System.NotSupportedException]::new("$Expression reads a property of current() in a field count, which Azure allows only in a value count, so it refuses the definition. Use a field condition on '$($scope.Alias).<property>' instead.")
            }
            return , $scope.Value
        }
    }
    $named = if ($Name) { " named '$Name'" } else { '' }
    throw [System.NotSupportedException]::new("$Expression is outside any count$named.")
}

function Add-BylawEvaluatorTrace {
    param(
        [Parameter(Mandatory)] [hashtable] $Context,
        [Parameter(Mandatory)] [string] $Path,
        [Parameter(Mandatory)] [string] $Condition,
        [AllowNull()] [string] $Value,
        [Parameter(Mandatory)] [string] $State,
        [AllowNull()] [string] $Reason
    )
    $Context.Trace.Add(@{ Path = $Path; Condition = $Condition; Value = $Value; State = $State; Reason = $Reason })
}

function Format-BylawEvaluatorRead {
    # A field's read as the trace shows it.
    param([Parameter(Mandatory)] [hashtable] $Read)
    switch ($Read.Kind) {
        'Unknown' { $null }
        'Elements' { if ($Read.Present) { "$($Read.Items.Count) element(s): " + (($Read.Items | Select-Object -First 5 | ForEach-Object { if ($_.Present) { Format-BylawEvaluatorValue $_.Value } else { 'missing' } }) -join ', ') } else { 'missing' } }
        default { if ($Read.Present) { Format-BylawEvaluatorValue $Read.Value } else { 'missing' } }
    }
}

function Get-BylawEvaluatorConditionOperator {
    # The operator of a field, value or count condition: its one key that isn't field, value,
    # count, where or name. $null when it hasn't exactly one.
    param([Parameter(Mandatory)] [System.Collections.IDictionary] $Condition)
    $operators = @($Condition.PSBase.Keys | Where-Object { $_ -notin 'field', 'value', 'count', 'where', 'name' })
    if ($operators.Count -eq 1) { [string] $operators[0] }
}

function Invoke-BylawEvaluatorCondition {
    # A policy rule's condition: True, False or Unknown, adding to the context's trace.
    [OutputType([string])]
    param([AllowNull()] [object] $Condition, [Parameter(Mandatory)] [hashtable] $Context, [string] $Path = 'if')

    if ($Condition -isnot [System.Collections.IDictionary]) {
        Add-BylawEvaluatorTrace -Context $Context -Path $Path -Condition (Format-BylawEvaluatorValue $Condition) -State 'Unknown' -Reason "This isn't a condition."
        return 'Unknown'
    }
    foreach ($logical in 'allOf', 'anyOf') {
        if ($Condition.ContainsKey($logical)) {
            $items = $Condition[$logical]
            if ($items -isnot [array]) {
                Add-BylawEvaluatorTrace -Context $Context -Path "$Path.$logical" -Condition $logical -State 'Unknown' -Reason "$logical needs a list of conditions."
                return 'Unknown'
            }
            $decisive = if ($logical -eq 'allOf') { 'False' } else { 'True' }
            $states = for ($index = 0; $index -lt $items.Count; $index++) {
                $state = Invoke-BylawEvaluatorCondition -Condition $items[$index] -Context $Context -Path "$Path.$logical[$index]"
                $state
                if ($Context.Quick -and $state -eq $decisive) { break }
            }
            return (Join-BylawEvaluatorState -States @($states) -All:($logical -eq 'allOf'))
        }
    }
    if ($Condition.ContainsKey('not')) {
        return (Get-BylawEvaluatorNot -State (Invoke-BylawEvaluatorCondition -Condition $Condition['not'] -Context $Context -Path "$Path.not"))
    }
    if ($Condition.ContainsKey('count')) {
        return (Invoke-BylawEvaluatorCount -Condition $Condition -Context $Context -Path $Path)
    }

    $operator = Get-BylawEvaluatorConditionOperator -Condition $Condition
    $isField = $Condition.ContainsKey('field')
    if (-not ($isField -or $Condition.ContainsKey('value')) -or -not $operator) {
        Add-BylawEvaluatorTrace -Context $Context -Path $Path -Condition (Format-BylawEvaluatorValue $Condition) -State 'Unknown' -Reason 'The condition needs a field or value and one operator.'
        return 'Unknown'
    }
    # The condition as the trace shows it, written only when it is traced.
    $describe = {
        $subject = if ($isField) { "field $(Format-BylawEvaluatorValue $Condition['field'])" } else { "value $(Format-BylawEvaluatorValue $Condition['value'])" }
        "$subject $operator $(Format-BylawEvaluatorValue $Condition[$operator])"
    }
    try {
        $operand = Resolve-BylawEvaluatorOperand -Value $Condition[$operator] -Context $Context
        if ($isField) {
            $field = Resolve-BylawEvaluatorOperand -Value $Condition['field'] -Context $Context
            if ($field -isnot [string]) {
                throw [System.NotSupportedException]::new("A field is a name, not a $(Get-BylawEvaluatorKind $field).")
            }
            $read = Read-BylawEvaluatorField -Field $field -Context $Context
        }
        else {
            $value = Resolve-BylawEvaluatorOperand -Value $Condition['value'] -Context $Context
            $read = @{ Kind = 'Value'; Present = ($null -ne $value); Value = $value }
        }
    }
    catch [System.NotSupportedException] {
        Add-BylawEvaluatorTrace -Context $Context -Path $Path -Condition (& $describe) -State 'Unknown' -Reason $_.Exception.Message
        return 'Unknown'
    }
    $result = Test-BylawEvaluatorCondition -Operator $operator -Read $read -Operand $operand
    if (-not $Context.Quick -or $result.State -eq 'Unknown') {
        Add-BylawEvaluatorTrace -Context $Context -Path $Path -Condition (& $describe) -Value (Format-BylawEvaluatorRead -Read $read) -State $result.State -Reason $result.Reason
    }
    $result.State
}

function Invoke-BylawEvaluatorCount {
    # A count condition: how many elements of a field's [*] array, or of a value's list, pass its
    # where (all of them without one), compared with its operator. Elements whose where is Unknown
    # make the count a range, and the result is Unknown only when the operator's answer differs
    # across it.
    [OutputType([string])]
    param([Parameter(Mandatory)] [System.Collections.IDictionary] $Condition, [Parameter(Mandatory)] [hashtable] $Context, [Parameter(Mandatory)] [string] $Path)

    $count = $Condition['count']
    $operator = Get-BylawEvaluatorConditionOperator -Condition $Condition
    $text = "count $(Format-BylawEvaluatorValue $count) $operator $(if ($operator) { Format-BylawEvaluatorValue $Condition[$operator] })"
    $unknown = {
        param($Reason)
        Add-BylawEvaluatorTrace -Context $Context -Path $Path -Condition $text -State 'Unknown' -Reason $Reason
        'Unknown'
    }
    if ($count -isnot [System.Collections.IDictionary] -or -not $operator) {
        return (& $unknown 'A count needs a field or value to count, and one operator.')
    }

    try {
        $operand = Resolve-BylawEvaluatorOperand -Value $Condition[$operator] -Context $Context
        if ($count.ContainsKey('field')) {
            $field = Resolve-BylawEvaluatorOperand -Value $count['field'] -Context $Context
            if ($field -isnot [string] -or -not $field.EndsWith('[*]')) {
                throw [System.NotSupportedException]::new("A field count counts a [*] alias, not $(Format-BylawEvaluatorValue $field).")
            }
            $where = Resolve-BylawEvaluatorFieldPath -Field $field -Context $Context
            $read = if ($where.ContainsKey('Read')) { $where.Read } else { Read-BylawEvaluatorField -Field $field -Context $Context }
            if ($read.Kind -eq 'Unknown') {
                throw [System.NotSupportedException]::new($read.Reason)
            }
            if ($read.Kind -ne 'Elements') {
                $read = @{ Kind = 'Elements'; Present = $false; Items = @() }
            }
            $tokens = if ($where.ContainsKey('Tokens')) { [hashtable[]] $where.Tokens } else { [hashtable[]] @() }
            $scopes = @(foreach ($item in $read.Items) { @{ Kind = 'Field'; Alias = $field; Tokens = $tokens; Value = $item.Value } })
        }
        elseif ($count.ContainsKey('value')) {
            $list = Resolve-BylawEvaluatorOperand -Value $count['value'] -Context $Context
            if ($list -isnot [array]) {
                throw [System.NotSupportedException]::new("A value count counts a list, and this is a $(Get-BylawEvaluatorKind $list), which Azure reports as an error.")
            }
            $name = if ($count.ContainsKey('name')) { [string] $count['name'] } else { $null }
            $scopes = @(foreach ($item in $list) { @{ Kind = 'Value'; Name = $name; Value = $item } })
        }
        else {
            throw [System.NotSupportedException]::new('A count needs a field or value to count.')
        }
    }
    catch [System.NotSupportedException] {
        return (& $unknown $_.Exception.Message)
    }

    $passed = 0
    $maybe = 0
    for ($index = 0; $index -lt $scopes.Count; $index++) {
        $state = 'True'
        if ($count.ContainsKey('where')) {
            $Context.Scopes.Add($scopes[$index])
            try {
                $state = Invoke-BylawEvaluatorCondition -Condition $count['where'] -Context $Context -Path "$Path.count.where[$index]"
            }
            finally {
                $Context.Scopes.RemoveAt($Context.Scopes.Count - 1)
            }
        }
        if ($state -eq 'True') { $passed++ }
        elseif ($state -eq 'Unknown') { $maybe++ }
    }

    $states = [System.Collections.Generic.List[string]]::new()
    $reasons = [System.Collections.Generic.List[string]]::new()
    for ($number = $passed; $number -le $passed + $maybe; $number++) {
        $result = Test-BylawEvaluatorCondition -Operator $operator -Read @{ Kind = 'Value'; Present = $true; Value = [decimal] $number } -Operand $operand
        $states.Add($result.State)
        if ($result.Reason) { $reasons.Add($result.Reason) }
    }
    $distinct = @($states | Select-Object -Unique)
    $state = if ($distinct.Count -eq 1) { $distinct[0] } else { 'Unknown' }
    $value = if ($maybe) { "between $passed and $($passed + $maybe)" } else { "$passed" }
    $reason = if ($state -ne 'Unknown') { $null } elseif ($reasons.Count) { $reasons[0] } else { "$maybe element(s) couldn't be evaluated, and the answer depends on them." }
    Add-BylawEvaluatorTrace -Context $Context -Path $Path -Condition $text -Value $value -State $state -Reason $reason
    $state
}
