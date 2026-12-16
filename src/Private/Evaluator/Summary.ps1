# A policy rule in plain English, for Test-BylawCompliance's Summary and a failed assertion's
# message (ADR-0038). It says what the rule checks as written, without the resource: the trace
# says what each condition read. A parameter reference shows the value the evaluation used.
#
#   If all of these are true:
#     - type is 'Microsoft.Storage/storageAccounts'
#     - Microsoft.Storage/storageAccounts/minimumTlsVersion is none of the versions parameter (["TLS1_2","TLS1_3"])
#   then Deny (the effect parameter).

# Each operator as a phrase, by its name in lower case.
$script:BylawSummaryOperators = @{
    equals                = 'is'
    notequals             = "isn't"
    in                    = 'is one of'
    notin                 = 'is none of'
    like                  = 'is like'
    notlike               = "isn't like"
    match                 = 'matches'
    notmatch              = "doesn't match"
    matchinsensitively    = 'matches, in any case,'
    notmatchinsensitively = "doesn't match, in any case,"
    contains              = 'contains'
    notcontains           = "doesn't contain"
    containskey           = 'has the key'
    notcontainskey        = "doesn't have the key"
    less                  = 'is less than'
    lessorequals          = 'is at most'
    greater               = 'is greater than'
    greaterorequals       = 'is at least'
}

# Each operator's exact complement, on a present value and a missing field alike (ADR-0004), so
# that not around one condition reads as that condition with the other operator.
$script:BylawSummaryComplements = @{
    equals                = 'notEquals'
    notequals             = 'equals'
    in                    = 'notIn'
    notin                 = 'in'
    like                  = 'notLike'
    notlike               = 'like'
    match                 = 'notMatch'
    notmatch              = 'match'
    matchinsensitively    = 'notMatchInsensitively'
    notmatchinsensitively = 'matchInsensitively'
    contains              = 'notContains'
    notcontains           = 'contains'
    containskey           = 'notContainsKey'
    notcontainskey        = 'containsKey'
    less                  = 'greaterOrEquals'
    greaterorequals       = 'less'
    greater               = 'lessOrEquals'
    lessorequals          = 'greater'
}

function Get-BylawSummaryComplement {
    # A field or value condition with its operator's complement, or $null when it has none, such as
    # exists with an expression.
    param([Parameter(Mandatory)] [System.Collections.IDictionary] $Condition, [Parameter(Mandatory)] [string] $Operator)

    $operand = $Condition[$Operator]
    $lower = $Operator.ToLowerInvariant()
    $copy = @{}
    foreach ($key in $Condition.Keys) {
        if ($key -ne $Operator) { $copy[$key] = $Condition[$key] }
    }
    if ($lower -eq 'exists') {
        $text = "$operand".ToLowerInvariant()
        if ($text -notin 'true', 'false') { return $null }
        $copy['exists'] = $text -eq 'false'
        return $copy
    }
    if (-not $script:BylawSummaryComplements.ContainsKey($lower)) { return $null }
    $copy[$script:BylawSummaryComplements[$lower]] = $operand
    $copy
}

function Format-BylawSummaryValue {
    # A value as the summary shows it: a parameter reference by its name and the value used, an
    # expression as written, and anything else as the trace shows values.
    [OutputType([string])]
    param([AllowNull()] [object] $Value, [Parameter(Mandatory)] [AllowEmptyCollection()] [System.Collections.IDictionary] $Parameters)

    if ($Value -is [string] -and $Value -match "^\[\s*parameters\(\s*'([^']+)'\s*\)\s*\]$") {
        $name = $Matches[1]
        if ($Parameters.ContainsKey($name)) {
            return "the $name parameter ($(Format-BylawEvaluatorValue $Parameters[$name]))"
        }
        return "the $name parameter, which has no value"
    }
    if ($Value -is [string] -and $Value.StartsWith('[') -and $Value.EndsWith(']') -and -not $Value.StartsWith('[[')) {
        return $Value
    }
    Format-BylawEvaluatorValue $Value
}

function Join-BylawSummaryOutline {
    # A heading with its items below it, each a list of lines: the first is the item's bullet, and
    # the rest, its own items, are indented under it.
    [OutputType([string[]])]
    param([Parameter(Mandatory)] [string] $Heading, [AllowEmptyCollection()] [object[]] $Items)

    $lines = [System.Collections.Generic.List[string]]::new()
    $lines.Add($Heading)
    foreach ($item in $Items) {
        $itemLines = @($item)
        $lines.Add("  - $($itemLines[0])")
        for ($index = 1; $index -lt $itemLines.Count; $index++) {
            $lines.Add("  $($itemLines[$index])")
        }
    }
    [string[]] $lines
}

