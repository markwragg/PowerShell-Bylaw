# The decompiler (ADR-0039): a policy definition, as parsed JSON, to the text of a .bylaw.ps1 file.
# ConvertTo-Bylaw proves each result by compiling it and comparing it with the input (ADR-0041),
# so the choices here are about readability; a wrong one is caught, not shipped.
#
# The if condition is read as Bylaw writes it: allOf[ type condition, When conditions..., the
# violation ]. Each alternative of the violation is a Require. Statements are inverted back to
# their compliant form, with the missing-field guards of ADR-0004 recognised by the same rules the
# compiler uses to add them. Anything that has no language form is written with Condition
# (ADR-0040).
#
# This file has the entry point, ConvertTo-BylawPolicySource. The rest of the decompiler is in the
# files beside it, by what they write: InitiativeSource.ps1, EffectSource.ps1, ParameterSource.ps1,
# StatementSource.ps1 and RequirementDescription.ps1, with PositiveForm.ps1 for rewriting conditions and
# SourceText.ps1 for values.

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
            return & $fail 'Its details have constraintTemplate and constraint, the form before templateInfo, for the retired Gatekeeper v2 add-on. Bylaw writes templateInfo (ADR-0051).'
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
