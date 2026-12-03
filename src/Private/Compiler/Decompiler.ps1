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
# Role GUID -> built-in role name, from the bundled role map; read on first use.
$script:BylawDecompileRoleNames = $null

function ConvertTo-BylawPolicySource {
    # The .bylaw.ps1 text for one policy definition. Returns Name, Script, EscapeHatch (how many
    # Condition statements it needed) and Problem (why it can't be converted, or $null).
    param(
        [Parameter(Mandatory)] [System.Collections.IDictionary] $Definition,
        [Parameter(Mandatory)] [BylawAliasSnapshot] $Snapshot,
        [Parameter(Mandatory)] [string] $Format,
        [string] $Source = '',

        # The name to use when the definition has none, such as its file's name.
        [string] $FallbackName = '',

        # Arrays whose [*] field conditions are kept as written, for Condition, rather than
        # rewritten as counts: set on the second try, when the rewrite would go over Azure's limit
        # of 5 field counts per array (#115).
        [string[]] $KeepArrays = @()
    )

    $name = [string] (Get-BylawDictionaryValue -Dictionary $Definition -Key 'name')
    $properties = Get-BylawDictionaryValue -Dictionary $Definition -Key 'properties'
    if ($properties -isnot [System.Collections.IDictionary]) {
        $properties = $Definition
    }
    $result = [pscustomobject]@{ Name = $name; Script = $null; EscapeHatch = 0; Problem = $null; UnknownType = $false; NameFromFile = $false; ModeMissing = $false; Templates = [ordered]@{}; ReferenceIds = [ordered]@{} }
    $fail = { param($Message) $result.Problem = $Message; $result }

    $isInitiative = $null -ne (Get-BylawDictionaryValue -Dictionary $properties -Key 'policyDefinitions')
    $rule = Get-BylawDictionaryValue -Dictionary $properties -Key 'policyRule'
    if ($rule -is [System.Collections.IDictionary]) {
        # A copy, with what Azure reads the same way written one way, so the input isn't changed.
        $rule = ConvertFrom-BylawJson -Json (ConvertTo-BylawJson -InputObject $rule)
        Repair-BylawDecompileCondition -Value $rule
        # The existence condition, not the deployment template, in forms the language can write. The
        # if condition is rewritten after it is split into conjuncts, below.
        $details = Get-BylawDictionaryValue -Dictionary (Get-BylawDictionaryValue -Dictionary $rule -Key 'then') -Key 'details'
        foreach ($owner in @(, @($details, 'existenceCondition'))) {
            if ($owner[0] -isnot [System.Collections.IDictionary]) {
                continue
            }
            foreach ($key in @($owner[0].Keys)) {
                if ([string]::Equals([string] $key, $owner[1], [System.StringComparison]::OrdinalIgnoreCase)) {
                    $owner[0][$key] = ConvertTo-BylawPositiveCondition -Condition $owner[0][$key] -Snapshot $Snapshot -KeepArrays $KeepArrays
                }
            }
        }
    }
    $if = Get-BylawDictionaryValue -Dictionary $rule -Key 'if'
    $then = Get-BylawDictionaryValue -Dictionary $rule -Key 'then'
    if (-not $isInitiative -and ($null -eq $if -or $then -isnot [System.Collections.IDictionary])) {
        return & $fail 'It has no policyRule with if and then, or policyDefinitions.'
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
    # The top-level version is PolicyVersion, which only plain JSON writes: EPAC's schemas don't
    # have it (ADR-0016).
    if ($Format -eq 'Epac' -and $null -ne (Get-BylawDictionaryValue -Dictionary $properties -Key 'version')) {
        return & $fail 'It has a top-level version, for Azure''s custom policy versioning, which EPAC''s schemas don''t have (ADR-0016). Convert it as plain JSON, where it is Properties PolicyVersion.'
    }
    $mode = [string] (Get-BylawDictionaryValue -Dictionary $properties -Key 'mode')
    $kubernetes = $mode -eq $script:BylawKubernetesMode
    if ($mode -and $mode -notin 'All', 'Indexed' -and -not $kubernetes) {
        # ADR-0051: Azure rejects the data-plane modes in a custom definition, which is all Bylaw
        # builds (measured 2026-12-02).
        $builtInOnly = $script:BylawBuiltInOnlyModes | Where-Object { $_ -eq $mode } | Select-Object -First 1
        if ($builtInOnly) {
            return & $fail "Its mode, $builtInOnly, is one Azure allows only in built-in definitions, so Bylaw can't build it (ADR-0051)."
        }
        return & $fail "Its mode, $mode, is a resource provider mode Bylaw doesn't support yet (ADR-0051)."
    }
    # The form before templateInfo, for the retired Gatekeeper v2 add-on, is reported before its
    # if, whose type list has the 'AKS Engine' pseudo-type that went with it.
    if ($kubernetes -and $then -is [System.Collections.IDictionary]) {
        $kubernetesDetails = Get-BylawDictionaryValue -Dictionary $then -Key 'details'
        if ($kubernetesDetails -is [System.Collections.IDictionary] -and $null -ne (Get-BylawDictionaryValue -Dictionary $kubernetesDetails -Key 'constraintTemplate')) {
            return & $fail $script:BylawKubernetesLegacyProblem
        }
    }
    $result.ModeMissing = -not $isInitiative -and -not $mode
    # Parameters, with the DSL name each JSON name is written as.
    $parameterData = Get-BylawDictionaryValue -Dictionary $properties -Key 'parameters'
    $parameters = [System.Collections.Generic.List[object]]::new()
    # By JSON name exactly: a reference written in other casing stays as written, as Arm, since
    # Param writes the declared name.
    $names = [System.Collections.Generic.Dictionary[string, string]]::new([System.StringComparer]::Ordinal)
    if ($parameterData -is [System.Collections.IDictionary]) {
        foreach ($jsonName in $parameterData.Keys) {
            $spec = ConvertTo-BylawParameterSpec -JsonName ([string] $jsonName) -Data $parameterData[$jsonName]
            $parameters.Add($spec)
            $names[[string] $jsonName] = $spec.DslName
        }
    }
    $context = [pscustomobject]@{
        Snapshot     = $Snapshot
        Type         = $null
        TypeKnown    = $false
        ParameterMap = $names
        EscapeHatch  = 0
    }
    if ($isInitiative) {
        $body = Get-BylawInitiativeBodySource -Properties $properties -Context $context -Format $Format
        if ($body.Problem) {
            return & $fail $body.Problem
        }
        $result.ReferenceIds = $body.ReferenceIds
        $lines = [System.Collections.Generic.List[string]]::new()
        $lines.Add("# Converted from $Source by ConvertTo-Bylaw.")
        $lines.Add("Initiative $(ConvertTo-BylawSourceString -Text $name) {")
        $lines.Add('')
        foreach ($line in Get-BylawPropertiesSource -Properties $properties) {
            $lines.Add("    $line")
        }
        if ($parameters.Count -gt 0) {
            $lines.Add('')
            foreach ($spec in $parameters) {
                foreach ($line in Get-BylawParameterSource -Spec $spec -Format $Format) {
                    $lines.Add("    $line")
                }
            }
        }
        foreach ($line in $body.Lines) {
            $lines.Add($(if ($line) { "    $line" } else { '' }))
        }
        $lines.Add('}')
        $result.Script = ($lines -join "`n") + "`n"
        return $result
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
    $types = @()
    foreach ($conjunct in @($conjuncts)) {
        if ($null -eq $type -and (Test-BylawTypeCondition -Condition $conjunct)) {
            $type = [string] (Get-BylawDictionaryValue -Dictionary $conjunct -Key 'equals')
            $null = $conjuncts.Remove($conjunct)
        }
        elseif ($kubernetes -and $null -eq $type -and $conjunct -is [System.Collections.IDictionary] -and @($conjunct.Keys).Count -eq 2 -and
            [string] (Get-BylawDictionaryValue -Dictionary $conjunct -Key 'field') -eq 'type' -and (Get-BylawDictionaryValue -Dictionary $conjunct -Key 'in') -is [System.Collections.IList]) {
            # type in [ ... ]: written as Resource with each type; one type is type equals it.
            $types = @((Get-BylawDictionaryValue -Dictionary $conjunct -Key 'in') | ForEach-Object { [string] $_ })
            $type = $types[0]
            $null = $conjuncts.Remove($conjunct)
        }
    }
    if ($kubernetes) {
        $others = @($types + @($type) | Where-Object { $_ -and $_ -notin $script:BylawKubernetesClusterTypes } | Select-Object -Unique)
        if ($null -eq $type -or $others.Count -gt 0) {
            $what = if ($others.Count -gt 0) { "type $($others -join ', '), which isn't a cluster type" } else { 'no cluster type' }
            return & $fail "Its if has $what. A Kubernetes policy applies to $($script:BylawKubernetesClusterTypes -join ' or ') (ADR-0051)."
        }
        if ($conjuncts.Count -gt 0) {
            return & $fail "Its if tests more than the cluster type, which a Kubernetes policy doesn't: the constraint template decides what complies (ADR-0051)."
        }
    }
    # Each conjunct in forms the language can write, after the split, so a rewrite that makes a
    # group, such as not(anyOf[ ... ]) becoming allOf[ ... ], stays one conjunct, as in the input.
    for ($i = 0; $i -lt $conjuncts.Count; $i++) {
        $conjuncts[$i] = ConvertTo-BylawPositiveCondition -Condition $conjuncts[$i] -Snapshot $Snapshot -KeepArrays $KeepArrays
    }
    # Azure allows at most 5 field counts on one array in a rule, existence condition included.
    # The rewrite writes one count per [*] condition, and conditions on one array can rarely be
    # combined into one count exactly: anyOf of "every element" isn't "every element" of an anyOf.
    # A [*] field condition isn't a count, so on an array that would go over, they are kept as
    # written instead, and convert with Condition (#115).
    if ($KeepArrays.Count -eq 0) {
        $counts = @{}
        Measure-BylawJsonFieldCount -Condition @($conjuncts) -Counts $counts
        foreach ($owner in @(, @($details, 'existenceCondition'))) {
            if ($owner[0] -is [System.Collections.IDictionary]) {
                Measure-BylawJsonFieldCount -Condition (Get-BylawDictionaryValue -Dictionary $owner[0] -Key $owner[1]) -Counts $counts
            }
        }
        $over = @($counts.Keys | Where-Object { $counts[$_] -gt 5 })
        if ($over.Count -gt 0) {
            return ConvertTo-BylawPolicySource -Definition $Definition -Snapshot $Snapshot -Format $Format -Source $Source -FallbackName $FallbackName -KeepArrays $over
        }
    }
    if ($type) {
        # The type keeps the input's spelling, as the compiler keeps the author's (ADR-0008).
        $context.Type = $type
        $context.TypeKnown = [bool] $Snapshot.GetTypeName($type)
    }
    # The file builds only with -AllowUnknownAlias when it uses a type or alias the snapshot
    # doesn't have, anywhere: the type, a related type, or a field, including one in Condition.
    $result.UnknownType = Test-BylawDecompileUnknownAlias -Rule $rule -Snapshot $Snapshot
    # The effect, with its details; see Get-BylawEffectSource. It needs the parameters, and for the
    # details the alias context of the rule's type and the related type.
    $effect = Get-BylawEffectSource -Then $then -Parameters $parameters -Context $context -Format $Format -Name $name
    if ($effect.Problem) {
        return & $fail $effect.Problem
    }
    $result.Templates = $effect.Templates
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
            foreach ($line in Get-BylawParameterSource -Spec $spec -Format $Format) {
                $lines.Add("    $line")
            }
        }
    }
    $lines.Add('')
    $resource = if (@($types | Select-Object -Unique).Count -gt 1) {
        (@($types | Select-Object -Unique) | ForEach-Object { ConvertTo-BylawSourceString -Text $_ }) -join ', '
    }
    elseif ($type) {
        ConvertTo-BylawSourceString -Text $context.Type
    }
    else {
        '*'
    }
    # Without conditions, as with most IfNotExists policies, Resource needs no block (ADR-0002).
    if ($conjuncts.Count -eq 0 -and $null -eq $violation) {
        $lines.Add("    Resource $resource")
    }
    else {
        $lines.Add("    Resource $resource {")
    }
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
    if ($conjuncts.Count -gt 0 -or $null -ne $violation) {
        $lines.Add('    }')
    }
    $lines.Add('')
    foreach ($line in $effect.Lines) {
        $lines.Add("    $line")
    }
    $lines.Add('}')

    $result.Script = ($lines -join "`n") + "`n"
    $result.EscapeHatch = $context.EscapeHatch
    $result
}

