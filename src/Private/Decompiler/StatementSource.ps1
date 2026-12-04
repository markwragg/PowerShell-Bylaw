# The decompiler (ADR-0039): conditions written as statements. A violation becomes Field ... |
# Must in its compliant form, with the missing-field guards of ADR-0004 recognised by the same rules
# the compiler uses to add them; [*] conditions become Each or Count; anything else is Condition
# (ADR-0040).

# The Must operator for each compliant Azure operator, and whether it needs -Not.
$script:BylawDecompileOperators = @{
    equals                = @('Be', $false)
    notEquals             = @('Be', $true)
    in                    = @('BeIn', $false)
    notIn                 = @('BeIn', $true)
    like                  = @('BeLike', $false)
    notLike               = @('BeLike', $true)
    matchInsensitively    = @('Match', $false)
    notMatchInsensitively = @('Match', $true)
    match                 = @('MatchCase', $false)
    notMatch              = @('MatchCase', $true)
    contains              = @('ContainText', $false)
    notContains           = @('ContainText', $true)
    containsKey           = @('ContainKey', $false)
    notContainsKey        = @('ContainKey', $true)
    greater               = @('BeGreaterThan', $false)
    greaterOrEquals       = @('BeGreaterOrEqual', $false)
    less                  = @('BeLessThan', $false)
    lessOrEquals          = @('BeLessOrEqual', $false)
}

function Test-BylawTypeCondition {
    # True for { field: type, equals: '<type>' }, with a type, not an expression such as a
    # parameter, which Resource can't take.
    param([AllowNull()] [object] $Condition)

    $value = Get-BylawDictionaryValue -Dictionary $Condition -Key 'equals'
    $Condition -is [System.Collections.IDictionary] -and @($Condition.Keys).Count -eq 2 -and
    [string] (Get-BylawDictionaryValue -Dictionary $Condition -Key 'field') -eq 'type' -and
    $value -is [string] -and $value.Contains('/') -and -not $value.StartsWith('[')
}

function Test-BylawGroupCondition {
    param([AllowNull()] [object] $Condition, [Parameter(Mandatory)] [string] $Kind)

    $Condition -is [System.Collections.IDictionary] -and @($Condition.Keys).Count -eq 1 -and $null -ne (Get-BylawDictionaryValue -Dictionary $Condition -Key $Kind)
}

function Get-BylawLeafCondition {
    # A field or value condition's parts: Subject ('field' or 'value'), the subject, the canonical
    # operator and the value. $null for anything else.
    param([AllowNull()] [object] $Condition)

    if ($Condition -isnot [System.Collections.IDictionary] -or @($Condition.Keys).Count -ne 2) {
        return $null
    }
    foreach ($subject in 'field', 'value') {
        $subjectKey = @($Condition.Keys) | Where-Object { [string] $_ -eq $subject } | Select-Object -First 1
        if ($null -eq $subjectKey) {
            continue
        }
        $operatorKey = @($Condition.Keys) | Where-Object { [string] $_ -ne $subject } | Select-Object -First 1
        $operator = [BylawOperator]::Canonical([string] $operatorKey)
        if (-not $operator) {
            return $null
        }
        return [pscustomobject]@{ Subject = $subject; Target = $Condition[$subjectKey]; Operator = $operator; Value = $Condition[$operatorKey] }
    }
    $null
}

function Get-BylawGuardPattern {
    # A missing-field guard as Bylaw writes one (ADR-0004): anyOf[ exists:false, C ] or
    # allOf[ exists:true, C ] on the same field. Returns Leaf (C) and Exists, or $null.
    param([AllowNull()] [object] $Condition)

    foreach ($kind in 'anyOf', 'allOf') {
        if (-not (Test-BylawGroupCondition -Condition $Condition -Kind $kind)) {
            continue
        }
        $children = (Get-BylawDictionaryValue -Dictionary $Condition -Key $kind)
        if ($children.Count -ne 2) {
            return $null
        }
        $guard = Get-BylawLeafCondition -Condition $children[0]
        $leaf = Get-BylawLeafCondition -Condition $children[1]
        if ($null -eq $guard -or $null -eq $leaf -or $guard.Subject -ne 'field' -or $leaf.Subject -ne 'field' -or $guard.Operator -ne 'exists' -or $leaf.Operator -eq 'exists') {
            return $null
        }
        if (-not [string]::Equals([string] $guard.Target, [string] $leaf.Target, [System.StringComparison]::OrdinalIgnoreCase)) {
            return $null
        }
        $exists = if ($guard.Value -is [bool]) { $guard.Value } else { [string] $guard.Value -eq 'true' }
        $expected = $kind -eq 'allOf'
        if ($exists -ne $expected) {
            return $null
        }
        return [pscustomobject]@{ Leaf = $leaf; Exists = $exists }
    }
    $null
}

