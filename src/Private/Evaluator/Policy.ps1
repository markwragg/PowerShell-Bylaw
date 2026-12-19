# A whole policy against a resource (ADR-0038): whether it applies, as Azure decides that, and
# whether the resource complies, given the policy's effect.
#
# Applicability, as Microsoft documents it (learn.microsoft.com, Azure Policy applicability logic,
# checked 2026-12-08): for AuditIfNotExists and DeployIfNotExists, the whole if; for every other
# effect, only the if's type, name and kind conditions, with every other condition taken as true,
# or false when negated, and some combinations considering fewer of them (see
# Get-BylawEvaluatorConsideredField).

$script:BylawEvaluatorEffects = @('Audit', 'Deny', 'Disabled', 'Modify', 'Append', 'AuditIfNotExists', 'DeployIfNotExists', 'Manual', 'DenyAction')

function Get-BylawEvaluatorPolicyFolder {
    # Where to look for the policy's bylaw.json from: the folder of the .bylaw.ps1 file a build
    # result came from, or of a policy JSON file, and otherwise the current folder, as for a policy
    # given as a hashtable or text.
    [OutputType([string])]
    param([AllowNull()] [object] $Policy)

    foreach ($item in @($Policy)) {
        $file = $null
        if ($item -is [psobject] -and $item.PSObject.TypeNames -contains 'Bylaw.BuildResult') {
            if ($item.Kind -eq 'Policy') { $file = $item.SourceFile }
        }
        elseif ($item -is [System.IO.FileInfo]) {
            $file = $item.FullName
        }
        elseif ($item -is [string] -and -not $item.TrimStart().StartsWith('{') -and (Test-Path -LiteralPath $item -PathType Leaf)) {
            $file = (Resolve-Path -LiteralPath $item).ProviderPath
        }
        if ($file) {
            return [System.IO.Path]::GetDirectoryName([System.IO.Path]::GetFullPath($file))
        }
    }
    (Get-Location -PSProvider FileSystem).ProviderPath
}

function ConvertFrom-BylawEvaluatorJson {
    # JSON text as dictionaries and arrays, with its strings as they are written, or $null for blank
    # text, as ConvertFrom-Json gives. Not ConvertFrom-Json, which reads a string that looks like a
    # date, such as the '2026-12-31T00:00:00.000Z' a tag is compared with, as a DateTime, and so as
    # another string, '2026-12-31T00:00:00Z' (see ConvertFrom-BylawJson). Comments and trailing
    # commas are allowed, as ConvertFrom-Json allows them. Invalid JSON throws what the parser says,
    # not the 'Exception calling "Parse"' that PowerShell wraps it in.
    param([AllowEmptyString()] [string] $Text)

    if (-not $Text.Trim()) {
        return $null
    }
    try {
        ConvertFrom-BylawJson -Json $Text -AllowComments
    }
    catch {
        throw ($_.Exception.InnerException ?? $_.Exception)
    }
}

