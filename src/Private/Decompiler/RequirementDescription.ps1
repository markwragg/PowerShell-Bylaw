# The decompiler (ADR-0039): a description for each Require block, made from its statements since
# the JSON has none, such as 'supportsHttpsTrafficOnly is true and minimumTlsVersion is TLS1_2'.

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
            # A name from Condition's JSON is inside a single-quoted string, with each quote doubled:
            # undoubled here, since the description is quoted again when it is written.
            $found = if ($pattern -like '"field"*') { $match.Groups['name'].Value.Replace("''", "'") } else { $match.Groups['name'].Value }
            $name = if ($match.Groups['tag'].Success) { "tag $($match.Groups['tag'].Value)" } else { Get-BylawShortFieldName -Name $found }
            if ($name -and -not $name.StartsWith('-') -and -not ($fields | Where-Object { [string]::Equals($_, $name, [System.StringComparison]::OrdinalIgnoreCase) })) {
                $fields.Add($name)
            }
        }
    }
    # The caller's claims (ADR-0044): 'the caller's AppId', or its claim name for Caller -Claim.
    foreach ($match in [regex]::Matches($text, "(?m)^\s*Caller (?:-Claim '(?<claim>[^']+)'|(?<name>[A-Za-z]+))")) {
        $name = if ($match.Groups['claim'].Success) { "the caller's $($match.Groups['claim'].Value)" } else { "the caller's $($match.Groups['name'].Value)" }
        if (-not ($fields | Where-Object { [string]::Equals($_, $name, [System.StringComparison]::OrdinalIgnoreCase) })) {
            $fields.Add($name)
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