function Get-BylawSummaryConditionOutline {
    # A condition as lines: one for a field or value condition, and a heading with indented items
    # for allOf, anyOf, not and a count with a where.
    [OutputType([string[]])]
    param([AllowNull()] [object] $Condition, [Parameter(Mandatory)] [AllowEmptyCollection()] [System.Collections.IDictionary] $Parameters)

    if ($Condition -isnot [System.Collections.IDictionary]) {
        return [string[]] @("(not a condition: $(Format-BylawEvaluatorValue $Condition))")
    }
    foreach ($logical in 'allOf', 'anyOf') {
        if ($Condition.ContainsKey($logical)) {
            $children = @(foreach ($item in @($Condition[$logical])) { , (Get-BylawSummaryConditionOutline -Condition $item -Parameters $Parameters) })
            if ($children.Count -eq 1) {
                return [string[]] $children[0]
            }
            $heading = if ($logical -eq 'allOf') { 'all of these are true:' } else { 'any of these are true:' }
            return (Join-BylawSummaryOutline -Heading $heading -Items $children)
        }
    }
    if ($Condition.ContainsKey('not')) {
        $inner = $Condition['not']
        if ($inner -is [System.Collections.IDictionary] -and ($inner.ContainsKey('allOf') -or $inner.ContainsKey('anyOf'))) {
            $logical = if ($inner.ContainsKey('allOf')) { 'allOf' } else { 'anyOf' }
            $children = @(foreach ($item in @($inner[$logical])) { , (Get-BylawSummaryConditionOutline -Condition $item -Parameters $Parameters) })
            if ($children.Count -gt 1) {
                $heading = if ($logical -eq 'allOf') { 'not all of these are true:' } else { 'none of these are true:' }
                return (Join-BylawSummaryOutline -Heading $heading -Items $children)
            }
        }
        # A field or value condition negated reads as its complement: not equals is "isn't".
        if ($inner -is [System.Collections.IDictionary] -and -not $inner.ContainsKey('count')) {
            $innerOperator = Get-BylawEvaluatorConditionOperator -Condition $inner
            if ($innerOperator) {
                $complement = Get-BylawSummaryComplement -Condition $inner -Operator $innerOperator
                if ($complement) {
                    return (Get-BylawSummaryConditionOutline -Condition $complement -Parameters $Parameters)
                }
            }
        }
        $lines = @(Get-BylawSummaryConditionOutline -Condition $inner -Parameters $Parameters)
        if ($lines.Count -eq 1) {
            return [string[]] @("not ($($lines[0]))")
        }
        return (Join-BylawSummaryOutline -Heading "it isn't so that:" -Items (, $lines))
    }

    $operator = Get-BylawEvaluatorConditionOperator -Condition $Condition
    if (-not $operator) {
        return [string[]] @("(a condition without one operator: $(Format-BylawEvaluatorValue $Condition))")
    }
    $operand = $Condition[$operator]
    $predicate = if ($operator -eq 'exists') {
        $text = "$operand".ToLowerInvariant()
        if ($text -eq 'true') { 'exists' }
        elseif ($text -eq 'false') { "doesn't exist" }
        else { "exists: $(Format-BylawSummaryValue -Value $operand -Parameters $Parameters)" }
    }
    elseif ($script:BylawSummaryOperators.ContainsKey($operator.ToLowerInvariant())) {
        "$($script:BylawSummaryOperators[$operator.ToLowerInvariant()]) $(Format-BylawSummaryValue -Value $operand -Parameters $Parameters)"
    }
    else {
        "$operator $(Format-BylawSummaryValue -Value $operand -Parameters $Parameters)"
    }

    if ($Condition.ContainsKey('count')) {
        $count = $Condition['count']
        $subject = if ($count -is [System.Collections.IDictionary] -and $count.ContainsKey('field')) {
            "the count of $($count['field'])"
        }
        elseif ($count -is [System.Collections.IDictionary] -and $count.ContainsKey('value')) {
            $named = if ($count.ContainsKey('name')) { " (each as $(Format-BylawEvaluatorValue $count['name']))" } else { '' }
            "the count of the items in $(Format-BylawSummaryValue -Value $count['value'] -Parameters $Parameters)$named"
        }
        else {
            'the count'
        }
        if ($count -isnot [System.Collections.IDictionary] -or -not $count.ContainsKey('where')) {
            return [string[]] @("$subject $predicate")
        }
        $where = @(Get-BylawSummaryConditionOutline -Condition $count['where'] -Parameters $Parameters)
        if ($where.Count -eq 1) {
            return [string[]] @("$subject $predicate, counting the items where $($where[0])")
        }
        # The where's own heading, such as "all of these are true:", follows "counting the items where".
        return [string[]] (@("$subject $predicate, counting the items where $($where[0])") + @($where | Select-Object -Skip 1))
    }
    $subject = if ($Condition.ContainsKey('field')) {
        [string] $Condition['field']
    }
    elseif ($Condition.ContainsKey('value')) {
        "the value $(Format-BylawSummaryValue -Value $Condition['value'] -Parameters $Parameters)"
    }
    else {
        '(no field or value)'
    }
    [string[]] @("$subject $predicate")
}