function Get-BylawViolationStatement {
    # The statements of a Require: those whose violation is Condition, or with -Compliance (an
    # existence condition, ADR-0030) those whose compliant form is Condition. Container is And
    # (Require, Each and AllOf bodies, whose statements must all hold) or Or (an AnyOf body).
    param(
        [Parameter(Mandatory)] [AllowNull()] [object] $Condition,
        [Parameter(Mandatory)] [pscustomobject] $Context,
        [AllowNull()] [string] $ArrayAlias,
        [Parameter(Mandatory)] [bool] $InEach,
        [Parameter(Mandatory)] [ValidateSet('And', 'Or')] [string] $Container,
        [switch] $Compliance
    )

    $form = if ($Compliance) { 'Compliant' } else { 'Violation' }
    $recurse = @{ Context = $Context; ArrayAlias = $ArrayAlias; InEach = $InEach; Compliance = $Compliance }
    $guard = Get-BylawGuardPattern -Condition $Condition
    if ($null -ne $guard) {
        $statement = Get-BylawMustStatement -Leaf $guard.Leaf -Context $Context -ArrayAlias $ArrayAlias -InEach $InEach -Guard $(if ($guard.Exists) { 'ExistsTrue' } else { 'ExistsFalse' }) -Compliance:$Compliance
        if ($statement) {
            return $statement
        }
        # A guard no Must statement compiles to: it is still a group of two field conditions, so
        # its parts are written on their own below.
    }
    # Statements in an And body all hold: their violations combine with anyOf, their compliant
    # forms with allOf. The other group is an AnyOf of alternatives; inside one, the first group
    # is an AllOf.
    $andGroup = if ($Compliance) { 'allOf' } else { 'anyOf' }
    $orGroup = if ($Compliance) { 'anyOf' } else { 'allOf' }
    if ($Container -eq 'And' -and (Test-BylawGroupCondition -Condition $Condition -Kind $andGroup)) {
        foreach ($child in (Get-BylawDictionaryValue -Dictionary $Condition -Key $andGroup)) {
            Get-BylawViolationStatement -Condition $child -Container 'And' @recurse
        }
        return
    }
    if (Test-BylawGroupCondition -Condition $Condition -Kind $orGroup) {
        $body = foreach ($child in (Get-BylawDictionaryValue -Dictionary $Condition -Key $orGroup)) {
            Get-BylawViolationStatement -Condition $child -Container 'Or' @recurse
        }
        return Format-BylawBlock -Header 'AnyOf' -Body @($body)
    }
    if ($Container -eq 'Or' -and (Test-BylawGroupCondition -Condition $Condition -Kind $andGroup)) {
        $body = foreach ($child in (Get-BylawDictionaryValue -Dictionary $Condition -Key $andGroup)) {
            Get-BylawViolationStatement -Condition $child -Container 'And' @recurse
        }
        return Format-BylawBlock -Header 'AllOf' -Body @($body)
    }

    $count = Get-BylawDictionaryValue -Dictionary $Condition -Key 'count'
    if ($count -is [System.Collections.IDictionary] -and @($Condition.Keys).Count -eq 2) {
        $each = Get-BylawEachStatement -Condition $Condition -Context $Context -ArrayAlias $ArrayAlias -Compliance:$Compliance
        if ($each) {
            return $each
        }
        $counted = Get-BylawCountStatement -Condition $Condition -Context $Context -ArrayAlias $ArrayAlias -Invert (-not $Compliance)
        if ($counted) {
            return $counted
        }
        return Get-BylawRawConditionSource -Condition $Condition -Context $Context -Form $form
    }

    $leaf = Get-BylawLeafCondition -Condition $Condition
    if ($null -ne $leaf) {
        $statement = Get-BylawMustStatement -Leaf $leaf -Context $Context -ArrayAlias $ArrayAlias -InEach $InEach -Guard 'None' -Compliance:$Compliance
        if ($statement) {
            return $statement
        }
    }
    Get-BylawRawConditionSource -Condition $Condition -Context $Context -Form $form
}