function Repair-BylawDecompileCondition {
    # Writes exists: "true" and "false", which Azure reads as booleans, as booleans, so they convert
    # to Must -Exist. In place.
    param([AllowNull()] [object] $Value)

    if ($Value -is [System.Collections.IDictionary]) {
        foreach ($key in @($Value.Keys)) {
            $item = $Value[$key]
            if ([string] $key -eq 'exists' -and $item -is [string] -and $item -in 'true', 'false') {
                $Value[$key] = [bool]::Parse($item)
            }
            else {
                Repair-BylawDecompileCondition -Value $item
            }
        }
    }
    elseif ($Value -is [System.Collections.IList]) {
        foreach ($item in $Value) {
            Repair-BylawDecompileCondition -Value $item
        }
    }
}

function Measure-BylawJsonFieldCount {
    # Adds the field counts in policy JSON conditions to Counts, by array, lower-cased, as
    # Test-BylawRuleLimit counts them in the compiled rule (BYL3050).
    param([AllowNull()] [object] $Condition, [Parameter(Mandatory)] [hashtable] $Counts)

    if ($Condition -is [System.Collections.IDictionary]) {
        foreach ($key in @($Condition.Keys)) {
            $item = $Condition[$key]
            if ([string] $key -eq 'count' -and $item -is [System.Collections.IDictionary]) {
                $field = Get-BylawDictionaryValue -Dictionary $item -Key 'field'
                if ($field -is [string]) {
                    $Counts[$field.ToLowerInvariant()] = 1 + [int] $Counts[$field.ToLowerInvariant()]
                }
            }
            Measure-BylawJsonFieldCount -Condition $item -Counts $Counts
        }
    }
    elseif ($Condition -is [System.Collections.IList]) {
        foreach ($item in $Condition) {
            Measure-BylawJsonFieldCount -Condition $item -Counts $Counts
        }
    }
}