function ConvertTo-BylawEvaluatorPolicy {
    # The policy to evaluate, from a Build-Bylaw -PassThru result, policy JSON as text or a file, or
    # a hashtable or object: @{ Name; Mode; Parameters (definitions); Rule }. Throws
    # ArgumentException, with what is wrong, for anything else.
    param([AllowNull()] [object] $Policy)

    if ($Policy -is [array]) {
        $policies = @($Policy | Where-Object { -not ($_ -is [psobject] -and $_.PSObject.TypeNames -contains 'Bylaw.BuildResult' -and $_.Kind -ne 'Policy') })
        if ($policies.Count -ne 1) {
            $names = @($Policy | ForEach-Object { if ($_ -is [psobject] -and $_.PSObject.Properties['Name']) { $_.Name } }) -join ', '
            throw [System.ArgumentException]::new("-Policy takes one policy, and $($policies.Count) were given$(if ($names) { ": $names" }). Pick one, such as with Where-Object Name -EQ '<name>'.")
        }
        $Policy = $policies[0]
    }
    if ($null -eq $Policy) {
        throw [System.ArgumentException]::new('-Policy is empty.')
    }
    $source = $Policy
    if ($Policy -is [psobject] -and $Policy.PSObject.TypeNames -contains 'Bylaw.BuildResult') {
        if ($Policy.Kind -ne 'Policy') {
            throw [System.ArgumentException]::new("$($Policy.Name) is an initiative. Test-BylawCompliance tests one policy: give it one of the initiative's policies.")
        }
        $source = $Policy.Json
    }
    if ($source -is [System.IO.FileInfo]) {
        $source = $source.FullName
    }
    if ($source -is [string]) {
        $text = $source
        if (-not $text.TrimStart().StartsWith('{')) {
            if ($text.EndsWith('.bylaw.ps1', [System.StringComparison]::OrdinalIgnoreCase)) {
                throw [System.ArgumentException]::new("$text is a Bylaw file: build it first, with `$policy = Build-Bylaw '$text' -PassThru, and give -Policy the result.")
            }
            if (-not (Test-Path -LiteralPath $text -PathType Leaf)) {
                throw [System.ArgumentException]::new("-Policy is neither policy JSON nor a file that exists: $text")
            }
            $text = [System.IO.File]::ReadAllText((Resolve-Path -LiteralPath $text).ProviderPath)
        }
        try {
            $source = ConvertFrom-BylawEvaluatorJson -Text $text
        }
        catch {
            throw [System.ArgumentException]::new("-Policy isn't valid JSON: $($_.Exception.Message)")
        }
    }
    $definition = ConvertTo-BylawEvaluatorValue -InputObject $source
    if ($definition -isnot [System.Collections.IDictionary]) {
        throw [System.ArgumentException]::new('-Policy must be a policy definition: a Build-Bylaw -PassThru result, policy JSON, or a hashtable.')
    }
    $properties = if ($definition.ContainsKey('properties') -and $definition['properties'] -is [System.Collections.IDictionary]) { $definition['properties'] } else { $definition }
    if ($properties.ContainsKey('policyDefinitions')) {
        throw [System.ArgumentException]::new('-Policy is an initiative. Test-BylawCompliance tests one policy: give it one of the initiative''s policies.')
    }
    if (-not $properties.ContainsKey('policyRule') -or $properties['policyRule'] -isnot [System.Collections.IDictionary]) {
        throw [System.ArgumentException]::new('-Policy has no policyRule, so it isn''t a policy definition.')
    }
    $name = if ($properties.ContainsKey('displayName') -and $properties['displayName']) { [string] $properties['displayName'] }
    elseif ($definition.ContainsKey('name') -and $definition['name']) { [string] $definition['name'] }
    else { 'the policy' }
    @{
        Name       = $name
        # Azure's default, for a definition that doesn't give one.
        Mode       = if ($properties.ContainsKey('mode') -and $properties['mode'] -is [string]) { $properties['mode'] } else { 'Indexed' }
        Parameters = if ($properties.ContainsKey('parameters') -and $properties['parameters'] -is [System.Collections.IDictionary]) { $properties['parameters'] } else { @{} }
        Rule       = $properties['policyRule']
    }
}

