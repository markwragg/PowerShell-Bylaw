# The ARM expressions the evaluator covers (ADR-0038): parameters(), field(), current(),
# concat(), length(), empty(), equals(), not(), and(), or(), if(), toLower(), toUpper(), true(),
# false(), and resourceGroup(), subscription() and requestContext() from what the caller gives.
# For the caller (ADR-0044), also contains(), tryGet(), split(), coalesce() and ipRangeContains(),
# as Azure was measured to evaluate them. indexOf() and lastIndexOf() of text, and string() of text,
# whole numbers, objects and arrays, as Learn documents them. less(), lessOrEquals(), greater() and
# greaterOrEquals() of two numbers or two strings, as Learn documents them. Anything else throws NotSupportedException, which the
# evaluator reports as an inconclusive result naming the expression, never a guess.

$script:BylawEvaluatorFunctions = @(
    'parameters', 'field', 'current', 'concat', 'length', 'empty', 'equals', 'not', 'and', 'or', 'if',
    'toLower', 'toUpper', 'true', 'false', 'resourceGroup', 'subscription', 'requestContext',
    'contains', 'tryGet', 'split', 'coalesce', 'ipRangeContains', 'indexOf', 'lastIndexOf', 'string',
    'less', 'lessOrEquals', 'greater', 'greaterOrEquals'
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
        # A '-' with no digits after it, or a digit .NET reads only in some scripts, isn't a number.
        $number = [decimal] 0
        $digits = $text.Substring($start, $Parser.Position - $start)
        if (-not [decimal]::TryParse($digits, [System.Globalization.NumberStyles]::AllowLeadingSign, [cultureinfo]::InvariantCulture, [ref] $number)) {
            throw [System.NotSupportedException]::new("The expression has '$digits' where a number should be.")
        }
        $node = @{ Kind = 'Literal'; Value = $number }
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
        { $_ -in 'less', 'lessOrEquals', 'greater', 'greaterOrEquals' } {
            & $need 2
            # Two numbers, or two strings compared ordinally, as Learn documents: less('A', 'a') is
            # true. Anything else is an error in ARM.
            $left = & $argument 0
            $right = & $argument 1
            $order = $null
            if (($left -is [decimal] -or $left -is [double]) -and ($right -is [decimal] -or $right -is [double])) {
                $order = ([double] $left).CompareTo([double] $right)
            }
            elseif ($left -is [string] -and $right -is [string]) {
                $order = [string]::CompareOrdinal($left, $right)
            }
            else {
                throw [System.NotSupportedException]::new("$Expression compares a $(Get-BylawEvaluatorKind $left) with a $(Get-BylawEvaluatorKind $right), which $function() doesn't take.")
            }
            switch ($function) {
                'less' { return $order -lt 0 }
                'lessOrEquals' { return $order -le 0 }
                'greater' { return $order -gt 0 }
                default { return $order -ge 0 }
            }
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
        { $_ -in 'indexOf', 'lastIndexOf' } {
            & $need 2
            # Of text, ignoring case, as Learn documents; -1 when it isn't there.
            $text = & $argument 0
            $find = & $argument 1
            if ($text -isnot [string] -or $find -isnot [string]) {
                throw [System.NotSupportedException]::new("$Expression looks for a $(Get-BylawEvaluatorKind $find) in a $(Get-BylawEvaluatorKind $text): the evaluator covers $function() of text only.")
            }
            if ($find.Length -eq 0) {
                throw [System.NotSupportedException]::new("$Expression looks for empty text, which the evaluator doesn't decide.")
            }
            $at = if ($function -eq 'indexOf') { $text.IndexOf($find, [System.StringComparison]::OrdinalIgnoreCase) } else { $text.LastIndexOf($find, [System.StringComparison]::OrdinalIgnoreCase) }
            return [decimal] $at
        }
        'string' {
            & $need 1
            return (ConvertTo-BylawEvaluatorString -Value (& $argument 0) -Expression $Expression)
        }
        'true' { & $need 0; return $true }
        'false' { & $need 0; return $false }
        { $_ -in 'resourceGroup', 'subscription', 'requestContext' } {
            & $need 0
            $value = $Context[$function]
            if ($null -eq $value) {
                $parameter = switch ($function) { 'resourceGroup' { '-ResourceGroup' } 'subscription' { '-Subscription' } default { '-RequestContext' } }
                throw [System.NotSupportedException]::new("$Expression reads $function(), which needs $parameter.")
            }
            return , $value
        }
        'contains' {
            # ARM's contains(): an object's key, ignoring case; an array's item; or text in a string,
            # matching case. On requestContext().identity, it tells a missing claim from a present one
            # without failing (measured 2026-12-06, ADR-0044).
            & $need 2
            $container = & $argument 0
            $item = & $argument 1
            if ($container -is [System.Collections.IDictionary]) {
                if ($item -isnot [string]) {
                    throw [System.NotSupportedException]::new("$Expression looks for a $(Get-BylawEvaluatorKind $item) key in an object.")
                }
                return ([System.Collections.IDictionary] $container).Contains($item)
            }
            if ($container -is [array]) {
                foreach ($member in $container) {
                    if ((Test-BylawEvaluatorSame -Left $member -Right $item)) { return $true }
                }
                return $false
            }
            if ($container -is [string]) {
                if ($item -isnot [string]) {
                    throw [System.NotSupportedException]::new("$Expression looks for a $(Get-BylawEvaluatorKind $item) in a string.")
                }
                return $container.Contains($item, [System.StringComparison]::Ordinal)
            }
            throw [System.NotSupportedException]::new("$Expression looks in a $(Get-BylawEvaluatorKind $container), which contains() doesn't take.")
        }
        'tryGet' {
            # ARM's tryGet(): a property or item, or null when it isn't there. But a claim missing
            # from requestContext().identity fails evaluation in Azure, which denies the request,
            # whatever reads it (measured 2026-12-06, ADR-0044), so the evaluator can't say more.
            if ($count -lt 2) { & $need 2 }
            $value = & $argument 0
            for ($index = 1; $index -lt $count; $index++) {
                $key = & $argument $index
                $present = $false
                if ($value -is [System.Collections.IDictionary] -and $key -is [string]) {
                    $present = ([System.Collections.IDictionary] $value).Contains($key)
                    if ($present) { $value = $value[$key] }
                }
                elseif ($value -is [array] -and ($key -is [decimal] -or $key -is [double])) {
                    $position = [int] $key
                    $present = $position -ge 0 -and $position -lt $value.Count
                    if ($present) { $value = $value[$position] }
                }
                elseif ($null -ne $value) {
                    throw [System.NotSupportedException]::new("$Expression reads $(Format-BylawEvaluatorValue $key) from a $(Get-BylawEvaluatorKind $value).")
                }
                if (-not $present) {
                    $source = $Node.Arguments[0]
                    if ($index -eq 1 -and $source.Kind -eq 'Member' -and $source.Name -eq 'identity' -and $source.Target.Kind -eq 'Call' -and $source.Target.Name -eq 'requestContext') {
                        throw [System.NotSupportedException]::new("$Expression reads the claim $(Format-BylawEvaluatorValue $key), which the caller's identity doesn't have. In Azure that fails evaluation, which denies the request, whatever the condition (ADR-0044). Guard it with contains(requestContext().identity, $(Format-BylawEvaluatorValue $key)), as Caller does.")
                    }
                    return $null
                }
            }
            return , $value
        }
        'split' {
            & $need 2
            $text = & $argument 0
            $delimiters = & $argument 1
            if ($text -isnot [string]) {
                throw [System.NotSupportedException]::new("$Expression splits a $(Get-BylawEvaluatorKind $text).")
            }
            $separators = @(if ($delimiters -is [array]) { $delimiters } else { , $delimiters })
            if (@($separators | Where-Object { $_ -isnot [string] }).Count) {
                throw [System.NotSupportedException]::new("$Expression splits on something other than text.")
            }
            return , [object[]] @($text.Split([string[]] $separators, [System.StringSplitOptions]::None))
        }
        'coalesce' {
            if ($count -lt 1) { & $need 1 }
            for ($index = 0; $index -lt $count; $index++) {
                $value = & $argument $index
                if ($null -ne $value) { return , $value }
            }
            return $null
        }
        'ipRangeContains' {
            # Whether a range holds an address or a range: each an address, a CIDR range or
            # start-end. Learn says ranges of different families fail evaluation. Measured on
            # 2026-12-06 (ADR-0044), ::/0 with an IPv4 address was false instead; the other
            # direction wasn't measured, so the evaluator can't say.
            & $need 2
            $rangeText = & $argument 0
            $targetText = & $argument 1
            $range = ConvertTo-BylawEvaluatorIpRange -Text $rangeText -Expression $Expression
            $target = ConvertTo-BylawEvaluatorIpRange -Text $targetText -Expression $Expression
            if ($range.Family -ne $target.Family) {
                if ($range.Family -eq 'InterNetworkV6') { return $false }
                throw [System.NotSupportedException]::new("$Expression tests an IPv6 address against an IPv4 range, which Learn says fails evaluation.")
            }
            return ($target.Start.CompareTo($range.Start) -ge 0 -and $target.End.CompareTo($range.End) -le 0)
        }
    }
}

