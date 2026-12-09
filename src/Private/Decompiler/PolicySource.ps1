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
    # The .bylaw.ps1 text for one policy or initiative definition. Returns Name, Script,
    # EscapeHatch (how many Condition statements it needed) and Problem (why it can't be
    # converted, or $null), with what ConvertTo-Bylaw needs to report and prove it. For a policy,
    # Body is the part of the file inside Policy, its Resource block and effect, as written for a
    # rule on its own (ADR-0039).
    param(
        [Parameter(Mandatory)] [System.Collections.IDictionary] $Definition,
        [Parameter(Mandatory)] [BylawAliasSnapshot] $Snapshot,
        [Parameter(Mandatory)] [string] $Format,
        [string] $Source = '',

        # The name to use when the definition has none, such as its file's name.
        [string] $FallbackName = '',

        # Arrays whose [*] field conditions are kept as written, for Condition, rather than
        # rewritten as counts: set on the second try, when the rewrite would go over Azure's limit
        # of 5 field counts per array (ADR-0045).
        [string[]] $KeepArrays = @()
    )

    $name = [string] (Get-BylawDictionaryValue -Dictionary $Definition -Key 'name')
    $properties = Get-BylawDictionaryValue -Dictionary $Definition -Key 'properties'
    if ($properties -isnot [System.Collections.IDictionary]) {
        $properties = $Definition
    }
    $result = [pscustomobject]@{ Name = $name; Script = $null; EscapeHatch = 0; Problem = $null; UnknownType = $false; NameFromFile = $false; ModeMissing = $false; Templates = [ordered]@{}; ReferenceIds = [ordered]@{}; DefinitionScope = $null; ScopedMembers = 0; Body = $null }
    $fail = { param($Message) $result.Problem = $Message; $result }

    # 1. The rule, and whether Bylaw can write the definition at all.
    $isInitiative = $null -ne (Get-BylawDictionaryValue -Dictionary $properties -Key 'policyDefinitions')
    $rule = Copy-BylawDecompileRule -Properties $properties -Snapshot $Snapshot -KeepArrays $KeepArrays
    $if = Get-BylawDictionaryValue -Dictionary $rule -Key 'if'
    $then = Get-BylawDictionaryValue -Dictionary $rule -Key 'then'
    if (-not $isInitiative -and ($null -eq $if -or $then -isnot [System.Collections.IDictionary])) {
        return & $fail 'It has no policyRule with if and then, or policyDefinitions.'
    }
    if (-not $name) {
        $problem = Get-BylawFallbackNameProblem -FallbackName $FallbackName
        if ($problem) {
            return & $fail $problem
        }
        $name = $FallbackName
        $result.Name = $name
        $result.NameFromFile = $true
    }
    $mode = [string] (Get-BylawDictionaryValue -Dictionary $properties -Key 'mode')
    $problem = Get-BylawDecompileFormProblem -Properties $properties -Mode $mode -Then $then -Format $Format
    if ($problem) {
        return & $fail $problem
    }
    $kubernetes = $mode -eq $script:BylawKubernetesMode
    $result.ModeMissing = -not $isInitiative -and -not $mode

    # 2. The parameters, and the context statements are written in. A list, since writing the
    # effect removes the effect parameter EPAC generates, which the file doesn't declare.
    $parameters = [System.Collections.Generic.List[object]]::new()
    foreach ($spec in Get-BylawParameterSpecList -Properties $properties) {
        $parameters.Add($spec)
    }
    $context = Get-BylawDecompileContext -Snapshot $Snapshot -Parameters $parameters

    # 3. An initiative: its members and groups.
    if ($isInitiative) {
        $body = Get-BylawInitiativeBodySource -Properties $properties -Context $context -Format $Format
        if ($body.Problem) {
            return & $fail $body.Problem
        }
        $result.ReferenceIds = $body.ReferenceIds
        $result.DefinitionScope = $body.DefinitionScope
        $result.ScopedMembers = $body.ScopedMembers
        $bodyLines = @($body.Lines | ForEach-Object { if ($_) { "    $_" } else { '' } })
        $result.Script = Format-BylawDefinitionSource -Keyword 'Initiative' -Name $name -Source $Source -Properties $properties -Parameters $parameters -Format $Format -Body $bodyLines
        return $result
    }

    # 4. A policy: the type, the When conditions and the violation, from the if. An if that is an
    # anyOf of branches, each with its own type, is a Resource block for each (ADR-0055).
    $branches = if ($kubernetes) { $null } else { Get-BylawTypeBranch -If $if -Snapshot $Snapshot }
    $splits = [System.Collections.Generic.List[object]]::new()
    foreach ($branch in @(if ($branches) { $branches } else { , $if })) {
        $split = Split-BylawRuleCondition -If $branch -Kubernetes $kubernetes -Snapshot $Snapshot
        if ($split.Problem) {
            return & $fail $split.Problem
        }
        # Each conjunct in forms the language can write, after the split, so a rewrite that makes
        # a group, such as not(anyOf[ ... ]) becoming allOf[ ... ], stays one conjunct, as in the
        # input.
        for ($i = 0; $i -lt $split.Conjuncts.Count; $i++) {
            $split.Conjuncts[$i] = ConvertTo-BylawPositiveCondition -Condition $split.Conjuncts[$i] -Snapshot $Snapshot -KeepArrays $KeepArrays
        }
        $splits.Add($split)
    }
    # On an array the rewrite would give more than Azure's 5 field counts, try again keeping its
    # [*] conditions as written.
    if ($KeepArrays.Count -eq 0) {
        $all = [System.Collections.Generic.List[object]]::new()
        foreach ($split in $splits) {
            $all.AddRange($split.Conjuncts)
        }
        $over = @(Get-BylawOverCountedArray -Conjuncts $all -Rule $rule)
        if ($over.Count -gt 0) {
            return ConvertTo-BylawPolicySource -Definition $Definition -Snapshot $Snapshot -Format $Format -Source $Source -FallbackName $FallbackName -KeepArrays $over
        }
    }
    # The effect's fields resolve against every type of every block, as the compiler resolves them.
    # The type keeps the input's spelling, as the compiler keeps the author's (ADR-0008).
    $allTypes = @($splits | ForEach-Object { $_.Types } | Where-Object { $_ } | Select-Object -Unique)
    $anyType = @($splits | Where-Object { -not $_.Type }).Count -gt 0
    if (-not $anyType -and $allTypes.Count -gt 0) {
        $context.Type = $allTypes[0]
        $context.TypeKnown = [bool] $Snapshot.GetTypeName($allTypes[0])
        $context.Types = $allTypes
    }
    # The file builds only with -AllowUnknownAlias when it uses a type or alias the snapshot
    # doesn't have, anywhere: the type, a related type, or a field, including one in Condition.
    $result.UnknownType = Test-BylawDecompileUnknownAlias -Rule $rule -Snapshot $Snapshot

    # 5. The effect, with its details; see Get-BylawEffectSource. It needs the parameters, and for
    # the details the alias context of the rule's type and the related type.
    $effect = Get-BylawEffectSource -Then $then -Parameters $parameters -Context $context -Format $Format -Name $name
    if ($effect.Problem) {
        return & $fail $effect.Problem
    }
    $result.Templates = $effect.Templates

    # 6. The file: each block's statements resolve against its own types. The if of
    # AddToNetworkGroup, AuditIfNotExists and DeployIfNotExists only selects resources: the first
    # chooses what to add to the group, and the others check a related resource, so the requirement
    # is the existence condition. Their conditions are all When, which reads as they work; as
    # Require on the Resource, negated, a condition that picks resources reads as one forbidding them.
    $selectOnly = $mode -eq $script:BylawNetworkDataMode -or $effect.Keyword -in 'AuditIfNotExists', 'DeployIfNotExists'
    $bodyLines = [System.Collections.Generic.List[string]]::new()
    foreach ($split in $splits) {
        $blockContext = $context.PSObject.Copy()
        $blockContext.Type = $split.Type
        $blockContext.TypeKnown = [bool] ($split.Type -and $Snapshot.GetTypeName($split.Type))
        $blockContext.Types = @($split.Types)
        foreach ($line in @(Get-BylawPolicyBodySource -Types $split.Types -Conjuncts $split.Conjuncts -Context $blockContext -SelectOnly:$selectOnly)) {
            $bodyLines.Add($line)
        }
        # The copy started from the count so far, so its count is the total.
        $context.EscapeHatch = $blockContext.EscapeHatch
    }
    $bodyLines.Add('')
    foreach ($line in $effect.Lines) {
        $bodyLines.Add("    $line")
    }
    $bodyLines = $bodyLines.ToArray()
    $result.Script = Format-BylawDefinitionSource -Keyword 'Policy' -Name $name -Source $Source -Properties $properties -Parameters $parameters -Format $Format -Body $bodyLines
    # The body on its own, without the Policy block's indent or its first blank line.
    $result.Body = ((@($bodyLines | Select-Object -Skip 1) | ForEach-Object { $_ -replace '^    ', '' }) -join "`n") + "`n"
    $result.EscapeHatch = $context.EscapeHatch
    $result
}

