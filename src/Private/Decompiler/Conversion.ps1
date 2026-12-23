# ConvertTo-Bylaw's steps (ADR-0039): read each input, convert it, and prove the result by
# compiling it and comparing it with the input (ADR-0041).

function ConvertTo-BylawConversion {
    # One input converted: Name, Source, Relative, Format, Status, Script, Diagnostics, and the
    # parsed Definition for the proof. Name, from -Name, names a definition that has none (ADR-0039).
    param([Parameter(Mandatory)] [object] $Entry, [Parameter(Mandatory)] [BylawAliasSnapshot] $Snapshot, [string] $Name = '')

    $result = [pscustomobject]@{
        Name        = $null
        Source      = $Entry.Source
        Relative    = $Entry.Relative
        Format      = $null
        Status      = 'Failed'
        Script      = $null
        OutputFile  = $null
        Diagnostics = [System.Collections.Generic.List[object]]::new()
        Definition  = $null
        # The JSON as written, for the line of a check it breaks (ADR-0039); $null for an object piped in.
        SourceText  = $null
        EscapeHatch = 0
        UnknownType = $false
        # The {token} an initiative's members from the build are scoped by, which the proof builds
        # it with as its definition scope (ADR-0035); '' for none.
        DefinitionScope = ''
        # Files the script refers to, such as DeployIfNotExists templates: path relative to the
        # script's folder -> text.
        Templates   = [ordered]@{}
        # A rule on its own, given directly (ADR-0039): Script is proved as a whole definition with
        # stand-ins, and replaced by PartialScript, its Resource block and effect, afterwards.
        Partial       = $false
        PartialScript = $null
        # For a partial, how many lines of Script come before its Resource block, so a warning's line
        # is given in the part the caller sees.
        PartialOffset = 0
        # A split (ADR-0068): each block's name -> the definition it is proved against. $null for
        # a file of one block, proved against Definition.
        Parts         = $null
    }
    $location = [BylawSourceLocation]::new($Entry.Source, 0, 0, 'ConvertTo-Bylaw')

    try {
        $result.SourceText = if ($null -eq $Entry.Data) { [System.IO.File]::ReadAllText($Entry.Source) } elseif ($Entry.Data -is [string]) { $Entry.Data }
        $definition = if ($null -ne $result.SourceText) { ConvertFrom-BylawJson -Json $result.SourceText -AllowComments } else { $Entry.Data }
    }
    catch {
        $result.Diagnostics.Add([BylawDiagnostic]::new([BylawSeverity]::Error, 'BYL6001', "The input isn't valid JSON: $($_.Exception.Message)", $location))
        return $result
    }
    # Part of a definition, such as the files Community-Policy keeps beside each azurepolicy.json
    # and azurepolicyset.json, or a deployment template, such as one ConvertTo-Bylaw writes to
    # templates: skipped in a search, since the definition it comes from is converted; reported
    # when given on its own.
    # A rule wrapped only in policyRule, piped with nothing to name it, is a rule on its own too
    # (ADR-0039): from a file, or with -Name, it is a whole definition, named after either.
    if ($Entry.Source -eq 'input' -and -not $Name) {
        $wrapped = Get-BylawWrappedRule -Json $definition
        if ($null -ne $wrapped) {
            $definition = $wrapped
        }
    }
    $fragment = Get-BylawDefinitionFragment -Json $definition
    # A rule on its own, given directly rather than found by a search, converts to the part of a
    # file a rule is (ADR-0039). It is proved inside a definition with stand-ins, which the caller
    # never sees. -Name, when given, is the stand-in name.
    if ($fragment -and $fragment.Kind -eq 'Rule' -and -not $Entry.Searched) {
        $standInName = if ($Name) { $Name } elseif ($Entry.Source -ne 'input') { [System.IO.Path]::GetFileName($Entry.Source).Split('.')[0] } else { '' }
        if (-not $standInName -or (Get-BylawNameProblem -Name $standInName)) {
            $standInName = 'rule'
        }
        $definition = ConvertTo-BylawRuleDefinition -Rule $definition -Name $standInName
        $result.Partial = $true
        $fragment = $null
    }
    if ($fragment) {
        if ($Entry.Searched) {
            $what = if ($fragment.Template) { $fragment.Description } else { "only $($fragment.Description)" }
            Write-Verbose "Skipped: $($Entry.Source), which is $what, not a definition."
            return
        }
        $message = if ($fragment.Template) {
            "The input isn't a policy definition: it's an ARM deployment template, as a DeployIfNotExists policy deploys. Convert the policy instead; its template is converted with it."
        }
        else {
            "The input isn't a policy definition: it's only $($fragment.Description), as in Community-Policy's $($fragment.Example). Convert the full definition instead, such as the $($fragment.Definition) beside it."
        }
        $result.Diagnostics.Add([BylawDiagnostic]::new([BylawSeverity]::Error, 'BYL6001', $message, $location))
        return $result
    }
    if ($definition -isnot [System.Collections.IDictionary]) {
        $result.Diagnostics.Add([BylawDiagnostic]::new([BylawSeverity]::Error, 'BYL6001', 'The input isn''t a policy definition: it must be a JSON object.', $location))
        return $result
    }
    $result.Definition = $definition
    # A parameter key Azure doesn't have, such as an ARM template's minValue: Azure rejects the
    # definition, so there is nothing faithful to write (ADR-0039).
    $unknownKeys = @(Get-BylawUnknownParameterKey -Definition $definition)
    foreach ($problem in $unknownKeys) {
        $result.Diagnostics.Add([BylawDiagnostic]::new([BylawSeverity]::Error, 'BYL6014', "Parameter '$($problem.Name)' has $($problem.Keys), which a policy parameter doesn't have, so Azure rejects the definition. A parameter takes $($script:BylawParameterKeys -join ', '). Remove the others; nothing was written.", $location))
    }
    if ($unknownKeys.Count -gt 0) {
        return $result
    }
    # EPAC files name their schema; the proof compiles in the same format.
    $result.Format = if ($null -ne (Get-BylawDictionaryValue -Dictionary $definition -Key '$schema')) { 'Epac' } else { 'PlainJson' }

    # A definition without a name is named after its file: the part before the first dot, since a
    # name can't contain one (ADR-0010), so x.json and x.alz_policy_definition.json are both x.
    # -Name names one without a name in place of its file (ADR-0039). It only fills a gap: renaming
    # would change the definition's identity in Azure (ADR-0010), and what the proof compares.
    $fromFile = $Entry.Source -ne 'input'
    $fileName = if ($fromFile) { [System.IO.Path]::GetFileName($Entry.Source) } else { 'pipeline input' }
    $fallback = if ($Name) { $Name } elseif ($fromFile) { $fileName.Split('.')[0] } else { '' }
    $ownName = [string] (Get-BylawDictionaryValue -Dictionary $definition -Key 'name')
    # A rule on its own has the stand-in's name, which may be -Name, so it isn't a name of its own.
    if ($Name -and $ownName -and -not $result.Partial) {
        $result.Name = $ownName
        $result.Diagnostics.Add([BylawDiagnostic]::new([BylawSeverity]::Error, 'BYL6002', "It has a name, '$ownName', so -Name '$Name' wasn't used: -Name is only for a definition without one. Leave -Name out to convert it as '$ownName'.", $location))
        return $result
    }
    # Without a display name, which Bylaw requires (ADR-0016), -Name is the display name too
    # (ADR-0039). The proof compares a copy of the input with it filled in, so the input isn't changed.
    $properties = Get-BylawDictionaryValue -Dictionary $definition -Key 'properties'
    if ($properties -isnot [System.Collections.IDictionary]) {
        $properties = $definition
    }
    if ($Name -and -not [string] (Get-BylawDictionaryValue -Dictionary $properties -Key 'displayName')) {
        $definition = ConvertFrom-BylawJson -Json (ConvertTo-BylawJson -InputObject $definition)
        $properties = Get-BylawDictionaryValue -Dictionary $definition -Key 'properties'
        if ($properties -isnot [System.Collections.IDictionary]) {
            $properties = $definition
        }
        $properties['displayName'] = $Name
        $result.Definition = $definition
        $result.Diagnostics.Add([BylawDiagnostic]::new([BylawSeverity]::Warning, 'BYL6016', "The definition has no display name, which Bylaw requires, so its display name is '$Name', from -Name. Change DisplayName to describe what it requires.", $location))
    }
    # A policy whose related type is an expression of its own type is split into a policy for
    # each type and an initiative that assigns them (ADR-0068).
    $split = if (-not $result.Partial) { Get-BylawRelatedTypeSplit -Definition $definition -Format $result.Format -FallbackName $fallback }
    try {
        $converted = if ($split -and -not $split.Problem) {
            ConvertTo-BylawSplitPolicySource -Split $split -Snapshot $Snapshot -Format $result.Format -Source $fileName
        }
        else {
            ConvertTo-BylawPolicySource -Definition $definition -Snapshot $Snapshot -Format $result.Format -Source $fileName -FallbackName $fallback
        }
    }
    catch {
        # A bug, not a problem with the input: reported, so the other definitions still convert.
        $result.Diagnostics.Add([BylawDiagnostic]::new([BylawSeverity]::Error, 'BYL6003', "ConvertTo-Bylaw failed while converting it, which is a ConvertTo-Bylaw bug: $($_.Exception.Message)", $location))
        return $result
    }
    $result.Name = $converted.Name
    if ($split -and -not $split.Problem) {
        $converted.NameFromFile = -not $ownName
    }
    if ($converted.NameFromFile -and -not $Name) {
        $result.Diagnostics.Add([BylawDiagnostic]::new([BylawSeverity]::Warning, 'BYL6008', "The definition has no name, so it is named '$($converted.Name)' after its file. Check the name: it is the definition's identity in Azure (ADR-0010).", $location))
    }
    if ($converted.Problem) {
        $problem = $converted.Problem
        if ($split -and $split.Problem) {
            $problem += " It can't be split into a policy for each type either (ADR-0068), because $($split.Problem)"
        }
        $result.Diagnostics.Add([BylawDiagnostic]::new([BylawSeverity]::Error, 'BYL6002', $problem, $location))
        return $result
    }
    if ($split -and -not $split.Problem) {
        # Proved block by block, each against the definition derived for it.
        $result.Parts = $converted.Parts
        $policies = @($split.Parts | ForEach-Object { "'$($_.Name)' for $($_.Type)" }) -join ', '
        $scope = if ($result.Format -eq 'Epac') { '' } else { " Build it with the scope the policies are deployed at as its definition scope, `"definitionScope`" in bylaw.json or -DefinitionScope, so the initiative can give its members their IDs (ADR-0035)." }
        $result.Diagnostics.Add([BylawDiagnostic]::new([BylawSeverity]::Warning, 'BYL6018', "Its related resource type is an expression that picks one for each type, which Bylaw writes out, so it is split into a policy for each type, $policies, and an initiative named '$($converted.Name)' that assigns them with the same parameters. Assign the initiative in place of the policy, and remove the policy's assignments: its remediation tasks and compliance history don't carry over.$scope", $location))
    }
    if ($converted.ModeMissing) {
        $result.Diagnostics.Add([BylawDiagnostic]::new([BylawSeverity]::Warning, 'BYL6012', "The definition has no mode, so it is converted as Mode = 'Indexed': Azure treats a policy without a mode as Indexed. If it was deployed with New-AzPolicyDefinition, which uses All when the mode is missing, set Mode = 'All' to match.", $location))
    }
    if ($converted.ReferenceIds.Count -gt 0) {
        # Members without a policyDefinitionReferenceId, named by the decompiler: the proof
        # compares a copy of the input with those names filled in, leaving the input as it is.
        $copy = ConvertFrom-BylawJson -Json (ConvertTo-BylawJson -InputObject $definition)
        $properties = Get-BylawDictionaryValue -Dictionary $copy -Key 'properties'
        if ($properties -isnot [System.Collections.IDictionary]) {
            $properties = $copy
        }
        $members = @((Get-BylawDictionaryValue -Dictionary $properties -Key 'policyDefinitions') | Where-Object { $null -ne $_ })
        foreach ($index in $converted.ReferenceIds.PSBase.Keys) {
            $members[[int] $index]['policyDefinitionReferenceId'] = $converted.ReferenceIds[$index]
        }
        $result.Definition = $copy
        $names = @($converted.ReferenceIds.PSBase.Values | ForEach-Object { "'$_'" }) -join ', '
        $result.Diagnostics.Add([BylawDiagnostic]::new([BylawSeverity]::Warning, 'BYL6010', "$($converted.ReferenceIds.Count) member(s) have no policyDefinitionReferenceId, so they are named after their policies: $names. Azure generates one for a member without it, so if the initiative is already deployed, set -ReferenceId to the ID Azure gave each member: assignments, exemptions and non-compliance messages refer to members by it.", $location))
    }
    # A split's token is only the proof's scope: BYL6018 says what the file needs instead.
    if ($converted.DefinitionScope -and $result.Parts) {
        $result.DefinitionScope = $converted.DefinitionScope
    }
    elseif ($converted.DefinitionScope) {
        $result.DefinitionScope = $converted.DefinitionScope
        $result.Diagnostics.Add([BylawDiagnostic]::new([BylawSeverity]::Warning, 'BYL6017', "$($converted.ScopedMembers) member(s) are policies deployed at $($converted.DefinitionScope), a token your deployment replaces, so they are written as members from the build, by name. Build them with the token as the definition scope, `"definitionScope`": `"$($converted.DefinitionScope)`" in bylaw.json or -DefinitionScope '$($converted.DefinitionScope)', and the output has the token as the input does, for your deployment to replace (ADR-0035).", $location))
    }
    $result.Script = $converted.Script
    $result.PartialScript = $converted.Body
    if ($result.Partial -and $converted.Script) {
        $lines = $converted.Script -split "`n"
        $result.PartialOffset = [Array]::FindIndex($lines, [Predicate[string]] { param($line) $line -match '^    Resource ' })
    }
    $result.EscapeHatch = $converted.EscapeHatch
    $result.UnknownType = $converted.UnknownType
    $result.Templates = $converted.Templates
    $result.Status = 'Pending'
    $result
}

