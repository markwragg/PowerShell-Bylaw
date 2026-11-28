# The decompiler (ADR-0039): a policy definition, as parsed JSON, to the text of a .bylaw.ps1 file.
# ConvertTo-Bylaw proves each result by compiling it and comparing it with the input (ADR-0041),
# so the choices here are about readability; a wrong one is caught, not shipped.
#
# The if condition is read as Bylaw writes it: allOf[ type condition, When conditions..., the
# violation ]. Each alternative of the violation is a Require. Statements are inverted back to
# their compliant form, with the missing-field guards of ADR-0004 recognised by the same rules the
# compiler uses to add them. Anything that has no language form is written with Condition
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

# Effects language version 1.0 writes with Effect. The others have keywords of their own.
$script:BylawDecompileEffects = @('Audit', 'Deny', 'Disabled')

function ConvertTo-BylawPolicySource {
    # The .bylaw.ps1 text for one policy definition. Returns Name, Script, EscapeHatch (how many
    # Condition statements it needed) and Problem (why it can't be converted, or $null).
    param(
        [Parameter(Mandatory)] [System.Collections.IDictionary] $Definition,
        [Parameter(Mandatory)] [BylawAliasSnapshot] $Snapshot,
        [Parameter(Mandatory)] [string] $Format,
        [string] $Source = '',

        # The name to use when the definition has none, such as its file's name.
        [string] $FallbackName = ''
    )

    $name = [string] (Get-BylawDictionaryValue -Dictionary $Definition -Key 'name')
    $properties = Get-BylawDictionaryValue -Dictionary $Definition -Key 'properties'
    if ($properties -isnot [System.Collections.IDictionary]) {
        $properties = $Definition
    }
    $result = [pscustomobject]@{ Name = $name; Script = $null; EscapeHatch = 0; Problem = $null; UnknownType = $false; NameFromFile = $false }
    $fail = { param($Message) $result.Problem = $Message; $result }

    if ($null -ne (Get-BylawDictionaryValue -Dictionary $properties -Key 'policyDefinitions')) {
        return & $fail 'It is an initiative (policy set definition), which ConvertTo-Bylaw doesn''t convert yet.'
    }
    $rule = Get-BylawDictionaryValue -Dictionary $properties -Key 'policyRule'
    $if = Get-BylawDictionaryValue -Dictionary $rule -Key 'if'
    $then = Get-BylawDictionaryValue -Dictionary $rule -Key 'then'
    if ($null -eq $if -or $then -isnot [System.Collections.IDictionary]) {
        return & $fail 'It has no policyRule with if and then.'
    }
    if (-not $name) {
        if (-not $FallbackName) {
            return & $fail 'It has no name. Add a name, or convert it from a file, which gives it the file''s name.'
        }
        # The file name must be a valid definition name too (ADR-0010), or the compile would fail.
        $nameProblem = Get-BylawNameProblem -Name $FallbackName
        if ($nameProblem) {
            return & $fail "It has no name, and its file name, '$FallbackName', $nameProblem, so it can't be used as one. Add a name, or rename the file."
        }
        $name = $FallbackName
        $result.Name = $name
        $result.NameFromFile = $true
    }
    $mode = [string] (Get-BylawDictionaryValue -Dictionary $properties -Key 'mode')
    if ($mode -and $mode -notin 'All', 'Indexed') {
        return & $fail "Its mode, $mode, is a resource provider mode, which language version 1.0 doesn't support."
    }
    if ($null -ne (Get-BylawDictionaryValue -Dictionary $then -Key 'details')) {
        $effectName = Get-BylawEffectName -Then $then -Parameters (Get-BylawDictionaryValue -Dictionary $properties -Key 'parameters')
        $which = if ($effectName) { "Its effect is $effectName, with details" } else { 'Its effect has details' }
        return & $fail "$which, which ConvertTo-Bylaw doesn't convert yet."
    }

    # Parameters, with the DSL name each JSON name is written as.
    $parameterData = Get-BylawDictionaryValue -Dictionary $properties -Key 'parameters'
    $parameters = [System.Collections.Generic.List[object]]::new()
    $names = @{}
    if ($parameterData -is [System.Collections.IDictionary]) {
        foreach ($jsonName in $parameterData.Keys) {
            $spec = ConvertTo-BylawParameterSpec -JsonName ([string] $jsonName) -Data $parameterData[$jsonName]
            $parameters.Add($spec)
            $names[([string] $jsonName).ToLowerInvariant()] = $spec.DslName
        }
    }
    $context = [pscustomobject]@{
        Snapshot     = $Snapshot
        Type         = $null
        TypeKnown    = $false
        ParameterMap = $names
        EscapeHatch  = 0
    }

    # The effect: a literal, a parameter, or (in EPAC output) the parameter Bylaw generates for a
    # literal effect, which becomes the literal again.
    $effectValue = Get-BylawDictionaryValue -Dictionary $then -Key 'effect'
    $effectLine = $null
    if ($effectValue -is [string] -and $effectValue -match "^\[parameters\('([^']+)'\)\]$") {
        $jsonName = $Matches[1]
        $spec = $parameters | Where-Object { $_.JsonName -eq $jsonName } | Select-Object -First 1
        if ($null -eq $spec) {
            return & $fail "Its effect uses parameter '$jsonName', which it doesn't declare."
        }
        if ($Format -eq 'Epac' -and (Test-BylawGeneratedEffectParameter -Spec $spec)) {
            $effectLine = "Effect $($spec.Default)"
            $null = $parameters.Remove($spec)
        }
        else {
            $effectLine = "Effect (Param $($spec.DslName))"
        }
    }
    elseif ($effectValue -is [string] -and ($canonical = $script:BylawDecompileEffects | Where-Object { $_ -eq $effectValue } | Select-Object -First 1)) {
        $effectLine = "Effect $canonical"
    }
    else {
        return & $fail "Its effect, $effectValue, isn't one ConvertTo-Bylaw converts yet."
    }

    # The rule: the type, the When conditions and the violation.
    # Nested allOf at the top are one list of conjuncts, as Bylaw writes them.
    $conjuncts = [System.Collections.Generic.List[object]]::new()
    $pending = [System.Collections.Generic.Queue[object]]::new()
    $pending.Enqueue($if)
    while ($pending.Count -gt 0) {
        $next = $pending.Dequeue()
        if ((Test-BylawGroupCondition -Condition $next -Kind 'allOf') -and $null -eq (Get-BylawGuardPattern -Condition $next)) {
            foreach ($child in (Get-BylawDictionaryValue -Dictionary $next -Key 'allOf')) {
                # A missing-field guard, allOf[ exists:true, C ], stays one statement.
                if ((Test-BylawGroupCondition -Condition $child -Kind 'allOf') -and $null -eq (Get-BylawGuardPattern -Condition $child)) { $pending.Enqueue($child) } else { $conjuncts.Add($child) }
            }
        }
        else {
            $conjuncts.Add($next)
        }
    }
    $type = $null
    foreach ($conjunct in @($conjuncts)) {
        if ($null -eq $type -and (Test-BylawTypeCondition -Condition $conjunct)) {
            $type = [string] (Get-BylawDictionaryValue -Dictionary $conjunct -Key 'equals')
            $null = $conjuncts.Remove($conjunct)
        }
    }
    if ($type) {
        $known = $Snapshot.GetTypeName($type)
        $context.Type = if ($known) { $known } else { $type }
        $context.TypeKnown = [bool] $known
        $result.UnknownType = -not $known
    }
    $violation = $null
    if ($conjuncts.Count -gt 0) {
        $violation = $conjuncts[$conjuncts.Count - 1]
        $conjuncts.RemoveAt($conjuncts.Count - 1)
    }

    # The file.
    $lines = [System.Collections.Generic.List[string]]::new()
    $lines.Add("# Converted from $Source by ConvertTo-Bylaw.")
    $lines.Add("Policy $(ConvertTo-BylawSourceString -Text $name) {")
    $lines.Add('')
    foreach ($line in Get-BylawPropertiesSource -Properties $properties) {
        $lines.Add("    $line")
    }
    if ($parameters.Count -gt 0) {
        $lines.Add('')
        foreach ($spec in $parameters) {
            foreach ($line in Get-BylawParameterSource -Spec $spec) {
                $lines.Add("    $line")
            }
        }
    }
    $lines.Add('')
    $resource = if ($type) { ConvertTo-BylawSourceString -Text $context.Type } else { '*' }
    $lines.Add("    Resource $resource {")
    if ($conjuncts.Count -gt 0) {
        $whenLines = foreach ($conjunct in $conjuncts) {
            Get-BylawSelectionStatement -Condition $conjunct -Context $context -ArrayAlias $null -InWhere $false
        }
        $lines.Add('')
        $lines.Add('        When {')
        foreach ($line in $whenLines) {
            $lines.Add("            $line")
        }
        $lines.Add('        }')
    }
    if ($null -ne $violation) {
        $alternatives = if (Test-BylawGroupCondition -Condition $violation -Kind 'anyOf') { (Get-BylawDictionaryValue -Dictionary $violation -Key 'anyOf') } else { @($violation) }
        $number = 0
        foreach ($alternative in $alternatives) {
            $number++
            $statements = @(Get-BylawViolationStatement -Condition $alternative -Context $context -ArrayAlias $null -InEach $false -Container 'And')
            $lines.Add('')
            $lines.Add("        Require $(ConvertTo-BylawSourceString -Text (Get-BylawRequirementDescription -Number $number -Statements $statements)) {")
            foreach ($line in $statements) {
                $lines.Add("            $line")
            }
            $lines.Add('        }')
        }
    }
    $lines.Add('    }')
    $lines.Add('')
    $lines.Add("    $effectLine")
    $lines.Add('}')

    $result.Script = ($lines -join "`n") + "`n"
    $result.EscapeHatch = $context.EscapeHatch
    $result
}