function Test-BylawEvaluatorSame {
    # Whether two values are the same, as ARM's equals() decides: text matching case.
    [OutputType([bool])]
    param([AllowNull()] [object] $Left, [AllowNull()] [object] $Right)

    if ($Left -is [string] -and $Right -is [string]) { return [string]::Equals($Left, $Right, [System.StringComparison]::Ordinal) }
    if (($Left -is [decimal] -or $Left -is [double]) -and ($Right -is [decimal] -or $Right -is [double])) { return [double] $Left -eq [double] $Right }
    if ($Left -is [bool] -and $Right -is [bool]) { return $Left -eq $Right }
    if ($null -eq $Left -and $null -eq $Right) { return $true }
    $false
}

function ConvertTo-BylawEvaluatorString {
    # string(): text as it is, a whole number, and an object or array as compact JSON, as Learn
    # documents it, such as {"valueA":10,"valueB":"Example Text"}. A boolean, null or a number with
    # a fraction throws NotSupportedException: how Azure writes them isn't measured.
    param([AllowNull()] [object] $Value, [Parameter(Mandatory)] [string] $Expression, [switch] $Nested)

    if ($Value -is [string]) {
        if ($Nested) { return (ConvertTo-Json -InputObject $Value -Compress) }
        return $Value
    }
    if ($Value -is [decimal] -and $Value -eq [decimal]::Truncate($Value)) {
        return [decimal]::Truncate($Value).ToString([System.Globalization.CultureInfo]::InvariantCulture)
    }
    if ($Value -is [System.Collections.IDictionary]) {
        $entries = @(foreach ($key in @($Value.PSBase.Keys)) { (ConvertTo-Json -InputObject ([string] $key) -Compress) + ':' + (ConvertTo-BylawEvaluatorString -Value $Value[$key] -Expression $Expression -Nested) })
        return '{' + ($entries -join ',') + '}'
    }
    if ($Value -is [array]) {
        $items = @(foreach ($item in $Value) { ConvertTo-BylawEvaluatorString -Value $item -Expression $Expression -Nested })
        return '[' + ($items -join ',') + ']'
    }
    throw [System.NotSupportedException]::new("$Expression makes text of $(Format-BylawEvaluatorValue $Value), which the evaluator doesn't decide: string() is covered for text, whole numbers, objects and arrays.")
}