function ConvertTo-BylawRuleDefinition {
    # A rule on its own wrapped in a definition with stand-ins, so it can be converted and proved
    # (ADR-0039): the name as name and display name, Mode All, or the Kubernetes mode for a
    # Kubernetes rule, and a declaration for each parameter the rule uses, with the type its use
    # suggests and, for the effect's, the effects its details allow. The stand-ins are the same on both sides of the
    # proof, so only the rule is really compared, and the caller sees only the rule's part.
    param([Parameter(Mandatory)] [System.Collections.IDictionary] $Rule, [Parameter(Mandatory)] [string] $Name)

    # The effect's details decide which effects its parameter may allow, and a Kubernetes rule
    # needs its own mode (ADR-0051), as the decompiler tells them apart.
    $then = Get-BylawDictionaryValue -Dictionary $Rule -Key 'then'
    $details = Get-BylawDictionaryValue -Dictionary $then -Key 'details'
    $has = { param([string] $Key) $details -is [System.Collections.IDictionary] -and $null -ne (Get-BylawDictionaryValue -Dictionary $details -Key $Key) }
    $mode = 'All'
    $effects = if ($null -eq $details) { $script:BylawSupportedEffects }
    elseif ($details -isnot [System.Collections.IDictionary]) { $script:BylawEffectKeywords.Append.Allowed }
    elseif (& $has 'operations') { $script:BylawEffectKeywords.Modify.Allowed }
    elseif (& $has 'actionNames') { $script:BylawEffectKeywords.DenyAction.Allowed }
    elseif (& $has 'defaultState') { $script:BylawEffectKeywords.Manual.Allowed }
    elseif (& $has 'deployment') { $script:BylawEffectKeywords.DeployIfNotExists.Allowed }
    elseif (& $has 'type') { $script:BylawEffectKeywords.AuditIfNotExists.Allowed }
    elseif (& $has 'mutationInfo') { $mode = $script:BylawKubernetesMode; $script:BylawKubernetesMutationEffects }
    elseif (& $has 'templateInfo') { $mode = $script:BylawKubernetesMode; $script:BylawKubernetesTemplateEffects }
    elseif (& $has 'networkGroupId') { $mode = $script:BylawNetworkDataMode; $script:BylawNetworkDataEffects }
    else { $script:BylawSupportedEffects }
    $effectParameter = $null
    $effect = Get-BylawDictionaryValue -Dictionary $then -Key 'effect'
    if ($effect -is [string] -and $effect -match "^\[parameters\(\s*'([^']+)'\s*\)\]$") {
        $effectParameter = $Matches[1]
    }

    $parameters = [ordered]@{}
    $types = Get-BylawRuleParameterType -Value $Rule
    foreach ($parameterName in $types.PSBase.Keys) {
        $parameters[$parameterName] = [ordered]@{ type = $types[$parameterName] }
        if ($parameterName -eq $effectParameter) {
            $parameters[$parameterName]['allowedValues'] = @($effects)
        }
    }
    $properties = [ordered]@{ displayName = $Name; mode = $mode }
    if ($parameters.Count -gt 0) {
        $properties['parameters'] = $parameters
    }
    $properties['policyRule'] = $Rule
    [ordered]@{ name = $Name; properties = $properties }
}