function Copy-BylawDecompileRule {
    # A copy of the definition's policyRule, so the input isn't changed, with what Azure reads the
    # same way written one way, and its existence condition in forms the language can write. The if
    # condition is rewritten later, after it is split into conjuncts. $null when there is no rule.
    param(
        [Parameter(Mandatory)] [System.Collections.IDictionary] $Properties,
        [Parameter(Mandatory)] [BylawAliasSnapshot] $Snapshot,
        [string[]] $KeepArrays = @()
    )

    $rule = Get-BylawDictionaryValue -Dictionary $Properties -Key 'policyRule'
    if ($null -eq $rule) {
        return $null
    }
    if ($rule -isnot [System.Collections.IDictionary]) {
        return , $rule
    }
    $rule = ConvertFrom-BylawJson -Json (ConvertTo-BylawJson -InputObject $rule)
    Repair-BylawDecompileCondition -Value $rule
    $details = Get-BylawDictionaryValue -Dictionary (Get-BylawDictionaryValue -Dictionary $rule -Key 'then') -Key 'details'
    if ($details -is [System.Collections.IDictionary]) {
        foreach ($key in @($details.PSBase.Keys)) {
            if ([string]::Equals([string] $key, 'existenceCondition', [System.StringComparison]::OrdinalIgnoreCase)) {
                $details[$key] = ConvertTo-BylawPositiveCondition -Condition $details[$key] -Snapshot $Snapshot -KeepArrays $KeepArrays
            }
        }
    }
    , $rule
}