function Get-BylawEffectName {
    # The effect a rule's then names: the literal, or for [parameters('x')] the parameter's
    # default, else its allowed values. '' when it can't tell.
    param([AllowNull()] [object] $Then, [AllowNull()] [object] $Parameters)

    $effect = [string] (Get-BylawDictionaryValue -Dictionary $Then -Key 'effect')
    if ($effect -notmatch "^\[parameters\('([^']+)'\)\]$") {
        return $effect
    }
    $parameter = Get-BylawDictionaryValue -Dictionary $Parameters -Key $Matches[1]
    # The default, unless it is Disabled, which every effect parameter allows: then the others.
    $default = Get-BylawDictionaryValue -Dictionary $parameter -Key 'defaultValue'
    if ($default -is [string] -and $default -and $default -ne 'Disabled') {
        return $default
    }
    $allowed = @((Get-BylawDictionaryValue -Dictionary $parameter -Key 'allowedValues') | Where-Object { $_ -and $_ -ne 'Disabled' })
    if ($allowed.Count -gt 0) {
        return $allowed -join ' or '
    }
    ''
}

function ConvertTo-BylawParameterSpec {
    # A parameter from JSON: its JSON name, the DSL name it is written as, and its options.
    param([Parameter(Mandatory)] [string] $JsonName, [AllowNull()] [object] $Data)

    $metadata = Get-BylawDictionaryValue -Dictionary $Data -Key 'metadata'
    $other = [ordered]@{}
    if ($metadata -is [System.Collections.IDictionary]) {
        foreach ($key in $metadata.Keys) {
            if ([string] $key -notin 'displayName', 'description') {
                $other[[string] $key] = $metadata[$key]
            }
        }
    }
    # A DSL name is a letter, then letters, digits and underscores; the JSON name is the DSL name
    # with its first letter lower-cased (ADR-0018), or JsonName when that wouldn't give it back.
    $dsl = $JsonName -replace '[^A-Za-z0-9_]', '_'
    if ($dsl -notmatch '^[A-Za-z]') {
        $dsl = "P$dsl"
    }
    $dsl = $dsl.Substring(0, 1).ToUpperInvariant() + $dsl.Substring(1)
    $roundTrips = ($dsl.Substring(0, 1).ToLowerInvariant() + $dsl.Substring(1)) -ceq $JsonName
    $hasDefault = $Data -is [System.Collections.IDictionary] -and $null -ne (@($Data.Keys) | Where-Object { [string] $_ -eq 'defaultValue' })
    [pscustomobject]@{
        JsonName      = $JsonName
        DslName       = $dsl
        NeedsJsonName = -not $roundTrips
        Type          = [string] (Get-BylawDictionaryValue -Dictionary $Data -Key 'type')
        AllowedValues = Get-BylawDictionaryValue -Dictionary $Data -Key 'allowedValues'
        HasDefault    = [bool] $hasDefault
        Default       = Get-BylawDictionaryValue -Dictionary $Data -Key 'defaultValue'
        DisplayName   = Get-BylawDictionaryValue -Dictionary $metadata -Key 'displayName'
        Description   = Get-BylawDictionaryValue -Dictionary $metadata -Key 'description'
        Metadata      = $other
    }
}