function Get-BylawRuleParameterType {
    # Each parameter a rule refers to with parameters('name'), in order of first use, and the type
    # its use suggests: Array as the value of in or notIn, or of a value count, and String otherwise.
    param([AllowNull()] [object] $Value, [System.Collections.Specialized.OrderedDictionary] $Types = [ordered]@{})

    $listOf = {
        param([object] $Item)
        if ($Item -is [string] -and $Item -match "^\[parameters\(\s*'([^']+)'\s*\)\]$") { $Matches[1] }
    }
    if ($Value -is [string]) {
        foreach ($match in [regex]::Matches($Value, "parameters\(\s*'([^']+)'\s*\)")) {
            $parameterName = $match.Groups[1].Value
            if (-not $Types.Contains($parameterName)) {
                $Types[$parameterName] = 'String'
            }
        }
    }
    elseif ($Value -is [System.Collections.IDictionary]) {
        foreach ($key in @($Value.PSBase.Keys)) {
            $item = $Value[$key]
            $listName = if ([string] $key -in 'in', 'notIn') {
                & $listOf $item
            }
            elseif ([string] $key -eq 'count' -and $item -is [System.Collections.IDictionary]) {
                # A value count, count: { value, where }, counts the members of its value.
                & $listOf (Get-BylawDictionaryValue -Dictionary $item -Key 'value')
            }
            if ($listName) {
                $Types[$listName] = 'Array'
            }
            $null = Get-BylawRuleParameterType -Value $item -Types $Types
        }
    }
    elseif ($Value -is [System.Collections.IList]) {
        foreach ($item in $Value) {
            $null = Get-BylawRuleParameterType -Value $item -Types $Types
        }
    }
    $Types
}

# The keys of a policy or initiative parameter. Azure rejects any other, in every API version up
# to 2026-07-01, with InvalidRequestContent: "Could not find member 'minValue' on object of type
# 'PolicyParameterDefinition'", measured in a sandbox (ADR-0039).
$script:BylawParameterKeys = @('type', 'metadata', 'defaultValue', 'allowedValues', 'schema')

function Get-BylawUnknownParameterKey {
    # Each parameter with keys Azure doesn't have: Name, and Keys as text ('minValue and maxValue').
    param([Parameter(Mandatory)] [System.Collections.IDictionary] $Definition)

    $properties = Get-BylawDictionaryValue -Dictionary $Definition -Key 'properties'
    if ($properties -isnot [System.Collections.IDictionary]) {
        $properties = $Definition
    }
    $parameters = Get-BylawDictionaryValue -Dictionary $properties -Key 'parameters'
    if ($parameters -isnot [System.Collections.IDictionary]) {
        return
    }
    foreach ($name in @($parameters.PSBase.Keys)) {
        $parameter = $parameters[$name]
        if ($parameter -isnot [System.Collections.IDictionary]) {
            continue
        }
        $unknown = @($parameter.PSBase.Keys | Where-Object { [string] $_ -notin $script:BylawParameterKeys } | ForEach-Object { [string] $_ })
        if ($unknown.Count -gt 0) {
            $keys = if ($unknown.Count -eq 1) { $unknown[0] } else { "$($unknown[0..($unknown.Count - 2)] -join ', ') and $($unknown[-1])" }
            [pscustomobject]@{ Name = [string] $name; Keys = $keys }
        }
    }
}

function Get-BylawWrappedRule {
    # The rule, when the JSON is a rule wrapped in policyRule and nothing else, as Microsoft Learn's
    # examples often are: { policyRule } or { properties: { policyRule } }, with no other key at
    # either level, and the rule with if and then. $null for anything else (ADR-0039).
    param([AllowNull()] [object] $Json)

    $only = {
        param([object] $Item, [string] $Key)
        if ($Item -is [System.Collections.IDictionary] -and $Item.PSBase.Count -eq 1) {
            Get-BylawDictionaryValue -Dictionary $Item -Key $Key
        }
    }
    $rule = & $only $Json 'policyRule'
    if ($null -eq $rule) {
        $rule = & $only (& $only $Json 'properties') 'policyRule'
    }
    if ($rule -is [System.Collections.IDictionary] -and $null -ne (Get-BylawDictionaryValue -Dictionary $rule -Key 'if') -and $null -ne (Get-BylawDictionaryValue -Dictionary $rule -Key 'then')) {
        return $rule
    }
    $null
}