function ConvertTo-BylawPositiveCondition {
    # A condition with each field condition that needs Condition written in a form the language
    # can write (ADR-0045), where one is exact: a not around a single field, and a [*] field that
    # no enclosing count iterates. See ConvertTo-BylawPositiveLeaf. CountArrays: the arrays
    # enclosing counts iterate.
    param([AllowNull()] [object] $Condition, [Parameter(Mandatory)] [object] $Snapshot, [string[]] $CountArrays = @(), [string[]] $KeepArrays = @())

    if ($Condition -isnot [System.Collections.IDictionary]) {
        return , $Condition
    }
    $keys = @($Condition.Keys)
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
            foreach ($countKey in @($count.Keys)) {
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

    if ($Condition -isnot [System.Collections.IDictionary] -or @($Condition.Keys).Count -ne 1) {
        return $null
    }
    $kind = [string] @($Condition.Keys)[0]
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

    if ($Condition -isnot [System.Collections.IDictionary] -or @($Condition.Keys).Count -ne 2) {
        return $null
    }
    $count = Get-BylawDictionaryValue -Dictionary $Condition -Key 'count'
    $operatorKey = @($Condition.Keys) | Where-Object { [string] $_ -ne 'count' } | Select-Object -First 1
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
        # Arrays to keep [*] conditions on as written, as the rule limit requires (#115).
        [string[]] $KeepArrays = @()
    )

    $inverses = @('equals', 'notEquals', 'in', 'notIn', 'like', 'notLike', 'match', 'notMatch', 'matchInsensitively', 'notMatchInsensitively', 'contains', 'notContains', 'containsKey', 'notContainsKey')
    if ($Leaf.Subject -eq 'value') {
        # A value has no missing case, so not(v equals x) is v notEquals x, and so on for each
        # operator with a complement (#91). The ordering operators are kept as written, as for fields.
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

function Test-BylawDecompileUnknownAlias {
    # True when a rule uses a resource type or alias the snapshot doesn't have.
    param([AllowNull()] [object] $Rule, [Parameter(Mandatory)] [BylawAliasSnapshot] $Snapshot)

    $pending = [System.Collections.Generic.Stack[object]]::new()
    $pending.Push($Rule)
    while ($pending.Count -gt 0) {
        $value = $pending.Pop()
        if ($value -is [System.Collections.IDictionary]) {
            foreach ($key in @($value.Keys)) {
                $item = $value[$key]
                $name = [string] $key
                if ($item -is [string] -and $name -eq 'field' -and $item.Contains('/') -and -not $item.StartsWith('[') -and -not $Snapshot.FindAlias($item)) {
                    return $true
                }
                # The type condition's value, and a related type in an IfNotExists effect's details.
                $typeName = if ($item -is [string] -and $name -eq 'equals' -and [string] (Get-BylawDictionaryValue -Dictionary $value -Key 'field') -eq 'type') { $item }
                elseif ($name -eq 'details' -and $item -is [System.Collections.IDictionary]) { [string] (Get-BylawDictionaryValue -Dictionary $item -Key 'type') }
                else { '' }
                if ($typeName -and $typeName.Contains('/') -and -not $typeName.StartsWith('[') -and -not $Snapshot.GetTypeName($typeName)) {
                    return $true
                }
                if ($item -is [System.Collections.IDictionary] -or $item -is [System.Collections.IList]) {
                    $pending.Push($item)
                }
            }
        }
        elseif ($value -is [System.Collections.IList]) {
            foreach ($item in $value) {
                $pending.Push($item)
            }
        }
    }
    $false
}

function Get-BylawInitiativeBodySource {
    # An initiative's DefinitionGroup and PolicyDefinition statements (ADR-0033, ADR-0035). EPAC
    # members from the build are policyDefinitionName, written by name; any ID is written with -Id
    # as it is, or as the GUID alone for a built-in policy. Returns Lines, Problem, and ReferenceIds:
    # the reference IDs given to members without one, by their index in policyDefinitions.
    param([Parameter(Mandatory)] [System.Collections.IDictionary] $Properties, [Parameter(Mandatory)] [pscustomobject] $Context, [Parameter(Mandatory)] [string] $Format)

    $result = [pscustomobject]@{ Lines = [System.Collections.Generic.List[string]]::new(); Problem = $null; ReferenceIds = [ordered]@{} }
    $groups = Get-BylawDictionaryValue -Dictionary $Properties -Key 'policyDefinitionGroups'
    if ($null -ne $groups) {
        $result.Lines.Add('')
    }
    foreach ($group in @($groups | Where-Object { $null -ne $_ })) {
        $groupName = [string] (Get-BylawDictionaryValue -Dictionary $group -Key 'name')
        $header = "DefinitionGroup $(ConvertTo-BylawSourceString -Text $groupName)"
        $line = $header
        $entries = [ordered]@{}
        foreach ($key in @($group.Keys)) {
            $option = @('displayName', 'category', 'description', 'additionalMetadataId') | Where-Object { $_ -eq [string] $key } | Select-Object -First 1
            if ([string] $key -eq 'name') {
                continue
            }
            if (-not $option) {
                $result.Problem = "Its definition group '$groupName' has $key, which Bylaw can't write."
                return $result
            }
            if ($Format -eq 'Epac' -and $option -ne 'additionalMetadataId') {
                $result.Problem = "Its definition group '$groupName' has $option, which the EPAC schema doesn't allow. Convert it as plain JSON, without `$schema, to keep it."
                return $result
            }
            $optionName = $option.Substring(0, 1).ToUpperInvariant() + $option.Substring(1)
            $entries[$optionName] = ConvertTo-BylawSourceString -Text ([string] $group[$key])
            $line += " -$optionName $($entries[$optionName])"
        }
        if ($line.Length -le 120) {
            $result.Lines.Add($line)
            continue
        }
        # Too long for one line: the options in a hashtable after the name, one per line (ADR-0033).
        foreach ($sourceLine in ConvertTo-BylawSourceHashtable -Name $header -Entries $entries -Verbatim @($entries.Keys)) {
            $result.Lines.Add($sourceLine)
        }
    }

    # A member without a policyDefinitionReferenceId, which Azure generates when it's left out, is
    # named after its policy: its name, or the last part of its ID, made unique with -2, -3 and so
    # on. Bylaw always writes one, so the proof compares the input with these filled in.
    $members = @((Get-BylawDictionaryValue -Dictionary $Properties -Key 'policyDefinitions') | Where-Object { $null -ne $_ })
    $taken = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($member in $members) {
        $existing = [string] (Get-BylawDictionaryValue -Dictionary $member -Key 'policyDefinitionReferenceId')
        if ($existing) {
            $null = $taken.Add($existing)
        }
    }
    for ($index = 0; $index -lt $members.Count; $index++) {
        $member = $members[$index]
        if ($member -isnot [System.Collections.IDictionary] -or [string] (Get-BylawDictionaryValue -Dictionary $member -Key 'policyDefinitionReferenceId')) {
            continue
        }
        $base = [string] (Get-BylawDictionaryValue -Dictionary $member -Key 'policyDefinitionName')
        if (-not $base) {
            $base = ([string] (Get-BylawDictionaryValue -Dictionary $member -Key 'policyDefinitionId')).TrimEnd('/').Split('/')[-1]
        }
        if (-not $base) {
            continue
        }
        $candidate = $base
        $count = 1
        while (-not $taken.Add($candidate)) {
            $count++
            $candidate = "$base-$count"
        }
        $result.ReferenceIds["$index"] = $candidate
    }

    for ($index = 0; $index -lt $members.Count; $index++) {
        $member = $members[$index]
        if ($member -isnot [System.Collections.IDictionary]) {
            $result.Problem = 'Its policyDefinitions has an entry that isn''t an object.'
            return $result
        }
        # effectiveDefinitionVersion and latestDefinitionVersion are set by Azure, on built-in and
        # deployed initiatives, to report the version it resolved: they're ignored, like versions.
        $unknown = @($member.Keys | Where-Object { [string] $_ -notin 'policyDefinitionReferenceId', 'policyDefinitionName', 'policyDefinitionId', 'definitionVersion', 'parameters', 'groupNames', 'effectiveDefinitionVersion', 'latestDefinitionVersion' })
        if ($unknown.Count -gt 0) {
            $result.Problem = "Its member $(Get-BylawDictionaryValue -Dictionary $member -Key 'policyDefinitionReferenceId') has $($unknown -join ', '), which Bylaw can't write."
            return $result
        }
        $referenceId = if ($result.ReferenceIds.Contains("$index")) { $result.ReferenceIds["$index"] } else { [string] (Get-BylawDictionaryValue -Dictionary $member -Key 'policyDefinitionReferenceId') }
        $policyName = [string] (Get-BylawDictionaryValue -Dictionary $member -Key 'policyDefinitionName')
        $id = [string] (Get-BylawDictionaryValue -Dictionary $member -Key 'policyDefinitionId')
        if ([bool] $policyName -eq [bool] $id) {
            $label = if ($referenceId) { $referenceId } else { $index + 1 }
            $result.Problem = "Its member $label needs exactly one of policyDefinitionName and policyDefinitionId."
            return $result
        }
        if ($policyName -and $Format -ne 'Epac') {
            $result.Problem = "Its member $referenceId uses policyDefinitionName, which only EPAC output writes. Add the EPAC `$schema, or use policyDefinitionId."
            return $result
        }

        # The options, in the order the keyword's help shows them.
        $options = [ordered]@{}
        if ($id) {
            $builtIn = '/providers/Microsoft.Authorization/policyDefinitions/'
            $guid = if ($id.StartsWith($builtIn, [System.StringComparison]::Ordinal)) { $id.Substring($builtIn.Length) } else { '' }
            $options['Id'] = if ($guid -match '^[0-9a-fA-F]{8}-([0-9a-fA-F]{4}-){3}[0-9a-fA-F]{12}$') { $guid } else { $id }
            $options['ReferenceId'] = $referenceId
        }
        elseif ($referenceId -cne $policyName) {
            $options['ReferenceId'] = $referenceId
        }
        $version = Get-BylawDictionaryValue -Dictionary $member -Key 'definitionVersion'
        if ($null -ne $version) {
            $options['Version'] = [string] $version
        }
        $groupNames = @((Get-BylawDictionaryValue -Dictionary $member -Key 'groupNames') | Where-Object { $null -ne $_ })
        if ($groupNames.Count -gt 0) {
            $options['Group'] = $groupNames
        }
        $values = [System.Collections.Generic.List[string]]::new()
        $memberParameters = Get-BylawDictionaryValue -Dictionary $member -Key 'parameters'
        if ($memberParameters -is [System.Collections.IDictionary]) {
            foreach ($key in $memberParameters.Keys) {
                $entry = $memberParameters[$key]
                if ($entry -isnot [System.Collections.IDictionary] -or @($entry.Keys).Count -ne 1 -or -not $entry.Contains('value')) {
                    $result.Problem = "Its member $referenceId passes parameter $key as something other than { value }."
                    return $result
                }
                $values.Add("$(ConvertTo-BylawSourceKey -Text ([string] $key)) = $(ConvertTo-BylawSourceValue -Value $entry['value'] -Context $Context -InWhere $false)")
            }
        }

        $result.Lines.Add('')
        $inline = 'PolicyDefinition'
        if ($policyName) {
            $inline += " $(ConvertTo-BylawSourceString -Text $policyName)"
        }
        foreach ($key in $options.Keys) {
            $inline += " -$key $(ConvertTo-BylawMemberOptionSource -Value $options[$key])"
        }
        # PolicyDefinition 'name' -Group G -Parameters @{ one per line }, when its first line fits.
        $oneLine = @(if ($values.Count -eq 0) { $inline } else { Format-BylawMemberParameterBlock -Header "$inline -Parameters" -Values $values })
        if ($oneLine[0].Length -le 120 -or ($options.Count -eq 0 -and $values.Count -eq 0)) {
            foreach ($line in $oneLine) {
                $result.Lines.Add($line)
            }
            continue
        }
        # Too long for one line, as IDs often are: the options in a hashtable after the name, one
        # per line, or with Id, which has no name, all in the hashtable (ADR-0033).
        $header = 'PolicyDefinition'
        if ($policyName) {
            $header += " $(ConvertTo-BylawSourceString -Text $policyName)"
        }
        $entries = [ordered]@{}
        foreach ($key in $options.Keys) {
            $entries[$key] = ConvertTo-BylawMemberOptionSource -Value $options[$key] -Expression
        }
        if ($values.Count -gt 0) {
            $entries['Parameters'] = $null
        }
        $width = ($entries.Keys | ForEach-Object Length | Measure-Object -Maximum).Maximum
        $result.Lines.Add("$header @{")
        foreach ($key in $entries.Keys) {
            if ($key -eq 'Parameters') {
                foreach ($line in Format-BylawMemberParameterBlock -Header "    $($key.PadRight($width)) =" -Values $values -Expression) {
                    $result.Lines.Add($(if ($line.StartsWith('    ')) { $line } else { "    $line" }))
                }
            }
            else {
                $result.Lines.Add("    $($key.PadRight($width)) = $($entries[$key])")
            }
        }
        $result.Lines.Add('}')
    }
    $result
}

function Format-BylawMemberParameterBlock {
    # 'Header @{', one value per line, '}': [ordered] for more than one, to keep the JSON's order.
    param([Parameter(Mandatory)] [string] $Header, [Parameter(Mandatory)] [System.Collections.Generic.List[string]] $Values, [switch] $Expression)

    $indent = ' ' * ($Header.Length - $Header.TrimStart().Length)
    if ($Values.Count -eq 1) {
        "$Header @{"
        "$indent    $($Values[0])"
        "$indent}"
        return
    }
    $keys = @($Values | ForEach-Object { $_.Substring(0, $_.IndexOf(' = ')) })
    $width = ($keys | Measure-Object -Property Length -Maximum).Maximum
    # As an argument, [ordered] needs parentheses; as a hashtable value, it doesn't. Inside the
    # parentheses the entries are two levels in and the closing line one, as PSScriptAnalyzer's
    # consistent indentation rule has it.
    $open, $close, $inner = if ($Expression) { '[ordered]@{', "$indent}", "$indent    " } else { '([ordered]@{', "$indent    })", "$indent        " }
    "$Header $open"
    foreach ($value in $Values) {
        $key = $value.Substring(0, $value.IndexOf(' = '))
        "$inner$($key.PadRight($width))$($value.Substring($key.Length))"
    }
    $close
}

function ConvertTo-BylawMemberOptionSource {
    # A PolicyDefinition option as an argument, or with -Expression as a hashtable value: a string,
    # or for -Group a list.
    param([Parameter(Mandatory)] [object] $Value, [switch] $Expression)

    $items = @($Value)
    if ($items.Count -eq 1) {
        return ConvertTo-BylawSourceString -Text ([string] $items[0])
    }
    $list = ($items | ForEach-Object { ConvertTo-BylawSourceString -Text ([string] $_) }) -join ', '
    if ($Expression) { "@($list)" } else { $list }
}

function Get-BylawEffectSource {
    # The effect statement: Effect for Audit, Deny and Disabled, or the keyword whose details the
    # rule has (ADR-0017, ADR-0024, ADR-0029 to ADR-0031), with -Effect (Param X) when an effect parameter
    # isn't the one EPAC output generates. Returns Lines, Templates (DeployIfNotExists templates,
    # by path relative to the file) and Problem.
    param(
        [Parameter(Mandatory)] [System.Collections.IDictionary] $Then,
        [Parameter(Mandatory)] [AllowEmptyCollection()] [System.Collections.Generic.List[object]] $Parameters,
        [Parameter(Mandatory)] [pscustomobject] $Context,
        [Parameter(Mandatory)] [string] $Format,
        [Parameter(Mandatory)] [string] $Name
    )

    $result = [pscustomobject]@{ Lines = @(); Templates = [ordered]@{}; Problem = $null }
    $effectValue = Get-BylawDictionaryValue -Dictionary $Then -Key 'effect'
    $details = Get-BylawDictionaryValue -Dictionary $Then -Key 'details'

    # The parameter behind [parameters('x')], if that is the effect.
    $spec = $null
    if ($effectValue -is [string] -and $effectValue -match "^\[parameters\('([^']+)'\)\]$") {
        $jsonName = $Matches[1]
        $spec = $Parameters | Where-Object { $_.JsonName -eq $jsonName } | Select-Object -First 1
        if ($null -eq $spec) {
            $result.Problem = "Its effect uses parameter '$jsonName', which it doesn't declare."
            return $result
        }
        # EPAC output names the effect parameter Effect, and describes it, itself (ADR-0023).
        $spec | Add-Member -NotePropertyName IsEffect -NotePropertyValue $true -Force
    }
    elseif ($effectValue -isnot [string]) {
        $result.Problem = 'Its effect isn''t a name or a parameter.'
        return $result
    }

    # Which keyword: from the details' shape, since the effect is often a parameter.
    $keyword = if ($null -eq $details) {
        $allowed = if ($spec) { @($spec.AllowedValues) + @($spec.Default) } else { @($effectValue) }
        if ($allowed -contains 'Manual') { 'Manual' } else { 'Effect' }
    }
    elseif ($details -isnot [System.Collections.IDictionary]) {
        'Append'
    }
    elseif ($null -ne (Get-BylawDictionaryValue -Dictionary $details -Key 'operations')) { 'Modify' }
    elseif ($null -ne (Get-BylawDictionaryValue -Dictionary $details -Key 'actionNames')) { 'DenyAction' }
    elseif ($null -ne (Get-BylawDictionaryValue -Dictionary $details -Key 'defaultState')) { 'Manual' }
    elseif ($null -ne (Get-BylawDictionaryValue -Dictionary $details -Key 'deployment')) { 'DeployIfNotExists' }
    elseif ($null -ne (Get-BylawDictionaryValue -Dictionary $details -Key 'type')) { 'AuditIfNotExists' }
    elseif ($null -ne (Get-BylawDictionaryValue -Dictionary $details -Key 'templateInfo') -or $null -ne (Get-BylawDictionaryValue -Dictionary $details -Key 'mutationInfo')) { 'Kubernetes' }
    else { $null }
    if ($null -eq $keyword -and $null -ne (Get-BylawDictionaryValue -Dictionary $details -Key 'constraintTemplate')) {
        $result.Problem = $script:BylawKubernetesLegacyProblem
        return $result
    }
    if ($null -eq $keyword) {
        $result.Problem = 'Its effect''s details aren''t a shape ConvertTo-Bylaw recognises.'
        return $result
    }

    # The effect option: nothing for the keyword's own literal effect, or for EPAC's generated
    # parameter; otherwise the parameter.
    $effectOption = ''
    if ($keyword -eq 'Effect') {
        if ($spec) {
            if ($Format -eq 'Epac' -and (Test-BylawGeneratedEffectParameter -Spec $spec -Allowed $script:BylawDecompileEffects)) {
                $result.Lines = @("Effect $($spec.Default)")
                $null = $Parameters.Remove($spec)
            }
            else {
                $result.Lines = @("Effect (Param $($spec.DslName))")
            }
        }
        elseif ($canonical = $script:BylawDecompileEffects | Where-Object { $_ -eq $effectValue } | Select-Object -First 1) {
            $result.Lines = @("Effect $canonical")
        }
        else {
            $result.Problem = "Its effect, $effectValue, isn't one Bylaw can write."
        }
        return $result
    }
    if ($keyword -eq 'Kubernetes') {
        return Get-BylawKubernetesSource -EffectValue $effectValue -Spec $spec -Details $details -Parameters $Parameters -Context $Context -Format $Format -Name $Name
    }
    if ($keyword -in 'Modify', 'DeployIfNotExists' -and @((Get-BylawDictionaryValue -Dictionary $details -Key 'roleDefinitionIds') | Where-Object { $_ }).Count -eq 0) {
        $result.Problem = "Its $keyword details have no roleDefinitionIds, which Azure needs to remediate."
        return $result
    }
    $generated = @($script:BylawEffectKeywords[$keyword].Generated)
    if ($spec) {
        if ($Format -eq 'Epac' -and $spec.Default -eq $keyword -and (Test-BylawGeneratedEffectParameter -Spec $spec -Allowed $generated)) {
            $null = $Parameters.Remove($spec)
        }
        else {
            $effectOption = " -Effect (Param $($spec.DslName))"
        }
    }
    elseif ($effectValue -ne $keyword) {
        $result.Problem = "Its effect, $effectValue, doesn't match its details, which are $keyword's."
        return $result
    }

    switch ($keyword) {
        'Manual' {
            $state = [string] (Get-BylawDictionaryValue -Dictionary $details -Key 'defaultState')
            $stateOption = if ($state) { " -DefaultState $($state -replace '-', '')" } else { '' }
            $result.Lines = @("Manual$stateOption$effectOption")
        }
        'DenyAction' {
            $actions = @((Get-BylawDictionaryValue -Dictionary $details -Key 'actionNames'))
            if ($actions.Count -ne 1 -or $actions[0] -ne 'delete') {
                $result.Problem = "Its DenyAction blocks $($actions -join ', '); Bylaw writes DenyAction Delete only."
                return $result
            }
            $cascade = Get-BylawDictionaryValue -Dictionary (Get-BylawDictionaryValue -Dictionary $details -Key 'cascadeBehaviors') -Key 'resourceGroup'
            $cascadeOption = if ($cascade) { " -CascadeBehavior $((Get-Culture).TextInfo.ToTitleCase(([string] $cascade).ToLowerInvariant()))" } else { '' }
            $result.Lines = @("DenyAction Delete$cascadeOption$effectOption")
        }
        'Append' {
            $body = foreach ($operation in @($details)) {
                $field = ConvertTo-BylawOperationField -Name ([string] (Get-BylawDictionaryValue -Dictionary $operation -Key 'field')) -Context $Context -AllowArray -AllowElementProperty
                if ($null -eq $field) {
                    $result.Problem = "It appends to $(Get-BylawDictionaryValue -Dictionary $operation -Key 'field'), a field Bylaw can't write in Append."
                    return $result
                }
                "$field | Add $(ConvertTo-BylawArgumentSource -Value (Get-BylawDictionaryValue -Dictionary $operation -Key 'value') -Context $Context)"
            }
            $result.Lines = @(Format-BylawBlock -Header "Append$effectOption" -Body @($body))
        }
        'Modify' {
            $roles = ConvertTo-BylawRoleSource -Ids (Get-BylawDictionaryValue -Dictionary $details -Key 'roleDefinitionIds')
            $conflict = Get-BylawDictionaryValue -Dictionary $details -Key 'conflictEffect'
            $conflictOption = if ($conflict) { " -ConflictEffect $((Get-Culture).TextInfo.ToTitleCase(([string] $conflict).ToLowerInvariant()))" } else { '' }
            $body = foreach ($operation in @((Get-BylawDictionaryValue -Dictionary $details -Key 'operations'))) {
                $kind = [string] (Get-BylawDictionaryValue -Dictionary $operation -Key 'operation')
                $verb = @('AddOrReplace', 'Add', 'Remove') | Where-Object { $_ -eq $kind } | Select-Object -First 1
                $field = ConvertTo-BylawOperationField -Name ([string] (Get-BylawDictionaryValue -Dictionary $operation -Key 'field')) -Context $Context -AllowArray -AllowElementProperty
                if ($null -eq $verb -or $null -eq $field) {
                    $result.Problem = "Its Modify operation '$kind' on $(Get-BylawDictionaryValue -Dictionary $operation -Key 'field') can't be written in Bylaw."
                    return $result
                }
                $line = "$field | $verb"
                $value = Get-BylawDictionaryValue -Dictionary $operation -Key 'value'
                if ($verb -ne 'Remove') {
                    $line += " $(ConvertTo-BylawArgumentSource -Value $value -Context $Context)"
                }
                $condition = Get-BylawDictionaryValue -Dictionary $operation -Key 'condition'
                if ($condition) {
                    $line += " -Condition (Arm $(ConvertTo-BylawSourceString -Text ([string] $condition)))"
                }
                $line
            }
            $result.Lines = @(Format-BylawBlock -Header "Modify -Role $roles$conflictOption$effectOption" -Body @($body))
        }
        default {
            # AuditIfNotExists and DeployIfNotExists: the related resource and its existence
            # condition, as compliant statements with the related type's aliases (ADR-0030).
            $type = [string] (Get-BylawDictionaryValue -Dictionary $details -Key 'type')
            $related = [pscustomobject]@{ Snapshot = $Context.Snapshot; Type = $type; TypeKnown = [bool] $Context.Snapshot.GetTypeName($type); ParameterMap = $Context.ParameterMap; EscapeHatch = 0 }
            # The related type is the first positional parameter, like Resource's (ADR-0030).
            $header = "$keyword $(ConvertTo-BylawSourceString -Text $related.Type)"
            # AuditIfNotExists only has -Role when its details have roleDefinitionIds, which Azure
            # doesn't use for it, but some built-in policies have (BYL3096).
            $roleIds = @((Get-BylawDictionaryValue -Dictionary $details -Key 'roleDefinitionIds') | Where-Object { $_ })
            if ($keyword -eq 'DeployIfNotExists' -or $roleIds.Count -gt 0) {
                $header += " -Role $(ConvertTo-BylawRoleSource -Ids $roleIds)"
            }
            foreach ($option in @(@('name', 'Name'), @('resourceGroupName', 'ResourceGroupName'))) {
                $value = Get-BylawDictionaryValue -Dictionary $details -Key $option[0]
                if ($null -ne $value) {
                    $header += " -$($option[1]) $(ConvertTo-BylawArgumentSource -Value $value -Context $Context)"
                }
            }
            $scope = Get-BylawDictionaryValue -Dictionary $details -Key 'existenceScope'
            if ($scope) {
                $header += " -ExistenceScope $(ConvertTo-BylawScopeSource -Scope $scope)"
            }
            $delay = Get-BylawDictionaryValue -Dictionary $details -Key 'evaluationDelay'
            if ($delay -is [string] -and $delay.StartsWith('[')) {
                # A parameter or expression: (Param X) or (Arm '...').
                $header += " -EvaluationDelay $(ConvertTo-BylawArgumentSource -Value $delay -Context $Context)"
            }
            elseif ($delay) {
                $header += " -EvaluationDelay $delay"
            }
            $header += $effectOption
            $body = [System.Collections.Generic.List[string]]::new()
            $existence = Get-BylawDictionaryValue -Dictionary $details -Key 'existenceCondition'
            if ($null -ne $existence) {
                $statements = @(Get-BylawViolationStatement -Condition $existence -Context $related -ArrayAlias $null -InEach $false -Container 'And' -Compliance)
                $Context.EscapeHatch += $related.EscapeHatch
                $body.Add("Require $(ConvertTo-BylawSourceString -Text (Get-BylawRequirementDescription -Number 1 -Statements $statements)) {")
                foreach ($line in $statements) {
                    $body.Add("    $line")
                }
                $body.Add('}')
            }
            if ($keyword -eq 'DeployIfNotExists') {
                $deployment = Get-BylawDeploymentSource -Details $details -Context $Context -Name $Name
                if ($deployment.Problem) {
                    $result.Problem = $deployment.Problem
                    return $result
                }
                $result.Templates = $deployment.Templates
                foreach ($line in $deployment.Lines) {
                    $body.Add($line)
                }
            }
            $result.Lines = if ($body.Count -gt 0) { @(Format-BylawBlock -Header $header -Body $body.ToArray()) } else { @($header) }
        }
    }
    $result
}

function Get-BylawKeyVaultSecretSource {
    # (KeyVaultSecret -VaultId ... -SecretName ... [-SecretVersion ...]) for a template parameter
    # passed as { reference: { keyVault: { id }, secretName, secretVersion? } } with string parts
    # (ADR-0043); $null for anything else.
    param([AllowNull()] [object] $Entry, [Parameter(Mandatory)] [pscustomobject] $Context)

    if ($Entry -isnot [System.Collections.IDictionary] -or @($Entry.Keys).Count -ne 1 -or -not $Entry.Contains('reference')) {
        return $null
    }
    $reference = $Entry['reference']
    if ($reference -isnot [System.Collections.IDictionary] -or @($reference.Keys | Where-Object { [string] $_ -cnotin 'keyVault', 'secretName', 'secretVersion' }).Count -gt 0) {
        return $null
    }
    $vault = $reference['keyVault']
    if ($vault -isnot [System.Collections.IDictionary] -or @($vault.Keys).Count -ne 1 -or -not $vault.Contains('id')) {
        return $null
    }
    $parts = [ordered]@{ VaultId = $vault['id']; SecretName = $reference['secretName'] }
    if ($reference.Contains('secretVersion')) {
        $parts['SecretVersion'] = $reference['secretVersion']
    }
    $text = '(KeyVaultSecret'
    foreach ($part in $parts.GetEnumerator()) {
        if ($part.Value -isnot [string] -or [string]::IsNullOrWhiteSpace($part.Value)) {
            return $null
        }
        $text += " -$($part.Key) $(ConvertTo-BylawArgumentSource -Value $part.Value -Context $Context)"
    }
    "$text)"
}

function Get-BylawKubernetesSource {
    # Kubernetes -Effect ... -TemplateUrl ... and the rest of its details (ADR-0051), in the
    # hashtable form when it is longer than a line. An embedded template or mutation is written
    # beside the file, as a deployment template is.
    param(
        [AllowNull()] [object] $EffectValue,
        [AllowNull()] [object] $Spec,
        [Parameter(Mandatory)] [System.Collections.IDictionary] $Details,
        [Parameter(Mandatory)] [AllowEmptyCollection()] [System.Collections.Generic.List[object]] $Parameters,
        [Parameter(Mandatory)] [pscustomobject] $Context,
        [Parameter(Mandatory)] [string] $Format,
        [Parameter(Mandatory)] [string] $Name
    )

    $result = [pscustomobject]@{ Lines = @(); Templates = [ordered]@{}; Problem = $null }
    $known = @('templateInfo', 'mutationInfo', 'values') + @($script:BylawKubernetesMatchOptions.Values)
    $unknown = @($Details.Keys | Where-Object { [string] $_ -cnotin $known })
    if ($unknown.Count -gt 0) {
        $result.Problem = "Its Kubernetes details have $(($unknown | ForEach-Object { "'$_'" }) -join ', '), which Bylaw doesn't write (ADR-0051)."
        return $result
    }
    $mutation = $null -ne (Get-BylawDictionaryValue -Dictionary $Details -Key 'mutationInfo')
    $infoKey = if ($mutation) { 'mutationInfo' } else { 'templateInfo' }
    $info = Get-BylawDictionaryValue -Dictionary $Details -Key $infoKey
    $sourceType = [string] (Get-BylawDictionaryValue -Dictionary $info -Key 'sourceType')
    $entries = [ordered]@{}

    # The effect: Kubernetes has none of its own, so it is always written.
    $allowed = if ($mutation) { $script:BylawKubernetesMutationEffects } else { $script:BylawKubernetesTemplateEffects }
    if ($Spec) {
        if ($Format -eq 'Epac' -and (Test-BylawGeneratedEffectParameter -Spec $Spec -Allowed $allowed)) {
            $entries['Effect'] = ConvertTo-BylawSourceString -Text ([string] $Spec.Default)
            $null = $Parameters.Remove($Spec)
        }
        else {
            $entries['Effect'] = "(Param $($Spec.DslName))"
        }
    }
    else {
        $canonical = $allowed | Where-Object { $_ -eq [string] $EffectValue } | Select-Object -First 1
        if (-not $canonical) {
            $result.Problem = "Its effect, $EffectValue, isn't one a Kubernetes $(if ($mutation) { 'mutation' } else { 'constraint template' }) can have: $($allowed -join ', ')."
            return $result
        }
        # Quoted: in the hashtable form, Effect = Audit would run a command called Audit.
        $entries['Effect'] = ConvertTo-BylawSourceString -Text $canonical
    }

    $prefix = if ($mutation) { 'Mutation' } else { 'Template' }
    if ($sourceType -eq 'PublicURL') {
        $entries["${prefix}Url"] = ConvertTo-BylawSourceString -Text ([string] (Get-BylawDictionaryValue -Dictionary $info -Key 'url'))
    }
    elseif ($sourceType -eq 'Base64Encoded') {
        $content = [string] (Get-BylawDictionaryValue -Dictionary $info -Key 'content')
        try {
            $text = [System.Text.Encoding]::UTF8.GetString([System.Convert]::FromBase64String($content))
        }
        catch {
            $result.Problem = "Its $infoKey content isn't valid base64."
            return $result
        }
        $suffix = if ($mutation) { '.mutation' } else { '' }
        $path = "templates/$Name$suffix.yaml"
        $result.Templates[$path] = $text
        $entries["${prefix}File"] = ConvertTo-BylawSourceString -Text "./$path"
    }
    else {
        $result.Problem = "Its $infoKey has sourceType '$sourceType'; Bylaw writes PublicURL and Base64Encoded (ADR-0051)."
        return $result
    }

    foreach ($option in $script:BylawKubernetesMatchOptions.Keys) {
        $key = $script:BylawKubernetesMatchOptions[$option]
        if (@($Details.Keys) -ccontains $key) {
            $entries[$option] = ConvertTo-BylawArgumentSource -Value $Details[$key] -Context $Context
        }
    }
    $values = Get-BylawDictionaryValue -Dictionary $Details -Key 'values'
    if ($null -ne $values) {
        if ($values -isnot [System.Collections.IDictionary]) {
            $result.Problem = 'Its Kubernetes values aren''t an object.'
            return $result
        }
        $pairs = foreach ($key in $values.Keys) {
            "$(ConvertTo-BylawSourceKey -Text ([string] $key)) = $(ConvertTo-BylawArgumentSource -Value $values[$key] -Context $Context)"
        }
        $entries['Values'] = if (@($pairs).Count -gt 0) { "@{ $(@($pairs) -join '; ') }" } else { '@{ }' }
    }

    # One line when it fits, otherwise the hashtable form, one option per line.
    $line = 'Kubernetes ' + (@($entries.Keys | ForEach-Object { "-$_ $($entries[$_])" }) -join ' ')
    $result.Lines = if ($line.Length -le 120) {
        @($line)
    }
    else {
        @(ConvertTo-BylawSourceHashtable -Name 'Kubernetes' -Entries $entries -Verbatim @($entries.Keys))
    }
    $result
}

function Get-BylawDeploymentSource {
    # Deployment -TemplateFile ./templates/<name>.json, with -Parameters, -Scope and -Location
    # (ADR-0031). The template is written beside the converted file.
    param([Parameter(Mandatory)] [System.Collections.IDictionary] $Details, [Parameter(Mandatory)] [pscustomobject] $Context, [Parameter(Mandatory)] [string] $Name)

    $result = [pscustomobject]@{ Lines = @(); Templates = [ordered]@{}; Problem = $null }
    $deployment = Get-BylawDictionaryValue -Dictionary $Details -Key 'deployment'
    $properties = Get-BylawDictionaryValue -Dictionary $deployment -Key 'properties'
    $mode = [string] (Get-BylawDictionaryValue -Dictionary $properties -Key 'mode')
    $template = Get-BylawDictionaryValue -Dictionary $properties -Key 'template'
    if ($template -isnot [System.Collections.IDictionary]) {
        $result.Problem = 'Its deployment has no template object; a template link can''t be converted.'
        return $result
    }
    if ($mode -and $mode -ne 'incremental') {
        $result.Problem = "Its deployment mode is $mode; Bylaw always deploys incrementally."
        return $result
    }
    $path = "templates/$Name.json"
    $result.Templates[$path] = ConvertTo-BylawJson -InputObject $template
    $line = "Deployment -TemplateFile $(ConvertTo-BylawSourceString -Text "./$path")"
    $parameters = Get-BylawDictionaryValue -Dictionary $properties -Key 'parameters'
    $pairs = [System.Collections.Generic.List[string]]::new()
    if ($parameters -is [System.Collections.IDictionary] -and @($parameters.Keys).Count -gt 0) {
        # One per line, aligned, in the template's order.
        $keys = @($parameters.Keys | ForEach-Object { ConvertTo-BylawSourceKey -Text ([string] $_) })
        $width = ($keys | Measure-Object -Property Length -Maximum).Maximum
        $index = 0
        foreach ($key in $parameters.Keys) {
            $entry = $parameters[$key]
            $secret = Get-BylawKeyVaultSecretSource -Entry $entry -Context $Context
            if ($secret) {
                $pairs.Add("        $($keys[$index].PadRight($width)) = $secret")
                $index++
                continue
            }
            if ($entry -isnot [System.Collections.IDictionary] -or @($entry.Keys).Count -ne 1 -or -not $entry.Contains('value')) {
                $result.Problem = "Its deployment passes template parameter $key as something other than { value } or a Key Vault reference, which Deployment -Parameters can't write."
                return $result
            }
            $value = $entry['value']
            $pairs.Add("        $($keys[$index].PadRight($width)) = $(ConvertTo-BylawSourceValue -Value $value -Context $Context -InWhere $false)")
            $index++
        }
    }
    # The options as hashtable values too, for the hashtable form.
    $entries = [ordered]@{ TemplateFile = ConvertTo-BylawSourceString -Text "./$path" }
    $scope = Get-BylawDictionaryValue -Dictionary $Details -Key 'deploymentScope'
    if ($scope) {
        $scopeName = ConvertTo-BylawScopeSource -Scope $scope
        $line += " -Scope $scopeName"
        $entries['Scope'] = ConvertTo-BylawSourceString -Text $scopeName
    }
    $location = Get-BylawDictionaryValue -Dictionary $deployment -Key 'location'
    if ($null -ne $location) {
        $line += " -Location $(ConvertTo-BylawArgumentSource -Value $location -Context $Context)"
        $entries['Location'] = ConvertTo-BylawSourceValue -Value $location -Context $Context -InWhere $false
    }
    $first = if ($pairs.Count -gt 0) { "$line -Parameters ([ordered]@{" } else { $line }
    if ($first.Length -le 120) {
        # The hashtable is inside parentheses, so its entries are two levels in and the closing
        # line one, as PSScriptAnalyzer's consistent indentation rule and the README's examples have it.
        $result.Lines = if ($pairs.Count -gt 0) { @($first) + $pairs + @('    })') } else { @($line) }
        return $result
    }
    # Too long for one line: the options in a hashtable, one per line (ADR-0031). The template
    # parameters are a hashtable inside it, so their entries are two levels in, as above.
    if ($pairs.Count -gt 0) {
        $entries['Parameters'] = '[ordered]@{'
    }
    $width = ($entries.Keys | ForEach-Object Length | Measure-Object -Maximum).Maximum
    $lines = [System.Collections.Generic.List[string]]::new()
    $lines.Add('Deployment @{')
    foreach ($key in $entries.Keys) {
        $lines.Add("    $($key.PadRight($width)) = $($entries[$key])")
    }
    if ($pairs.Count -gt 0) {
        $lines.AddRange([string[]] $pairs)
        $lines.Add('    }')
    }
    $lines.Add('}')
    $result.Lines = $lines.ToArray()
    $result
}

function ConvertTo-BylawScopeSource {
    # An existence or deployment scope in the casing the keywords take: ResourceGroup or Subscription.
    param([Parameter(Mandatory)] [object] $Scope)

    $known = $script:BylawExistenceScopes | Where-Object { $_ -eq [string] $Scope } | Select-Object -First 1
    if ($known) { $known } else { [string] $Scope }
}

function ConvertTo-BylawOperationField {
    # The field of a Modify or Append operation: Field or Tag. With -AllowArray, a [*] at the end,
    # which adds an array element. With -AllowElementProperty as well, a [*] before a property,
    # which Append and Modify set in every element (ADR-0029, ADR-0024). $null when the
    # language can't write it.
    param([Parameter(Mandatory)] [string] $Name, [Parameter(Mandatory)] [pscustomobject] $Context, [switch] $AllowArray, [switch] $AllowElementProperty)

    $oneLevel = ([regex]::Matches($Name, '\[\*\]')).Count -eq 1
    $isArray = $AllowArray -and $oneLevel -and $Name.EndsWith('[*]')
    $isElementProperty = $AllowElementProperty -and $oneLevel -and $Name.Contains('[*].')
    if ($isArray -or $isElementProperty) {
        $known = $Context.Snapshot.FindAlias($Name)
        $text = if ($known -and $Context.TypeKnown -and $known.StartsWith("$($Context.Type)/", [System.StringComparison]::OrdinalIgnoreCase)) { $known.Substring($Context.Type.Length + 1) } else { $Name }
        $allow = if ($known) { '' } else { ' -AllowUnknownAlias' }
        return "Field $(ConvertTo-BylawSourceString -Text $text)$allow"
    }
    $field = ConvertTo-BylawFieldSource -Name $Name -Context $Context -ArrayAlias $null
    if ($null -eq $field -or $field.IsElement) {
        return $null
    }
    $field.Text
}

function ConvertTo-BylawRoleSource {
    # Role definition IDs as -Role values: the role's name from the role map where it has one, the
    # GUID otherwise (ADR-0022).
    param([AllowNull()] [object] $Ids)

    if ($null -eq $script:BylawDecompileRoleNames) {
        $script:BylawDecompileRoleNames = @{}
        $data = Read-BylawRoleMapData -Path (Get-BylawBundledRoleMapPath)
        foreach ($entry in $data.Roles.GetEnumerator()) {
            $script:BylawDecompileRoleNames[$entry.Value.ToLowerInvariant()] = $entry.Key
        }
    }
    $roles = foreach ($id in @($Ids)) {
        $guid = ([string] $id).Substring(([string] $id).LastIndexOf('/') + 1).ToLowerInvariant()
        $name = $script:BylawDecompileRoleNames[$guid]
        ConvertTo-BylawSourceString -Text $(if ($name) { $name } else { $guid })
    }
    $roles -join ', '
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
        Schema        = Get-BylawDictionaryValue -Dictionary $Data -Key 'schema'
    }
}

function Test-BylawGeneratedEffectParameter {
    # True for the parameter EPAC output gets for a literal effect (ADR-0023): effect, a String
    # allowing exactly the given effects, defaulting to one of them, with Bylaw's display name and
    # description and nothing else.
    param([Parameter(Mandatory)] [object] $Spec, [Parameter(Mandatory)] [string[]] $Allowed)

    $values = @($Spec.AllowedValues)
    $Spec.JsonName -ceq 'effect' -and $Spec.Type -eq 'String' -and $Spec.HasDefault -and
    $Spec.Default -in $Allowed -and
    ($values -join '|') -ceq ($Allowed -join '|') -and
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
                # Properties takes a string Category and Version and a boolean Preview and
                # Deprecated. A value of another type, such as the "preview": "true" of some
                # built-ins, stays in Metadata as it is (ADR-0016, #115).
                { $_ -in 'category', 'version' -and $metadata[$key] -is [string] } { $entries[(Get-Culture).TextInfo.ToTitleCase($lower)] = $metadata[$key]; break }
                { $_ -in 'preview', 'deprecated' -and $metadata[$key] -is [bool] } { $entries[(Get-Culture).TextInfo.ToTitleCase($lower)] = $metadata[$key]; break }
                { $_ -in 'category', 'version', 'preview', 'deprecated' } { $other[[string] $key] = $metadata[$key]; break }
                default {
                    if ($lower -notin $script:BylawIgnoredMetadataKeys) {
                        $other[[string] $key] = $metadata[$key]
                    }
                }
            }
        }
    }
    $policyVersion = Get-BylawDictionaryValue -Dictionary $Properties -Key 'version'
    if ($null -ne $policyVersion) {
        $entries['PolicyVersion'] = [string] $policyVersion
    }
    $mode = Get-BylawDictionaryValue -Dictionary $Properties -Key 'mode'
    if ($mode) {
        $entries['Mode'] = if ($mode -eq 'Indexed') { 'Indexed' } elseif ($mode -eq $script:BylawKubernetesMode) { $script:BylawKubernetesMode } else { 'All' }
    }
    elseif ($null -ne (Get-BylawDictionaryValue -Dictionary $Properties -Key 'policyRule')) {
        # A policy without a mode: Azure documents a null mode as the same as Indexed, and Bylaw's
        # default is All, so it is written (BYL6012).
        $entries['Mode'] = 'Indexed'
    }
    if ($other.Count -gt 0) {
        $entries['Metadata'] = $other
    }
    ConvertTo-BylawSourceHashtable -Name 'Properties' -Entries $entries
}