function ConvertTo-BylawEvaluatorIpRange {
    # An address, CIDR range or start-end range, as @{ Family; Start; End }, the first and last
    # addresses as numbers.
    param([AllowNull()] [object] $Text, [Parameter(Mandatory)] [string] $Expression)

    $message = "$Expression gives ipRangeContains() $(Format-BylawEvaluatorValue $Text), which isn't an IP address or range."
    $bad = { throw [System.NotSupportedException]::new($message) }
    if ($Text -isnot [string] -or -not $Text.Trim()) { & $bad }
    $number = {
        param([System.Net.IPAddress] $Address)
        $bytes = $Address.GetAddressBytes()
        [System.Numerics.BigInteger]::new([byte[]] (@([byte[]] $bytes)[($bytes.Length - 1)..0] + [byte] 0))
    }
    $address = $null
    $trimmed = $Text.Trim()
    if ($trimmed.Contains('/')) {
        $parts = $trimmed.Split('/')
        $prefix = 0
        if ($parts.Count -ne 2 -or -not [System.Net.IPAddress]::TryParse($parts[0], [ref] $address) -or -not [int]::TryParse($parts[1], [ref] $prefix)) { & $bad }
        $bits = $address.GetAddressBytes().Length * 8
        if ($prefix -lt 0 -or $prefix -gt $bits) { & $bad }
        $size = [System.Numerics.BigInteger]::Pow(2, $bits - $prefix)
        $start = [System.Numerics.BigInteger]::Multiply([System.Numerics.BigInteger]::Divide((& $number $address), $size), $size)
        return @{ Family = [string] $address.AddressFamily; Start = $start; End = [System.Numerics.BigInteger]::Subtract([System.Numerics.BigInteger]::Add($start, $size), [System.Numerics.BigInteger]::One) }
    }
    if ($trimmed.Contains('-')) {
        $parts = $trimmed.Split('-')
        $last = $null
        if ($parts.Count -ne 2 -or -not [System.Net.IPAddress]::TryParse($parts[0].Trim(), [ref] $address) -or -not [System.Net.IPAddress]::TryParse($parts[1].Trim(), [ref] $last) -or
            $address.AddressFamily -ne $last.AddressFamily) { & $bad }
        return @{ Family = [string] $address.AddressFamily; Start = (& $number $address); End = (& $number $last) }
    }
    if (-not [System.Net.IPAddress]::TryParse($trimmed, [ref] $address)) { & $bad }
    $value = & $number $address
    @{ Family = [string] $address.AddressFamily; Start = $value; End = $value }
}