function Get-BylawMustStatement {
    # 'subject | Must ...' whose violation (or with -Compliance, compliant form), with the guards
    # Bylaw adds, is exactly the leaf with the given guard; or $null when no Must statement compiles
    # to it.
    param(
        [Parameter(Mandatory)] [object] $Leaf,
        [Parameter(Mandatory)] [pscustomobject] $Context,
        [AllowNull()] [string] $ArrayAlias,
        [Parameter(Mandatory)] [bool] $InEach,
        [Parameter(Mandatory)] [ValidateSet('None', 'ExistsFalse', 'ExistsTrue')] [string] $Guard,
        [switch] $Compliance
    )

    # Inside Each, the language can't test a value yet (BYL1024), so it is written with Condition.
    if ($Leaf.Subject -eq 'value' -and $ArrayAlias) {
        return $null
    }
    $subject = Get-BylawSubjectSource -Leaf $Leaf -Context $Context -ArrayAlias $ArrayAlias
    if ($null -eq $subject) {
        return $null
    }
    if ($Leaf.Operator -eq 'exists') {
        if ($Guard -ne 'None' -or $subject.Kind -ne 'Field') {
            return $null
        }
        $exists = if ($Leaf.Value -is [bool]) { $Leaf.Value } elseif ([string] $Leaf.Value -in 'true', 'false') { [bool]::Parse([string] $Leaf.Value) } else { return $null }
        # A violation exists:true is the compliant -Not -Exist, and the reverse; a compliant form
        # is as written.
        $present = if ($Compliance) { $exists } else { -not $exists }
        $not = if ($present) { '' } else { '-Not ' }
        return "$($subject.Text) | Must $not-Exist"
    }

    $compliant = if ($Compliance) { $Leaf.Operator } else { Get-BylawInverseOperator -Operator $Leaf.Operator }
    $falseOnMissing = Test-BylawFalseOnMissing -Operator $Leaf.Operator -Value $null
    # A guard that changes nothing, as in ALZ's allOf[ exists: true, less ], where less is already
    # false on a missing field, or anyOf[ exists: false, notEquals ], where notEquals is already
    # true: the condition alone is the same (ADR-0004), so it is written as if unguarded, and the
    # comparison proves the two equivalent (ADR-0041).
    if (($Guard -eq 'ExistsTrue' -and $falseOnMissing) -or ($Guard -eq 'ExistsFalse' -and -not $falseOnMissing)) {
        $Guard = 'None'
    }
    # Expressions and Element are never guarded; fields are, by ADR-0004's rules. Find the mode
    # whose guard is the one the JSON has. Inside Each, statements are always violations.
    $mode = ''
    # A field every resource has, such as type, is never missing: the compiler writes no guard for
    # it, so it takes neither -IfPresent nor -Strict.
    $alwaysPresent = $subject.Kind -eq 'Field' -and -not $subject.IsElement -and (Test-BylawAlwaysPresentField -Name ([string] $Leaf.Target))
    if ($subject.Kind -ne 'Field' -or $subject.IsElement -or $alwaysPresent) {
        if ($Guard -ne 'None') {
            return $null
        }
    }
    elseif ($Compliance -and -not $InEach) {
        # Strict: allOf[ exists:true, P ] when P is true on a missing field; -IfPresent:
        # anyOf[ exists:false, P ] when P is false on one.
        $mode = switch ($Guard) {
            'ExistsTrue' { if (-not $falseOnMissing) { '' } else { $null } }
            'ExistsFalse' { if ($falseOnMissing) { ' -IfPresent' } else { $null } }
            'None' { if ($falseOnMissing) { '' } else { ' -IfPresent' } }
        }
    }
    else {
        $strictWord = if ($InEach) { ' -Strict' } else { '' }
        $lenientWord = if ($InEach) { '' } else { ' -IfPresent' }
        $mode = switch ($Guard) {
            'ExistsFalse' { if ($falseOnMissing) { $strictWord } else { $null } }
            'ExistsTrue' { if (-not $falseOnMissing) { $lenientWord } else { $null } }
            'None' { if ($falseOnMissing) { $lenientWord } else { $strictWord } }
        }
    }
    if ($null -eq $mode) {
        return $null
    }
    $operator, $negated = $script:BylawDecompileOperators[$compliant]
    $value = ConvertTo-BylawSourceValue -Value $Leaf.Value -Context $Context -InWhere $false
    $not = if ($negated) { '-Not ' } else { '' }
    "$($subject.Text) | Must $not-$operator $value$mode"
}