function Get-BylawEvaluatorParameterValue {
    # Each parameter's value: the one given, as an assignment gives it, or else its default. A
    # parameter with neither has no value, and an expression that reads it is Unknown. Throws
    # ArgumentException for a value given for a parameter the policy doesn't have.
    param([Parameter(Mandatory)] [System.Collections.IDictionary] $Definitions, [AllowNull()] [System.Collections.IDictionary] $Values)

    $names = [System.Collections.Generic.HashSet[string]]::new([string[]] @($Definitions.PSBase.Keys), [System.StringComparer]::OrdinalIgnoreCase)
    $given = [System.Collections.Generic.Dictionary[string, object]]::new([System.StringComparer]::OrdinalIgnoreCase)
    if ($Values) {
        foreach ($key in $Values.PSBase.Keys) {
            if (-not $names.Contains([string] $key)) {
                $known = if ($names.Count) { "Its parameters are: $((@($Definitions.PSBase.Keys) | Sort-Object) -join ', ')." } else { 'It has no parameters.' }
                throw [System.ArgumentException]::new("The policy has no parameter '$key'. $known")
            }
            $given[[string] $key] = $Values[$key]
        }
    }
    $result = [System.Collections.Generic.Dictionary[string, object]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($key in $Definitions.PSBase.Keys) {
        $definition = $Definitions[$key]
        if ($given.ContainsKey($key)) {
            $result[$key] = ConvertTo-BylawEvaluatorValue -InputObject $given[$key]
        }
        elseif ($definition -is [System.Collections.IDictionary] -and $definition.ContainsKey('defaultValue')) {
            $result[$key] = $definition['defaultValue']
        }
    }
    Write-Output -InputObject $result -NoEnumerate
}

function Get-BylawEvaluatorConditionKind {
    # The kinds of condition in an if, for applicability: type, name and kind, for field conditions
    # on those fields by name, and other for everything else.
    param([AllowNull()] [object] $Condition, [Parameter(Mandatory)] [AllowEmptyCollection()] [System.Collections.Generic.HashSet[string]] $Kinds)

    if ($Condition -isnot [System.Collections.IDictionary]) {
        $null = $Kinds.Add('other')
        return
    }
    foreach ($logical in 'allOf', 'anyOf') {
        if ($Condition.ContainsKey($logical)) {
            foreach ($item in @($Condition[$logical])) {
                Get-BylawEvaluatorConditionKind -Condition $item -Kinds $Kinds
            }
            return
        }
    }
    if ($Condition.ContainsKey('not')) {
        Get-BylawEvaluatorConditionKind -Condition $Condition['not'] -Kinds $Kinds
        return
    }
    $field = if ($Condition.ContainsKey('field') -and $Condition['field'] -is [string]) { $Condition['field'].ToLowerInvariant() }
    $null = $Kinds.Add($(if ($field -in 'type', 'name', 'kind') { $field } else { 'other' }))
}

function Get-BylawEvaluatorConsideredField {
    # Which of type, name and kind decide applicability, by the kinds of condition the if has, as
    # Microsoft's table gives them: none for only kind or only name conditions, only type for type
    # with kind or name and nothing else, and otherwise all three.
    [OutputType([string[]])]
    param([Parameter(Mandatory)] [AllowEmptyCollection()] [System.Collections.Generic.HashSet[string]] $Kinds)

    $set = (@($Kinds) | Sort-Object) -join ','
    switch ($set) {
        { $_ -in 'kind', 'name' } { return , [string[]] @() }
        { $_ -in 'kind,type', 'name,type' } { return , [string[]] @('type') }
    }
    , [string[]] @('type', 'name', 'kind')
}

function Invoke-BylawEvaluatorApplicability {
    # Whether the policy applies: the if, evaluating only the considered fields' conditions, and
    # taking every other condition as true, or false under an odd number of nots.
    [OutputType([string])]
    param(
        [AllowNull()] [object] $Condition,
        [Parameter(Mandatory)] [hashtable] $Context,
        [Parameter(Mandatory)] [AllowEmptyCollection()] [string[]] $Considered,
        [string] $Path = 'if',
        [bool] $Negated = $false
    )

    if ($Condition -is [System.Collections.IDictionary]) {
        foreach ($logical in 'allOf', 'anyOf') {
            if ($Condition.ContainsKey($logical) -and $Condition[$logical] -is [array]) {
                $items = $Condition[$logical]
                $states = for ($index = 0; $index -lt $items.Count; $index++) {
                    Invoke-BylawEvaluatorApplicability -Condition $items[$index] -Context $Context -Considered $Considered -Path "$Path.$logical[$index]" -Negated $Negated
                }
                return (Join-BylawEvaluatorState -States @($states) -All:($logical -eq 'allOf'))
            }
        }
        if ($Condition.ContainsKey('not')) {
            return (Get-BylawEvaluatorNot -State (Invoke-BylawEvaluatorApplicability -Condition $Condition['not'] -Context $Context -Considered $Considered -Path "$Path.not" -Negated (-not $Negated)))
        }
        if (-not $Condition.ContainsKey('count') -and $Condition.ContainsKey('field') -and $Condition['field'] -is [string] -and $Condition['field'].ToLowerInvariant() -in $Considered) {
            return (Invoke-BylawEvaluatorCondition -Condition $Condition -Context $Context -Path $Path)
        }
    }
    if ($Negated) { 'False' } else { 'True' }
}

function Get-BylawEvaluatorUnknownReason {
    # Why a result is Unknown: the first condition in the trace that was, and why.
    param([Parameter(Mandatory)] [AllowEmptyCollection()] [hashtable[]] $Trace)
    $entry = @($Trace | Where-Object { $_.State -eq 'Unknown' } | Select-Object -First 1)
    if ($entry.Count) {
        "$($entry[0].Path), $($entry[0].Condition): $($entry[0].Reason)"
    }
}

function Invoke-BylawEvaluatorPolicy {
    # Evaluates a policy (ConvertTo-BylawEvaluatorPolicy) against a resource:
    # @{ Effect; Applies = $true|$false|$null; Result; Reason; Trace }. Result is Compliant,
    # NonCompliant, NotApplicable or Inconclusive.
    param(
        [Parameter(Mandatory)] [hashtable] $Definition,
        [AllowNull()] [object] $Resource,
        [AllowNull()] [System.Collections.IDictionary] $Parameters,
        [AllowNull()] [System.Collections.IDictionary] $AliasPaths,
        [AllowNull()] [object] $ResourceGroup,
        [AllowNull()] [object] $Subscription,
        [AllowNull()] [object] $RequestContext,
        # The related resources, for AuditIfNotExists and DeployIfNotExists; $null when not given.
        [AllowNull()] [AllowEmptyCollection()] [object[]] $Related
    )

    $context = New-BylawEvaluatorContext -Resource $Resource -Parameters $Parameters -AliasPaths $AliasPaths -ResourceGroup $ResourceGroup -Subscription $Subscription -RequestContext $RequestContext
    $finish = {
        param($Effect, $Applies, $Result, $Reason, $Trace)
        @{ Effect = $Effect; Applies = $Applies; Result = $Result; Reason = $Reason; Trace = [hashtable[]] @($Trace); Remediated = $null; Operations = [hashtable[]] @() }
    }

    if ($Definition.Mode -notin 'All', 'Indexed') {
        return (& $finish $null $null 'Inconclusive' "The policy's mode is $($Definition.Mode), a resource provider mode, which the evaluator doesn't cover." @())
    }

    # The effect, which may be a parameter.
    $rule = $Definition.Rule
    $then = if ($rule.ContainsKey('then')) { $rule['then'] } else { $null }
    if ($then -isnot [System.Collections.IDictionary] -or -not $then.ContainsKey('effect')) {
        return (& $finish $null $null 'Inconclusive' 'The policy rule has no then.effect.' @())
    }
    try {
        $effectValue = Resolve-BylawEvaluatorOperand -Value $then['effect'] -Context $context
    }
    catch [System.NotSupportedException] {
        return (& $finish $null $null 'Inconclusive' "The effect couldn't be read: $($_.Exception.Message)" @())
    }
    $effect = $script:BylawEvaluatorEffects | Where-Object { $_ -eq [string] $effectValue } | Select-Object -First 1
    if (-not $effect) {
        return (& $finish ([string] $effectValue) $null 'Inconclusive' "The effect $(Format-BylawEvaluatorValue $effectValue) isn't one Azure has." @())
    }
    if ($effect -eq 'Disabled') {
        return (& $finish $effect $false 'NotApplicable' 'The effect is Disabled, so Azure doesn''t evaluate the policy.' @())
    }

    $condition = if ($rule.ContainsKey('if')) { $rule['if'] } else { $null }
    if ($effect -in 'AuditIfNotExists', 'DeployIfNotExists') {
        # The whole if decides whether it applies; the existence condition decides compliance.
        $state = Invoke-BylawEvaluatorCondition -Condition $condition -Context $context
        $trace = $context.Trace.ToArray()
        switch ($state) {
            'False' { return (& $finish $effect $false 'NotApplicable' 'The if condition is false, so the policy doesn''t apply.' $trace) }
            'True' {
                if ($null -eq $Related) {
                    return (& $finish $effect $true 'Inconclusive' 'The policy applies, and whether the resource complies depends on its related resources: give them with -Related, or -Related @() when there are none.' $trace)
                }
                $existence = Invoke-BylawEvaluatorExistence -Then $then -Context $context -Related $Related
                $trace = $context.Trace.ToArray()
                switch ($existence.State) {
                    'True' { return (& $finish $effect $true 'Compliant' $existence.Reason $trace) }
                    'False' {
                        $what = if ($effect -eq 'AuditIfNotExists') { 'Azure reports the resource as non-compliant.' } else { 'Azure would deploy the policy''s template.' }
                        return (& $finish $effect $true 'NonCompliant' "$($existence.Reason) $what" $trace)
                    }
                    default { return (& $finish $effect $true 'Inconclusive' $existence.Reason $trace) }
                }
            }
            default { return (& $finish $effect $null 'Inconclusive' (Get-BylawEvaluatorUnknownReason -Trace $trace) $trace) }
        }
    }

    $kinds = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    Get-BylawEvaluatorConditionKind -Condition $condition -Kinds $kinds
    $considered = Get-BylawEvaluatorConsideredField -Kinds $kinds
    $applies = Invoke-BylawEvaluatorApplicability -Condition $condition -Context $context -Considered $considered
    $applicabilityTrace = $context.Trace.ToArray()
    if ($applies -eq 'False') {
        return (& $finish $effect $false 'NotApplicable' 'The policy''s type, name or kind conditions don''t match the resource, so it doesn''t apply.' $applicabilityTrace)
    }
    $context.Trace.Clear()
    $state = Invoke-BylawEvaluatorCondition -Condition $condition -Context $context
    $trace = $context.Trace.ToArray()
    if ($state -eq 'Unknown') {
        return (& $finish $effect $(if ($applies -eq 'True') { $true }) 'Inconclusive' (Get-BylawEvaluatorUnknownReason -Trace $trace) $trace)
    }
    if ($state -eq 'False' -and $applies -eq 'Unknown') {
        return (& $finish $effect $null 'Inconclusive' "Whether the policy applies couldn't be decided: $(Get-BylawEvaluatorUnknownReason -Trace $applicabilityTrace)" $trace)
    }
    # The if is true only where the policy applies, since applicability takes the other conditions
    # as passing.
    switch ($effect) {
        'Manual' { return (& $finish $effect $true 'Inconclusive' 'The effect is Manual: compliance is set by attestation, not by the resource.' $trace) }
    }
    if ($state -eq 'True') {
        $what = switch ($effect) {
            'Deny' { 'Azure denies a request that would make it so.' }
            'DenyAction' { 'Azure denies a request to delete it, and reports it as protected.' }
            'Audit' { 'Azure reports it as non-compliant.' }
            default { "Azure would remediate it with $effect." }
        }
        $result = & $finish $effect $true 'NonCompliant' "The if condition is true: $what" $trace
        # What the remediation leaves, from the resource as it was (ADR-0069).
        if ($effect -in 'Modify', 'Append') {
            $remediation = Invoke-BylawEvaluatorRemediation -Effect $effect -Then $then -Context $context
            $result.Remediated = $remediation.Remediated
            $result.Operations = $remediation.Operations
        }
        return $result
    }
    & $finish $effect $true 'Compliant' 'The policy applies, and its if condition is false.' $trace
}

function ConvertTo-BylawEvaluatorResource {
    # A resource to evaluate, in the shape Azure Resource Manager returns: from a hashtable, a
    # PSCustomObject, JSON text, or Get-AzResource's PSResource, whose Type, Id, Properties and the
    # rest are ARM's under the same names. ResourceType and ResourceId, as older Az versions and
    # Get-AzResourceGroup name them, stand in for type and id. Throws ArgumentException for anything
    # else, such as Get-AzStorageAccount's objects, which have names of their own, and their own
    # Context, which holds the account's credentials, so their properties are never read. Writes a
    # warning for a PSResource without its properties.
    param([AllowNull()] [object] $InputObject, [string] $Parameter = '-Resource')

    $item = $InputObject
    if ($item -is [string]) {
        try {
            $item = ConvertFrom-BylawEvaluatorJson -Text $item
        }
        catch {
            throw [System.ArgumentException]::new("$Parameter isn't valid JSON: $($_.Exception.Message)")
        }
    }
    $base = if ($item -is [psobject]) { $item.psobject.BaseObject } else { $item }
    $typed = $null -ne $base -and $base -isnot [System.Collections.IDictionary] -and $base -isnot [System.Management.Automation.PSCustomObject] -and
    $base -isnot [array] -and -not $base.GetType().IsPrimitive -and $base -isnot [string]
    if ($typed) {
        $names = @(foreach ($property in $base.GetType().GetProperties()) { $property.Name })
        if ('Type' -notin $names -and 'ResourceType' -notin $names) {
            $hint = if ('Id' -in $names) { " Get it as Azure Resource Manager returns it with Get-AzResource -ResourceId <its Id> -ExpandProperties, or copy its JSON from the portal's JSON view." } else { ' Give it as Get-AzResource -ExpandProperties returns it, or as the portal''s JSON view shows it.' }
            throw [System.ArgumentException]::new("$Parameter is a $($base.GetType().Name), which isn't in the shape Azure Resource Manager returns: it has no type, and its properties have names of their own.$hint")
        }
    }
    $resource = ConvertTo-BylawEvaluatorValue -InputObject $item
    if ($resource -isnot [System.Collections.IDictionary]) {
        throw [System.ArgumentException]::new("$Parameter must be a resource: a hashtable or object with type, name and properties, or its JSON.")
    }
    foreach ($pair in @(@('type', 'ResourceType'), @('id', 'ResourceId'))) {
        if ((-not $resource.ContainsKey($pair[0]) -or -not $resource[$pair[0]]) -and $resource.ContainsKey($pair[1]) -and $resource[$pair[1]]) {
            $resource[$pair[0]] = $resource[$pair[1]]
        }
    }
    if (-not $resource.ContainsKey('type') -or $resource['type'] -isnot [string] -or -not $resource['type']) {
        throw [System.ArgumentException]::new("$Parameter has no type, such as 'Microsoft.Storage/storageAccounts', which every resource Azure Resource Manager returns has.")
    }
    if ($typed -and (-not $resource.ContainsKey('properties') -or $null -eq $resource['properties'])) {
        Write-Warning "$Parameter, the $($resource['type']) '$($resource['name'])', has no properties, so every field in them reads as missing. Get-AzResource returns them with -ExpandProperties."
    }
    Write-Output -InputObject $resource -NoEnumerate
}