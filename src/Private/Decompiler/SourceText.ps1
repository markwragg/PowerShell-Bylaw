# The decompiler (ADR-0039): values written as PowerShell source: strings, literals, hashtables,
# arguments, and long lines split.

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
    $width = ($Entries.PSBase.Keys | ForEach-Object { ([string] $_).Length } | Measure-Object -Maximum).Maximum
    "$Name @{"
    foreach ($key in $Entries.PSBase.Keys) {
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
    # string, such as a multi-line description.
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
        $pairs = foreach ($key in $Value.PSBase.Keys) {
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
        $lines = foreach ($key in $Value.PSBase.Keys) {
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
    # A single-quoted PowerShell string. PowerShell reads the curly quotes U+2018 to U+201B as single
    # quotes too, so each is doubled like ': a display name with a curly apostrophe, as in
    # "shouldn't" typed in Word, otherwise ended the string.
    param([Parameter(Mandatory)] [AllowEmptyString()] [string] $Text)

    "'" + (ConvertTo-BylawQuotedContent -Text $Text) + "'"
}

function ConvertTo-BylawQuotedContent {
    # Text to put between single quotes in PowerShell source: every kind of single quote doubled,
    # the curly ones included, as ConvertTo-BylawSourceString does.
    [OutputType([string])]
    param([Parameter(Mandatory)] [AllowEmptyString()] [string] $Text)

    [System.Management.Automation.Language.CodeGeneration]::EscapeSingleQuotedStringContent($Text)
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