function Get-BylawSubjectSource {
    # What a Must statement tests: Field, Tag or Element for a field condition, or Param, Arm or
    # ResourceGroupTag for a value condition. Returns Kind, Text and IsElement, or $null when the
    # language can't name it.
    param([Parameter(Mandatory)] [object] $Leaf, [Parameter(Mandatory)] [pscustomobject] $Context, [AllowNull()] [string] $ArrayAlias, [bool] $InWhere = $false, [string] $CurrentArray = '')

    if ($Leaf.Subject -eq 'value') {
        $text = ConvertTo-BylawSourceValue -Value $Leaf.Target -Context $Context -InWhere $InWhere -CurrentArray $CurrentArray -SubjectOnly
        if ($null -eq $text) {
            return $null
        }
        # Without the brackets that make it a value: 'Param X', not '(Param X)'.
        return [pscustomobject]@{ Kind = 'Value'; Text = $text.Substring(1, $text.Length - 2); IsElement = $false }
    }
    $field = ConvertTo-BylawFieldSource -Name ([string] $Leaf.Target) -Context $Context -ArrayAlias $ArrayAlias -AllowResource:$InWhere
    if ($null -eq $field) {
        return $null
    }
    [pscustomobject]@{ Kind = 'Field'; Text = $field.Text; IsElement = $field.IsElement }
}

# A tag named by a parameter, [concat('tags[', parameters('tagName'), ']')], spaced or not, as
# Community Policy writes it both ways.
$script:BylawTagParameterField = "^\[concat\(\s*'tags\[',\s*parameters\(\s*'([^']+)'\s*\)\s*,\s*'\]'\s*\)\]$"

function ConvertTo-BylawFieldSource {
    # Field, Tag or Element for a field name, in the shortest form that resolves back to it; $null
    # when it needs Condition: a [*] field outside its array, or a name that is an expression.
    # With -AllowResource, in a -Where, a field not under the array is the resource's: Field
    # <name> -Resource, or Tag, which always names the resource's tag (ADR-0032).
    param([Parameter(Mandatory)] [string] $Name, [Parameter(Mandatory)] [pscustomobject] $Context, [AllowNull()] [string] $ArrayAlias, [switch] $AllowResource)

    if ($ArrayAlias) {
        if ([string]::Equals($Name, $ArrayAlias, [System.StringComparison]::OrdinalIgnoreCase)) {
            return [pscustomobject]@{ Text = 'Element'; IsElement = $true }
        }
        $prefix = "$ArrayAlias."
        if (-not $Name.StartsWith($prefix, [System.StringComparison]::OrdinalIgnoreCase)) {
            if (-not $AllowResource -or $Name.Contains('[*]')) {
                return $null
            }
            $field = ConvertTo-BylawFieldSource -Name $Name -Context $Context -ArrayAlias $null
            if ($null -ne $field -and $field.Text.StartsWith('Field ')) {
                $field.Text += ' -Resource'
            }
            return $field
        }
        $relative = $Name.Substring($prefix.Length)
        if ($relative.Contains('[*]')) {
            return $null
        }
        $known = $Context.Snapshot.FindAlias($Name)
        $allow = if ($known) { '' } else { ' -AllowUnknownAlias' }
        return [pscustomobject]@{ Text = "Field $(ConvertTo-BylawSourceWord -Text $relative)$allow"; IsElement = $false }
    }
    if ($Name.StartsWith('[') -or $Name.Contains('[*]')) {
        if ($Name -match $script:BylawTagParameterField) {
            $dsl = $Context.ParameterMap[$Matches[1]]
            if ($dsl) {
                return [pscustomobject]@{ Text = "Tag (Param $dsl)"; IsElement = $false }
            }
        }
        return $null
    }
    if ($Name -match "^tags\['([^'\[\]]+)'\]$" -or $Name -match '^tags\[([^''\[\]]+)\]$' -or $Name -match '^tags\.([A-Za-z0-9_-]+)$') {
        return [pscustomobject]@{ Text = "Tag $(ConvertTo-BylawSourceWord -Text $Matches[1])"; IsElement = $false }
    }
    $reserved = Get-BylawReservedField -Name $Name
    if ($reserved) {
        return [pscustomobject]@{ Text = "Field $(ConvertTo-BylawSourceWord -Text $reserved)"; IsElement = $false }
    }
    if (-not $Name.Contains('/')) {
        return $null
    }
    $known = $Context.Snapshot.FindAlias($Name)
    if (-not $known) {
        return [pscustomobject]@{ Text = "Field $(ConvertTo-BylawSourceWord -Text $Name) -AllowUnknownAlias"; IsElement = $false }
    }
    # Short when it resolves back to the same alias: Field tries <type>/<name> first, after the
    # reserved fields, so extensions/type stays in full.
    $short = Get-BylawShortAliasSource -Alias $known -Context $Context
    if ($short -and -not (Get-BylawReservedField -Name $short)) {
        return [pscustomobject]@{ Text = "Field $(ConvertTo-BylawSourceWord -Text $short)"; IsElement = $false }
    }
    # In full as the input spells it: the compiler keeps its type segments (ADR-0008).
    [pscustomobject]@{ Text = "Field $(ConvertTo-BylawSourceWord -Text $Name)"; IsElement = $false }
}

