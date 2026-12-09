# The decompiler (ADR-0039): the effect and its details, as Effect or the effect's own keyword,
# such as Modify, DeployIfNotExists with its Deployment, or Kubernetes.

# Effects language version 1.0 writes with Effect. The others have keywords of their own.
$script:BylawDecompileEffects = @('Audit', 'Deny', 'Disabled')

# Role GUID -> built-in role name, from the bundled role map; read on first use.
$script:BylawDecompileRoleNames = $null

function Get-BylawEffectSource {
    # The effect statement: Effect for Audit, Deny and Disabled, or the keyword whose details the
    # rule has (ADR-0017, ADR-0024, ADR-0029 to ADR-0031), with -Effect (Param X) when an effect parameter
    # isn't the one EPAC output generates. Returns Keyword (the effect keyword written), Lines,
    # Templates (DeployIfNotExists templates, by path relative to the file) and Problem.
    param(
        [Parameter(Mandatory)] [System.Collections.IDictionary] $Then,
        [Parameter(Mandatory)] [AllowEmptyCollection()] [System.Collections.Generic.List[object]] $Parameters,
        [Parameter(Mandatory)] [pscustomobject] $Context,
        [Parameter(Mandatory)] [string] $Format,
        [Parameter(Mandatory)] [string] $Name
    )

    $result = [pscustomobject]@{ Keyword = $null; Lines = @(); Templates = [ordered]@{}; Problem = $null }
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
    elseif ($null -ne (Get-BylawDictionaryValue -Dictionary $details -Key 'networkGroupId')) { 'AddToNetworkGroup' }
    else { $null }
    if ($null -eq $keyword) {
        $result.Problem = 'Its effect''s details aren''t a shape ConvertTo-Bylaw recognises.'
        return $result
    }
    $result.Keyword = $keyword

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
        'AddToNetworkGroup' {
            # Exactly networkGroupId, written out: Azure takes nothing else there (ADR-0056).
            $id = Get-BylawDictionaryValue -Dictionary $details -Key 'networkGroupId'
            $others = @($details.PSBase.Keys | Where-Object { [string] $_ -ne 'networkGroupId' })
            if ($others.Count -gt 0 -or $id -isnot [string] -or $id -notmatch $script:BylawNetworkGroupIdPattern) {
                $result.Problem = 'Its addToNetworkGroup details aren''t one network group ID written out, which is all Azure accepts (ADR-0056).'
                return $result
            }
            $result.Lines = @("AddToNetworkGroup -NetworkGroupId '$id'$effectOption")
        }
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
            # -CascadeBehavior takes Deny or Allow written out, not a parameter or expression.
            if ($null -ne $cascade -and ([string] $cascade).ToLowerInvariant() -notin $script:BylawCascadeBehaviors) {
                $result.Problem = "Its DenyAction's cascadeBehaviors.resourceGroup is '$cascade', not Deny or Allow; DenyAction -CascadeBehavior takes one of those written out, not a parameter or expression."
                return $result
            }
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
            # The related type written out, which its existence condition's fields resolve
            # against: an expression, such as one that picks a type with if(), can't be.
            if ($type.StartsWith('[') -and -not $type.StartsWith('[[')) {
                $result.Problem = "Its $keyword related resource type is an expression, $type; $keyword takes the type written out, which its existence condition's fields resolve against (ADR-0030)."
                return $result
            }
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

    if ($Entry -isnot [System.Collections.IDictionary] -or @($Entry.PSBase.Keys).Count -ne 1 -or -not $Entry.Contains('reference')) {
        return $null
    }
    $reference = $Entry['reference']
    if ($reference -isnot [System.Collections.IDictionary] -or @($reference.PSBase.Keys | Where-Object { [string] $_ -cnotin 'keyVault', 'secretName', 'secretVersion' }).Count -gt 0) {
        return $null
    }
    $vault = $reference['keyVault']
    if ($vault -isnot [System.Collections.IDictionary] -or @($vault.PSBase.Keys).Count -ne 1 -or -not $vault.Contains('id')) {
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

    $result = [pscustomobject]@{ Keyword = $null; Lines = @(); Templates = [ordered]@{}; Problem = $null }
    $known = @('templateInfo', 'mutationInfo', 'values') + @($script:BylawKubernetesMatchOptions.Values)
    $unknown = @($Details.PSBase.Keys | Where-Object { [string] $_ -cnotin $known })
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
        if (@($Details.PSBase.Keys) -ccontains $key) {
            $entries[$option] = ConvertTo-BylawArgumentSource -Value $Details[$key] -Context $Context
        }
    }
    $values = Get-BylawDictionaryValue -Dictionary $Details -Key 'values'
    if ($null -ne $values) {
        if ($values -isnot [System.Collections.IDictionary]) {
            $result.Problem = 'Its Kubernetes values aren''t an object.'
            return $result
        }
        $pairs = foreach ($key in $values.PSBase.Keys) {
            "$(ConvertTo-BylawSourceKey -Text ([string] $key)) = $(ConvertTo-BylawArgumentSource -Value $values[$key] -Context $Context)"
        }
        $entries['Values'] = if (@($pairs).Count -gt 0) { "@{ $(@($pairs) -join '; ') }" } else { '@{ }' }
    }

    # One line when it fits, otherwise the hashtable form, one option per line.
    $line = 'Kubernetes ' + (@($entries.PSBase.Keys | ForEach-Object { "-$_ $($entries[$_])" }) -join ' ')
    $result.Lines = if ($line.Length -le 120) {
        @($line)
    }
    else {
        @(ConvertTo-BylawSourceHashtable -Name 'Kubernetes' -Entries $entries -Verbatim @($entries.PSBase.Keys))
    }
    $result
}

