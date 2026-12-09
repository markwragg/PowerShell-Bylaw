# The ARM expressions the evaluator covers first (ADR-0038): parameters(), field(), current(),
# concat(), length(), empty(), equals(), not(), and(), or(), if(), toLower(), toUpper(), true(),
# false(), and resourceGroup() and subscription() from what the caller gives. Anything else
# throws NotSupportedException, which the evaluator reports as an inconclusive result naming the
# expression, never a guess.

$script:BylawEvaluatorFunctions = @(
    'parameters', 'field', 'current', 'concat', 'length', 'empty', 'equals', 'not', 'and', 'or', 'if',
    'toLower', 'toUpper', 'true', 'false', 'resourceGroup', 'subscription'
)

function Test-BylawEvaluatorExpression {
    # Whether a string is an ARM expression: [ ... ], but not [[, which is a literal [.
    [OutputType([bool])]
    param([AllowNull()] [object] $Value)
    $Value -is [string] -and $Value.Length -ge 2 -and $Value.StartsWith('[') -and $Value.EndsWith(']') -and -not $Value.StartsWith('[[')
}

function Resolve-BylawEvaluatorOperand {
    # A condition's value: an expression evaluated, '[[...' as the literal '[...', and anything
    # else as it is. Throws NotSupportedException for what the evaluator can't evaluate.
    param([AllowNull()] [object] $Value, [Parameter(Mandatory)] [hashtable] $Context)

    if (Test-BylawEvaluatorExpression -Value $Value) {
        # Whole: a list of one stays a list.
        return , (Invoke-BylawEvaluatorExpression -Expression $Value -Context $Context)
    }
    if ($Value -is [string] -and $Value.StartsWith('[[')) {
        return $Value.Substring(1)
    }
    if ($Value -is [array]) {
        # Each item of a list can be an expression too.
        $items = @(foreach ($item in $Value) { , (Resolve-BylawEvaluatorOperand -Value $item -Context $Context) })
        return , [object[]] $items
    }
    $Value
}

function Invoke-BylawEvaluatorExpression {
    # Evaluates an ARM expression, such as "[parameters('effect')]".
    param([Parameter(Mandatory)] [string] $Expression, [Parameter(Mandatory)] [hashtable] $Context)

    $parser = @{ Text = $Expression.Substring(1, $Expression.Length - 2); Position = 0 }
    $tree = Read-BylawEvaluatorExpressionNode -Parser $parser
    Skip-BylawEvaluatorSpace -Parser $parser
    if ($parser.Position -lt $parser.Text.Length) {
        throw [System.NotSupportedException]::new("The expression $Expression couldn't be read after position $($parser.Position + 1).")
    }
    Invoke-BylawEvaluatorExpressionNode -Node $tree -Context $Context -Expression $Expression
}

function Skip-BylawEvaluatorSpace {
    param([Parameter(Mandatory)] [hashtable] $Parser)
    while ($Parser.Position -lt $Parser.Text.Length -and [char]::IsWhiteSpace($Parser.Text[$Parser.Position])) {
        $Parser.Position++
    }
}