function Get-BylawFallbackNameProblem {
    # Why a definition without a name can't be named after its file, or $null when it can.
    param([string] $FallbackName)

    if (-not $FallbackName) {
        return 'It has no name. Add one, give one with -Name, or convert it from a file, which gives it the file''s name.'
    }
    # The file name must be a valid definition name too (ADR-0010), or the compile would fail.
    $nameProblem = Get-BylawNameProblem -Name $FallbackName
    if ($nameProblem) {
        return "It has no name, and its file name, '$FallbackName', $nameProblem, so it can't be used as one. Add a name, or rename the file."
    }
    $null
}

function Get-BylawDecompileFormProblem {
    # Why Bylaw can't write a definition of this form, from its properties alone, or $null: a
    # top-level version in EPAC, a mode Bylaw doesn't build, or Kubernetes details in the form
    # before templateInfo.
    param(
        [Parameter(Mandatory)] [System.Collections.IDictionary] $Properties,
        [string] $Mode,
        [AllowNull()] [object] $Then,
        [Parameter(Mandatory)] [string] $Format
    )

    # The top-level version is PolicyVersion, which only plain JSON writes: EPAC's schemas don't
    # have it (ADR-0016).
    if ($Format -eq 'Epac' -and $null -ne (Get-BylawDictionaryValue -Dictionary $Properties -Key 'version')) {
        return 'It has a top-level version, for Azure''s custom policy versioning, which EPAC''s schemas don''t have (ADR-0016). Convert it as plain JSON, where it is Properties PolicyVersion.'
    }
    $kubernetes = $Mode -eq $script:BylawKubernetesMode
    if ($Mode -and $Mode -notin 'All', 'Indexed', $script:BylawNetworkDataMode -and -not $kubernetes) {
        # ADR-0051: Azure rejects the data-plane modes in a custom definition, which is all Bylaw
        # builds.
        $builtInOnly = $script:BylawBuiltInOnlyModes | Where-Object { $_ -eq $Mode } | Select-Object -First 1
        if ($builtInOnly) {
            return "Its mode, $builtInOnly, is one Azure allows only in built-in definitions, so Bylaw can't build it (ADR-0051)."
        }
        return "Its mode, $Mode, is a resource provider mode Bylaw doesn't support yet (ADR-0051)."
    }
    # The form before templateInfo, for the retired Gatekeeper v2 add-on, is reported before its
    # if, whose type list has the 'AKS Engine' pseudo-type that went with it.
    if ($kubernetes -and $Then -is [System.Collections.IDictionary]) {
        $details = Get-BylawDictionaryValue -Dictionary $Then -Key 'details'
        if ($details -is [System.Collections.IDictionary] -and $null -ne (Get-BylawDictionaryValue -Dictionary $details -Key 'constraintTemplate')) {
            return 'Its details have constraintTemplate and constraint, the form before templateInfo, for the retired Gatekeeper v2 add-on. Bylaw writes templateInfo (ADR-0051).'
        }
    }
    $null
}