function Get-BylawEachStatement {
    # Each path[*] { ... } for count(field: path[*], where: W) greater 0, when W is the violation
    # of statements Bylaw can write for the element; $null otherwise.
    # With -Compliance, the compliant form: count(...) equals 0 (ADR-0030).
    param([Parameter(Mandatory)] [System.Collections.IDictionary] $Condition, [Parameter(Mandatory)] [pscustomobject] $Context, [AllowNull()] [string] $ArrayAlias, [switch] $Compliance)

    $count = Get-BylawDictionaryValue -Dictionary $Condition -Key 'count'
    $greater = Get-BylawDictionaryValue -Dictionary $Condition -Key $(if ($Compliance) { 'equals' } else { 'greater' })
    $field = Get-BylawDictionaryValue -Dictionary $count -Key 'field'
    $where = Get-BylawDictionaryValue -Dictionary $count -Key 'where'
    $isZero = ($greater -is [long] -or $greater -is [int]) -and $greater -eq 0
    if ($null -eq $field -or $null -eq $where -or -not $isZero -or @($count.Keys).Count -ne 2) {
        return $null
    }
    $path = ConvertTo-BylawArrayPathSource -Name ([string] $field) -Context $Context -ArrayAlias $ArrayAlias
    if ($null -eq $path) {
        return $null
    }
    $before = $Context.EscapeHatch
    # Each -Where: the conjuncts that select elements, as written, and the requirement (ADR-0049).
    $split = Split-BylawEachWhere -Where $where
    if ($null -ne $split -and $split.Requirement.Count -eq 0) {
        # Every conjunct selects: Count -Where { ... } | Must -Be 0 reads as written.
        return $null
    }
    if ($null -ne $split) {
        $selection = @(foreach ($conjunct in $split.Selection) {
                Get-BylawSelectionStatement -Condition $conjunct -Context $Context -ArrayAlias ([string] $field) -InWhere $true -CurrentArray ([string] $field)
            })
        $requirement = if ($split.Requirement.Count -eq 1) { $split.Requirement[0] } else { [ordered]@{ allOf = @($split.Requirement) } }
        $body = @(Get-BylawViolationStatement -Condition $requirement -Context $Context -ArrayAlias ([string] $field) -InEach $true -Container 'And')
        if ($Context.EscapeHatch -eq $before) {
            $lines = @(Format-BylawBlock -Header "Each $path -Where" -Body $selection)
            $block = @(Format-BylawBlock -Header 'Requirement' -Body $body)
            $lines[$lines.Count - 1] = '} {'
            return @($lines) + @($block | Select-Object -Skip 1)
        }
        # Only clearer when both blocks are the language's own: write it as before.
        $Context.EscapeHatch = $before
    }
    $body = @(Get-BylawViolationStatement -Condition $where -Context $Context -ArrayAlias ([string] $field) -InEach $true -Container 'And')
    if ($Context.EscapeHatch -ne $before) {
        # Each is only clearer than Count when its statements are the language's own.
        $Context.EscapeHatch = $before
        return $null
    }
    Format-BylawBlock -Header "Each $path" -Body $body
}