function Get-BylawDefinitionFragment {
    # What part of a definition the JSON is, with Description, Example (the Community-Policy file
    # that holds it) and Definition (the file beside it that holds the whole): a bare policy rule
    # ({ if, then }), a bare parameters map (every value an object with a type), or an
    # initiative's members or groups as a list. An ARM deployment template or parameters file is
    # one too, with Template set. $null for anything else, such as a definition.
    param([AllowNull()] [object] $Json)

    $parts = @{
        Rule       = [pscustomobject]@{ Kind = 'Rule'; Description = 'a policy''s rule'; Example = 'azurepolicy.rules.json'; Definition = 'azurepolicy.json'; Template = $false }
        Parameters = [pscustomobject]@{ Kind = 'Parameters'; Description = 'a definition''s parameters'; Example = 'azurepolicy.parameters.json and azurepolicyset.parameters.json'; Definition = 'azurepolicy.json or azurepolicyset.json'; Template = $false }
        Members    = [pscustomobject]@{ Kind = 'Members'; Description = 'an initiative''s members (policyDefinitions)'; Example = 'azurepolicyset.definitions.json'; Definition = 'azurepolicyset.json'; Template = $false }
        Groups     = [pscustomobject]@{ Kind = 'Groups'; Description = 'an initiative''s groups (policyDefinitionGroups)'; Example = 'azurepolicyset.groups.json'; Definition = 'azurepolicyset.json'; Template = $false }
        Template   = [pscustomobject]@{ Kind = 'Template'; Description = 'an ARM deployment template'; Example = ''; Definition = ''; Template = $true }
    }
    # A member or group on its own: only its keys, and the one that identifies it.
    $memberKeys = 'policyDefinitionReferenceId', 'policyDefinitionName', 'policyDefinitionId', 'definitionVersion', 'parameters', 'groupNames', 'effectiveDefinitionVersion', 'latestDefinitionVersion'
    $groupKeys = 'name', 'displayName', 'category', 'description', 'additionalMetadataId'
    $shape = {
        param([object] $Item)
        if ($Item -isnot [System.Collections.IDictionary] -or $Item.PSBase.Count -eq 0) {
            return $null
        }
        $keys = @($Item.PSBase.Keys | ForEach-Object { [string] $_ })
        if (@($keys | Where-Object { $_ -notin $memberKeys }).Count -eq 0 -and ($keys -contains 'policyDefinitionId' -or $keys -contains 'policyDefinitionName')) {
            return 'Members'
        }
        if (@($keys | Where-Object { $_ -notin $groupKeys }).Count -eq 0 -and $keys -contains 'name' -and $keys.Count -gt 1) {
            return 'Groups'
        }
        $null
    }

    # A list of members or groups; a member or group alone, as from the pipeline, is one too.
    if ($Json -is [System.Collections.IList] -and $Json -isnot [System.Collections.IDictionary]) {
        $shapes = @($Json | ForEach-Object { & $shape $_ } | Sort-Object -Unique)
        if ($Json.Count -gt 0 -and $shapes.Count -eq 1 -and @($Json | Where-Object { $null -eq (& $shape $_) }).Count -eq 0) {
            return $parts[$shapes[0]]
        }
        return $null
    }
    if ($Json -isnot [System.Collections.IDictionary] -or $Json.PSBase.Count -eq 0) {
        return $null
    }
    $schema = Get-BylawDictionaryValue -Dictionary $Json -Key '$schema'
    # By its schema, or by the contentVersion and resources every template has, as a template
    # whose $schema key is misspelt still has them.
    $bySchema = $schema -is [string] -and $schema -match 'deployment(Template|Parameters)\.json'
    $byShape = $null -ne (Get-BylawDictionaryValue -Dictionary $Json -Key 'contentVersion') -and $null -ne (Get-BylawDictionaryValue -Dictionary $Json -Key 'resources')
    if ($bySchema -or $byShape) {
        return $parts.Template
    }
    $single = & $shape $Json
    if ($single) {
        return $parts[$single]
    }
    foreach ($key in 'name', 'properties', 'policyRule', 'policyDefinitions', '$schema') {
        if ($null -ne (Get-BylawDictionaryValue -Dictionary $Json -Key $key)) {
            return $null
        }
    }
    if ($null -ne (Get-BylawDictionaryValue -Dictionary $Json -Key 'if') -and $null -ne (Get-BylawDictionaryValue -Dictionary $Json -Key 'then')) {
        return $parts.Rule
    }
    foreach ($value in $Json.PSBase.Values) {
        if ($value -isnot [System.Collections.IDictionary] -or $null -eq (Get-BylawDictionaryValue -Dictionary $value -Key 'type')) {
            return $null
        }
    }
    $parts.Parameters
}

function Confirm-BylawConversion {
    # Compiles every pending result in its input's format and compares the output with the input.
    # A result that proves equivalent becomes Converted or EscapeHatch; any other is Failed.
    param([Parameter(Mandatory)] [AllowEmptyCollection()] [object[]] $Result, [Parameter(Mandatory)] [string] $SnapshotPath)

    $pending = @($Result | Where-Object Status -EQ 'Pending')
    if ($pending.Count -eq 0) {
        return
    }
    $folder = Join-Path ([System.IO.Path]::GetTempPath()) "bylaw-convert-$([guid]::NewGuid().ToString('n'))"
    # The proof's own files, so not subject to -WhatIf.
    $null = New-Item -ItemType Directory -Path $folder -Force -WhatIf:$false
    try {
        $snapshotData = Read-BylawAliasSnapshotData -Path $SnapshotPath
        $roleData = Read-BylawRoleMapData -Path (Resolve-BylawRoleMapPath -RoleCachePath $null -SettingsRoleCache $null)
        # Each runspace imports Bylaw once and proves one file after another, since these files
        # are Bylaw's own (ADR-0014). More than 2 at once were no faster: converting the Azure
        # Landing Zones Library took 25.5s with 2, 28.6s with 4 and 41.7s with 12, on 12 processors.
        $throttle = [Math]::Min((Get-BylawDefaultThrottleLimit), 2)
        # One compile per format, alias setting and definition scope, so each batch runs in parallel.
        $groups = @($pending | Group-Object -Property Format, UnknownType, DefinitionScope)
        # One progress count across the batches.
        $proved = 0
        for ($batch = 0; $batch -lt $groups.Count; $batch++) {
            $group = $groups[$batch]
            $files = for ($index = 0; $index -lt $group.Group.Count; $index++) {
                $item = $group.Group[$index]
                # A folder each, so each script finds its own templates beside it.
                $scriptFolder = Join-Path $folder "$batch-$index"
                $null = New-Item -ItemType Directory -Path $scriptFolder -Force -WhatIf:$false
                $file = Join-Path $scriptFolder "$($item.Name).bylaw.ps1"
                [System.IO.File]::WriteAllText($file, $item.Script, [System.Text.UTF8Encoding]::new($false))
                Write-BylawConversionTemplate -Result $item -Folder $scriptFolder
                $file
            }
            $first = $group.Group[0]
            # Always in restricted mode, so every file ConvertTo-Bylaw writes passes it (ADR-0047),
            # with each script's own folder as its project root.
            $roots = [string[]] @($files | ForEach-Object { [System.IO.Path]::GetDirectoryName($_) })
            $compiled = @(Invoke-BylawFileInRunspace -File @($files) -SnapshotData $snapshotData -RoleData $roleData -AllowUnknownAlias $first.UnknownType -Format $first.Format -DefinitionScope $first.DefinitionScope -ThrottleLimit $throttle -Activity 'Proving conversions' -Offset $proved -Total $pending.Count -Noun 'definitions' -ReuseRunspace -ProjectRoot $roots)
            $proved += $group.Group.Count
            for ($index = 0; $index -lt $group.Group.Count; $index++) {
                Complete-BylawConversionProof -Result $group.Group[$index] -Compiled $compiled[$index]
            }
        }
    }
    finally {
        Remove-Item -LiteralPath $folder -Recurse -Force -ErrorAction SilentlyContinue -WhatIf:$false
    }
}

function Write-BylawConversionTemplate {
    # Writes a result's templates into the folder its script is in.
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'The caller decides whether to write; the proof writes to its own temporary folder.')]
    param([Parameter(Mandatory)] [object] $Result, [Parameter(Mandatory)] [string] $Folder)

    foreach ($relative in $Result.Templates.PSBase.Keys) {
        $path = Join-Path $Folder $relative
        $null = New-Item -ItemType Directory -Path ([System.IO.Path]::GetDirectoryName($path)) -Force -WhatIf:$false
        [System.IO.File]::WriteAllText($path, $Result.Templates[$relative], [System.Text.UTF8Encoding]::new($false))
    }
}

# The checks that look only at values ConvertTo-Bylaw copies from the source as they are, so an
# error from one means the source breaks it (ADR-0039). A pattern limits a code to the messages that
# do: BYL1015 also reports declarations the conversion writes itself.
$script:BylawSourceChecks = @{
    BYL1015 = '^Parameter ''[^'']*'' has unknown type '  # a type Azure doesn't have, such as 'int'
    BYL1029 = $null  # a conflictEffect Azure refuses, such as disabled
    BYL1060 = '^Condition isn''t a valid policy condition: '  # a condition copied as raw JSON that isn't one, such as {"source": "action"}
    BYL3002 = $null  # a display name over 128 characters
    BYL3003 = $null  # a description over 512 characters
    BYL3007 = $null  # a metadata key or value over Azure's limits
    BYL3023 = $null  # a single-value operator, such as equals, with an Array parameter
    BYL3024 = $null  # in or notIn with a parameter that isn't a list
    BYL3027 = $null  # a default not of its parameter's type
    BYL3060 = $null  # a role definition ID that doesn't end in a GUID; a role name the conversion writes is always in the map
    BYL3062 = $null  # an effect parameter that allows an effect the policy can't have
    BYL3064 = $null  # Modify on a field Azure doesn't mark as modifiable
    BYL3068 = $null  # a Modify operation's condition that reads field(), resourceGroup() or subscription()
    BYL3072 = $null  # an effect parameter that allows an effect the policy can't have
    BYL3093 = $null  # a deployment passing a parameter its template doesn't have
    BYL3094 = $null  # a template parameter without a default that the deployment doesn't pass
    BYL3177 = $null  # a Modify operation's condition that is the same for every request
    BYL3111 = $null  # an initiative member's policyDefinitionId that isn't one, such as one with a deployment token
}