function Get-BylawParameterSpecList {
    # The definition's parameters, each with the DSL name its JSON name is written as.
    param([Parameter(Mandatory)] [System.Collections.IDictionary] $Properties)

    $parameterData = Get-BylawDictionaryValue -Dictionary $Properties -Key 'parameters'
    if ($parameterData -is [System.Collections.IDictionary]) {
        foreach ($jsonName in $parameterData.PSBase.Keys) {
            ConvertTo-BylawParameterSpec -JsonName ([string] $jsonName) -Data $parameterData[$jsonName]
        }
    }
}

function Get-BylawDecompileContext {
    # What writing statements needs to know: the alias snapshot, the rule's type once it is known,
    # each parameter's DSL name by its JSON name, and a count of the Condition statements written.
    param(
        [Parameter(Mandatory)] [BylawAliasSnapshot] $Snapshot,
        [object[]] $Parameters = @()
    )

    # By JSON name exactly: a reference written in other casing stays as written, as Arm, since
    # Param writes the declared name.
    $names = [System.Collections.Generic.Dictionary[string, string]]::new([System.StringComparer]::Ordinal)
    foreach ($spec in $Parameters) {
        $names[$spec.JsonName] = $spec.DslName
    }
    [pscustomobject]@{
        Snapshot     = $Snapshot
        Type         = $null
        TypeKnown    = $false
        # Every type, when there are several, for the shared short-name rule (ADR-0055).
        Types        = @()
        ParameterMap = $names
        EscapeHatch  = 0
    }
}

