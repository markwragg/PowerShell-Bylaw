# ConvertTo-Bylaw's split of a policy whose AuditIfNotExists or DeployIfNotExists related resource
# type is an expression of the resource's own type, such as Community Policy's DSC policies'
# [if(equals(tolower(field('Type')), 'microsoft.compute/virtualmachines'), ...)] (ADR-0068).
# Bylaw takes the related type written out (ADR-0030), so the definition is written as a policy
# for each type its if admits, with that type's related type, and an initiative with the
# definition's name that assigns them all. Each is proved against a definition derived from the
# input; the derivation is the part the proof can't check, so it only splits what it can show
# is the same rule: an if that admits only the types it names, by type conditions it can read,
# and an expression of field('type') and nothing else that gives a type for each.

# The token the split initiative's plain JSON member IDs are scoped by, which the proof builds
# with as its definition scope (ADR-0035). The file needs a real one: see BYL6018.
$script:BylawSplitScopeToken = '{definitionScope}'

# The functions a related type expression may use besides field('type'): those that read only
# their arguments, so the type decides its value.
$script:BylawSplitPureFunctions = @(
    'concat', 'length', 'empty', 'equals', 'not', 'and', 'or', 'if', 'toLower', 'toUpper', 'true',
    'false', 'contains', 'tryGet', 'split', 'coalesce', 'indexOf', 'lastIndexOf', 'string'
)