function Get-BylawSummaryEffectOutline {
    # The then: the effect, from a parameter or as written, with what an IfNotExists effect looks
    # for and what Modify and Append would change.
    [OutputType([string[]])]
    param([AllowNull()] [object] $Then, [Parameter(Mandatory)] [AllowEmptyCollection()] [System.Collections.IDictionary] $Parameters)

    if ($Then -isnot [System.Collections.IDictionary] -or -not $Then.ContainsKey('effect')) {
        return [string[]] @('then (no effect).')
    }
    # The effect by its name, as Azure spells it, and from which parameter, when one gives it.
    $written = $Then['effect']
    $value = $written
    $source = ''
    if ($written -is [string] -and $written -match "^\[\s*parameters\(\s*'([^']+)'\s*\)\s*\]$") {
        $name = $Matches[1]
        if (-not $Parameters.ContainsKey($name)) {
            return [string[]] @("then the effect the $name parameter gives, which has no value.")
        }
        $value = $Parameters[$name]
        $source = " (the $name parameter)"
    }
    $effect = $script:BylawEvaluatorEffects | Where-Object { $value -is [string] -and $_ -eq $value } | Select-Object -First 1
    $effectText = if ($effect) { "$effect$source" } else { "$(Format-BylawSummaryValue -Value $value -Parameters $Parameters)$source" }
    $details = if ($Then.ContainsKey('details')) { $Then['details'] } else { $null }

    if ($effect -in 'AuditIfNotExists', 'DeployIfNotExists' -and $details -is [System.Collections.IDictionary]) {
        $type = if ($details.ContainsKey('type')) { $details['type'] }
        $related = if ($type -is [string] -and -not $type.StartsWith('[')) { "a related $type" }
        elseif ($null -ne $type) { "a related $(Format-BylawSummaryValue -Value $type -Parameters $Parameters)" }
        else { 'a related resource' }
        if ($details.ContainsKey('name')) {
            $related += " named $(Format-BylawSummaryValue -Value $details['name'] -Parameters $Parameters)"
        }
        if (-not $details.ContainsKey('existenceCondition')) {
            return [string[]] @("then $effectText, unless $related exists.")
        }
        $condition = @(Get-BylawSummaryConditionOutline -Condition $details['existenceCondition'] -Parameters $Parameters)
        if ($condition.Count -eq 1) {
            return [string[]] @("then $effectText, unless $related exists where $($condition[0]).")
        }
        return [string[]] (@("then $effectText, unless $related exists where $($condition[0])") + @($condition | Select-Object -Skip 1))
    }
    if ($effect -eq 'Modify' -and $details -is [System.Collections.IDictionary] -and $details.ContainsKey('operations')) {
        $changes = foreach ($operation in @($details['operations'])) {
            if ($operation -isnot [System.Collections.IDictionary]) { continue }
            $field = [string] $operation['field']
            $value = if ($operation.ContainsKey('value')) { Format-BylawSummaryValue -Value $operation['value'] -Parameters $Parameters }
            switch ([string] $operation['operation']) {
                'addOrReplace' { "set $field to $value" }
                'add' { "add $field as $value" }
                'remove' { "remove $field" }
                default { "$($operation['operation']) $field $value".TrimEnd() }
            }
        }
        return (Join-BylawSummaryOutline -Heading "then $effectText, which would:" -Items @($changes))
    }
    if ($effect -eq 'Append' -and $null -ne $details) {
        $changes = foreach ($item in @($details)) {
            if ($item -isnot [System.Collections.IDictionary]) { continue }
            "add $(Format-BylawSummaryValue -Value $item['value'] -Parameters $Parameters) to $($item['field'])"
        }
        return (Join-BylawSummaryOutline -Heading "then $effectText, which would:" -Items @($changes))
    }
    [string[]] @("then $effectText.")
}

function Get-BylawEvaluatorRuleSummary {
    # The policy rule in plain English: its if as an outline, then its effect. Lines are joined
    # with newlines.
    [OutputType([string])]
    param([AllowNull()] [object] $Rule, [Parameter(Mandatory)] [AllowEmptyCollection()] [System.Collections.IDictionary] $Parameters)

    if ($Rule -isnot [System.Collections.IDictionary] -or -not $Rule.ContainsKey('if')) {
        return 'The policy rule has no if.'
    }
    $if = @(Get-BylawSummaryConditionOutline -Condition $Rule['if'] -Parameters $Parameters)
    $then = @(Get-BylawSummaryEffectOutline -Then $(if ($Rule.ContainsKey('then')) { $Rule['then'] }) -Parameters $Parameters)
    $lines = @("If $($if[0])") + @($if | Select-Object -Skip 1) + $then
    $lines -join [System.Environment]::NewLine
}