function Test-BylawGeneratedEffectParameter {
    # True for the parameter EPAC output gets for a literal effect (ADR-0023): effect, a String
    # allowing Audit, Deny and Disabled, defaulting to one of them, with Bylaw's display name and
    # description and nothing else.
    param([Parameter(Mandatory)] [object] $Spec)

    $allowed = @($Spec.AllowedValues)
    $Spec.JsonName -ceq 'effect' -and $Spec.Type -eq 'String' -and $Spec.HasDefault -and
    $Spec.Default -in $script:BylawDecompileEffects -and
    ($allowed -join '|') -ceq ($script:BylawDecompileEffects -join '|') -and
    $Spec.DisplayName -ceq 'Effect' -and $Spec.Description -ceq $script:BylawEffectDescription -and $Spec.Metadata.Count -eq 0
}

function Get-BylawPropertiesSource {
    # The Properties block.
    param([Parameter(Mandatory)] [System.Collections.IDictionary] $Properties)

    $entries = [ordered]@{}
    foreach ($key in 'displayName', 'description') {
        $value = Get-BylawDictionaryValue -Dictionary $Properties -Key $key
        if ($null -ne $value) {
            $entries[$key.Substring(0, 1).ToUpperInvariant() + $key.Substring(1)] = $value
        }
    }
    $metadata = Get-BylawDictionaryValue -Dictionary $Properties -Key 'metadata'
    $other = [ordered]@{}
    if ($metadata -is [System.Collections.IDictionary]) {
        foreach ($key in $metadata.Keys) {
            $lower = ([string] $key).ToLowerInvariant()
            switch ($lower) {
                'category' { $entries['Category'] = $metadata[$key] }
                'version' { $entries['Version'] = $metadata[$key] }
                'preview' { $entries['Preview'] = $metadata[$key] }
                'deprecated' { $entries['Deprecated'] = $metadata[$key] }
                default {
                    if ($lower -notin $script:BylawIgnoredMetadataKeys) {
                        $other[[string] $key] = $metadata[$key]
                    }
                }
            }
        }
    }
    $mode = Get-BylawDictionaryValue -Dictionary $Properties -Key 'mode'
    if ($mode) {
        $entries['Mode'] = if ($mode -eq 'Indexed') { 'Indexed' } else { 'All' }
    }
    if ($other.Count -gt 0) {
        $entries['Metadata'] = $other
    }
    ConvertTo-BylawSourceHashtable -Name 'Properties' -Entries $entries
}