function Test-BylawSourceCheck {
    # Whether a compile error is from a check on a value copied from the source.
    param([Parameter(Mandatory)] [object] $Diagnostic)

    if (-not $script:BylawSourceChecks.ContainsKey($Diagnostic.Code)) {
        return $false
    }
    $pattern = $script:BylawSourceChecks[$Diagnostic.Code]
    $null -eq $pattern -or $Diagnostic.Message -match $pattern
}

function Restore-BylawSourceMessage {
    # A source check's message in the JSON's own terms (ADR-0039). Each parameter is named as the source
    # spells it: ConvertTo-Bylaw writes softDeleteValue as Parameter SoftDeleteValue, so the message
    # names that, which a search of the JSON that matches case doesn't find. And a deployment's
    # template is the one in the JSON, not the file ConvertTo-Bylaw writes it to.
    param([AllowNull()] [object] $Definition, [Parameter(Mandatory)] [object] $Diagnostic)

    $text = [string] $Diagnostic.Message
    if ($Diagnostic.Code -eq 'BYL3093') {
        $text = $text -replace "\bthe template file '[^']*'", 'its template'
    }
    if ($Diagnostic.Code -eq 'BYL3094') {
        $text = $text -replace "^The template file '[^']*'", 'Its template'
    }
    if ($Diagnostic.Code -eq 'BYL3060') {
        # The converted file has the ID's last part, so name the whole ID, as the JSON has it.
        $id = Find-BylawSourceRoleDefinitionId -Definition $Definition -Message $text
        if ($null -ne $id) {
            return "Role definition ID '$($id.Value)' doesn't end in a role's GUID, so it isn't one Azure can assign."
        }
    }
    if ($Diagnostic.Code -eq 'BYL3111') {
        $text = $text -replace '^PolicyDefinition -Id ', 'policyDefinitionId '
        # A bare GUID is the converted file's shorthand; the JSON needs the full ID.
        $text = $text -replace ' Use /providers/Microsoft\.Authorization/policyDefinitions/<name>, optionally after a management group or subscription scope, or a built-in policy''s GUID on its own\.$', ' Azure needs /providers/Microsoft.Authorization/policyDefinitions/<name>, optionally after a management group or subscription scope.'
        # A token a deployment pipeline replaces, in a form the definition scope doesn't take, such as
        # {policy-location}: a {name} token is read as the definition scope instead (BYL6017).
        if ($text -match "^policyDefinitionId '[^']*(\{[^}']+\})") {
            $text += " If $($Matches[1]) is a token your deployment replaces, replace it before converting."
        }
    }
    $parameters = Get-BylawDictionaryValue -Dictionary (Get-BylawSourcePropertyBag -Definition $Definition) -Key 'parameters'
    if ($parameters -isnot [System.Collections.IDictionary]) {
        return $text
    }
    foreach ($name in @($parameters.PSBase.Keys)) {
        # Only where a message names a parameter: "Parameter 'x'", "parameter 'x'".
        $text = [regex]::Replace($text, "(?i)(?<=\bparameter ')$([regex]::Escape($name))(?=')", $name.Replace('$', '$$'))
    }
    $text
}

function Get-BylawSourcePropertyBag {
    # A definition's properties: under properties, or the definition itself when it is only those.
    param([AllowNull()] [object] $Definition)

    $properties = Get-BylawDictionaryValue -Dictionary $Definition -Key 'properties'
    if ($properties -is [System.Collections.IDictionary]) { $properties } else { $Definition }
}

function Get-BylawSourceCheckPath {
    # Where in the definition's JSON a source check's error is (ADR-0039), as the keys and indexes from
    # its root, each key as the JSON spells it. Each check's message names what it is about, such
    # as a parameter, so the path comes from that. As far as it goes when the JSON doesn't have all
    # of it, and empty when nothing in the message points anywhere.
    param([AllowNull()] [object] $Definition, [Parameter(Mandatory)] [object] $Diagnostic)

    if ($Definition -isnot [System.Collections.IDictionary]) {
        return
    }
    $properties = Get-BylawSourcePropertyBag -Definition $Definition
    $base = @(if (-not [object]::ReferenceEquals($properties, $Definition)) { 'properties' })
    $message = [string] $Diagnostic.Message
    $name = if ($message -match "(?i)\bparameter '([^']*)'") { $Matches[1] }
    $details = @('policyRule', 'then', 'details')
    $relative = switch ($Diagnostic.Code) {
        'BYL1015' { , @('parameters', $name, 'type') }
        'BYL1060' {
            # The first condition in the rule that isn't one Azure's language has.
            $rule = Get-BylawDictionaryValue -Dictionary $properties -Key 'policyRule'
            $inner = Find-BylawInvalidCondition -Node (Get-BylawDictionaryValue -Dictionary $rule -Key 'if')
            if ($null -ne $inner) {
                , (@('policyRule', 'if') + $inner)
            }
            else {
                $inner = Find-BylawInvalidCondition -Node (Get-BylawExistenceCondition -Then (Get-BylawDictionaryValue -Dictionary $rule -Key 'then'))
                if ($null -ne $inner) { , (@('policyRule', 'then', 'details', 'existenceCondition') + $inner) }
            }
        }
        'BYL3002' { , @('displayName') }
        'BYL3003' { , @('description') }
        'BYL3007' { , @('metadata') }
        'BYL3023' {
            # The single-value comparison that uses the parameter, or else the parameter's type.
            $rule = Get-BylawDictionaryValue -Dictionary $properties -Key 'policyRule'
            $found = Find-BylawParameterCondition -Node $rule -Name $name -Operator $script:BylawSingleValueOperators
            if ($null -ne $found) { , (@('policyRule') + $found) } else { , @('parameters', $name, 'type') }
        }
        'BYL3024' {
            # The in or notIn that uses the parameter, or else the parameter's type.
            $rule = Get-BylawDictionaryValue -Dictionary $properties -Key 'policyRule'
            $found = Find-BylawParameterCondition -Node $rule -Name $name -Operator 'in', 'notIn'
            if ($null -ne $found) { , (@('policyRule') + $found) } else { , @('parameters', $name, 'type') }
        }
        'BYL3027' { , @('parameters', $name, 'defaultValue') }
        { $_ -in 'BYL3062', 'BYL3072' } {
            # The allowed value the policy can't have.
            $effect = if ($message -match "\ballows '([^']*)'") { $Matches[1] }
            $allowed = Get-BylawDictionaryValue -Dictionary (Get-BylawDictionaryValue -Dictionary (Get-BylawDictionaryValue -Dictionary $properties -Key 'parameters') -Key $name) -Key 'allowedValues'
            if ($allowed -isnot [System.Collections.IList]) { $allowed = @() }
            $index = -1
            for ($at = 0; $at -lt $allowed.Count -and $index -lt 0; $at++) {
                if ([string]::Equals([string] $allowed[$at], $effect, [System.StringComparison]::OrdinalIgnoreCase)) { $index = $at }
            }
            if ($index -ge 0) { , @('parameters', $name, 'allowedValues', $index) } else { , @('parameters', $name, 'allowedValues') }
        }
        'BYL3064' {
            # The operation on the field Modify can't change. The message may name it as the
            # converted file does, without the resource type.
            $field = if ($message -match "^(?:Modify can't change|Alias) '([^']*)'") { $Matches[1] }
            $operations = Get-BylawDictionaryValue -Dictionary (Get-BylawDictionaryValue -Dictionary (Get-BylawDictionaryValue -Dictionary (Get-BylawDictionaryValue -Dictionary $properties -Key 'policyRule') -Key 'then') -Key 'details') -Key 'operations'
            if ($operations -isnot [System.Collections.IList]) { $operations = @() }
            $index = -1
            for ($at = 0; $field -and $at -lt $operations.Count -and $index -lt 0; $at++) {
                $value = [string] (Get-BylawDictionaryValue -Dictionary $operations[$at] -Key 'field')
                if ([string]::Equals($value, $field, [System.StringComparison]::OrdinalIgnoreCase) -or $value.EndsWith("/$field", [System.StringComparison]::OrdinalIgnoreCase)) { $index = $at }
            }
            if ($index -ge 0) { , ($details + @('operations', $index, 'field')) } else { , ($details + @('operations')) }
        }
        'BYL3093' {
            $passed = if ($message -match "^Deployment passes '([^']*)'") { $Matches[1] }
            , ($details + @('deployment', 'properties', 'parameters', $passed))
        }
        'BYL3094' { , ($details + @('deployment', 'properties', 'template', 'parameters', $name)) }
        'BYL3060' {
            $id = Find-BylawSourceRoleDefinitionId -Definition $Definition -Message $message
            if ($null -ne $id) { , ($details + @('roleDefinitionIds', $id.Index)) } else { , ($details + @('roleDefinitionIds')) }
        }
        'BYL3111' {
            # The member whose policyDefinitionId the message names.
            $id = if ($message -match "^PolicyDefinition -Id '([^']*)'") { $Matches[1] }
            $members = Get-BylawDictionaryValue -Dictionary $properties -Key 'policyDefinitions'
            if ($members -isnot [System.Collections.IList]) { $members = @() }
            $index = -1
            for ($at = 0; $id -and $at -lt $members.Count -and $index -lt 0; $at++) {
                if ([string]::Equals([string] (Get-BylawDictionaryValue -Dictionary $members[$at] -Key 'policyDefinitionId'), $id, [System.StringComparison]::OrdinalIgnoreCase)) { $index = $at }
            }
            if ($index -ge 0) { , @('policyDefinitions', $index, 'policyDefinitionId') } else { , @('policyDefinitions') }
        }
    }
    if ($null -eq $relative -or @($relative | Where-Object { $null -eq $_ -or ($_ -is [string] -and $_ -eq '') }).Count -gt 0) {
        # A message that doesn't name what the path needs.
        return
    }
    $path = @(Resolve-BylawJsonPath -Node $Definition -Path ($base + $relative))
    if ($path.Count -gt $base.Count) { $path }
}