function Get-BylawParameterSource {
    # A Parameter declaration: one line when it is short, the hashtable form otherwise (ADR-0021).
    param([Parameter(Mandatory)] [object] $Spec, [string] $Format = 'PlainJson')

    $entries = [ordered]@{}
    # The type is inferred from a string default, and EPAC output names a parameter after it when it
    # has no display name, so neither is written when it is what the compiler would give.
    if ($Spec.Type -and -not ($Spec.Type -ceq 'String' -and $Spec.HasDefault -and $Spec.Default -is [string])) {
        $entries['Type'] = $Spec.Type
    }
    # An empty allowedValues restricts nothing, so it isn't written (ADR-0041).
    if ($null -ne $Spec.AllowedValues -and @($Spec.AllowedValues).Count -gt 0) {
        $entries['AllowedValues'] = [object[]] @($Spec.AllowedValues)
    }
    if ($Spec.HasDefault) {
        $entries['Default'] = $Spec.Default
    }
    $isEffect = $Format -eq 'Epac' -and $Spec.PSObject.Properties['IsEffect'] -and $Spec.IsEffect
    if ($null -ne $Spec.DisplayName -and -not ($Format -eq 'Epac' -and $Spec.DisplayName -ceq $(if ($isEffect) { 'Effect' } else { Get-BylawGeneratedDisplayName -Name $Spec.DslName }))) {
        $entries['DisplayName'] = $Spec.DisplayName
    }
    if ($null -ne $Spec.Description -and -not ($isEffect -and $Spec.Description -ceq $script:BylawEffectDescription)) {
        $entries['Description'] = $Spec.Description
    }
    if ($Spec.NeedsJsonName) {
        $entries['JsonName'] = $Spec.JsonName
    }
    if ($Spec.Metadata.Count -gt 0) {
        $entries['Metadata'] = $Spec.Metadata
    }
    $verbatim = @()
    if ($null -ne $Spec.Schema) {
        # A schema can be long, so it is written one key per line.
        $entries['Schema'] = ConvertTo-BylawSourceBlockLiteral -Value $Spec.Schema -Indent 4
        $verbatim = @('Schema')
    }
    ConvertTo-BylawSourceHashtable -Name "Parameter $($Spec.DslName)" -Entries $entries -Verbatim $verbatim
}