function Get-BylawParameterSource {
    # A Parameter declaration: one line when it is short, the hashtable form otherwise (ADR-0021).
    param([Parameter(Mandatory)] [object] $Spec)

    $entries = [ordered]@{}
    if ($Spec.Type) {
        $entries['Type'] = $Spec.Type
    }
    if ($null -ne $Spec.AllowedValues) {
        $entries['AllowedValues'] = [object[]] @($Spec.AllowedValues)
    }
    if ($Spec.HasDefault) {
        $entries['Default'] = $Spec.Default
    }
    if ($null -ne $Spec.DisplayName) {
        $entries['DisplayName'] = $Spec.DisplayName
    }
    if ($null -ne $Spec.Description) {
        $entries['Description'] = $Spec.Description
    }
    if ($Spec.NeedsJsonName) {
        $entries['JsonName'] = $Spec.JsonName
    }
    if ($Spec.Metadata.Count -gt 0) {
        $entries['Metadata'] = $Spec.Metadata
    }
    ConvertTo-BylawSourceHashtable -Name "Parameter $($Spec.DslName)" -Entries $entries
}

function ConvertTo-BylawSourceHashtable {
    # 'Name @{ ... }' with one key per line, aligned.
    param([Parameter(Mandatory)] [string] $Name, [Parameter(Mandatory)] [System.Collections.IDictionary] $Entries)

    if ($Entries.Count -eq 0) {
        return "$Name @{ }"
    }
    $width = ($Entries.Keys | ForEach-Object { ([string] $_).Length } | Measure-Object -Maximum).Maximum
    "$Name @{"
    foreach ($key in $Entries.Keys) {
        "    $(([string] $key).PadRight($width)) = $(ConvertTo-BylawSourceLiteral -Value $Entries[$key])"
    }
    '}'
}