function Get-BylawRelatedTypeSplit {
    # The split of a policy whose related type is an expression: Parts, each @{ Type; Name;
    # Definition }, then the initiative's @{ Name; Definition }, as Initiative. $null when the
    # definition isn't a policy with such a type, and Problem, saying why, when it is one that
    # can't be split.
    param(
        [Parameter(Mandatory)] [System.Collections.IDictionary] $Definition,
        [Parameter(Mandatory)] [string] $Format,
        [string] $FallbackName = ''
    )

    $properties = Get-BylawSourcePropertyBag -Definition $Definition
    if ($null -ne (Get-BylawDictionaryValue -Dictionary $properties -Key 'policyDefinitions')) {
        return $null
    }
    $rule = Get-BylawDictionaryValue -Dictionary $properties -Key 'policyRule'
    $if = Get-BylawDictionaryValue -Dictionary $rule -Key 'if'
    $details = Get-BylawDictionaryValue -Dictionary (Get-BylawDictionaryValue -Dictionary $rule -Key 'then') -Key 'details'
    $expression = Get-BylawDictionaryValue -Dictionary $details -Key 'type'
    if ($details -isnot [System.Collections.IDictionary] -or -not (Test-BylawEvaluatorExpression -Value $expression)) {
        return $null
    }
    $fail = { param([string] $Message) [pscustomobject]@{ Parts = @(); Initiative = $null; Problem = $Message } }

    $name = [string] (Get-BylawDictionaryValue -Dictionary $Definition -Key 'name')
    if (-not $name) {
        $name = $FallbackName
    }
    if (-not $name) {
        return & $fail 'it has no name for the initiative.'
    }

    # The types the if admits: each type a type condition names, kept when the if can hold for it.
    # The if must be false for any other type, so the parts cover every resource it matches.
    try {
        $named = [System.Collections.Generic.List[string]]::new()
        Get-BylawSplitTypeName -Node $if -Types $named
        $other = Select-BylawSplitTypeCondition -Node $if -Type '<another type>'
        if ($other.Constant -ne $false) {
            return & $fail "its if doesn't limit the resource to the types it names, $(Format-BylawSplitTypeList -Types $named)."
        }
        $admitted = foreach ($type in $named) {
            $pruned = Select-BylawSplitTypeCondition -Node $if -Type $type
            if ($pruned.Constant -ne $false) {
                [pscustomobject]@{ Type = $type; Condition = $pruned }
            }
        }
        $admitted = @($admitted)
    }
    catch [System.NotSupportedException] {
        return & $fail $_.Exception.Message
    }
    if ($admitted.Count -lt 2) {
        return & $fail "its if admits only $(if ($admitted.Count) { "one type, $($admitted[0].Type)" } else { 'no type' }), so there is nothing to split: write the related type in place of the expression."
    }

    # The related type for each: the expression with field('type') as the type. As Azure gives the
    # type in its own case, it must not depend on how the type is written.
    $related = @{}
    foreach ($item in $admitted) {
        try {
            $values = @($item.Type, $item.Type.ToLowerInvariant(), $item.Type.ToUpperInvariant() | ForEach-Object { Invoke-BylawSplitTypeExpression -Expression $expression -Type $_ })
        }
        catch [System.NotSupportedException] {
            return & $fail $_.Exception.Message
        }
        $value = $values[0]
        if ($value -isnot [string] -or -not $value -or (Test-BylawEvaluatorExpression -Value $value)) {
            return & $fail "the expression doesn't give a resource type for $($item.Type)."
        }
        if (@($values | Where-Object { -not [string]::Equals($_, $value, [System.StringComparison]::Ordinal) }).Count -gt 0) {
            return & $fail "the type it gives for $($item.Type) depends on how the type is written, which Azure may write in another case."
        }
        $related[$item.Type] = $value
    }

    # A name for each part: the definition's, and the type's last segment, or its provider and
    # last segment when two types share one, such as Microsoft.Compute/virtualMachines and
    # Microsoft.ClassicCompute/virtualMachines.
    $suffix = @{}
    $last = @($admitted | ForEach-Object { $_.Type.Split('/')[-1].ToLowerInvariant() })
    for ($index = 0; $index -lt $admitted.Count; $index++) {
        $type = $admitted[$index].Type
        $suffix[$type] = if (@($last | Where-Object { $_ -eq $last[$index] }).Count -gt 1) {
            "$($type.Split('/')[0].Split('.')[-1].ToLowerInvariant())-$($last[$index])"
        }
        else {
            $last[$index]
        }
    }
    if (@($suffix.Values | Select-Object -Unique).Count -lt $suffix.Count) {
        return & $fail "two of its types, $(Format-BylawSplitTypeList -Types $admitted.Type), would give their policies the same name."
    }
    $displayName = [string] (Get-BylawDictionaryValue -Dictionary $properties -Key 'displayName')
    $parts = [System.Collections.Generic.List[object]]::new()
    foreach ($item in $admitted) {
        $partName = "$name-$($suffix[$item.Type])"
        $problem = Get-BylawNameProblem -Name $partName
        if ($problem) {
            return & $fail "the policy for $($item.Type) would be named '$partName', which $problem."
        }
        $partDisplayName = if ($displayName) { "$displayName ($($item.Type))" } else { '' }
        if ($partDisplayName.Length -gt 128) {
            return & $fail "the policy for $($item.Type) would have a display name over Azure's 128 characters, '$partDisplayName'."
        }
        # A copy of the input, with this type's if and related type.
        $copy = ConvertFrom-BylawJson -Json (ConvertTo-BylawJson -InputObject $Definition)
        $copyProperties = Get-BylawSourcePropertyBag -Definition $copy
        Edit-BylawSplitValue -Dictionary $copy -Key 'name' -Value $partName
        if ($partDisplayName) {
            Edit-BylawSplitValue -Dictionary $copyProperties -Key 'displayName' -Value $partDisplayName
        }
        $copyRule = Get-BylawDictionaryValue -Dictionary $copyProperties -Key 'policyRule'
        Edit-BylawSplitValue -Dictionary $copyRule -Key 'if' -Value (Get-BylawSplitIf -Type $item.Type -Condition $item.Condition)
        $copyDetails = Get-BylawDictionaryValue -Dictionary (Get-BylawDictionaryValue -Dictionary $copyRule -Key 'then') -Key 'details'
        Edit-BylawSplitValue -Dictionary $copyDetails -Key 'type' -Value $related[$item.Type]
        $parts.Add([pscustomobject]@{ Type = $item.Type; Name = $partName; ReferenceId = $suffix[$item.Type]; Definition = $copy })
    }

    [pscustomobject]@{
        Parts      = $parts.ToArray()
        Initiative = [pscustomobject]@{ Name = $name; Definition = (Get-BylawSplitInitiative -Name $name -Properties $properties -Parts $parts -Format $Format) }
        Problem    = $null
    }
}