function ConvertTo-BylawSourceHashtable {
    # 'Name @{ ... }' with one key per line, aligned.
    param(
        [Parameter(Mandatory)] [string] $Name,
        [Parameter(Mandatory)] [System.Collections.IDictionary] $Entries,
        # Keys whose values are already source text.
        [string[]] $Verbatim = @()
    )

    if ($Entries.Count -eq 0) {
        return "$Name @{ }"
    }
    $width = ($Entries.Keys | ForEach-Object { ([string] $_).Length } | Measure-Object -Maximum).Maximum
    "$Name @{"
    foreach ($key in $Entries.Keys) {
        $text = if ([string] $key -in $Verbatim) { $Entries[$key] } else { ConvertTo-BylawSourceLiteral -Value $Entries[$key] }
        # A value over several lines, such as a Schema, is returned as lines, so the caller indents
        # each of them; a line break inside a string stays in its line, as part of the value.
        Split-BylawSourceLine -Text "    $(([string] $key).PadRight($width)) = $text"
    }
    '}'
}

function Split-BylawSourceLine {
    # PowerShell source as lines for a caller to indent, split only at line breaks outside strings. A
    # line break inside a string is part of its value: indenting the line after it would change the
    # string, as it did to multi-line descriptions (#109's layout of Schema split them).
    param([Parameter(Mandatory)] [AllowEmptyString()] [string] $Text)

    if (-not $Text.Contains("`n")) {
        return $Text
    }
    $tokens = $null
    $errors = $null
    $null = [System.Management.Automation.Language.Parser]::ParseInput($Text, [ref] $tokens, [ref] $errors)
    $strings = @($tokens | Where-Object { $_.Kind -in 'StringLiteral', 'StringExpandable', 'HereStringLiteral', 'HereStringExpandable' })
    $start = 0
    for ($index = 0; $index -lt $Text.Length; $index++) {
        if ($Text[$index] -ne "`n") {
            continue
        }
        $insideString = @($strings | Where-Object { $_.Extent.StartOffset -lt $index -and $index -lt $_.Extent.EndOffset }).Count -gt 0
        if (-not $insideString) {
            $Text.Substring($start, $index - $start)
            $start = $index + 1
        }
    }
    $Text.Substring($start)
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
        # A guard Bylaw never writes, such as anyOf[ exists: false, notEquals ], where notEquals is
        # already true on a missing field: it is still a group of two field conditions, so its
        # parts are written on their own below, as Must -Exist beside Must -Be.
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
    # Expressions and Element are never guarded; fields are, by ADR-0004's rules. Find the mode
    # whose guard is the one the JSON has. Inside Each, statements are always violations.
    $mode = ''
    if ($subject.Kind -ne 'Field' -or $subject.IsElement) {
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
        if ($Name -match "^\[concat\('tags\[', parameters\('([^']+)'\), '\]'\)\]$") {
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
    if ($Context.TypeKnown -and $known.StartsWith("$($Context.Type)/", [System.StringComparison]::OrdinalIgnoreCase) -and
        -not (Get-BylawReservedField -Name $known.Substring($Context.Type.Length + 1))) {
        $short = $known.Substring($Context.Type.Length + 1)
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
    # a[*].b[*], which counts the innermost elements across all the outer ones (#89).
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

$script:BylawRequirementNameLength = 100

function Get-BylawRequirementDescription {
    # A description for a Require made from its statements, since the JSON has none:
    #   - each statement in words, when every one is a plain field test and the whole fits, such as
    #     'supportsHttpsTrafficOnly is true and minimumTlsVersion is TLS1_2'
    #   - otherwise the fields it tests, such as 'minimumTlsVersion and networkAcls are as required',
    #     from Field, Tag, Each and Count, field('...') in Arm, and "field" in Condition JSON
    #   - 'Requirement <n>' only when it tests no field Bylaw can name.
    param([Parameter(Mandatory)] [int] $Number, [string[]] $Statements = @())

    $parts = @($Statements | ForEach-Object { Get-BylawStatementPhrase -Statement $_ -Parts })
    if ($Statements.Count -gt 0 -and $parts.Count -eq $Statements.Count -and @($parts | Where-Object { -not $_ }).Count -eq 0) {
        # The field once when every statement tests the same one: 'x exists and is true'.
        $sameField = @($parts.Field | Sort-Object -Unique).Count -eq 1
        $phrases = for ($i = 0; $i -lt $parts.Count; $i++) {
            if ($sameField -and $i -gt 0) { $parts[$i].Predicate } else { "$($parts[$i].Field) $($parts[$i].Predicate)" }
        }
        $text = Join-BylawPhrase -Items @($phrases)
        if ($text.Length -le $script:BylawRequirementNameLength) {
            return $text
        }
    }

    $fields = [System.Collections.Generic.List[string]]::new()
    $text = $Statements -join "`n"
    $patterns = @(
        "(?m)^\s*(?:Field|Each|Count) '?(?<name>[^' |{(]+)"
        "(?m)^\s*Tag '?(?<tag>[^' |{(]+)"
        "field\(''(?<name>[^']+)''\)"
        '"field": "(?<name>[^"]+)"'
    )
    foreach ($pattern in $patterns) {
        foreach ($match in [regex]::Matches($text, $pattern)) {
            $name = if ($match.Groups['tag'].Success) { "tag $($match.Groups['tag'].Value)" } else { Get-BylawShortFieldName -Name $match.Groups['name'].Value }
            if ($name -and -not $name.StartsWith('-') -and -not ($fields | Where-Object { [string]::Equals($_, $name, [System.StringComparison]::OrdinalIgnoreCase) })) {
                $fields.Add($name)
            }
        }
    }
    # A resource group's tags, by name, or all of them when the name is a value such as Current.
    foreach ($match in [regex]::Matches($text, "ResourceGroupTag (?:(?<name>[A-Za-z0-9_.-]+)|\()")) {
        $name = if ($match.Groups['name'].Success) { "resource group tag $($match.Groups['name'].Value)" } else { 'resource group tags' }
        if (-not ($fields | Where-Object { [string]::Equals($_, $name, [System.StringComparison]::OrdinalIgnoreCase) })) {
            $fields.Add($name)
        }
    }
    if ($fields.Count -eq 0) {
        return "Requirement $Number"
    }
    $shown = @($fields | Select-Object -First 3)
    if ($fields.Count -gt 3) {
        $shown += "$($fields.Count - 3) more"
    }
    # 'tags' names every tag, so it takes 'are' like a list.
    $verb = if ($fields.Count -eq 1 -and $fields[0] -notin 'tags', 'resource group tags') { 'is' } else { 'are' }
    "$(Join-BylawPhrase -Items $shown) $verb as required"
}

function Get-BylawStatementPhrase {
    # One plain field test in words, such as 'publicNetworkAccess is Disabled', or $null. With
    # -Parts, the field and the rest apart: Field 'publicNetworkAccess', Predicate 'is Disabled'.
    param([Parameter(Mandatory)] [AllowEmptyString()] [string] $Statement, [switch] $Parts)

    if ($Statement -notmatch '^(?:Field|Tag) (?<field>.+?) \| Must (?<not>-Not )?-(?<operator>\w+)(?: (?<value>.+?))?(?: -IfPresent| -Strict)?$') {
        return $null
    }
    $words = @{ Be = 'is'; BeIn = 'is one of'; BeLike = 'is like'; Match = 'matches'; MatchCase = 'matches'; ContainText = 'contains'; ContainKey = 'has the key'; Exist = 'exists'; BeGreaterThan = 'is greater than'; BeGreaterOrEqual = 'is at least'; BeLessThan = 'is less than'; BeLessOrEqual = 'is at most' }
    $notWords = @{ Be = 'is not'; BeIn = 'is not one of'; BeLike = 'is not like'; Match = 'does not match'; MatchCase = 'does not match'; ContainText = 'does not contain'; ContainKey = 'does not have the key'; Exist = 'does not exist' }
    $operator = $Matches['operator']
    $phrase = if ($Matches.ContainsKey('not')) { $notWords[$operator] } else { $words[$operator] }
    if (-not $phrase) {
        return $null
    }
    $field = Get-BylawShortFieldName -Name ($Matches['field'] -replace ' -AllowUnknownAlias$', '')
    if ($Statement.StartsWith('Tag ')) {
        $field = "tag $field"
    }
    $value = if ($Matches.ContainsKey('value')) { $Matches['value'].Trim() } else { '' }
    if ($value.StartsWith('@(')) {
        # A list reads better counted than spelled out.
        $count = [regex]::Matches($value, "'(?:[^']|'')*'|-?\d+(?:\.\d+)?|\`$(?:true|false)").Count
        $value = "$count value$(if ($count -ne 1) { 's' })"
    }
    elseif ($value -match '^\(Param (?<name>\w+)\)$') {
        $value = "the $($Matches['name']) parameter"
    }
    elseif ($value -in '$true', '$false') {
        $value = $value.TrimStart('$')
    }
    else {
        $value = $value.Trim("'")
    }
    $predicate = if ($value) { "$phrase $value" } else { $phrase }
    if ($Parts) {
        return [pscustomobject]@{ Field = $field; Predicate = $predicate }
    }
    "$field $predicate"
}

function Get-BylawShortFieldName {
    # A field as people would name it: the alias after its type, without [*], such as
    # 'networkAcls.ipRules' for 'Microsoft.Storage/storageAccounts/networkAcls.ipRules[*]'.
    param([Parameter(Mandatory)] [AllowEmptyString()] [string] $Name)

    $short = $Name.Trim().Trim("'")
    $short = $short.Substring($short.LastIndexOf('/') + 1)
    $short.Replace('[*]', '').TrimEnd('.')
}

function Join-BylawPhrase {
    # 'a', 'a and b', or 'a, b and c'.
    param([Parameter(Mandatory)] [string[]] $Items)

    if ($Items.Count -le 2) {
        return $Items -join ' and '
    }
    "$(($Items | Select-Object -SkipLast 1) -join ', ') and $($Items[-1])"
}

function ConvertTo-BylawSourceValue {
    # A value as PowerShell source: Param, Arm, ResourceGroupTag or Current for the expressions
    # Bylaw writes, a literal otherwise. With -SubjectOnly, $null for a literal, which a value
    # condition can't test.
    param(
        [AllowNull()] [object] $Value,
        [Parameter(Mandatory)] [pscustomobject] $Context,
        [Parameter(Mandatory)] [bool] $InWhere,
        # The array the innermost field count iterates, in its -Where, where Current is its element.
        [string] $CurrentArray = '',
        [switch] $SubjectOnly
    )

    if ($Value -is [string] -and $Value.StartsWith('[') -and -not $Value.StartsWith('[[') -and $Value.EndsWith(']')) {
        # current('<the array>') is Current, which compiles to that text again when the array is
        # spelled as the snapshot spells it, under the type as written (ADR-0032). Otherwise Arm.
        if ($InWhere -and $CurrentArray -and $Value -ceq "[current('$CurrentArray')]" -and
            $Context.Snapshot.FindAlias($CurrentArray) -ceq $CurrentArray -and
            (-not $Context.Type -or $CurrentArray.StartsWith("$($Context.Type)/", [System.StringComparison]::Ordinal))) {
            return '(Current)'
        }
        if ($Value -match "^\[parameters\('([^']+)'\)\]$" -and $Context.ParameterMap.ContainsKey($Matches[1])) {
            return "(Param $($Context.ParameterMap[$Matches[1]]))"
        }
        if ($Value -match "^\[length\(parameters\('([^']+)'\)\)\]$" -and $Context.ParameterMap.ContainsKey($Matches[1])) {
            return "(Param $($Context.ParameterMap[$Matches[1]]) -Length)"
        }
        if ($Value -match "^\[resourceGroup\(\)\.tags\['([^'\[\]]+)'\]\]$") {
            return "(ResourceGroupTag $(ConvertTo-BylawSourceWord -Text $Matches[1]))"
        }
        if ($Value -match "^\[resourceGroup\(\)\.tags\[parameters\('([^']+)'\)\]\]$" -and $Context.ParameterMap.ContainsKey($Matches[1])) {
            return "(ResourceGroupTag (Param $($Context.ParameterMap[$Matches[1]])))"
        }
        if ($InWhere -and $Value -match "^\[resourceGroup\(\)\.tags\[current\('([A-Za-z0-9]+)'\)\]\]$") {
            return "(ResourceGroupTag (Current $($Matches[1])))"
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

function ConvertTo-BylawArgumentSource {
    # A value as a command argument: as ConvertTo-BylawSourceValue, in parentheses when it starts
    # with a type, as [ordered]@{ } does, which argument mode would read as a string.
    param([AllowNull()] [object] $Value, [Parameter(Mandatory)] [pscustomobject] $Context)

    $text = ConvertTo-BylawSourceValue -Value $Value -Context $Context -InWhere $false
    if ($text.StartsWith('[')) { "($text)" } else { $text }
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

function ConvertTo-BylawSourceBlockLiteral {
    # A literal as PowerShell source over several lines, for a long value such as a parameter's
    # schema: an object one key per line, and an array one item per line unless its items are all
    # simple. What fits in 80 characters on one line, as ConvertTo-BylawSourceLiteral writes it,
    # stays on one line. Indent is the column of the closing brace.
    param([AllowNull()] [object] $Value, [int] $Indent = 0)

    $inline = ConvertTo-BylawSourceLiteral -Value $Value
    $isDictionary = $Value -is [System.Collections.IDictionary]
    $isList = -not $isDictionary -and $Value -is [System.Collections.IEnumerable] -and $Value -isnot [string]
    if ((-not $isDictionary -and -not $isList) -or $inline.Length + $Indent -le 80) {
        return $inline
    }
    $pad = ' ' * ($Indent + 4)
    $close = ' ' * $Indent
    if ($isDictionary) {
        $lines = foreach ($key in $Value.Keys) {
            "$pad$(ConvertTo-BylawSourceKey -Text ([string] $key)) = $(ConvertTo-BylawSourceBlockLiteral -Value $Value[$key] -Indent ($Indent + 4))"
        }
        return "[ordered]@{`n$($lines -join "`n")`n$close}"
    }
    $items = @(foreach ($item in $Value) { $item })
    $simple = @($items | Where-Object { $_ -is [System.Collections.IEnumerable] -and $_ -isnot [string] }).Count -eq 0
    if ($simple) {
        return $inline
    }
    # Commas, so an item that is itself an array stays one item.
    $lines = foreach ($item in $items) {
        "$pad$(ConvertTo-BylawSourceBlockLiteral -Value $item -Indent ($Indent + 4))"
    }
    "@(`n$($lines -join ",`n")`n$close)"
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