function Test-BylawTypeCondition {
    # True for { field: type, equals: '<type>' }.
    param([AllowNull()] [object] $Condition)

    $Condition -is [System.Collections.IDictionary] -and @($Condition.Keys).Count -eq 2 -and
    [string] (Get-BylawDictionaryValue -Dictionary $Condition -Key 'field') -eq 'type' -and
    (Get-BylawDictionaryValue -Dictionary $Condition -Key 'equals') -is [string]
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
    # The compliant statements whose violation is Condition. Container is And (Require, Each and
    # AllOf bodies, whose statements must all hold) or Or (an AnyOf body).
    param(
        [Parameter(Mandatory)] [AllowNull()] [object] $Condition,
        [Parameter(Mandatory)] [pscustomobject] $Context,
        [AllowNull()] [string] $ArrayAlias,
        [Parameter(Mandatory)] [bool] $InEach,
        [Parameter(Mandatory)] [ValidateSet('And', 'Or')] [string] $Container
    )

    $guard = Get-BylawGuardPattern -Condition $Condition
    if ($null -ne $guard) {
        $statement = Get-BylawMustStatement -Leaf $guard.Leaf -Context $Context -ArrayAlias $ArrayAlias -InEach $InEach -Guard $(if ($guard.Exists) { 'ExistsTrue' } else { 'ExistsFalse' })
        if ($statement) {
            return $statement
        }
        return Get-BylawRawConditionSource -Condition $Condition -Context $Context -Form 'Violation'
    }
    # In an And body, statements combine with AND, so their violations combine with OR.
    if ($Container -eq 'And' -and (Test-BylawGroupCondition -Condition $Condition -Kind 'anyOf')) {
        foreach ($child in (Get-BylawDictionaryValue -Dictionary $Condition -Key 'anyOf')) {
            Get-BylawViolationStatement -Condition $child -Context $Context -ArrayAlias $ArrayAlias -InEach $InEach -Container 'And'
        }
        return
    }
    # The violation of AnyOf is allOf of the violations; of AllOf (inside AnyOf), anyOf.
    if (Test-BylawGroupCondition -Condition $Condition -Kind 'allOf') {
        $body = foreach ($child in (Get-BylawDictionaryValue -Dictionary $Condition -Key 'allOf')) {
            Get-BylawViolationStatement -Condition $child -Context $Context -ArrayAlias $ArrayAlias -InEach $InEach -Container 'Or'
        }
        return Format-BylawBlock -Header 'AnyOf' -Body @($body)
    }
    if ($Container -eq 'Or' -and (Test-BylawGroupCondition -Condition $Condition -Kind 'anyOf')) {
        $body = foreach ($child in (Get-BylawDictionaryValue -Dictionary $Condition -Key 'anyOf')) {
            Get-BylawViolationStatement -Condition $child -Context $Context -ArrayAlias $ArrayAlias -InEach $InEach -Container 'And'
        }
        return Format-BylawBlock -Header 'AllOf' -Body @($body)
    }

    $count = Get-BylawDictionaryValue -Dictionary $Condition -Key 'count'
    if ($count -is [System.Collections.IDictionary] -and @($Condition.Keys).Count -eq 2) {
        $each = Get-BylawEachStatement -Condition $Condition -Context $Context -ArrayAlias $ArrayAlias
        if ($each) {
            return $each
        }
        $counted = Get-BylawCountStatement -Condition $Condition -Context $Context -ArrayAlias $ArrayAlias -Invert $true
        if ($counted) {
            return $counted
        }
        return Get-BylawRawConditionSource -Condition $Condition -Context $Context -Form 'Violation'
    }

    $leaf = Get-BylawLeafCondition -Condition $Condition
    if ($null -ne $leaf) {
        $statement = Get-BylawMustStatement -Leaf $leaf -Context $Context -ArrayAlias $ArrayAlias -InEach $InEach -Guard 'None'
        if ($statement) {
            return $statement
        }
    }
    Get-BylawRawConditionSource -Condition $Condition -Context $Context -Form 'Violation'
}