function Find-BylawSourceRoleDefinitionId {
    # The role definition ID a BYL3060 is about, as @{ Index; Value }, or $null. The message names
    # the -Role the conversion wrote, which is the ID's last part, in lower case.
    param([AllowNull()] [object] $Definition, [Parameter(Mandatory)] [AllowEmptyString()] [string] $Message)

    if ($Message -notmatch "^Role '([^']*)'") {
        return $null
    }
    $role = $Matches[1]
    $details = Get-BylawDictionaryValue -Dictionary (Get-BylawDictionaryValue -Dictionary (Get-BylawDictionaryValue -Dictionary (Get-BylawSourcePropertyBag -Definition $Definition) -Key 'policyRule') -Key 'then') -Key 'details'
    $ids = Get-BylawDictionaryValue -Dictionary $details -Key 'roleDefinitionIds'
    if ($ids -isnot [System.Collections.IList]) {
        return $null
    }
    for ($index = 0; $index -lt $ids.Count; $index++) {
        $id = [string] $ids[$index]
        if ([string]::Equals($id.Substring($id.LastIndexOf('/') + 1), $role, [System.StringComparison]::OrdinalIgnoreCase)) {
            return @{ Index = $index; Value = $id }
        }
    }
    $null
}

function Find-BylawInvalidCondition {
    # The path, from Node, to the first condition without exactly one of allOf, anyOf, not, field,
    # value or count, or $null. A count's where is a condition too.
    param([AllowNull()] [object] $Node)

    if ($Node -isnot [System.Collections.IDictionary]) {
        return $null
    }
    $kinds = @('allOf', 'anyOf', 'not', 'field', 'value', 'count' | Where-Object { $null -ne (Get-BylawDictionaryValue -Dictionary $Node -Key $_) })
    if ($kinds.Count -ne 1) {
        return , @()
    }
    $key = @($Node.PSBase.Keys | Where-Object { [string]::Equals([string] $_, $kinds[0], [System.StringComparison]::OrdinalIgnoreCase) })[0]
    # Each child condition with its path from Node.
    $children = [System.Collections.Generic.List[object]]::new()
    switch ($kinds[0]) {
        { $_ -in 'allOf', 'anyOf' } {
            $list = $Node[$key]
            if ($list -is [System.Collections.IList]) {
                for ($index = 0; $index -lt $list.Count; $index++) { $children.Add([pscustomobject]@{ Path = @($key, $index); Node = $list[$index] }) }
            }
        }
        'not' { $children.Add([pscustomobject]@{ Path = @($key); Node = $Node[$key] }) }
        'count' {
            $where = Get-BylawDictionaryValue -Dictionary $Node[$key] -Key 'where'
            if ($null -ne $where) { $children.Add([pscustomobject]@{ Path = @($key, 'where'); Node = $where }) }
        }
    }
    foreach ($child in $children) {
        $inner = Find-BylawInvalidCondition -Node $child.Node
        if ($null -ne $inner) {
            return , (@($child.Path) + $inner)
        }
    }
    $null
}

# The condition operators that compare with a single value, which an Array parameter isn't (BYL3023).
$script:BylawSingleValueOperators = @('equals', 'notEquals', 'like', 'notLike', 'match', 'notMatch', 'matchInsensitively', 'notMatchInsensitively', 'contains', 'notContains', 'containsKey', 'notContainsKey', 'greater', 'greaterOrEquals', 'less', 'lessOrEquals')

function Find-BylawParameterCondition {
    # The path, from Node, to the first of the operators whose value is the parameter Name, or $null.
    param([AllowNull()] [object] $Node, [AllowNull()] [string] $Name, [Parameter(Mandatory)] [string[]] $Operator)

    if (-not $Name) {
        return $null
    }
    if ($Node -is [System.Collections.IDictionary]) {
        foreach ($key in @($Node.PSBase.Keys)) {
            $value = $Node[$key]
            if ([string] $key -in $Operator -and $value -is [string] -and $value -match "^\[\s*parameters\(\s*'$([regex]::Escape($Name))'\s*\)\s*\]$") {
                return , @([string] $key)
            }
            $inner = Find-BylawParameterCondition -Node $value -Name $Name -Operator $Operator
            if ($null -ne $inner) {
                return , (@([string] $key) + $inner)
            }
        }
    }
    elseif ($Node -is [System.Collections.IList]) {
        for ($index = 0; $index -lt $Node.Count; $index++) {
            $inner = Find-BylawParameterCondition -Node $Node[$index] -Name $Name -Operator $Operator
            if ($null -ne $inner) {
                return , (@($index) + $inner)
            }
        }
    }
    $null
}

function Resolve-BylawJsonPath {
    # The part of Path that the JSON has, from Node: each key as the JSON spells it, matched
    # ignoring case as Azure does, and each index within its array.
    param([AllowNull()] [object] $Node, [Parameter(Mandatory)] [object[]] $Path)

    $resolved = [System.Collections.Generic.List[object]]::new()
    foreach ($segment in $Path) {
        if ($segment -is [int]) {
            if ($Node -isnot [System.Collections.IList] -or $segment -ge $Node.Count) {
                break
            }
            $resolved.Add($segment)
            $Node = $Node[$segment]
            continue
        }
        if ($Node -isnot [System.Collections.IDictionary]) {
            break
        }
        $key = $Node.PSBase.Keys | Where-Object { [string]::Equals([string] $_, [string] $segment, [System.StringComparison]::OrdinalIgnoreCase) } | Select-Object -First 1
        if ($null -eq $key) {
            break
        }
        $resolved.Add([string] $key)
        $Node = $Node[$key]
    }
    $resolved.ToArray()
}

