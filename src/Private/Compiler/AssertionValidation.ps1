# Validation of each Must statement after alias resolution: its value, a count's comparison, and a
# parameter used with an operator or as a tag name (ADR-0015, ADR-0020, ADR-0025, ADR-0032).

function Test-BylawAssertionValue {
    # Per-operator value rules (ADR-0015) and parameter references.
    param(
        [Parameter(Mandatory)] [BylawAssertion] $Assertion,
        [Parameter(Mandatory)] [BylawPolicy] $Policy,
        [Parameter(Mandatory)] [scriptblock] $Add
    )

    $value = $Assertion.Value
    $location = $Assertion.Location
    $operatorName = '-' + $Assertion.DslOperator

    if ($Assertion.Subject -is [BylawCount]) {
        Test-BylawCountAssertion -Assertion $Assertion -Policy $Policy -Add $Add
        return
    }
    if ($Assertion.DslOperator -eq 'BeInRange') {
        Test-BylawIpRangeAssertion -Assertion $Assertion -Policy $Policy -Add $Add
        return
    }
    if ($Assertion.Subject -is [BylawParamLength]) {
        Test-BylawParamLength -Length $Assertion.Subject -DslOperator $Assertion.DslOperator -AsSubject -Policy $Policy -Add $Add
    }
    if ($value -is [BylawParamLength]) {
        Test-BylawParamLength -Length $value -DslOperator $Assertion.DslOperator -Policy $Policy -Add $Add
        return
    }
    if ($value -is [BylawParamRef]) {
        $parameter = $Policy.FindParameter($value.Name)
        if ($null -eq $parameter) {
            & $Add 'BYL3020' "Parameter '$($value.Name)' is used but not declared. Add a Parameter $($value.Name) declaration." $value.Location
            return
        }
        Test-BylawParameterOperator -Parameter $parameter -DslOperator $Assertion.DslOperator -Location $value.Location -Add $Add
        return
    }
    if ($value -is [BylawResourceGroupTag] -and $Assertion.DslOperator -eq 'BeIn') {
        & $Add 'BYL3017' '-BeIn needs a list, but ResourceGroupTag is a single value. Use -Be.' $location
        return
    }
    if ($value -isnot [BylawLiteral]) {
        return
    }

    $literal = $value.Value
    $isArray = $literal -is [System.Array]
    $dslOperator = $Assertion.DslOperator

    if ($dslOperator -eq 'Be' -and $isArray) {
        & $Add 'BYL3010' '-Be compares with a single value; use -BeIn for a list of values.' $location
    }

    if ($dslOperator -in 'BeLike', 'Match', 'MatchCase', 'ContainText', 'ContainKey') {
        if ($literal -isnot [string]) {
            & $Add 'BYL3014' "$operatorName needs a string value." $location
            return
        }
        if ($dslOperator -eq 'BeLike' -and ($literal.Length - $literal.Replace('*', '').Length) -gt 1) {
            & $Add 'BYL3011' "-BeLike pattern '$literal' has more than one '*'; Azure allows at most one wildcard." $location
        }
        if ($dslOperator -eq 'ContainText' -and $literal.Contains('*')) {
            & $Add 'BYL3012' "-ContainText value '$literal' contains '*', which contains looks for literally, not as a wildcard. Use -BeLike for a wildcard match." $location ([BylawSeverity]::Warning)
        }
        if ($dslOperator -in 'Match', 'MatchCase' -and $literal -match '\^|\$|\\d|\[|\(|\+') {
            & $Add 'BYL3013' "$operatorName pattern '$literal' looks like a regular expression. Azure match patterns are not regex: '#' is a digit, '?' a letter, '.' any character; everything else is literal." $location ([BylawSeverity]::Warning)
        }
    }

    if ($dslOperator -in 'BeGreaterThan', 'BeGreaterOrEqual', 'BeLessThan', 'BeLessOrEqual') {
        if ($isArray -or $literal -is [bool] -or $literal -is [System.Collections.IDictionary]) {
            & $Add 'BYL3016' "$operatorName needs a number, string or date string to compare with." $location
        }
    }
}