function Read-BylawEvaluatorExpressionNode {
    # One expression: a string, a number or a function call, then any .name or [index] after it.
    # Nodes: @{ Kind = 'Literal'; Value } | @{ Kind = 'Call'; Name; Arguments } |
    #        @{ Kind = 'Member'; Target; Name } | @{ Kind = 'Index'; Target; Index }.
    param([Parameter(Mandatory)] [hashtable] $Parser)

    Skip-BylawEvaluatorSpace -Parser $Parser
    $text = $Parser.Text
    if ($Parser.Position -ge $text.Length) {
        throw [System.NotSupportedException]::new('The expression ended early.')
    }
    $character = $text[$Parser.Position]
    $node = $null
    if ($character -eq "'") {
        $builder = [System.Text.StringBuilder]::new()
        $Parser.Position++
        while ($true) {
            if ($Parser.Position -ge $text.Length) {
                throw [System.NotSupportedException]::new('A string in the expression has no closing quote.')
            }
            $next = $text[$Parser.Position]
            if ($next -eq "'") {
                if ($Parser.Position + 1 -lt $text.Length -and $text[$Parser.Position + 1] -eq "'") {
                    $null = $builder.Append("'")
                    $Parser.Position += 2
                    continue
                }
                $Parser.Position++
                break
            }
            $null = $builder.Append($next)
            $Parser.Position++
        }
        $node = @{ Kind = 'Literal'; Value = $builder.ToString() }
    }
    elseif ([char]::IsDigit($character) -or $character -eq '-') {
        $start = $Parser.Position
        $Parser.Position++
        while ($Parser.Position -lt $text.Length -and [char]::IsDigit($text[$Parser.Position])) {
            $Parser.Position++
        }
        $node = @{ Kind = 'Literal'; Value = [decimal]::Parse($text.Substring($start, $Parser.Position - $start), [cultureinfo]::InvariantCulture) }
    }
    elseif ([char]::IsLetter($character)) {
        $start = $Parser.Position
        while ($Parser.Position -lt $text.Length -and ([char]::IsLetterOrDigit($text[$Parser.Position]) -or $text[$Parser.Position] -eq '_')) {
            $Parser.Position++
        }
        $name = $text.Substring($start, $Parser.Position - $start)
        Skip-BylawEvaluatorSpace -Parser $Parser
        if ($Parser.Position -ge $text.Length -or $text[$Parser.Position] -ne '(') {
            throw [System.NotSupportedException]::new("'$name' in the expression isn't a function call.")
        }
        $Parser.Position++
        $arguments = [System.Collections.Generic.List[object]]::new()
        Skip-BylawEvaluatorSpace -Parser $Parser
        if ($Parser.Position -lt $text.Length -and $text[$Parser.Position] -eq ')') {
            $Parser.Position++
        }
        else {
            while ($true) {
                $arguments.Add((Read-BylawEvaluatorExpressionNode -Parser $Parser))
                Skip-BylawEvaluatorSpace -Parser $Parser
                if ($Parser.Position -ge $text.Length) {
                    throw [System.NotSupportedException]::new("The call to $name has no closing bracket.")
                }
                if ($text[$Parser.Position] -eq ',') {
                    $Parser.Position++
                    continue
                }
                if ($text[$Parser.Position] -eq ')') {
                    $Parser.Position++
                    break
                }
                throw [System.NotSupportedException]::new("The call to $name couldn't be read.")
            }
        }
        $node = @{ Kind = 'Call'; Name = $name; Arguments = $arguments.ToArray() }
    }
    else {
        throw [System.NotSupportedException]::new("The expression has '$character' where a value should be.")
    }

    # Member access and indexing, such as resourceGroup().tags['costCenter'].
    while ($true) {
        Skip-BylawEvaluatorSpace -Parser $Parser
        if ($Parser.Position -ge $text.Length) {
            break
        }
        if ($text[$Parser.Position] -eq '.') {
            $Parser.Position++
            $start = $Parser.Position
            while ($Parser.Position -lt $text.Length -and ([char]::IsLetterOrDigit($text[$Parser.Position]) -or $text[$Parser.Position] -eq '_')) {
                $Parser.Position++
            }
            $node = @{ Kind = 'Member'; Target = $node; Name = $text.Substring($start, $Parser.Position - $start) }
        }
        elseif ($text[$Parser.Position] -eq '[') {
            $Parser.Position++
            $index = Read-BylawEvaluatorExpressionNode -Parser $Parser
            Skip-BylawEvaluatorSpace -Parser $Parser
            if ($Parser.Position -ge $text.Length -or $text[$Parser.Position] -ne ']') {
                throw [System.NotSupportedException]::new('An index in the expression has no closing bracket.')
            }
            $Parser.Position++
            $node = @{ Kind = 'Index'; Target = $node; Index = $index }
        }
        else {
            break
        }
    }
    $node
}

function Get-BylawEvaluatorMember {
    # A property of an object, ignoring case, or an item of an array. ARM reports an error for one
    # that isn't there, so the evaluator can't say what Azure would.
    param([AllowNull()] [object] $Target, [AllowNull()] [object] $Key, [Parameter(Mandatory)] [string] $Expression)

    if ($Target -is [System.Collections.IDictionary] -and $Key -is [string]) {
        if (([System.Collections.IDictionary] $Target).Contains($Key)) {
            return , $Target[$Key]
        }
        throw [System.NotSupportedException]::new("$Expression reads '$Key', which isn't there, and ARM reports that as an error.")
    }
    if ($Target -is [array] -and ($Key -is [decimal] -or $Key -is [double])) {
        $index = [int] $Key
        if ($index -ge 0 -and $index -lt $Target.Count) {
            return , $Target[$index]
        }
        throw [System.NotSupportedException]::new("$Expression reads item $index of a list of $($Target.Count), and ARM reports that as an error.")
    }
    throw [System.NotSupportedException]::new("$Expression reads $(Format-BylawEvaluatorValue $Key) from a $(Get-BylawEvaluatorKind $Target).")
}