function Format-BylawJsonPath {
    # A path as properties.parameters.effect.allowedValues[1], with a key that isn't a plain name
    # in brackets: metadata['a.b'].
    param([Parameter(Mandatory)] [object[]] $Path)

    $text = [System.Text.StringBuilder]::new()
    foreach ($segment in $Path) {
        if ($segment -is [int]) {
            $null = $text.Append("[$segment]")
        }
        elseif ($segment -match '^[A-Za-z_$][A-Za-z0-9_$]*$') {
            $null = $text.Append($(if ($text.Length -gt 0) { ".$segment" } else { $segment }))
        }
        else {
            $null = $text.Append("['$($segment.Replace("'", "\'"))']")
        }
    }
    $text.ToString()
}

function Find-BylawJsonLine {
    # The line in Json of the value at Path (keys as the JSON spells them, and indexes), or 0. Read
    # with Newtonsoft's reader, which PowerShell has and which, unlike System.Text.Json's from
    # PowerShell, gives each token's line; it takes the comments and trailing commas of .jsonc.
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter', 'Path', Justification = 'Read in the isAt script block.')]
    param([Parameter(Mandatory)] [string] $Json, [Parameter(Mandatory)] [object[]] $Path)

    $reader = [Newtonsoft.Json.JsonTextReader]::new([System.IO.StringReader]::new($Json))
    $reader.DateParseHandling = [Newtonsoft.Json.DateParseHandling]::None
    # Where the reader is: a key for each object, an index for each array.
    $frames = [System.Collections.Generic.List[object]]::new()
    $isAt = {
        if ($frames.Count -ne $Path.Count) {
            return $false
        }
        for ($index = 0; $index -lt $Path.Count; $index++) {
            $frame = $frames[$index]
            $at = if ($frame.Array) { $frame.Index } else { $frame.Key }
            if ($Path[$index] -is [int]) {
                if (-not $frame.Array -or $at -ne $Path[$index]) { return $false }
            }
            elseif ($frame.Array -or -not [string]::Equals($at, [string] $Path[$index], [System.StringComparison]::Ordinal)) {
                return $false
            }
        }
        $true
    }
    try {
        while ($reader.Read()) {
            $type = $reader.TokenType
            if ($type -eq [Newtonsoft.Json.JsonToken]::Comment) {
                continue
            }
            if ($type -eq [Newtonsoft.Json.JsonToken]::PropertyName) {
                $frames[$frames.Count - 1].Key = [string] $reader.Value
                if (& $isAt) { return $reader.LineNumber }
                continue
            }
            if ($type -in [Newtonsoft.Json.JsonToken]::EndObject, [Newtonsoft.Json.JsonToken]::EndArray) {
                $frames.RemoveAt($frames.Count - 1)
                continue
            }
            # A value: the next element when it is in an array.
            if ($frames.Count -gt 0 -and $frames[$frames.Count - 1].Array) {
                $frames[$frames.Count - 1].Index++
                if (& $isAt) { return $reader.LineNumber }
            }
            if ($type -in [Newtonsoft.Json.JsonToken]::StartObject, [Newtonsoft.Json.JsonToken]::StartArray) {
                $frames.Add([pscustomobject]@{ Array = $type -eq [Newtonsoft.Json.JsonToken]::StartArray; Key = $null; Index = -1 })
            }
        }
    }
    catch [Newtonsoft.Json.JsonException] {
        # The definition was read already, so this isn't expected; without a line, the path still says where.
        return 0
    }
    finally {
        $reader.Close()
    }
    0
}

# Warnings a rule on its own can only get from its stand-ins (ADR-0039): Mode All with a tag or
# location test.
$script:BylawStandInWarnings = @('BYL3040')

function Complete-BylawEpacReference {
    # An EPAC input as Bylaw's EPAC build completes it (ADR-0023), from Output, the compiled
    # definition's text, for what the input leaves out and only that: a parameter's display name,
    # the effect parameter's description, and an effect parameter for a literal effect, whose
    # default is that effect. Returns Reference, a copy when anything is added, and Added, what
    # was, as text.
    param([Parameter(Mandatory)] [System.Collections.IDictionary] $Reference, [Parameter(Mandatory)] [string] $Output)

    $added = [System.Collections.Generic.List[string]]::new()
    $compiled = ConvertFrom-BylawJson -Json $Output
    $outProperties = Get-BylawSourcePropertyBag -Definition $compiled
    $outParameters = Get-BylawDictionaryValue -Dictionary $outProperties -Key 'parameters'
    if ($outParameters -isnot [System.Collections.IDictionary] -or $outParameters.PSBase.Count -eq 0) {
        return [pscustomobject]@{ Reference = $Reference; Added = $added }
    }
    $copy = ConvertFrom-BylawJson -Json (ConvertTo-BylawJson -InputObject $Reference)
    $properties = Get-BylawSourcePropertyBag -Definition $copy
    $parameters = Get-BylawDictionaryValue -Dictionary $properties -Key 'parameters'
    $findKey = {
        param([System.Collections.IDictionary] $Dictionary, [string] $Key)
        @($Dictionary.PSBase.Keys | Where-Object { [string]::Equals([string] $_, $Key, [System.StringComparison]::OrdinalIgnoreCase) }) | Select-Object -First 1
    }

    # A literal effect: EPAC's build writes an effect parameter whose default is it.
    $then = Get-BylawDictionaryValue -Dictionary (Get-BylawDictionaryValue -Dictionary $properties -Key 'policyRule') -Key 'then'
    $outThen = Get-BylawDictionaryValue -Dictionary (Get-BylawDictionaryValue -Dictionary $outProperties -Key 'policyRule') -Key 'then'
    $effect = Get-BylawDictionaryValue -Dictionary $then -Key 'effect'
    $outEffect = Get-BylawDictionaryValue -Dictionary $outParameters -Key 'effect'
    $hasEffectParameter = $parameters -is [System.Collections.IDictionary] -and $null -ne (& $findKey $parameters 'effect')
    if ($effect -is [string] -and -not (Test-BylawEvaluatorExpression -Value $effect) -and -not $hasEffectParameter -and
        [string] (Get-BylawDictionaryValue -Dictionary $outThen -Key 'effect') -eq "[parameters('effect')]" -and
        $outEffect -is [System.Collections.IDictionary] -and [string]::Equals([string] (Get-BylawDictionaryValue -Dictionary $outEffect -Key 'defaultValue'), $effect, [System.StringComparison]::OrdinalIgnoreCase)) {
        if ($parameters -isnot [System.Collections.IDictionary]) {
            $parameters = [ordered]@{}
            $properties[$(if ($key = & $findKey $properties 'parameters') { $key } else { 'parameters' })] = $parameters
        }
        $parameters['effect'] = ConvertFrom-BylawJson -Json (ConvertTo-BylawJson -InputObject $outEffect)
        $then[(& $findKey $then 'effect')] = "[parameters('effect')]"
        $added.Add("an effect parameter for its effect, $effect, which is its default")
    }

    # Each parameter's display name, and the effect parameter's description.
    if ($parameters -is [System.Collections.IDictionary]) {
        foreach ($name in @($parameters.PSBase.Keys)) {
            $parameter = $parameters[$name]
            $outParameter = Get-BylawDictionaryValue -Dictionary $outParameters -Key ([string] $name)
            $outMetadata = Get-BylawDictionaryValue -Dictionary $outParameter -Key 'metadata'
            if ($parameter -isnot [System.Collections.IDictionary] -or $outMetadata -isnot [System.Collections.IDictionary]) {
                continue
            }
            $metadataKey = & $findKey $parameter 'metadata'
            $metadata = if ($metadataKey) { $parameter[$metadataKey] } else { $null }
            if ($null -ne $metadata -and $metadata -isnot [System.Collections.IDictionary]) {
                continue
            }
            $keys = @('displayName') + @(if ([string] $name -ieq 'effect') { 'description' })
            foreach ($key in $keys) {
                $value = Get-BylawDictionaryValue -Dictionary $outMetadata -Key $key
                if (-not $value -or ($null -ne $metadata -and [string] (Get-BylawDictionaryValue -Dictionary $metadata -Key $key))) {
                    continue
                }
                if ($null -eq $metadata) {
                    $metadata = [ordered]@{}
                    $parameter['metadata'] = $metadata
                    $metadataKey = 'metadata'
                }
                $metadata[$(if ($existing = & $findKey $metadata $key) { $existing } else { $key })] = $value
                $added.Add("parameter $name's $key, '$value'")
            }
        }
    }
    [pscustomobject]@{ Reference = $(if ($added.Count) { $copy } else { $Reference }); Added = $added }
}