function Get-BylawDeploymentSource {
    # Deployment -TemplateFile ./templates/<name>.json, with -Parameters, -Scope and -Location
    # (ADR-0031). The template is written beside the converted file.
    param([Parameter(Mandatory)] [System.Collections.IDictionary] $Details, [Parameter(Mandatory)] [pscustomobject] $Context, [Parameter(Mandatory)] [string] $Name)

    $result = [pscustomobject]@{ Keyword = $null; Lines = @(); Templates = [ordered]@{}; Problem = $null }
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
    # Deployment writes a mode, a template and its parameters, which is all Learn documents.
    $others = @($properties.PSBase.Keys | Where-Object { [string] $_ -notin 'mode', 'template', 'parameters' })
    if ($others.Count -gt 0) {
        $result.Problem = "Its deployment's properties have $(@($others | ForEach-Object { "'$_'" }) -join ', '), which Deployment doesn't write: it takes a mode, a template and its parameters."
        return $result
    }
    $path = "templates/$Name.json"
    $result.Templates[$path] = ConvertTo-BylawJson -InputObject $template
    $line = "Deployment -TemplateFile $(ConvertTo-BylawSourceString -Text "./$path")"
    $parameters = Get-BylawDictionaryValue -Dictionary $properties -Key 'parameters'
    $pairs = [System.Collections.Generic.List[string]]::new()
    if ($parameters -is [System.Collections.IDictionary] -and @($parameters.PSBase.Keys).Count -gt 0) {
        # One per line, aligned, in the template's order.
        $keys = @($parameters.PSBase.Keys | ForEach-Object { ConvertTo-BylawSourceKey -Text ([string] $_) })
        $width = ($keys | Measure-Object -Property Length -Maximum).Maximum
        $index = 0
        foreach ($key in $parameters.PSBase.Keys) {
            $entry = $parameters[$key]
            $secret = Get-BylawKeyVaultSecretSource -Entry $entry -Context $Context
            if ($secret) {
                $pairs.Add("        $($keys[$index].PadRight($width)) = $secret")
                $index++
                continue
            }
            if ($entry -isnot [System.Collections.IDictionary] -or @($entry.PSBase.Keys).Count -ne 1 -or -not $entry.Contains('value')) {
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
    $width = ($entries.PSBase.Keys | ForEach-Object { $_.Length } | Measure-Object -Maximum).Maximum
    $lines = [System.Collections.Generic.List[string]]::new()
    $lines.Add('Deployment @{')
    foreach ($key in $entries.PSBase.Keys) {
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
        $short = if ($known) { Get-BylawShortAliasSource -Alias $known -Context $Context } else { '' }
        $text = if ($short) { $short } else { $Name }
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