function ConvertTo-BylawSplitPolicySource {
    # One file for a split (ADR-0068): each part's Policy, then the Initiative, from
    # ConvertTo-BylawPolicySource, with what ConvertTo-Bylaw needs as that returns it, and Parts,
    # each block's name and the definition it is proved against.
    param(
        [Parameter(Mandatory)] [object] $Split,
        [Parameter(Mandatory)] [BylawAliasSnapshot] $Snapshot,
        [Parameter(Mandatory)] [string] $Format,
        [string] $Source = ''
    )

    $blocks = @(@($Split.Parts) + @($Split.Initiative))
    $result = [pscustomobject]@{ Name = $Split.Initiative.Name; Script = $null; EscapeHatch = 0; Problem = $null; UnknownType = $false; NameFromFile = $false; ModeMissing = $false; Templates = [ordered]@{}; ReferenceIds = [ordered]@{}; DefinitionScope = $null; ScopedMembers = 0; Body = $null; Parts = [ordered]@{} }
    $scripts = [System.Collections.Generic.List[string]]::new()
    foreach ($block in $blocks) {
        $converted = ConvertTo-BylawPolicySource -Definition $block.Definition -Snapshot $Snapshot -Format $Format -Source $Source
        if ($converted.Problem) {
            $result.Problem = $converted.Problem
            return $result
        }
        # The comment naming the source once, at the top of the file.
        $text = if ($scripts.Count -eq 0) { $converted.Script } else { ($converted.Script -split "`n", 2)[1] }
        $scripts.Add($text)
        $result.EscapeHatch += $converted.EscapeHatch
        $result.UnknownType = $result.UnknownType -or $converted.UnknownType
        $result.ModeMissing = $result.ModeMissing -or $converted.ModeMissing
        foreach ($relative in $converted.Templates.PSBase.Keys) {
            $result.Templates[$relative] = $converted.Templates[$relative]
        }
        if ($converted.DefinitionScope) {
            $result.DefinitionScope = $converted.DefinitionScope
        }
        $result.Parts[$block.Name] = $block.Definition
    }
    $result.Script = $scripts -join "`n"
    $result
}

function Format-BylawSplitTypeList {
    param([AllowEmptyCollection()] [string[]] $Types)
    if (@($Types).Count -eq 0) { return 'none' }
    @($Types) -join ', '
}

function Edit-BylawSplitValue {
    # Sets a key matched ignoring case, keeping the input's spelling, or adds it.
    param([Parameter(Mandatory)] [System.Collections.IDictionary] $Dictionary, [Parameter(Mandatory)] [string] $Key, [AllowNull()] [object] $Value)

    $existing = @($Dictionary.PSBase.Keys | Where-Object { [string]::Equals([string] $_, $Key, [System.StringComparison]::OrdinalIgnoreCase) })
    $Dictionary[$(if ($existing.Count) { $existing[0] } else { $Key })] = $Value
}

function Test-BylawSplitTypeField {
    # Whether a condition tests field 'type'.
    param([AllowNull()] [object] $Node)
    $field = Get-BylawDictionaryValue -Dictionary $Node -Key 'field'
    $field -is [string] -and [string]::Equals($field, 'type', [System.StringComparison]::OrdinalIgnoreCase)
}

function Test-BylawSplitMentionsType {
    # Whether anything in a condition reads the resource's type: a type condition, or field('type')
    # in an expression.
    param([AllowNull()] [object] $Node)

    if ($Node -is [string]) {
        return $Node -match "(?i)field\(\s*'type'\s*\)"
    }
    if ($Node -is [System.Collections.IDictionary]) {
        if (Test-BylawSplitTypeField -Node $Node) {
            return $true
        }
        foreach ($key in @($Node.PSBase.Keys)) {
            if (Test-BylawSplitMentionsType -Node $Node[$key]) {
                return $true
            }
        }
        return $false
    }
    if ($Node -is [System.Collections.IList]) {
        foreach ($item in $Node) {
            if (Test-BylawSplitMentionsType -Node $item) {
                return $true
            }
        }
    }
    $false
}

function Get-BylawSplitTypeOperand {
    # A type condition's operator and its types, as written: equals with one, in with a list.
    # Throws NotSupportedException for any other.
    param([Parameter(Mandatory)] [System.Collections.IDictionary] $Node)

    $operators = @($Node.PSBase.Keys | Where-Object { -not [string]::Equals([string] $_, 'field', [System.StringComparison]::OrdinalIgnoreCase) })
    if ($operators.Count -eq 1) {
        $operator = [string] $operators[0]
        $value = $Node[$operators[0]]
        if ($operator -ieq 'equals' -and $value -is [string] -and -not (Test-BylawEvaluatorExpression -Value $value)) {
            return , @($value)
        }
        if ($operator -ieq 'in' -and $value -is [System.Collections.IList] -and @($value | Where-Object { $_ -isnot [string] -or (Test-BylawEvaluatorExpression -Value $_) }).Count -eq 0) {
            return , @($value)
        }
    }
    throw [System.NotSupportedException]::new("its if tests the type with $(ConvertTo-Json -InputObject $Node -Depth 20 -Compress), where only equals or in with types written out can be split by.")
}