function Complete-BylawConversionProof {
    # The status of one result from its compiled output.
    param([Parameter(Mandatory)] [object] $Result, [Parameter(Mandatory)] [object] $Compiled)

    $location = [BylawSourceLocation]::new($Result.Source, 0, 0, 'ConvertTo-Bylaw')
    $diagnostics = @(@($Compiled.Diagnostics) + @(@($Compiled.Policies) + @($Compiled.Initiatives) | Where-Object { $null -ne $_ } | ForEach-Object { $_.Diagnostics }) | Where-Object { $null -ne $_ })
    $errors = @($diagnostics | Where-Object { $_.Severity -eq [BylawSeverity]::Error })
    $policy = @(@($Compiled.Policies) + @($Compiled.Initiatives) | Where-Object { $null -ne $_ }) | Select-Object -First 1
    if ($errors.Count -gt 0 -or $null -eq $policy -or -not $policy.Text) {
        $first = @($errors | Select-Object -First 3 | ForEach-Object { "$($_.Code): $($_.Message)" }) -join ' '
        $Result.Status = 'Failed'
        # When every error is a check on a value copied from the source as it is, the definition
        # breaks the check, not the conversion (ADR-0039). Any other error is still a bug.
        $fromSource = $errors.Count -gt 0 -and @($errors | Where-Object { -not (Test-BylawSourceCheck -Diagnostic $_) }).Count -eq 0
        if ($fromSource) {
            # Each error at the place in the JSON it is about, and the first one's line.
            $line = 0
            $reasons = foreach ($problem in @($errors | Select-Object -First 3)) {
                $path = @(Get-BylawSourceCheckPath -Definition $Result.Definition -Diagnostic $problem)
                $text = Restore-BylawSourceMessage -Definition $Result.Definition -Diagnostic $problem
                if ($path.Count -eq 0) {
                    "$($problem.Code): $text"
                    continue
                }
                if ($line -eq 0 -and $Result.SourceText) {
                    $line = Find-BylawJsonLine -Json $Result.SourceText -Path $path
                }
                "$($problem.Code) at $(Format-BylawJsonPath -Path $path): $text"
            }
            $at = [BylawSourceLocation]::new($Result.Source, $line, 0, 'ConvertTo-Bylaw')
            $Result.Diagnostics.Add([BylawDiagnostic]::new([BylawSeverity]::Error, 'BYL6013', "The definition breaks a Bylaw check, so ConvertTo-Bylaw can't convert it as it is: $($reasons -join ' ')", $at))
        }
        else {
            $Result.Diagnostics.Add([BylawDiagnostic]::new([BylawSeverity]::Error, 'BYL6003', "The converted file doesn't compile, which is a ConvertTo-Bylaw bug: $first", $location))
        }
        return
    }
    # Each block against the definition it was written from: the input, or for a split, the
    # definition derived for that block (ADR-0068).
    $pairs = if ($Result.Parts) {
        $blocks = @(@($Compiled.Policies) + @($Compiled.Initiatives) | Where-Object { $null -ne $_ })
        $names = @($blocks | ForEach-Object { $_.Name })
        $expected = @($Result.Parts.PSBase.Keys)
        if ($blocks.Count -ne $expected.Count -or @($expected | Where-Object { $_ -notin $names }).Count -gt 0) {
            $Result.Status = 'Failed'
            $Result.Diagnostics.Add([BylawDiagnostic]::new([BylawSeverity]::Error, 'BYL6004', "The converted file doesn't compile to the definitions it was split into, $($expected -join ', '), but to $($names -join ', '), so it wasn't kept.", $location))
            return
        }
        foreach ($block in $blocks) {
            [pscustomobject]@{ Name = $block.Name; Reference = $Result.Parts[$block.Name]; Text = $block.Text }
        }
    }
    else {
        [pscustomobject]@{ Name = ''; Reference = $Result.Definition; Text = $policy.Text }
    }
    # EPAC output always has an effect parameter and parameter display names, generated where the
    # file doesn't say (ADR-0023), so an EPAC input without them is compared as the EPAC build
    # completes it, and told so (BYL6019).
    $added = [System.Collections.Generic.List[string]]::new()
    foreach ($pair in @($pairs)) {
        $reference = $pair.Reference
        if ($Result.Format -eq 'Epac') {
            $completed = Complete-BylawEpacReference -Reference $reference -Output $pair.Text
            $reference = $completed.Reference
            foreach ($item in $completed.Added) {
                $added.Add($(if ($pair.Name) { "$($pair.Name): $item" } else { $item }))
            }
        }
        $comparison = Compare-BylawDefinition -Reference $reference -Difference $pair.Text
        if ($comparison.Result -ne 'Equivalent') {
            $first = @($comparison.Differences | Select-Object -First 3 | ForEach-Object { "$($_.Path): $($_.Message)" }) -join ' '
            $which = if ($pair.Name) { " for $($pair.Name)" } else { '' }
            $Result.Status = 'Failed'
            $Result.Diagnostics.Add([BylawDiagnostic]::new([BylawSeverity]::Error, 'BYL6004', "The converted file doesn't compile to the same definition$which ($($comparison.Result)), so it wasn't kept. $first", $location))
            return
        }
    }
    if ($added.Count -gt 0) {
        $Result.Diagnostics.Add([BylawDiagnostic]::new([BylawSeverity]::Information, 'BYL6019', "The definition leaves out what Bylaw's EPAC build always writes, generating it where the file doesn't say (ADR-0023): $($added -join '; '). The proof compared the input with them added, and the converted file builds with them.", $location))
    }
    if ($Result.EscapeHatch -gt 0) {
        $Result.Status = 'EscapeHatch'
        $Result.Diagnostics.Add([BylawDiagnostic]::new([BylawSeverity]::Warning, 'BYL6005', "$($Result.EscapeHatch) condition(s) are written as raw JSON with Condition, because the language can't express them. Check them, and replace them as the language grows (ADR-0040).", $location))
    }
    else {
        $Result.Status = 'Converted'
    }
    if ($Result.UnknownType) {
        $Result.Diagnostics.Add([BylawDiagnostic]::new([BylawSeverity]::Warning, 'BYL6007', 'It uses a resource type or alias that isn''t in the alias snapshot, so the converted file builds only with -AllowUnknownAlias, or after Update-BylawAliasCache.', $location))
    }
    # What Build-Bylaw will warn about when the converted file is built, so it isn't a surprise:
    # each under its own code, with the line in the converted file. Unknown aliases (BYL2xxx) are
    # already covered by BYL6007.
    # For a rule on its own, a warning about a stand-in, such as the mode, isn't the caller's to fix,
    # and a line is counted in the part the caller sees (ADR-0039).
    $warnings = @($diagnostics | Where-Object { $_.Severity -eq [BylawSeverity]::Warning -and -not ($Result.UnknownType -and $_.Code -like 'BYL2*') -and -not ($Result.Partial -and $_.Code -in $script:BylawStandInWarnings) })
    foreach ($warning in $warnings | Sort-Object { if ($_.Location) { $_.Location.Line } else { 0 } }, Code) {
        $at = if ($warning.Location) { $warning.Location.Line - $(if ($Result.Partial) { $Result.PartialOffset } else { 0 }) } else { 0 }
        $line = if ($at -gt 0) { " at line $at" } else { '' }
        $Result.Diagnostics.Add([BylawDiagnostic]::new([BylawSeverity]::Warning, 'BYL6009', "The converted file compiles with a warning$line, $($warning.Code): $($warning.Message)", $location))
    }
}