function Get-BylawMustStatement {
    # 'subject | Must ...' whose violation, with the guards Bylaw adds, is exactly the leaf with the
    # given guard; or $null when no Must statement compiles to it.
    param(
        [Parameter(Mandatory)] [object] $Leaf,
        [Parameter(Mandatory)] [pscustomobject] $Context,
        [AllowNull()] [string] $ArrayAlias,
        [Parameter(Mandatory)] [bool] $InEach,
        [Parameter(Mandatory)] [ValidateSet('None', 'ExistsFalse', 'ExistsTrue')] [string] $Guard
    )

    $subject = Get-BylawSubjectSource -Leaf $Leaf -Context $Context -ArrayAlias $ArrayAlias
    if ($null -eq $subject) {
        return $null
    }
    if ($Leaf.Operator -eq 'exists') {
        if ($Guard -ne 'None') {
            return $null
        }
        $exists = if ($Leaf.Value -is [bool]) { $Leaf.Value } elseif ([string] $Leaf.Value -in 'true', 'false') { [bool]::Parse([string] $Leaf.Value) } else { return $null }
        if ($subject.Kind -ne 'Field') {
            return $null
        }
        # The violation exists:true is the compliant -Not -Exist, and the reverse.
        $not = if ($exists) { '-Not ' } else { '' }
        return "$($subject.Text) | Must $not-Exist"
    }

    $compliant = Get-BylawInverseOperator -Operator $Leaf.Operator
    $falseOnMissing = Test-BylawFalseOnMissing -Operator $Leaf.Operator -Value $null
    # Expressions and Element are never guarded; fields are, by ADR-0004's rules. Find the mode
    # whose guard is the one the JSON has.
    $mode = ''
    if ($subject.Kind -ne 'Field' -or $subject.IsElement) {
        if ($Guard -ne 'None') {
            return $null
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
        if ($null -eq $mode) {
            return $null
        }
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
    param([Parameter(Mandatory)] [object] $Leaf, [Parameter(Mandatory)] [pscustomobject] $Context, [AllowNull()] [string] $ArrayAlias)

    if ($Leaf.Subject -eq 'value') {
        $text = ConvertTo-BylawSourceValue -Value $Leaf.Target -Context $Context -InWhere $false -SubjectOnly
        if ($null -eq $text) {
            return $null
        }
        # Without the brackets that make it a value: 'Param X', not '(Param X)'.
        return [pscustomobject]@{ Kind = 'Value'; Text = $text.Substring(1, $text.Length - 2); IsElement = $false }
    }
    $field = ConvertTo-BylawFieldSource -Name ([string] $Leaf.Target) -Context $Context -ArrayAlias $ArrayAlias
    if ($null -eq $field) {
        return $null
    }
    [pscustomobject]@{ Kind = 'Field'; Text = $field.Text; IsElement = $field.IsElement }
}

function ConvertTo-BylawFieldSource {
    # Field, Tag or Element for a field name, in the shortest form that resolves back to it; $null
    # when it needs Condition: a [*] field outside its array, or a name that is an expression.
    param([Parameter(Mandatory)] [string] $Name, [Parameter(Mandatory)] [pscustomobject] $Context, [AllowNull()] [string] $ArrayAlias)

    if ($ArrayAlias) {
        if ([string]::Equals($Name, $ArrayAlias, [System.StringComparison]::OrdinalIgnoreCase)) {
            return [pscustomobject]@{ Text = 'Element'; IsElement = $true }
        }
        $prefix = "$ArrayAlias."
        if (-not $Name.StartsWith($prefix, [System.StringComparison]::OrdinalIgnoreCase)) {
            return $null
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
        if ($Name -match "^\[concat\('tags\[', parameters\('([^']+)'\), '\]'\)\]$") {
            $dsl = $Context.ParameterMap[$Matches[1].ToLowerInvariant()]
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
    # Short when it resolves back to the same alias: Field tries <type>/<name> first.
    if ($Context.TypeKnown -and $known.StartsWith("$($Context.Type)/", [System.StringComparison]::OrdinalIgnoreCase)) {
        $short = $known.Substring($Context.Type.Length + 1)
        return [pscustomobject]@{ Text = "Field $(ConvertTo-BylawSourceWord -Text $short)"; IsElement = $false }
    }
    [pscustomobject]@{ Text = "Field $(ConvertTo-BylawSourceWord -Text $known)"; IsElement = $false }
}

function Get-BylawEachStatement {
    # Each path[*] { ... } for count(field: path[*], where: W) greater 0, when W is the violation
    # of statements Bylaw can write for the element; $null otherwise.
    param([Parameter(Mandatory)] [System.Collections.IDictionary] $Condition, [Parameter(Mandatory)] [pscustomobject] $Context, [AllowNull()] [string] $ArrayAlias)

    $count = Get-BylawDictionaryValue -Dictionary $Condition -Key 'count'
    $greater = Get-BylawDictionaryValue -Dictionary $Condition -Key 'greater'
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
    $body = @(Get-BylawViolationStatement -Condition $where -Context $Context -ArrayAlias ([string] $field) -InEach $true -Container 'And')
    if ($Context.EscapeHatch -ne $before) {
        # Each is only clearer than Count when its statements are the language's own.
        $Context.EscapeHatch = $before
        return $null
    }
    Format-BylawBlock -Header "Each $path" -Body $body
}

function ConvertTo-BylawArrayPathSource {
    # The path of an Each or Count, relative to the element inside another array; $null when the
    # language can't write it.
    param([Parameter(Mandatory)] [string] $Name, [Parameter(Mandatory)] [pscustomobject] $Context, [AllowNull()] [string] $ArrayAlias)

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
        if ($relative.Substring(0, $relative.Length - 3).Contains('[*]')) {
            return $null
        }
        return ConvertTo-BylawSourceWord -Text $relative
    }
    if ($inner.Contains('[*]') -or -not $Name.Contains('/') -or -not $Context.Snapshot.FindAlias($Name)) {
        return $null
    }
    if ($Context.TypeKnown -and $Name.StartsWith("$($Context.Type)/", [System.StringComparison]::OrdinalIgnoreCase)) {
        return ConvertTo-BylawSourceWord -Text $Name.Substring($Context.Type.Length + 1)
    }
    ConvertTo-BylawSourceWord -Text $Name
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
        $path = ConvertTo-BylawArrayPathSource -Name ([string] $field) -Context $Context -ArrayAlias $ArrayAlias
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
    $tail = "| Must $not-$mustOperator $value"
    if ($null -eq $where) {
        return "$header $tail"
    }
    $whereAlias = if ($null -ne $field) { [string] $field } else { $ArrayAlias }
    $body = @(Get-BylawSelectionStatement -Condition $where -Context $Context -ArrayAlias $whereAlias -InWhere $true)
    $lines = @(Format-BylawBlock -Header "$header -Where" -Body $body)
    $lines[$lines.Count - 1] = "} $tail"
    $lines
}

function Get-BylawSelectionStatement {
    # Statements emitted as written, for When and Count -Where: the operator as it is, no guards.
    param([Parameter(Mandatory)] [AllowNull()] [object] $Condition, [Parameter(Mandatory)] [pscustomobject] $Context, [AllowNull()] [string] $ArrayAlias, [Parameter(Mandatory)] [bool] $InWhere, [string] $Container = 'And')

    if (Test-BylawGroupCondition -Condition $Condition -Kind 'allOf') {
        $children = (Get-BylawDictionaryValue -Dictionary $Condition -Key 'allOf')
        if ($Container -eq 'And') {
            foreach ($child in $children) {
                Get-BylawSelectionStatement -Condition $child -Context $Context -ArrayAlias $ArrayAlias -InWhere $InWhere -Container 'And'
            }
            return
        }
        $body = foreach ($child in $children) {
            Get-BylawSelectionStatement -Condition $child -Context $Context -ArrayAlias $ArrayAlias -InWhere $InWhere -Container 'And'
        }
        return Format-BylawBlock -Header 'AllOf' -Body @($body)
    }
    if (Test-BylawGroupCondition -Condition $Condition -Kind 'anyOf') {
        $body = foreach ($child in (Get-BylawDictionaryValue -Dictionary $Condition -Key 'anyOf')) {
            Get-BylawSelectionStatement -Condition $child -Context $Context -ArrayAlias $ArrayAlias -InWhere $InWhere -Container 'Or'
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
        $subject = Get-BylawSubjectSource -Leaf $leaf -Context $Context -ArrayAlias $ArrayAlias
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
                $value = ConvertTo-BylawSourceValue -Value $leaf.Value -Context $Context -InWhere $InWhere
                return "$($subject.Text) | Must $not-$operator $value"
            }
        }
    }
    Get-BylawRawConditionSource -Condition $Condition -Context $Context -Form 'AsWritten'
}

function Get-BylawRawConditionSource {
    # Condition '<json>' for what the language can't write (ADR-0040).
    param([Parameter(Mandatory)] [AllowNull()] [object] $Condition, [Parameter(Mandatory)] [pscustomobject] $Context, [Parameter(Mandatory)] [ValidateSet('Violation', 'AsWritten')] [string] $Form)

    $Context.EscapeHatch++
    $json = ((ConvertTo-BylawJson -InputObject $Condition) -replace '\s*\n\s*', ' ').Trim()
    $switch = if ($Form -eq 'Violation') { '-Violation ' } else { '' }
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

function Get-BylawRequirementDescription {
    # A description for a Require made from its statement, since the JSON has none: the statement
    # for a single one, such as 'publicNetworkAccess is Disabled', or 'Requirement <n>'.
    param([Parameter(Mandatory)] [int] $Number, [string[]] $Statements = @())

    if ($Statements.Count -eq 1 -and $Statements[0] -match '^(?:Field|Tag) (?<field>.+?) \| Must (?<not>-Not )?-(?<operator>\w+)(?: (?<value>.+?))?(?: -IfPresent| -Strict)?$') {
        $words = @{ Be = 'is'; BeIn = 'is one of'; BeLike = 'is like'; Match = 'matches'; MatchCase = 'matches'; ContainText = 'contains'; ContainKey = 'has the key'; Exist = 'exists'; BeGreaterThan = 'is greater than'; BeGreaterOrEqual = 'is at least'; BeLessThan = 'is less than'; BeLessOrEqual = 'is at most' }
        $phrase = $words[$Matches['operator']]
        if ($Matches.ContainsKey('not')) {
            $phrase = switch ($Matches['operator']) { 'Be' { 'is not' } 'Exist' { 'does not exist' } default { "does not satisfy: $phrase" } }
        }
        $field = $Matches['field'].Trim("'") -replace ' -AllowUnknownAlias$', ''
        $value = if ($Matches.ContainsKey('value')) { ' ' + $Matches['value'].Trim().Trim("'") } else { '' }
        $text = "$field $phrase$value"
        if ($text.Length -le 100) {
            return $text
        }
    }
    "Requirement $Number"
}

function ConvertTo-BylawSourceValue {
    # A value as PowerShell source: Param, Arm, ResourceGroupTag or Current for the expressions
    # Bylaw writes, a literal otherwise. With -SubjectOnly, $null for a literal, which a value
    # condition can't test.
    param([AllowNull()] [object] $Value, [Parameter(Mandatory)] [pscustomobject] $Context, [Parameter(Mandatory)] [bool] $InWhere, [switch] $SubjectOnly)

    if ($Value -is [string] -and $Value.StartsWith('[') -and -not $Value.StartsWith('[[') -and $Value.EndsWith(']')) {
        if ($Value -match "^\[parameters\('([^']+)'\)\]$" -and $Context.ParameterMap.ContainsKey($Matches[1].ToLowerInvariant())) {
            return "(Param $($Context.ParameterMap[$Matches[1].ToLowerInvariant()]))"
        }
        if ($Value -match "^\[length\(parameters\('([^']+)'\)\)\]$" -and $Context.ParameterMap.ContainsKey($Matches[1].ToLowerInvariant())) {
            return "(Param $($Context.ParameterMap[$Matches[1].ToLowerInvariant()]) -Length)"
        }
        if ($Value -match "^\[resourceGroup\(\)\.tags\['([^'\[\]]+)'\]\]$") {
            return "(ResourceGroupTag $(ConvertTo-BylawSourceWord -Text $Matches[1]))"
        }
        if ($Value -match "^\[resourceGroup\(\)\.tags\[parameters\('([^']+)'\)\]\]$" -and $Context.ParameterMap.ContainsKey($Matches[1].ToLowerInvariant())) {
            return "(ResourceGroupTag (Param $($Context.ParameterMap[$Matches[1].ToLowerInvariant()])))"
        }
        if ($InWhere -and $Value -match "^\[current\('([A-Za-z0-9]+)'\)\]$") {
            return "(Current $($Matches[1]))"
        }
        return "(Arm $(ConvertTo-BylawSourceString -Text $Value))"
    }
    if ($SubjectOnly) {
        return $null
    }
    ConvertTo-BylawSourceLiteral -Value $Value
}

function ConvertTo-BylawSourceLiteral {
    # A literal as PowerShell source: strings quoted, arrays as @(...), objects as [ordered]@{ }.
    param([AllowNull()] [object] $Value)

    if ($null -eq $Value) {
        return '$null'
    }
    if ($Value -is [bool]) {
        return $(if ($Value) { '$true' } else { '$false' })
    }
    if ($Value -is [string]) {
        return ConvertTo-BylawSourceString -Text $Value
    }
    if ($Value -is [double] -or $Value -is [single] -or $Value -is [decimal]) {
        return $Value.ToString('R', [cultureinfo]::InvariantCulture)
    }
    if ($Value -is [int] -or $Value -is [long]) {
        return $Value.ToString([cultureinfo]::InvariantCulture)
    }
    if ($Value -is [System.Collections.IDictionary]) {
        $pairs = foreach ($key in $Value.Keys) {
            "$(ConvertTo-BylawSourceKey -Text ([string] $key)) = $(ConvertTo-BylawSourceLiteral -Value $Value[$key])"
        }
        return "[ordered]@{ $($pairs -join '; ') }"
    }
    if ($Value -is [System.Collections.IEnumerable]) {
        $items = foreach ($item in $Value) {
            ConvertTo-BylawSourceLiteral -Value $item
        }
        return "@($($items -join ', '))"
    }
    ConvertTo-BylawSourceString -Text ([string] $Value)
}

function ConvertTo-BylawSourceString {
    # A single-quoted PowerShell string.
    param([Parameter(Mandatory)] [AllowEmptyString()] [string] $Text)

    "'" + $Text.Replace("'", "''") + "'"
}

function ConvertTo-BylawSourceWord {
    # A bare word when PowerShell reads it as one, otherwise a quoted string.
    param([Parameter(Mandatory)] [string] $Text)

    if ($Text -match '^[A-Za-z][A-Za-z0-9_.]*$' -and $Text -notmatch '\.$') {
        return $Text
    }
    ConvertTo-BylawSourceString -Text $Text
}

function ConvertTo-BylawSourceKey {
    param([Parameter(Mandatory)] [string] $Text)

    if ($Text -match '^[A-Za-z_][A-Za-z0-9_]*$') {
        return $Text
    }
    ConvertTo-BylawSourceString -Text $Text
}