function Split-BylawEachWhere {
    # The conjuncts of a count's where that select elements, and the rest, the requirement
    # (ADR-0049); $null when the where isn't an allOf of two or more conjuncts, or nothing selects.
    # A selection is a field or value condition with a positive operator. exists is left out, as it
    # is part of a missing-field guard, and so is a condition on a field the requirement also tests,
    # so that a field's conditions stay together.
    param([Parameter(Mandatory)] [AllowNull()] [object] $Where)

    if (-not (Test-BylawGroupCondition -Condition $Where -Kind 'allOf')) {
        return $null
    }
    $conjuncts = @(foreach ($conjunct in (Get-BylawDictionaryValue -Dictionary $Where -Key 'allOf')) { $conjunct })
    if ($conjuncts.Count -lt 2) {
        return $null
    }
    $positive = 'equals', 'in', 'like', 'match', 'matchInsensitively', 'contains', 'containsKey'
    $candidates = [System.Collections.Generic.List[object]]::new()
    $requirement = [System.Collections.Generic.List[object]]::new()
    foreach ($conjunct in $conjuncts) {
        $leaf = Get-BylawLeafCondition -Condition $conjunct
        if ($null -ne $leaf -and $leaf.Operator -in $positive) {
            $candidates.Add([pscustomobject]@{ Condition = $conjunct; Leaf = $leaf })
        }
        else {
            $requirement.Add($conjunct)
        }
    }
    $tested = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($conjunct in $requirement) {
        foreach ($name in Get-BylawConditionFieldName -Condition $conjunct) {
            $null = $tested.Add($name)
        }
    }
    $selection = [System.Collections.Generic.List[object]]::new()
    foreach ($candidate in $candidates) {
        if ($candidate.Leaf.Subject -eq 'field' -and $tested.Contains([string] $candidate.Leaf.Target)) {
            $requirement.Add($candidate.Condition)
        }
        else {
            $selection.Add($candidate.Condition)
        }
    }
    if ($selection.Count -eq 0) {
        return $null
    }
    [pscustomobject]@{ Selection = $selection.ToArray(); Requirement = $requirement.ToArray() }
}

function Get-BylawConditionFieldName {
    # Every field a condition names, at any depth: the field keys of its leaves and counts.
    param([AllowNull()] [object] $Condition)

    if ($Condition -is [System.Collections.IDictionary]) {
        foreach ($key in @($Condition.Keys)) {
            $value = $Condition[$key]
            if ([string] $key -eq 'field' -and $value -is [string]) {
                $value
            }
            else {
                Get-BylawConditionFieldName -Condition $value
            }
        }
    }
    elseif ($Condition -is [System.Collections.IList]) {
        foreach ($item in $Condition) {
            Get-BylawConditionFieldName -Condition $item
        }
    }
}

function ConvertTo-BylawArrayPathSource {
    # The path of an Each or Count, relative to the element inside another array; $null when the
    # language can't write it. -AllowNested, for a Count, allows a path across more than one array,
    # a[*].b[*], which counts the innermost elements across all the outer ones (ADR-0032).
    param([Parameter(Mandatory)] [string] $Name, [Parameter(Mandatory)] [pscustomobject] $Context, [AllowNull()] [string] $ArrayAlias, [switch] $AllowNested)

    if (-not $Name.EndsWith('[*]')) {
        return $null
    }
    $inner = $Name.Substring(0, $Name.Length - 3)
    if ($ArrayAlias) {
        $prefix = "$ArrayAlias."
        if (-not $Name.StartsWith($prefix, [System.StringComparison]::OrdinalIgnoreCase)) {
            return $null
        }
        $relative = $Name.Substring($prefix.Length)
        if (-not $AllowNested -and $relative.Substring(0, $relative.Length - 3).Contains('[*]')) {
            return $null
        }
        return ConvertTo-BylawSourceWord -Text $relative
    }
    if ((-not $AllowNested -and $inner.Contains('[*]')) -or -not $Name.Contains('/') -or -not $Context.Snapshot.FindAlias($Name)) {
        return $null
    }
    $short = Get-BylawShortAliasSource -Alias $Name -Context $Context
    if ($short) {
        return ConvertTo-BylawSourceWord -Text $short
    }
    ConvertTo-BylawSourceWord -Text $Name
}