function Invoke-BylawEvaluatorExpressionNode {
    param([Parameter(Mandatory)] [hashtable] $Node, [Parameter(Mandatory)] [hashtable] $Context, [Parameter(Mandatory)] [string] $Expression)

    if ($Node.Kind -in 'Member', 'Index' -and $Node.Target.Kind -eq 'Call' -and $Node.Target.Name -eq 'current') {
        # A property of current(), which Azure refuses in a field count.
        $currentName = if (@($Node.Target.Arguments).Count) { [string] (Invoke-BylawEvaluatorExpressionNode -Node $Node.Target.Arguments[0] -Context $Context -Expression $Expression) } else { $null }
        $null = Get-BylawEvaluatorCurrent -Name $currentName -Context $Context -Expression $Expression -Accessed
    }
    switch ($Node.Kind) {
        'Literal' { return , $Node.Value }
        'Member' {
            $target = Invoke-BylawEvaluatorExpressionNode -Node $Node.Target -Context $Context -Expression $Expression
            # A resource group or subscription without tags reads as having none, so a tag of it reads
            # as '' below (measured 2026-12-08, build/verify-conformance).
            if ($Node.Name -eq 'tags' -and $Node.Target.Kind -eq 'Call' -and $Node.Target.Name -in 'resourceGroup', 'subscription' -and
                $target -is [System.Collections.IDictionary] -and -not ([System.Collections.IDictionary] $target).Contains('tags')) {
                return , ([System.Collections.Generic.Dictionary[string, object]]::new([System.StringComparer]::OrdinalIgnoreCase))
            }
            return , (Get-BylawEvaluatorMember -Target $target -Key $Node.Name -Expression $Expression)
        }
        'Index' {
            $target = Invoke-BylawEvaluatorExpressionNode -Node $Node.Target -Context $Context -Expression $Expression
            $key = Invoke-BylawEvaluatorExpressionNode -Node $Node.Index -Context $Context -Expression $Expression
            # A tag the resource group or subscription doesn't have reads as an empty string in Azure
            # Policy, not as an error (measured 2026-11-26, build/verify-missing-field): the built-in
            # tag inheritance policies rely on that.
            $tagsOf = $Node.Target
            if ($tagsOf.Kind -eq 'Member' -and $tagsOf.Name -eq 'tags' -and $tagsOf.Target.Kind -eq 'Call' -and
                $tagsOf.Target.Name -in 'resourceGroup', 'subscription' -and $target -is [System.Collections.IDictionary] -and
                $key -is [string] -and -not ([System.Collections.IDictionary] $target).Contains($key)) {
                return ''
            }
            return , (Get-BylawEvaluatorMember -Target $target -Key $key -Expression $Expression)
        }
    }

    $name = $Node.Name
    $function = $script:BylawEvaluatorFunctions | Where-Object { [string]::Equals($_, $name, [System.StringComparison]::OrdinalIgnoreCase) } | Select-Object -First 1
    if (-not $function) {
        throw [System.NotSupportedException]::new("$Expression uses $name(), which the evaluator doesn't cover yet.")
    }
    # Arguments are evaluated as needed: if() evaluates only the branch it takes, as ARM does.
    $argument = { param($Index) Invoke-BylawEvaluatorExpressionNode -Node $Node.Arguments[$Index] -Context $Context -Expression $Expression }
    $count = $Node.Arguments.Count
    $need = {
        param([int] $Minimum, [int] $Maximum = $Minimum)
        if ($count -lt $Minimum -or $count -gt $Maximum) {
            throw [System.NotSupportedException]::new("$Expression calls $function() with $count argument(s).")
        }
    }
    $asBool = {
        param($Value)
        if ($Value -isnot [bool]) {
            throw [System.NotSupportedException]::new("$Expression gives $function() a $(Get-BylawEvaluatorKind $Value) where it needs true or false.")
        }
        $Value
    }
    switch ($function) {
        'parameters' {
            & $need 1
            $parameterName = & $argument 0
            if (-not $Context.Parameters.ContainsKey([string] $parameterName)) {
                throw [System.NotSupportedException]::new("$Expression reads the parameter '$parameterName', which has no value: give one with -Parameters, or a default in the definition.")
            }
            return , $Context.Parameters[[string] $parameterName]
        }
        'field' {
            & $need 1
            # In an existence condition, field() reads the resource the if matched, while its field
            # conditions read the related resource (ADR-0038).
            $fieldContext = if ($Context.ContainsKey('FieldContext') -and $Context.FieldContext) { $Context.FieldContext } else { $Context }
            # field() of the counted array's [*] field, in a field count's where, is an error in Azure
            # (measured 2026-12-08, build/verify-conformance), so the evaluator can't say what Azure would.
            $fieldName = [string] (& $argument 0)
            foreach ($scope in $fieldContext.Scopes) {
                if ($scope.Kind -ne 'Value' -and $scope.Alias -and $fieldName.StartsWith($scope.Alias, [System.StringComparison]::OrdinalIgnoreCase)) {
                    throw [System.NotSupportedException]::new("$Expression reads a [*] field of the array a count is counting, which Azure reports as an error. Use a field condition on '$fieldName' instead.")
                }
            }
            $read = Read-BylawEvaluatorField -Field $fieldName -Context $fieldContext
            if ($read.Kind -eq 'Unknown') {
                throw [System.NotSupportedException]::new($read.Reason)
            }
            if ($read.Kind -eq 'Elements') {
                # Outside a count, a [*] field reads as the list of its elements' values.
                if (-not $read.Present) {
                    return $null
                }
                if (@($read.Items | Where-Object { -not $_.Present }).Count) {
                    throw [System.NotSupportedException]::new("$Expression reads a [*] field that some elements don't have, and how Azure lists those isn't measured.")
                }
                return , [object[]] @(foreach ($item in $read.Items) { , $item.Value })
            }
            if (-not $read.Present) {
                return $null
            }
            return , $read.Value
        }
        'current' {
            & $need 0 1
            $scopeName = if ($count -eq 1) { [string] (& $argument 0) } else { $null }
            return , (Get-BylawEvaluatorCurrent -Name $scopeName -Context $Context -Expression $Expression)
        }
        'concat' {
            $values = @(for ($index = 0; $index -lt $count; $index++) { , (& $argument $index) })
            if ($values.Count -gt 0 -and @($values | Where-Object { $_ -is [array] }).Count -eq $values.Count) {
                return , [object[]] @(foreach ($list in $values) { $list })
            }
            if (@($values | Where-Object { $_ -isnot [string] -and $_ -isnot [decimal] -and $_ -isnot [bool] }).Count) {
                throw [System.NotSupportedException]::new("$Expression concatenates values of different kinds.")
            }
            return (($values | ForEach-Object { if ($_ -is [bool]) { if ($_) { 'True' } else { 'False' } } else { [string] $_ } }) -join '')
        }
        'length' {
            & $need 1
            $value = & $argument 0
            if ($value -is [string]) { return [decimal] $value.Length }
            if ($value -is [array]) { return [decimal] $value.Count }
            if ($value -is [System.Collections.IDictionary]) { return [decimal] $value.PSBase.Count }
            throw [System.NotSupportedException]::new("$Expression asks the length of a $(Get-BylawEvaluatorKind $value).")
        }
        'empty' {
            & $need 1
            $value = & $argument 0
            if ($null -eq $value) { return $true }
            if ($value -is [string]) { return $value.Length -eq 0 }
            if ($value -is [array]) { return $value.Count -eq 0 }
            if ($value -is [System.Collections.IDictionary]) { return $value.PSBase.Count -eq 0 }
            throw [System.NotSupportedException]::new("$Expression asks whether a $(Get-BylawEvaluatorKind $value) is empty.")
        }
        'equals' {
            & $need 2
            # ARM's equals is case-sensitive for strings, unlike the policy operator.
            $left = & $argument 0
            $right = & $argument 1
            if ($left -is [string] -and $right -is [string]) { return [string]::Equals($left, $right, [System.StringComparison]::Ordinal) }
            if (($left -is [decimal] -or $left -is [double]) -and ($right -is [decimal] -or $right -is [double])) { return [double] $left -eq [double] $right }
            if ($left -is [bool] -and $right -is [bool]) { return $left -eq $right }
            throw [System.NotSupportedException]::new("$Expression compares a $(Get-BylawEvaluatorKind $left) with a $(Get-BylawEvaluatorKind $right).")
        }
        'not' {
            & $need 1
            return -not (& $asBool (& $argument 0))
        }
        'and' {
            if ($count -lt 1) { & $need 1 }
            for ($index = 0; $index -lt $count; $index++) {
                if (-not (& $asBool (& $argument $index))) { return $false }
            }
            return $true
        }
        'or' {
            if ($count -lt 1) { & $need 1 }
            for ($index = 0; $index -lt $count; $index++) {
                if (& $asBool (& $argument $index)) { return $true }
            }
            return $false
        }
        'if' {
            & $need 3
            $branch = if (& $asBool (& $argument 0)) { 1 } else { 2 }
            return , (& $argument $branch)
        }
        { $_ -in 'toLower', 'toUpper' } {
            & $need 1
            $value = & $argument 0
            if ($value -isnot [string]) {
                throw [System.NotSupportedException]::new("$Expression changes the case of a $(Get-BylawEvaluatorKind $value).")
            }
            return $(if ($function -eq 'toLower') { $value.ToLowerInvariant() } else { $value.ToUpperInvariant() })
        }
        'true' { & $need 0; return $true }
        'false' { & $need 0; return $false }
        { $_ -in 'resourceGroup', 'subscription' } {
            & $need 0
            $value = $Context[$function]
            if ($null -eq $value) {
                $parameter = if ($function -eq 'resourceGroup') { '-ResourceGroup' } else { '-Subscription' }
                throw [System.NotSupportedException]::new("$Expression reads $function(), which needs $parameter.")
            }
            return , $value
        }
    }
}
