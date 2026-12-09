# The decompiler (ADR-0039): conditions rewritten, where it is exact, into forms the language can
# write, before they are written as statements (ADR-0045): a not around a field condition, a group
# or a count, and a [*] field that no enclosing count iterates.

function ConvertTo-BylawPositiveCondition {
    # A condition with each field condition that needs Condition written in a form the language
    # can write (ADR-0045), where one is exact: a not around a single field, and a [*] field that
    # no enclosing count iterates. See ConvertTo-BylawPositiveLeaf. CountArrays: the arrays
    # enclosing counts iterate.
    param([AllowNull()] [object] $Condition, [Parameter(Mandatory)] [object] $Snapshot, [string[]] $CountArrays = @(), [string[]] $KeepArrays = @())

    if ($Condition -isnot [System.Collections.IDictionary]) {
        return , $Condition
    }
    $keys = @($Condition.PSBase.Keys)
    if ($keys.Count -eq 1 -and [string] $keys[0] -eq 'not') {
        # The leaf under the not is rewritten with the not, not on its own first: not(a[*] cond) is
        # one count, where not(count ...) would need Condition.
        $leaf = Get-BylawLeafCondition -Condition $Condition[$keys[0]]
        if ($null -ne $leaf) {
            $rewritten = ConvertTo-BylawPositiveLeaf -Leaf $leaf -Negated $true -Snapshot $Snapshot -CountArrays $CountArrays -KeepArrays $KeepArrays
            if ($null -ne $rewritten) {
                return $rewritten
            }
            return , $Condition
        }
        $count = ConvertTo-BylawPositiveCount -Condition $Condition[$keys[0]]
        if ($null -ne $count) {
            return ConvertTo-BylawPositiveCondition -Condition $count -Snapshot $Snapshot -CountArrays $CountArrays -KeepArrays $KeepArrays
        }
        # not(anyOf[ a, b ]) is allOf[ not a, not b ], and not(allOf[ ... ]) anyOf of the nots, by De
        # Morgan's laws; each not is then rewritten as the rules above allow. A child they can't
        # rewrite keeps its not, which is still exact, so a not around a group never needs
        # Condition on its own account (ADR-0045).
        $group = ConvertTo-BylawNegatedGroup -Condition $Condition[$keys[0]]
        if ($null -ne $group) {
            return ConvertTo-BylawPositiveCondition -Condition $group -Snapshot $Snapshot -CountArrays $CountArrays -KeepArrays $KeepArrays
        }
        $Condition[$keys[0]] = ConvertTo-BylawPositiveCondition -Condition $Condition[$keys[0]] -Snapshot $Snapshot -CountArrays $CountArrays -KeepArrays $KeepArrays
        return , $Condition
    }
    $leaf = Get-BylawLeafCondition -Condition $Condition
    if ($null -ne $leaf) {
        $rewritten = ConvertTo-BylawPositiveLeaf -Leaf $leaf -Negated $false -Snapshot $Snapshot -CountArrays $CountArrays -KeepArrays $KeepArrays
        if ($null -ne $rewritten) {
            return $rewritten
        }
        return , $Condition
    }
    foreach ($key in $keys) {
        if ([string] $key -in 'allOf', 'anyOf' -and $Condition[$key] -is [System.Collections.IList]) {
            $Condition[$key] = @(foreach ($child in $Condition[$key]) { ConvertTo-BylawPositiveCondition -Condition $child -Snapshot $Snapshot -CountArrays $CountArrays -KeepArrays $KeepArrays })
        }
        elseif ([string] $key -eq 'count' -and $Condition[$key] -is [System.Collections.IDictionary]) {
            $count = $Condition[$key]
            $field = Get-BylawDictionaryValue -Dictionary $count -Key 'field'
            $arrays = if ($field -is [string]) { @($CountArrays) + $field } else { $CountArrays }
            foreach ($countKey in @($count.PSBase.Keys)) {
                if ([string] $countKey -eq 'where') {
                    $count[$countKey] = ConvertTo-BylawPositiveCondition -Condition $count[$countKey] -Snapshot $Snapshot -CountArrays $arrays -KeepArrays $KeepArrays
                }
            }
        }
    }
    , $Condition
}

function ConvertTo-BylawNegatedGroup {
    # The group under a not with De Morgan's laws applied, or $null when it isn't a group: the other
    # group kind, with not around each child, so not(anyOf[ a, b ]) is allOf[ not(a), not(b) ].
    param([AllowNull()] [object] $Condition)

    if ($Condition -isnot [System.Collections.IDictionary] -or @($Condition.PSBase.Keys).Count -ne 1) {
        return $null
    }
    $kind = [string] @($Condition.PSBase.Keys)[0]
    $children = $Condition[$kind]
    if ($kind -notin 'allOf', 'anyOf' -or $children -isnot [System.Collections.IList]) {
        return $null
    }
    $other = if ($kind -eq 'anyOf') { 'allOf' } else { 'anyOf' }
    [ordered]@{ $other = @(foreach ($child in $children) { [ordered]@{ not = $child } }) }
}

