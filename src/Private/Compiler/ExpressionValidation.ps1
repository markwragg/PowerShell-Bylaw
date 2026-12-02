# Checks on the ARM expressions in a compiled rule (#77): ones that fail evaluation for some
# requests. Learn: "If the result of a template function is an error, policy evaluation fails. A
# failed evaluation is an implicit deny." Azure accepts such definitions, so these are warnings.
# They follow azure-policy-linter's rules of the same names (ADR-0052).
#
#   BYL3140  substring() of a value that isn't a literal, without a length check
#            (unguarded-substring-function)
#   BYL3141  a compared value that is only tryGet(), which is null when the property is missing
#            (unguarded-tryget-operator-value)
#   BYL3142  a claim of requestContext().identity read directly, not through tryGet()
#            (unguarded-request-context-identity-access)

function Get-BylawRuleExpression {
    # Every expression in the compiled rule, as @{ Text; Role; Location }: Arm values, and strings
    # that start with '[', which Azure evaluates too, as a Condition statement's values are. Role is
    # 'Compared' for the value an operator compares with, and 'Other' for anything else.
    param([Parameter(Mandatory)] [BylawPolicy] $Policy)

    function Get-ExpressionUse([object] $Value, [string] $Role, [BylawSourceLocation] $Fallback) {
        $text = if ($Value -is [BylawExpr]) { $Value.Text } elseif ($Value -is [BylawLiteral] -and $Value.Value -is [string] -and $Value.Value.StartsWith('[') -and -not $Value.Value.StartsWith('[[')) { $Value.Value }
        if ($text) {
            $location = if ($Value.Location) { $Value.Location } else { $Fallback }
            [pscustomobject]@{ Text = $text; Role = $Role; Location = $location }
        }
    }

    function Get-ConditionExpression([object] $Condition, [BylawSourceLocation] $Fallback) {
        if ($null -eq $Condition) {
            return
        }
        $here = if ($Condition.Origin -and $Condition.Origin.Location) { $Condition.Origin.Location } else { $Fallback }
        if ($Condition -is [BylawGroup]) {
            foreach ($child in $Condition.Children) {
                Get-ConditionExpression $child $here
            }
            return
        }
        if ($Condition -is [BylawNot]) {
            Get-ConditionExpression $Condition.Child $here
            return
        }
        $subject = if ($Condition -is [BylawValueCondition]) { $Condition.Subject } elseif ($Condition -is [BylawCountCondition]) { $Condition.ValueSource }
        Get-ExpressionUse -Value $subject -Role 'Other' -Fallback $here
        if ($Condition.PSObject.Properties['Value']) {
            Get-ExpressionUse -Value $Condition.Value -Role 'Compared' -Fallback $here
        }
        if ($Condition -is [BylawCountCondition]) {
            Get-ConditionExpression $Condition.Where $here
        }
    }

    if ($null -eq $Policy.Rule) {
        return
    }
    Get-ConditionExpression $Policy.Rule.If $Policy.Location
    $effect = $Policy.Effect
    if ($effect -is [BylawIfNotExists]) {
        Get-ConditionExpression $effect.ExistenceCondition $effect.Location
        foreach ($name in 'Name', 'ResourceGroupName') {
            $value = $effect.PSObject.Properties[$name]
            if ($value) {
                Get-ExpressionUse -Value $value.Value -Role 'Other' -Fallback $effect.Location
            }
        }
    }
    if ($effect -is [BylawModify] -or $effect -is [BylawAppend]) {
        foreach ($operation in $effect.Operations) {
            foreach ($value in @($operation.Value, $operation.Condition)) {
                Get-ExpressionUse -Value $value -Role 'Other' -Fallback $operation.Location
            }
        }
    }
}

function Test-BylawRuleExpression {
    # BYL3140, BYL3141 and BYL3142 for a compiled policy (#77).
    [CmdletBinding()]
    [OutputType([BylawDiagnostic])]
    param([Parameter(Mandatory)] [BylawPolicy] $Policy)

    $seen = [System.Collections.Generic.HashSet[string]]::new()
    foreach ($use in @(Get-BylawRuleExpression -Policy $Policy)) {
        $text = $use.Text
        $tree = ConvertFrom-BylawArmExpression -Text $text
        if ($null -eq $tree) {
            continue
        }
        $location = $use.Location
        $found = [System.Collections.Generic.List[object]]::new()

        foreach ($entry in @(Get-BylawArmNode -Node $tree)) {
            $node = $entry.Node
            # substring() of something that isn't a literal fails when it's shorter than the range,
            # unless an if() whose test uses length() is around it.
            if ((Test-BylawArmCall -Node $node -Name 'substring') -and $node.Arguments.Count -ge 1 -and $node.Arguments[0].Kind -ne 'String') {
                $guarded = @($entry.Ancestors | Where-Object {
                        (Test-BylawArmCall -Node $_ -Name 'if') -and $_.Arguments.Count -ge 1 -and
                        @(Get-BylawArmNode -Node $_.Arguments[0] | Where-Object { Test-BylawArmCall -Node $_.Node -Name 'length' }).Count -gt 0
                    }).Count -gt 0
                if (-not $guarded) {
                    $found.Add(@('BYL3140', "$text takes substring() of a value that isn't a literal. substring() fails when the value is shorter than the range, and a failed evaluation denies the request. Check the length first: [if(greaterOrEquals(length(x), n), substring(x, 0, n), x)]."))
                }
            }
            # A claim read past requestContext().identity: target.claim or target['claim'].
            if ($node.Kind -in 'Member', 'Index') {
                $target = $node.Target
                if ($target.Kind -eq 'Member' -and $target.Name -eq 'identity' -and (Test-BylawArmCall -Node $target.Target -Name 'requestContext')) {
                    $claim = if ($node.Kind -eq 'Member') { $node.Name } elseif ($node.Index.Kind -eq 'String') { $node.Index.Value } else { '<claim>' }
                    $found.Add(@('BYL3142', "$text reads the claim '$claim' of requestContext().identity directly. A claim isn't in every token, and reading a missing one fails evaluation, which denies the request. Use tryGet(requestContext().identity, '$claim'), with coalesce() for a fallback."))
                }
            }
        }
        # The value compared with is only tryGet(): null when the property is missing, which fails.
        if ($use.Role -eq 'Compared' -and (Test-BylawArmCall -Node $tree -Name 'tryGet')) {
            $found.Add(@('BYL3141', "The value compared with, $text, is only tryGet(), which is null when the property is missing, and comparing with null fails evaluation, which denies the request. Give it a fallback: [coalesce(tryGet(...), '<fallback>')], with a fallback no real value matches."))
        }

        foreach ($item in $found) {
            # Require's inversion can copy an expression into a guard: report each once.
            if ($seen.Add("$($item[0])|$text|$location")) {
                [BylawDiagnostic]::new([BylawSeverity]::Warning, $item[0], $item[1], $location)
            }
        }
    }
}