function Test-BylawCountAssertion {
    # A count is compared with whole numbers (BYL3100), and a value count's list parameter must be
    # declared and an Array (BYL3020, BYL3101) (ADR-0032).
    param(
        [Parameter(Mandatory)] [BylawAssertion] $Assertion,
        [Parameter(Mandatory)] [BylawPolicy] $Policy,
        [Parameter(Mandatory)] [scriptblock] $Add
    )

    $count = [BylawCount] $Assertion.Subject
    $source = $count.ValueSource
    if ($source -is [BylawParamRef]) {
        $parameter = $Policy.FindParameter($source.Name)
        if ($null -eq $parameter) {
            & $Add 'BYL3020' "Parameter '$($source.Name)' is counted but not declared. Add: Parameter $($source.Name) -Type Array." $source.Location
        }
        elseif ($parameter.Type -ne 'Array') {
            & $Add 'BYL3101' "Count -Value (Param $($parameter.Name)) needs an Array parameter to count the members of (it is $($parameter.Type))." $source.Location
        }
    }

    $value = $Assertion.Value
    $operatorName = '-' + $Assertion.DslOperator
    if ($value -is [BylawParamLength]) {
        # A length is a whole number, like the count (ADR-0020).
        Test-BylawParamLength -Length $value -DslOperator $Assertion.DslOperator -Policy $Policy -Add $Add
        return
    }
    if ($value -is [BylawParamRef]) {
        $parameter = $Policy.FindParameter($value.Name)
        if ($null -eq $parameter) {
            & $Add 'BYL3020' "Parameter '$($value.Name)' is used but not declared. Add a Parameter $($value.Name) declaration." $value.Location
            return
        }
        $expected = if ($Assertion.DslOperator -eq 'BeIn') { 'Array' } else { 'Integer' }
        if ($parameter.Type -ne $expected) {
            & $Add 'BYL3100' "$count is a whole number, so $operatorName needs an $expected parameter (Parameter '$($parameter.Name)' is $($parameter.Type))." $value.Location
        }
        return
    }
    if ($value -isnot [BylawLiteral]) {
        # Arm, ResourceGroupTag or Current: only known when the policy is evaluated.
        return
    }
    $items = if ($Assertion.DslOperator -eq 'BeIn') { @($value.Value) } else { , $value.Value }
    foreach ($item in $items) {
        $isWholeNumber = ($item -is [int] -or $item -is [long]) -and $item -ge 0
        if (-not $isWholeNumber) {
            $what = if ($Assertion.DslOperator -eq 'BeIn') { 'a list of whole numbers' } else { 'a whole number' }
            & $Add 'BYL3100' "$count is a whole number, so $operatorName needs $what, e.g. $count | Must -BeGreaterThan 0." $Assertion.Location
            return
        }
    }
}

function Test-BylawParamLength {
    # Param Name -Length (ADR-0020): the parameter must be declared (BYL3020) and something Azure's
    # length() takes, an Array, String or Object (BYL3130). The length is a whole number, so as a
    # value it is compared with -Be or a comparison, and as a subject also with -BeIn (BYL3130).
    param(
        [Parameter(Mandatory)] [BylawParamLength] $Length,
        [Parameter(Mandatory)] [string] $DslOperator,
        [switch] $AsSubject,
        [Parameter(Mandatory)] [BylawPolicy] $Policy,
        [Parameter(Mandatory)] [scriptblock] $Add
    )

    $reference = $Length.Parameter
    $parameter = $Policy.FindParameter($reference.Name)
    if ($null -eq $parameter) {
        & $Add 'BYL3020' "Parameter '$($reference.Name)' is used but not declared. Add a Parameter $($reference.Name) -Type Array declaration." $Length.Location
        return
    }
    if ($parameter.Type -notin 'Array', 'String', 'Object') {
        & $Add 'BYL3130' "$Length needs an Array, String or Object parameter, which length() takes (Parameter '$($parameter.Name)' is $($parameter.Type))." $Length.Location
        return
    }
    $allowed = @('Be', 'BeGreaterThan', 'BeGreaterOrEqual', 'BeLessThan', 'BeLessOrEqual')
    if ($AsSubject) {
        $allowed += 'BeIn'
    }
    if ($DslOperator -notin $allowed) {
        & $Add 'BYL3130' "$Length is a whole number, so it is tested with -Be or a comparison, not -$DslOperator." $Length.Location
    }
}

function Test-BylawParameterOperator {
    # A parameter's type against the operator that uses it (ADR-0021).
    param(
        [Parameter(Mandatory)] [BylawParameter] $Parameter,
        [Parameter(Mandatory)] [string] $DslOperator,
        [BylawSourceLocation] $Location,
        [Parameter(Mandatory)] [scriptblock] $Add
    )

    $name = $Parameter.Name
    $type = $Parameter.Type
    $operatorName = '-' + $DslOperator
    $singleValue = @('Be', 'BeLike', 'Match', 'MatchCase', 'ContainText', 'ContainKey', 'BeGreaterThan', 'BeGreaterOrEqual', 'BeLessThan', 'BeLessOrEqual')
    $comparison = @('BeGreaterThan', 'BeGreaterOrEqual', 'BeLessThan', 'BeLessOrEqual')
    $text = @('BeLike', 'Match', 'MatchCase', 'ContainText')

    if ($DslOperator -eq 'BeIn') {
        if ($type -ne 'Array') {
            & $Add 'BYL3024' "-BeIn needs a list, but parameter '$name' is of type $type. Declare it with -Type Array, or use -Be." $Location
        }
        return
    }
    if ($type -eq 'Array' -and $DslOperator -in $singleValue) {
        $hint = if ($DslOperator -eq 'Be') { ' Use -BeIn to match any value in the list.' } else { '' }
        & $Add 'BYL3023' "$operatorName compares with a single value, but parameter '$name' is an Array.$hint" $Location
        return
    }
    if ($type -in 'Boolean', 'Object' -and $DslOperator -in $text) {
        & $Add 'BYL3025' "$operatorName needs a string, but parameter '$name' is of type $type." $Location
        return
    }
    if ($DslOperator -in $comparison -and $type -notin 'Integer', 'Float', 'String', 'DateTime') {
        & $Add 'BYL3026' "$operatorName needs a number, string or date, but parameter '$name' is of type $type." $Location
    }
}

