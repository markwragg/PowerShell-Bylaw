# The decompiler (ADR-0039): the body of an initiative, its members and groups (ADR-0033).

function Get-BylawInitiativeBodySource {
    # An initiative's DefinitionGroup and PolicyDefinition statements (ADR-0033, ADR-0035). EPAC
    # members from the build are policyDefinitionName, written by name; any ID is written with -Id
    # as it is, or as the GUID alone for a built-in policy. Returns Lines, Problem, and ReferenceIds:
    # the reference IDs given to members without one, by their index in policyDefinitions. A plain
    # JSON ID scoped by a {token} is written by name too; DefinitionScope is the token, and
    # ScopedMembers how many members have it.
    param([Parameter(Mandatory)] [System.Collections.IDictionary] $Properties, [Parameter(Mandatory)] [pscustomobject] $Context, [Parameter(Mandatory)] [string] $Format)

    $result = [pscustomobject]@{ Lines = [System.Collections.Generic.List[string]]::new(); Problem = $null; ReferenceIds = [ordered]@{}; DefinitionScope = $null; ScopedMembers = 0 }
    $groups = Get-BylawDictionaryValue -Dictionary $Properties -Key 'policyDefinitionGroups'
    if ($null -ne $groups) {
        $result.Lines.Add('')
    }
    foreach ($group in @($groups | Where-Object { $null -ne $_ })) {
        $groupName = [string] (Get-BylawDictionaryValue -Dictionary $group -Key 'name')
        $header = "DefinitionGroup $(ConvertTo-BylawSourceString -Text $groupName)"
        $line = $header
        $entries = [ordered]@{}
        foreach ($key in @($group.PSBase.Keys)) {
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
        foreach ($sourceLine in ConvertTo-BylawSourceHashtable -Name $header -Entries $entries -Verbatim @($entries.PSBase.Keys)) {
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
        $unknown = @($member.PSBase.Keys | Where-Object { [string] $_ -notin 'policyDefinitionReferenceId', 'policyDefinitionName', 'policyDefinitionId', 'definitionVersion', 'parameters', 'groupNames', 'effectiveDefinitionVersion', 'latestDefinitionVersion' })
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
        # A plain JSON ID whose scope is a token a deployment replaces, such as AzPolicyFactory's
        # {policyLocationResourceId}: a policy deployed with the initiative, so a member from the
        # build, which Build-Bylaw gives that ID with the token as its definition scope (ADR-0035).
        # One token per initiative: members with another keep their ID.
        if ($id -and $Format -ne 'Epac' -and $id -cmatch "^($($script:BylawDefinitionScopeTokenPattern))/providers/Microsoft\.Authorization/policyDefinitions/([^/]+)$") {
            $token, $memberName = $Matches[1], $Matches[2]
            if (-not $result.DefinitionScope -or $result.DefinitionScope -ceq $token) {
                $result.DefinitionScope = $token
                $result.ScopedMembers++
                $policyName = $memberName
                $id = ''
            }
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
            foreach ($key in $memberParameters.PSBase.Keys) {
                $entry = $memberParameters[$key]
                if ($entry -isnot [System.Collections.IDictionary] -or @($entry.PSBase.Keys).Count -ne 1 -or -not $entry.Contains('value')) {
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
        foreach ($key in $options.PSBase.Keys) {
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
        foreach ($key in $options.PSBase.Keys) {
            $entries[$key] = ConvertTo-BylawMemberOptionSource -Value $options[$key] -Expression
        }
        if ($values.Count -gt 0) {
            $entries['Parameters'] = $null
        }
        $width = ($entries.PSBase.Keys | ForEach-Object { $_.Length } | Measure-Object -Maximum).Maximum
        $result.Lines.Add("$header @{")
        foreach ($key in $entries.PSBase.Keys) {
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