function Get-BylawSplitTypeName {
    # Each type the if's type conditions name, once each, in order.
    param([AllowNull()] [object] $Node, [Parameter(Mandatory)] [AllowEmptyCollection()] [System.Collections.Generic.List[string]] $Types)

    if ($Node -is [System.Collections.IDictionary]) {
        if (Test-BylawSplitTypeField -Node $Node) {
            foreach ($type in (Get-BylawSplitTypeOperand -Node $Node)) {
                if (-not @($Types | Where-Object { [string]::Equals($_, $type, [System.StringComparison]::OrdinalIgnoreCase) }).Count) {
                    $Types.Add($type)
                }
            }
            return
        }
        foreach ($key in @($Node.PSBase.Keys)) {
            Get-BylawSplitTypeName -Node $Node[$key] -Types $Types
        }
    }
    elseif ($Node -is [System.Collections.IList]) {
        foreach ($item in $Node) {
            Get-BylawSplitTypeName -Node $item -Types $Types
        }
    }
}

function Select-BylawSplitTypeCondition {
    # The condition for a resource of Type: Constant $true or $false when it decides alone, or
    # Node, what is left of it once its type conditions are decided. Throws NotSupportedException
    # where the type is read in a way that can't be decided, such as in not, a count or a value.
    param([AllowNull()] [object] $Node, [Parameter(Mandatory)] [string] $Type)

    if ($Node -isnot [System.Collections.IDictionary]) {
        throw [System.NotSupportedException]::new('its if has a condition that isn''t an object.')
    }
    if (Test-BylawSplitTypeField -Node $Node) {
        $match = @((Get-BylawSplitTypeOperand -Node $Node) | Where-Object { [string]::Equals($_, $Type, [System.StringComparison]::OrdinalIgnoreCase) }).Count -gt 0
        return [pscustomobject]@{ Constant = $match; Node = $null }
    }
    foreach ($group in 'allOf', 'anyOf') {
        $list = Get-BylawDictionaryValue -Dictionary $Node -Key $group
        if ($null -eq $list -or $Node.Count -ne 1) {
            continue
        }
        if (-not (Test-BylawSplitMentionsType -Node $list)) {
            return [pscustomobject]@{ Constant = $null; Node = $Node }
        }
        # allOf is false when one part is, and anyOf true; the parts that decide nothing are kept.
        $decisive = $group -eq 'anyOf'
        $kept = [System.Collections.Generic.List[object]]::new()
        foreach ($child in @($list)) {
            $selected = Select-BylawSplitTypeCondition -Node $child -Type $Type
            if ($selected.Constant -eq $decisive) {
                return [pscustomobject]@{ Constant = $decisive; Node = $null }
            }
            if ($null -eq $selected.Constant) {
                $kept.Add($selected.Node)
            }
        }
        if ($kept.Count -eq 0) {
            return [pscustomobject]@{ Constant = -not $decisive; Node = $null }
        }
        if ($kept.Count -eq 1) {
            return [pscustomobject]@{ Constant = $null; Node = $kept[0] }
        }
        return [pscustomobject]@{ Constant = $null; Node = [ordered]@{ $group = $kept.ToArray() } }
    }
    if (Test-BylawSplitMentionsType -Node $Node) {
        throw [System.NotSupportedException]::new("its if reads the type in $(ConvertTo-Json -InputObject $Node -Depth 20 -Compress), which can't be split by.")
    }
    [pscustomobject]@{ Constant = $null; Node = $Node }
}

function Get-BylawSplitIf {
    # The if for one type: its type condition, then what is left of the input's if for it.
    param([Parameter(Mandatory)] [string] $Type, [Parameter(Mandatory)] [object] $Condition)

    $typeCondition = [ordered]@{ field = 'type'; equals = $Type }
    if ($Condition.Constant -eq $true) {
        return $typeCondition
    }
    $rest = $Condition.Node
    $allOf = Get-BylawDictionaryValue -Dictionary $rest -Key 'allOf'
    $conjuncts = if ($null -ne $allOf -and $rest.Count -eq 1) { @($allOf) } else { @($rest) }
    [ordered]@{ allOf = @(@($typeCondition) + $conjuncts) }
}