function Split-BylawRuleCondition {
    # The if condition as Bylaw writes it: allOf[ type condition, When conditions..., the violation ].
    # Returns Type (the first type, or $null for Resource *), Types (every type, from type in
    # [ ... ]), Conjuncts (the When conditions and, last, the violation) and Problem.
    param(
        [Parameter(Mandatory)] [object] $If,
        [bool] $Kubernetes,
        [Parameter(Mandatory)] [BylawAliasSnapshot] $Snapshot
    )

    $result = [pscustomobject]@{ Type = $null; Types = @(); Conjuncts = $null; Problem = $null }
    # Nested allOf at the top are one list of conjuncts, as Bylaw writes them.
    $conjuncts = [System.Collections.Generic.List[object]]::new()
    $pending = [System.Collections.Generic.Queue[object]]::new()
    $pending.Enqueue($If)
    while ($pending.Count -gt 0) {
        $next = Get-BylawSingleChildCondition -Condition $pending.Dequeue()
        if ((Test-BylawGroupCondition -Condition $next -Kind 'allOf') -and $null -eq (Get-BylawGuardPattern -Condition $next)) {
            foreach ($child in (Get-BylawDictionaryValue -Dictionary $next -Key 'allOf')) {
                # A missing-field guard, allOf[ exists:true, C ], stays one statement.
                $child = Get-BylawSingleChildCondition -Condition $child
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
        elseif ($null -eq $type -and ($Kubernetes -or (Test-BylawTypeListCondition -Condition $conjunct -Snapshot $Snapshot)) -and $conjunct -is [System.Collections.IDictionary] -and @($conjunct.PSBase.Keys).Count -eq 2 -and
            [string] (Get-BylawDictionaryValue -Dictionary $conjunct -Key 'field') -eq 'type' -and (Get-BylawDictionaryValue -Dictionary $conjunct -Key 'in') -is [System.Collections.IList]) {
            # type in [ ... ]: written as Resource with each type (ADR-0051, ADR-0055).
            $types = @((Get-BylawDictionaryValue -Dictionary $conjunct -Key 'in') | ForEach-Object { [string] $_ })
            $type = $types[0]
            $null = $conjuncts.Remove($conjunct)
        }
    }
    if ($Kubernetes) {
        $others = @($types + @($type) | Where-Object { $_ -and $_ -notin $script:BylawKubernetesClusterTypes } | Select-Object -Unique)
        if ($null -eq $type -or $others.Count -gt 0) {
            $what = if ($others.Count -gt 0) { "type $($others -join ', '), which isn't a cluster type" } else { 'no cluster type' }
            $result.Problem = "Its if has $what. A Kubernetes policy applies to $($script:BylawKubernetesClusterTypes -join ' or ') (ADR-0051)."
            return $result
        }
        if ($conjuncts.Count -gt 0) {
            $result.Problem = "Its if tests more than the cluster type, which a Kubernetes policy doesn't: the constraint template decides what complies (ADR-0051)."
            return $result
        }
    }
    $result.Type = $type
    $result.Types = if ($types.Count -gt 0) { $types } elseif ($type) { @($type) } else { @() }
    $result.Conjuncts = $conjuncts
    $result
}

function Test-BylawTypeListCondition {
    # True for type in [ ... ] of two or more literal types, each once ignoring case and each in the
    # alias snapshot: what Resource with several types compiles to (ADR-0055). Any other list, such
    # as one with a parameter, a repeated type, or a retired type such as
    # Microsoft.ClassicCompute/virtualMachines, stays a When condition, as before.
    param([AllowNull()] [object] $Condition, [Parameter(Mandatory)] [BylawAliasSnapshot] $Snapshot)

    if ($Condition -isnot [System.Collections.IDictionary] -or [string] (Get-BylawDictionaryValue -Dictionary $Condition -Key 'field') -ne 'type') {
        return $false
    }
    $list = Get-BylawDictionaryValue -Dictionary $Condition -Key 'in'
    if ($list -isnot [System.Collections.IList] -or $list.Count -lt 2) {
        return $false
    }
    $seen = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($item in $list) {
        if ($item -isnot [string] -or $item -notmatch '^[A-Za-z0-9.]+/[A-Za-z0-9./]+$' -or -not $seen.Add($item) -or -not $Snapshot.GetTypeName($item)) {
            return $false
        }
    }
    $true
}

function Get-BylawTypeBranch {
    # The branches of an if that is anyOf[ allOf[ type condition, ... ], ... ], each with a type of
    # its own, as several Resource blocks compile (ADR-0055). $null for any other if, which
    # converts as one Resource: an anyOf beside other conditions would need them copied into each
    # block, which compiles to a different rule.
    param([AllowNull()] [object] $If, [Parameter(Mandatory)] [BylawAliasSnapshot] $Snapshot)

    $node = Get-BylawSingleChildCondition -Condition $If
    if (-not (Test-BylawGroupCondition -Condition $node -Kind 'anyOf')) {
        return $null
    }
    # The list itself: Get-BylawDictionaryValue returns it as one object.
    $children = Get-BylawDictionaryValue -Dictionary $node -Key 'anyOf'
    if ($children -isnot [System.Collections.IList] -or $children.Count -lt 2) {
        return $null
    }
    foreach ($child in $children) {
        $split = Split-BylawRuleCondition -If $child -Kubernetes $false -Snapshot $Snapshot
        if ($split.Problem -or -not $split.Type) {
            return $null
        }
    }
    , $children
}

function Get-BylawSingleChildCondition {
    # An allOf or anyOf with one child is that child, so the type condition and the conjuncts in
    # anyOf[ allOf[ type, ... ] ] are found as in allOf[ type, ... ]. Nested ones are unwrapped too.
    param([AllowNull()] [object] $Condition)

    while ($true) {
        $kind = @('allOf', 'anyOf') | Where-Object { Test-BylawGroupCondition -Condition $Condition -Kind $_ } | Select-Object -First 1
        if (-not $kind) {
            return , $Condition
        }
        $children = Get-BylawDictionaryValue -Dictionary $Condition -Key $kind
        if ($children -isnot [System.Collections.IList] -or $children.Count -ne 1) {
            return , $Condition
        }
        $Condition = $children[0]
    }
}

function Get-BylawOverCountedArray {
    # The arrays that would have more than Azure's 5 field counts in the rule, existence condition
    # included. The rewrite writes one count per [*] condition, and conditions on one array can
    # rarely be combined into one count exactly: anyOf of "every element" isn't "every element" of
    # an anyOf. A [*] field condition isn't a count, so on such an array they are kept as written
    # instead, and convert with Condition (ADR-0045).
    param(
        [Parameter(Mandatory)] [AllowEmptyCollection()] [object] $Conjuncts,
        [AllowNull()] [object] $Rule
    )

    $counts = @{}
    Measure-BylawJsonFieldCount -Condition @($Conjuncts) -Counts $counts
    $details = Get-BylawDictionaryValue -Dictionary (Get-BylawDictionaryValue -Dictionary $Rule -Key 'then') -Key 'details'
    if ($details -is [System.Collections.IDictionary]) {
        Measure-BylawJsonFieldCount -Condition (Get-BylawDictionaryValue -Dictionary $details -Key 'existenceCondition') -Counts $counts
    }
    @($counts.PSBase.Keys | Where-Object { $counts[$_] -gt 5 })
}

function Get-BylawPolicyBodySource {
    # One Resource block, with its When and Require blocks, after a blank line, as lines indented
    # for the Policy block. The last conjunct is the violation; each alternative of it is a Require.
    param(
        [string[]] $Types = @(),
        [Parameter(Mandatory)] [AllowEmptyCollection()] [System.Collections.Generic.List[object]] $Conjuncts,
        [Parameter(Mandatory)] [object] $Context,
        # Every conjunct is a When, with no violation: for AddToNetworkGroup (ADR-0056),
        # AuditIfNotExists and DeployIfNotExists, whose if only selects resources.
        [switch] $SelectOnly
    )

    # A claim test and its guard are one statement (ADR-0044). A single Require with -IfPresent
    # on a claim is allOf[ guard true, C ] in the rule's allOf, so it is the last pair.
    $when = [System.Collections.Generic.List[object]]::new([object[]] @(Join-BylawCallerConjunct -Conditions @($Conjuncts) -Present $true -Context $Context))
    $violation = $null
    if ($when.Count -gt 0 -and -not $SelectOnly) {
        $violation = $when[$when.Count - 1]
        $when.RemoveAt($when.Count - 1)
    }

    ''
    $unique = @($Types | Select-Object -Unique)
    $resource = if ($unique.Count -gt 1) {
        ($unique | ForEach-Object { ConvertTo-BylawSourceString -Text $_ }) -join ', '
    }
    elseif ($Context.Type) {
        ConvertTo-BylawSourceString -Text $Context.Type
    }
    else {
        '*'
    }
    # Without conditions, as with most IfNotExists policies, Resource needs no block (ADR-0002).
    if ($when.Count -eq 0 -and $null -eq $violation) {
        "    Resource $resource"
    }
    else {
        "    Resource $resource {"
    }
    if ($when.Count -gt 0) {
        $whenLines = foreach ($conjunct in $when) {
            Get-BylawSelectionStatement -Condition $conjunct -Context $Context -ArrayAlias $null -InWhere $false
        }
        ''
        '        When {'
        foreach ($line in $whenLines) {
            "            $line"
        }
        '        }'
    }
    if ($null -ne $violation) {
        # A guard, anyOf[ exists: false, C ], is one statement, not an alternative for each part.
        # So is a claim test with its guard, anyOf[ guard false, C ], even when other Require blocks'
        # violations are in the same anyOf (ADR-0044).
        $alternatives = if ((Test-BylawGroupCondition -Condition $violation -Kind 'anyOf') -and $null -eq (Get-BylawGuardPattern -Condition $violation)) {
            $list = Get-BylawDictionaryValue -Dictionary $violation -Key 'anyOf'
            @(Join-BylawCallerConjunct -Conditions @($list) -Present $false -Context $Context)
        }
        else {
            @($violation)
        }
        $number = 0
        foreach ($alternative in $alternatives) {
            $number++
            $statements = @(Get-BylawViolationStatement -Condition $alternative -Context $Context -ArrayAlias $null -InEach $false -Container 'And')
            ''
            "        Require $(ConvertTo-BylawSourceString -Text (Get-BylawRequirementDescription -Number $number -Statements $statements)) {"
            foreach ($line in $statements) {
                "            $line"
            }
            '        }'
        }
    }
    if ($when.Count -gt 0 -or $null -ne $violation) {
        '    }'
    }
}

function Format-BylawDefinitionSource {
    # The file: a comment naming the source, then Policy or Initiative with its Properties,
    # Parameter statements and body. The body's lines are indented already.
    param(
        [Parameter(Mandatory)] [ValidateSet('Policy', 'Initiative')] [string] $Keyword,
        [Parameter(Mandatory)] [string] $Name,
        [string] $Source = '',
        [Parameter(Mandatory)] [System.Collections.IDictionary] $Properties,
        [object[]] $Parameters = @(),
        [Parameter(Mandatory)] [string] $Format,
        [string[]] $Body = @()
    )

    $lines = [System.Collections.Generic.List[string]]::new()
    $lines.Add("# Converted from $Source by ConvertTo-Bylaw.")
    $lines.Add("$Keyword $(ConvertTo-BylawSourceString -Text $Name) {")
    $lines.Add('')
    foreach ($line in Get-BylawPropertiesSource -Properties $Properties) {
        $lines.Add("    $line")
    }
    if ($Parameters.Count -gt 0) {
        $lines.Add('')
        foreach ($spec in $Parameters) {
            foreach ($line in Get-BylawParameterSource -Spec $spec -Format $Format) {
                $lines.Add("    $line")
            }
        }
    }
    foreach ($line in $Body) {
        $lines.Add($line)
    }
    $lines.Add('}')
    ($lines -join "`n") + "`n"
}

function Repair-BylawDecompileCondition {
    # Writes exists: "true" and "false", which Azure reads as booleans, as booleans, so they convert
    # to Must -Exist. In place.
    param([AllowNull()] [object] $Value)

    if ($Value -is [System.Collections.IDictionary]) {
        foreach ($key in @($Value.PSBase.Keys)) {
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
        foreach ($key in @($Condition.PSBase.Keys)) {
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
            foreach ($key in @($value.PSBase.Keys)) {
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