function ConvertTo-BylawPositiveCount {
    # The count condition under a not, with its comparison inverted, or $null. A count is a number
    # and is never missing, so not(count equals n) is exactly count notEquals n: the not of a value
    # count over a parameter's members, as in ALZ's mandatory-tag policies, is a Count piped to
    # Must -Not -Be. The ordering operators are inverted only against a whole number, where the
    # comparison (ADR-0041) reads both as a range; against an expression it doesn't fold them.
    param([AllowNull()] [object] $Condition)

    if ($Condition -isnot [System.Collections.IDictionary] -or @($Condition.PSBase.Keys).Count -ne 2) {
        return $null
    }
    $count = Get-BylawDictionaryValue -Dictionary $Condition -Key 'count'
    $operatorKey = @($Condition.PSBase.Keys) | Where-Object { [string] $_ -ne 'count' } | Select-Object -First 1
    if ($count -isnot [System.Collections.IDictionary] -or $null -eq $operatorKey) {
        return $null
    }
    $operator = [BylawOperator]::Canonical([string] $operatorKey)
    $value = $Condition[$operatorKey]
    $whole = $value -is [int] -or $value -is [long]
    if ($operator -notin 'equals', 'notEquals', 'in', 'notIn' -and -not ($whole -and $operator -in 'greater', 'greaterOrEquals', 'less', 'lessOrEquals')) {
        return $null
    }
    [ordered]@{ count = $count; (Get-BylawInverseOperator -Operator $operator) = $value }
}

function ConvertTo-BylawPositiveLeaf {
    # A field or value condition, with a not around it when Negated, in a form the language can
    # write; or $null to keep it as written (ADR-0045).
    #
    # On a single value, not(f equals v) is f notEquals v, and not(f exists true) is f exists
    # false: each pair is exact, missing fields included (ADR-0004). Without a not, a single value
    # needs no rewrite.
    #
    # A [*] field that no enclosing count iterates is every element of the array a[*]: true for an
    # empty array, and on a missing one what its operator is on a missing field (ADR-0041 step 6).
    # With c' the complement on the element:
    #   a[*] cond       is count(a[*] where c') equals 0, and also a exists when cond's operator
    #                   is false on a missing field: allOf[ a exists true, count ].
    #   not(a[*] cond)  is count(a[*] where c') greater 0, or anyOf[ a exists false, count ] then.
    # The count's where is rewritten again for the next [*], one count per array level, inside
    # another count's where as at the top (step 4).
    #
    # Kept as written: the ordering operators, whose complements the comparison doesn't fold; an
    # array, or the guard's field, the snapshot lacks, which the language can't name; and anything
    # whose deeper levels can't all be rewritten.
    param(
        [Parameter(Mandatory)] [object] $Leaf,
        [Parameter(Mandatory)] [bool] $Negated,
        [Parameter(Mandatory)] [object] $Snapshot,
        [string[]] $CountArrays = @(),
        # Arrays to keep [*] conditions on as written, as the rule limit requires.
        [string[]] $KeepArrays = @()
    )

    $inverses = @('equals', 'notEquals', 'in', 'notIn', 'like', 'notLike', 'match', 'notMatch', 'matchInsensitively', 'notMatchInsensitively', 'contains', 'notContains', 'containsKey', 'notContainsKey')
    if ($Leaf.Subject -eq 'value') {
        # A value has no missing case, so not(v equals x) is v notEquals x, and so on for each
        # operator with a complement (ADR-0045). The ordering operators are kept as written, as for fields.
        if ($Negated -and $Leaf.Operator -in $inverses) {
            return [ordered]@{ value = $Leaf.Target; (Get-BylawInverseOperator -Operator $Leaf.Operator) = $Leaf.Value }
        }
        return $null
    }
    if ($Leaf.Subject -ne 'field') {
        return $null
    }
    $complement = if ($Leaf.Operator -eq 'exists' -and $Leaf.Value -is [bool]) {
        [ordered]@{ field = $Leaf.Target; exists = -not $Leaf.Value }
    }
    elseif ($Leaf.Operator -in $inverses) {
        [ordered]@{ field = $Leaf.Target; (Get-BylawInverseOperator -Operator $Leaf.Operator) = $Leaf.Value }
    }
    if ($null -eq $complement) {
        return $null
    }
    $array = Get-BylawUncoveredArrayPath -Field ([string] $Leaf.Target) -Context ([pscustomobject]@{ CountArrays = $CountArrays })
    if (-not $array) {
        if ($Negated) {
            return $complement
        }
        return $null
    }
    $arrayField = $array.Substring(0, $array.Length - 3)
    if (-not $Snapshot.FindAlias($array) -or -not $Snapshot.FindAlias($arrayField) -or $array -in $KeepArrays) {
        return $null
    }
    # The elements that break cond: not(cond) on one element of a[*]. When the field is under
    # another array, that is still a [*] condition, so it is rewritten again, one level in: the
    # complementary operator would be "every element breaks it", not "some does".
    $where = ConvertTo-BylawPositiveLeaf -Leaf $Leaf -Negated $true -Snapshot $Snapshot -CountArrays (@($CountArrays) + $array) -KeepArrays $KeepArrays
    if ($null -eq $where) {
        return $null
    }
    $falseOnMissing = Test-BylawConditionFalseOnMissing -Operator $Leaf.Operator -Value $Leaf.Value
    if ($Negated) {
        $some = [ordered]@{ count = [ordered]@{ field = $array; where = $where }; greater = 0 }
        if (-not $falseOnMissing) {
            return $some
        }
        return [ordered]@{ anyOf = @([ordered]@{ field = $arrayField; exists = $false }, $some) }
    }
    $none = [ordered]@{ count = [ordered]@{ field = $array; where = $where }; equals = 0 }
    if (-not $falseOnMissing) {
        return $none
    }
    [ordered]@{ allOf = @([ordered]@{ field = $arrayField; exists = $true }, $none) }
}