function Get-BylawShortAliasSource {
    # The short name Field resolves back to Alias, or '' when it must stay in full. Under one type,
    # the part after '<type>/'. Under several (ADR-0055), the property path, when it is the one
    # alias of that name every type has, as the compiler resolves it (Get-BylawSharedShortAlias).
    param([Parameter(Mandatory)] [string] $Alias, [Parameter(Mandatory)] [pscustomobject] $Context)

    # @( ): an if's output is unrolled, so one type would otherwise be a string, with no Count.
    $types = @(if ($Context.PSObject.Properties['Types']) { $Context.Types })
    if ($types.Count -le 1) {
        # Not when the rest still has a '/', as a child type's alias does, such as
        # Microsoft.Sql/managedInstances/securityAlertPolicies/state under Microsoft.Sql/managedInstances:
        # the compiler reads a name with a '/' as a full alias.
        if ($Context.TypeKnown -and $Alias.StartsWith("$($Context.Type)/", [System.StringComparison]::OrdinalIgnoreCase) -and -not $Alias.Substring($Context.Type.Length + 1).Contains('/')) {
            return $Alias.Substring($Context.Type.Length + 1)
        }
        return ''
    }
    $short = $Alias.Substring($Alias.LastIndexOf('/') + 1)
    if (-not $short -or (Get-BylawReservedField -Name $short)) {
        return ''
    }
    $common = $null
    foreach ($type in $types) {
        if (-not $Context.Snapshot.GetTypeName($type)) {
            return ''
        }
        $set = [System.Collections.Generic.HashSet[string]]::new([string[]] @(Get-BylawShortAliasCandidate -Name $short -Type $type -Snapshot $Context.Snapshot), [System.StringComparer]::OrdinalIgnoreCase)
        if ($null -eq $common) { $common = $set } else { $common.IntersectWith($set) }
    }
    if ($common.Count -eq 1 -and $common.Contains($Alias)) {
        return $short
    }
    ''
}

function Get-BylawCountStatement {
    # Count ... -Where { ... } | Must ...: the comparison inverted in Require (-Invert), as written
    # in When and -Where; its -Where as written. $null when the language can't write it.
    param([Parameter(Mandatory)] [System.Collections.IDictionary] $Condition, [Parameter(Mandatory)] [pscustomobject] $Context, [AllowNull()] [string] $ArrayAlias, [Parameter(Mandatory)] [bool] $Invert)

    $count = Get-BylawDictionaryValue -Dictionary $Condition -Key 'count'
    $operatorKey = @($Condition.Keys) | Where-Object { [string] $_ -ne 'count' } | Select-Object -First 1
    $operator = [BylawOperator]::Canonical([string] $operatorKey)
    if ($operator -notin 'equals', 'notEquals', 'greater', 'greaterOrEquals', 'less', 'lessOrEquals', 'in', 'notIn') {
        return $null
    }
    $field = Get-BylawDictionaryValue -Dictionary $count -Key 'field'
    $source = Get-BylawDictionaryValue -Dictionary $count -Key 'value'
    $name = Get-BylawDictionaryValue -Dictionary $count -Key 'name'
    $where = Get-BylawDictionaryValue -Dictionary $count -Key 'where'
    $header = if ($null -ne $field) {
        $path = ConvertTo-BylawArrayPathSource -Name ([string] $field) -Context $Context -ArrayAlias $ArrayAlias -AllowNested
        if ($null -eq $path) {
            return $null
        }
        "Count $path"
    }
    else {
        "Count -Value $(ConvertTo-BylawSourceValue -Value $source -Context $Context -InWhere $false)"
    }
    if ($null -ne $name) {
        $header += " -Name $name"
    }
    $compliant = if ($Invert) { Get-BylawInverseOperator -Operator $operator } else { $operator }
    $mustOperator, $negated = $script:BylawDecompileOperators[$compliant]
    $not = if ($negated) { '-Not ' } else { '' }
    $value = ConvertTo-BylawSourceValue -Value $Condition[$operatorKey] -Context $Context -InWhere $false
    # A count is never negative, so "at most 0" and "less than 1" are "none": Must -Be 0 (ADR-0049).
    $number = $Condition[$operatorKey]
    if (($number -is [int] -or $number -is [long]) -and (($compliant -eq 'lessOrEquals' -and $number -eq 0) -or ($compliant -eq 'less' -and $number -eq 1))) {
        $mustOperator, $not, $value = 'Be', '', '0'
    }
    $tail = "| Must $not-$mustOperator $value"
    if ($null -eq $where) {
        return "$header $tail"
    }
    $whereAlias = if ($null -ne $field) { [string] $field } else { $ArrayAlias }
    # Current, with no name, is the element of a field count; in a value count it is the member.
    $currentArray = if ($null -ne $field) { [string] $field } else { '' }
    $body = @(Get-BylawSelectionStatement -Condition $where -Context $Context -ArrayAlias $whereAlias -InWhere $true -CurrentArray $currentArray)
    $lines = @(Format-BylawBlock -Header "$header -Where" -Body $body)
    $lines[$lines.Count - 1] = "} $tail"
    $lines
}