function Invoke-BylawSplitTypeExpression {
    # The value of a related type expression for a resource of Type: field('type') is the type,
    # and anything else it reads, such as a parameter or another field, throws
    # NotSupportedException, since the type alone must decide it.
    param([Parameter(Mandatory)] [string] $Expression, [Parameter(Mandatory)] [string] $Type)

    $parser = @{ Text = $Expression.Substring(1, $Expression.Length - 2); Position = 0 }
    $tree = Read-BylawEvaluatorExpressionNode -Parser $parser
    Skip-BylawEvaluatorSpace -Parser $parser
    if ($parser.Position -lt $parser.Text.Length) {
        throw [System.NotSupportedException]::new("its related type expression, $Expression, couldn't be read.")
    }
    $substituted = ConvertTo-BylawSplitTypeNode -Node $tree -Type $Type -Expression $Expression
    try {
        Invoke-BylawEvaluatorExpressionNode -Node $substituted -Context @{ Parameters = @{} } -Expression $Expression
    }
    catch [System.NotSupportedException] {
        throw [System.NotSupportedException]::new("its related type expression, $Expression, can't be evaluated: $($_.Exception.Message)")
    }
}

function ConvertTo-BylawSplitTypeNode {
    # An expression tree with field('type') replaced by Type. Throws NotSupportedException for a
    # call that reads anything else.
    param([Parameter(Mandatory)] [hashtable] $Node, [Parameter(Mandatory)] [string] $Type, [Parameter(Mandatory)] [string] $Expression)

    switch ($Node.Kind) {
        'Literal' { return $Node }
        'Member' { return @{ Kind = 'Member'; Target = (ConvertTo-BylawSplitTypeNode -Node $Node.Target -Type $Type -Expression $Expression); Name = $Node.Name } }
        'Index' { return @{ Kind = 'Index'; Target = (ConvertTo-BylawSplitTypeNode -Node $Node.Target -Type $Type -Expression $Expression); Index = (ConvertTo-BylawSplitTypeNode -Node $Node.Index -Type $Type -Expression $Expression) } }
    }
    $arguments = @($Node.Arguments)
    if ($Node.Name -ieq 'field') {
        if ($arguments.Count -eq 1 -and $arguments[0].Kind -eq 'Literal' -and $arguments[0].Value -is [string] -and $arguments[0].Value -ieq 'type') {
            return @{ Kind = 'Literal'; Value = $Type }
        }
        throw [System.NotSupportedException]::new("its related type expression, $Expression, reads a field other than the type.")
    }
    if (-not @($script:BylawSplitPureFunctions | Where-Object { $_ -ieq $Node.Name }).Count) {
        throw [System.NotSupportedException]::new("its related type expression, $Expression, uses $($Node.Name)(), so the type alone doesn't decide it.")
    }
    @{ Kind = 'Call'; Name = $Node.Name; Arguments = @($arguments | ForEach-Object { ConvertTo-BylawSplitTypeNode -Node $_ -Type $Type -Expression $Expression }) }
}

function Get-BylawSplitInitiative {
    # The initiative the parts are assigned by: the definition's name, display name, description,
    # metadata and parameters, and each part as a member passed every parameter. In EPAC a member
    # is named by policyDefinitionName; in plain JSON by an ID scoped by a token, which the proof
    # builds with as its definition scope (ADR-0035).
    param(
        [Parameter(Mandatory)] [string] $Name,
        [Parameter(Mandatory)] [System.Collections.IDictionary] $Properties,
        [Parameter(Mandatory)] [object[]] $Parts,
        [Parameter(Mandatory)] [string] $Format
    )

    $copy = ConvertFrom-BylawJson -Json (ConvertTo-BylawJson -InputObject $Properties)
    $setProperties = [ordered]@{}
    foreach ($key in 'displayName', 'description', 'metadata', 'parameters') {
        $value = Get-BylawDictionaryValue -Dictionary $copy -Key $key
        if ($null -ne $value) {
            $setProperties[$key] = $value
        }
    }
    $parameterNames = @(if ($setProperties.Contains('parameters')) { $setProperties['parameters'].PSBase.Keys })
    $setProperties['policyDefinitions'] = @(foreach ($part in $Parts) {
            $member = [ordered]@{ policyDefinitionReferenceId = $part.ReferenceId }
            if ($Format -eq 'Epac') {
                $member['policyDefinitionName'] = $part.Name
            }
            else {
                $member['policyDefinitionId'] = "$script:BylawSplitScopeToken/providers/Microsoft.Authorization/policyDefinitions/$($part.Name)"
            }
            if ($parameterNames.Count) {
                $values = [ordered]@{}
                foreach ($parameterName in $parameterNames) {
                    $values[[string] $parameterName] = [ordered]@{ value = "[parameters('$parameterName')]" }
                }
                $member['parameters'] = $values
            }
            $member
        })
    $initiative = [ordered]@{}
    if ($Format -eq 'Epac') {
        $initiative['$schema'] = $script:BylawEpacSetSchemaUrl
    }
    $initiative['name'] = $Name
    $initiative['properties'] = $setProperties
    $initiative
}