function Test-BylawTagParameter {
    # Parameters used by Tag, by ResourceGroupTag, and as the subject of a value condition must be
    # declared. One that holds a tag name must be a String (ADR-0020, ADR-0025).
    param(
        [Parameter(Mandatory)] [BylawAssertion] $Assertion,
        [Parameter(Mandatory)] [BylawPolicy] $Policy,
        [Parameter(Mandatory)] [scriptblock] $Add
    )

    $tagNames = [System.Collections.Generic.List[object]]::new()
    if ($null -ne $Assertion.Field -and $Assertion.Field.Kind -eq [BylawFieldKind]::Tag) {
        $tagNames.Add($Assertion.Field.TagName)
    }
    foreach ($value in $Assertion.Subject, $Assertion.Value) {
        if ($value -is [BylawResourceGroupTag]) {
            $tagNames.Add($value.TagName)
        }
    }
    foreach ($tagName in $tagNames) {
        if ($tagName -isnot [BylawParamRef]) {
            continue
        }
        $parameter = $Policy.FindParameter($tagName.Name)
        if ($null -eq $parameter) {
            & $Add 'BYL3020' "Parameter '$($tagName.Name)' is used as a tag name but not declared. Add: Parameter $($tagName.Name) -Type String." $tagName.Location
        }
        elseif ($parameter.Type -ne 'String') {
            & $Add 'BYL3034' "Parameter '$($parameter.Name)' holds a tag name, so it must be of type String (it is $($parameter.Type))." $tagName.Location
        }
    }

    $subject = $Assertion.Subject
    if ($subject -is [BylawParamRef] -and $null -eq $Policy.FindParameter($subject.Name)) {
        & $Add 'BYL3020' "Parameter '$($subject.Name)' is used but not declared. Add a Parameter $($subject.Name) declaration." $subject.Location
    }
}

function Test-BylawAliasDataType {
    # An operator that doesn't fit the field's data type, where the alias snapshot gives one (#78):
    # ordering a Boolean, Array or Object (BYL3175), and comparing a whole Array or Object as one
    # value (BYL3176). Warnings, since Azure accepts the definition. Text is left out of BYL3175:
    # Azure orders it ordinally, and the TLS version policies in ALZ rely on that.
    param(
        [Parameter(Mandatory)] [BylawAssertion] $Assertion,
        [AllowNull()] [BylawAliasSnapshot] $Snapshot,
        [Parameter(Mandatory)] [scriptblock] $Add
    )

    $field = $Assertion.Field
    if ($null -eq $Snapshot -or $null -eq $field -or $field.Kind -eq [BylawFieldKind]::Tag -or -not $field.Resolved -or -not $field.Resolved.Contains('/')) {
        return
    }
    $alias = $field.Resolved
    $type = $Snapshot.GetAliasType($alias)
    if (-not $type) {
        return
    }
    $operatorName = "-$(if ($Assertion.Negated) { 'Not -' })$($Assertion.DslOperator)"
    $snapshotNote = "the alias snapshot says '$alias' is $(if ($type -match '^[AEIOU]') { 'an' } else { 'a' }) $type"

    if ($Assertion.Operator -in 'less', 'lessOrEquals', 'greater', 'greaterOrEquals' -and $type -in 'Boolean', 'Array', 'Object') {
        & $Add 'BYL3175' "$operatorName orders numbers, text and dates, but $snapshotNote, so the comparison is probably a mistake." $Assertion.Location ([BylawSeverity]::Warning)
        return
    }
    if ($Assertion.Operator -in 'equals', 'in', 'like', 'match', 'matchInsensitively' -and $type -in 'Array', 'Object') {
        $hint = if ($type -eq 'Array') {
            "To test its elements, use Each $alias[*] { ... }, or Count $alias[*] -Where { ... }."
        }
        else {
            "To test one of its properties, name it, such as '$alias.<property>'."
        }
        & $Add 'BYL3176' "$operatorName compares one value, but $snapshotNote, which it would compare whole. $hint" $Assertion.Location ([BylawSeverity]::Warning)
    }
}