function Get-BylawSelectionStatement {
    # Statements emitted as written, for When and Count -Where: the operator as it is, no guards.
    param([Parameter(Mandatory)] [AllowNull()] [object] $Condition, [Parameter(Mandatory)] [pscustomobject] $Context, [AllowNull()] [string] $ArrayAlias, [Parameter(Mandatory)] [bool] $InWhere, [string] $Container = 'And', [string] $CurrentArray = '')

    if (Test-BylawGroupCondition -Condition $Condition -Kind 'allOf') {
        $children = (Get-BylawDictionaryValue -Dictionary $Condition -Key 'allOf')
        if ($Container -eq 'And') {
            foreach ($child in $children) {
                Get-BylawSelectionStatement -Condition $child -Context $Context -ArrayAlias $ArrayAlias -InWhere $InWhere -Container 'And' -CurrentArray $CurrentArray
            }
            return
        }
        $body = foreach ($child in $children) {
            Get-BylawSelectionStatement -Condition $child -Context $Context -ArrayAlias $ArrayAlias -InWhere $InWhere -Container 'And' -CurrentArray $CurrentArray
        }
        return Format-BylawBlock -Header 'AllOf' -Body @($body)
    }
    if (Test-BylawGroupCondition -Condition $Condition -Kind 'anyOf') {
        $body = foreach ($child in (Get-BylawDictionaryValue -Dictionary $Condition -Key 'anyOf')) {
            Get-BylawSelectionStatement -Condition $child -Context $Context -ArrayAlias $ArrayAlias -InWhere $InWhere -Container 'Or' -CurrentArray $CurrentArray
        }
        return Format-BylawBlock -Header 'AnyOf' -Body @($body)
    }
    $count = Get-BylawDictionaryValue -Dictionary $Condition -Key 'count'
    if ($count -is [System.Collections.IDictionary] -and @($Condition.Keys).Count -eq 2) {
        $counted = Get-BylawCountStatement -Condition $Condition -Context $Context -ArrayAlias $ArrayAlias -Invert $false
        if ($counted) {
            return $counted
        }
        return Get-BylawRawConditionSource -Condition $Condition -Context $Context -Form 'AsWritten'
    }
    $leaf = Get-BylawLeafCondition -Condition $Condition
    if ($null -ne $leaf) {
        $subject = Get-BylawSubjectSource -Leaf $leaf -Context $Context -ArrayAlias $ArrayAlias -InWhere $InWhere -CurrentArray $CurrentArray
        if ($null -ne $subject) {
            if ($leaf.Operator -eq 'exists') {
                $exists = if ($leaf.Value -is [bool]) { $leaf.Value } elseif ([string] $leaf.Value -in 'true', 'false') { [bool]::Parse([string] $leaf.Value) } else { $null }
                if ($null -ne $exists -and $subject.Kind -eq 'Field') {
                    $not = if ($exists) { '' } else { '-Not ' }
                    return "$($subject.Text) | Must $not-Exist"
                }
            }
            elseif ($script:BylawDecompileOperators.ContainsKey($leaf.Operator)) {
                $operator, $negated = $script:BylawDecompileOperators[$leaf.Operator]
                $not = if ($negated) { '-Not ' } else { '' }
                $value = ConvertTo-BylawSourceValue -Value $leaf.Value -Context $Context -InWhere $InWhere -CurrentArray $CurrentArray
                return "$($subject.Text) | Must $not-$operator $value"
            }
        }
    }
    Get-BylawRawConditionSource -Condition $Condition -Context $Context -Form 'AsWritten'
}

function Get-BylawRawConditionSource {
    # Condition '<json>' for what the language can't write (ADR-0040). -Compliant is for an
    # existence condition, where the JSON is the compliant state as written.
    param([Parameter(Mandatory)] [AllowNull()] [object] $Condition, [Parameter(Mandatory)] [pscustomobject] $Context, [Parameter(Mandatory)] [ValidateSet('Violation', 'Compliant', 'AsWritten')] [string] $Form)

    $Context.EscapeHatch++
    $json = ((ConvertTo-BylawJson -InputObject $Condition) -replace '\s*\n\s*', ' ').Trim()
    $switch = switch ($Form) { 'Violation' { '-Violation ' } 'Compliant' { '-Compliant ' } default { '' } }
    "Condition $switch$(ConvertTo-BylawSourceString -Text $json)"
}

function Format-BylawBlock {
    # 'Header {', the body indented, '}'.
    param([Parameter(Mandatory)] [string] $Header, [string[]] $Body = @())

    "$Header {"
    foreach ($line in $Body) {
        "    $line"
    }
    '}'
}
