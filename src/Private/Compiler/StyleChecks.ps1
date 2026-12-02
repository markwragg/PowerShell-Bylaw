# Style and clarity (#77, group 4 of ADR-0053): Information, hidden unless asked for, since the
# policy works. They follow azure-policy-linter's rules.
#
#   BYL3151  type compared with like, match or contains (broad-type-matching-operator)
#   BYL3152  and(), or() or not() at the top of a value condition, rather than AllOf, AnyOf or -Not
#            (logical-functions-in-value-conditions). if() isn't reported: it is how an expression
#            guards against failing, as BYL3140 suggests.
#   BYL3153  length() of an array alias, as a value or as what a count is compared with, where a
#            count says it (length-function-on-array-alias, count-less-than-array-length)
#
# Left out, as not worth reporting (ADR-0053): numeric equals (comparing numbers as text is almost
# always what's meant), and tryGet() as a subject (the usual way to read a caller's claims).

$script:BylawBroadTypeOperators = @('like', 'notLike', 'match', 'notMatch', 'matchInsensitively', 'notMatchInsensitively', 'contains', 'notContains')

function Get-BylawRuleCondition {
    # Every leaf condition in a compiled condition, with the location of its source, including counts
    # and their -Where, as @{ Condition; Location }.
    param([AllowNull()] [object] $Condition, [BylawSourceLocation] $Fallback)

    if ($null -eq $Condition) {
        return
    }
    $here = if ($Condition.Origin -and $Condition.Origin.Location) { $Condition.Origin.Location } else { $Fallback }
    if ($Condition -is [BylawGroup]) {
        foreach ($child in $Condition.Children) {
            Get-BylawRuleCondition -Condition $child -Fallback $here
        }
        return
    }
    if ($Condition -is [BylawNot]) {
        Get-BylawRuleCondition -Condition $Condition.Child -Fallback $here
        return
    }
    [pscustomobject]@{ Condition = $Condition; Location = $here }
    if ($Condition -is [BylawCountCondition]) {
        Get-BylawRuleCondition -Condition $Condition.Where -Fallback $here
    }
}

function Get-BylawExpressionText {
    # The expression a value stands for, or $null: an Arm value, or a string starting with '['.
    param([AllowNull()] [object] $Value)
    if ($Value -is [BylawExpr]) {
        return $Value.Text
    }
    if ($Value -is [BylawLiteral] -and $Value.Value -is [string] -and $Value.Value.StartsWith('[') -and -not $Value.Value.StartsWith('[[')) {
        return $Value.Value
    }
    $null
}

function Get-BylawLengthOfArray {
    # The array alias in an expression that is only length(field('<alias>[*]')), or $null.
    param([AllowNull()] [string] $Text)

    $tree = ConvertFrom-BylawArmExpression -Text $Text
    if ((Test-BylawArmCall -Node $tree -Name 'length') -and $tree.Arguments.Count -eq 1) {
        $argument = $tree.Arguments[0]
        if ((Test-BylawArmCall -Node $argument -Name 'field') -and $argument.Arguments.Count -eq 1 -and $argument.Arguments[0].Kind -eq 'String' -and $argument.Arguments[0].Value.EndsWith('[*]')) {
            return $argument.Arguments[0].Value
        }
    }
    $null
}

function Test-BylawRuleStyle {
    # BYL3151, BYL3152 and BYL3153 for a compiled policy (#77).
    [CmdletBinding()]
    [OutputType([BylawDiagnostic])]
    param([Parameter(Mandatory)] [BylawPolicy] $Policy)

    if ($null -eq $Policy.Rule) {
        return
    }
    $conditions = @(Get-BylawRuleCondition -Condition $Policy.Rule.If -Fallback $Policy.Location)
    if ($Policy.Effect -is [BylawIfNotExists]) {
        $conditions += @(Get-BylawRuleCondition -Condition $Policy.Effect.ExistenceCondition -Fallback $Policy.Effect.Location)
    }
    $seen = [System.Collections.Generic.HashSet[string]]::new()
    foreach ($entry in $conditions) {
        $condition = $entry.Condition
        $found = $null
        if ($condition -is [BylawFieldCondition] -and $null -ne $condition.Field -and (Get-BylawFieldName -Field $condition.Field) -eq 'type' -and $condition.Operator -in $script:BylawBroadTypeOperators) {
            $found = 'BYL3151', "type is compared with $($condition.Operator), which matches by pattern or text, so it can match resource types you didn't mean, such as Microsoft.Compute/virtualMachines/extensions for 'virtualMachines'. Use -Be for one type, or -BeIn with a list."
        }
        elseif ($condition -is [BylawValueCondition]) {
            $text = Get-BylawExpressionText -Value $condition.Subject
            $tree = ConvertFrom-BylawArmExpression -Text $text
            $array = Get-BylawLengthOfArray -Text $text
            if (Test-BylawArmCall -Node $tree -Name 'and', 'or', 'not') {
                $found = 'BYL3152', "$text combines checks with $($tree.Name)(), so compliance details show only its result, not which check failed. Write each check as its own statement, with AllOf, AnyOf or -Not, unless the function is needed to avoid a failed evaluation."
            }
            elseif ($array) {
                $found = 'BYL3153', "$text is the number of elements in '$array'. Count says it directly: Count $array | Must ..."
            }
        }
        elseif ($condition -is [BylawCountCondition] -and $null -ne $condition.Field) {
            $array = Get-BylawLengthOfArray -Text (Get-BylawExpressionText -Value $condition.Value)
            if ($array -and $array -eq (Get-BylawFieldName -Field $condition.Field)) {
                $found = 'BYL3153', "The count of '$array' is compared with the array's own length(). That says whether every element, or none, matches -Where, which Each, or a count of the elements that don't match compared with 0, says directly."
            }
        }
        if ($found -and $seen.Add("$($found[0])|$($entry.Location)")) {
            [BylawDiagnostic]::new([BylawSeverity]::Information, $found[0], $found[1], $entry.Location)
        }
    }
}
