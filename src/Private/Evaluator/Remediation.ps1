# Modify and Append applied to a copy of the resource (ADR-0069), so a test can check what
# remediation leaves, not only that Azure would act. Each operation is traced: Applied, Skipped,
# Denied (Append on a field with another value) or Unknown, with a reason. What Learn doesn't
# document is Unknown until a sandbox recording decides it, so the copy is never a guess: when any
# operation is Unknown or Denied, there is no copy.

# Why an undocumented case is Unknown, the same in every message.
$script:BylawRemediationPending = "Learn doesn't document what Azure does here, so the evaluator doesn't guess until a sandbox run records it (ADR-0069)."

function Invoke-BylawEvaluatorRemediation {
    # The operations of a Modify or Append policy that acts on the resource, applied in order to a
    # copy of it: @{ Remediated; Operations }. Remediated is the copy, or $null when an operation
    # is Unknown or Denied. Values and conditions are read from the resource as it was, before any
    # operation, as the context holds it.
    param(
        [Parameter(Mandatory)] [ValidateSet('Modify', 'Append')] [string] $Effect,
        [Parameter(Mandatory)] [System.Collections.IDictionary] $Then,
        [Parameter(Mandatory)] [hashtable] $Context
    )

    $copy = Copy-BylawEvaluatorValue -Value $Context.Resource
    $operations = [System.Collections.Generic.List[hashtable]]::new()
    # The paths changed so far, for a value or condition that reads one.
    $changed = [System.Collections.Generic.List[string]]::new()
    $details = $Then['details']
    $items = if ($Effect -eq 'Modify') {
        $list = if ($details -is [System.Collections.IDictionary]) { $details['operations'] } else { $null }
        for ($index = 0; $index -lt @($list).Count; $index++) {
            @{ Path = "then.details.operations[$index]"; Entry = @($list)[$index] }
        }
    }
    else {
        # Assigned, not from an if, which would unroll a list of one.
        $list = @()
        if ($details -is [array]) { $list = $details } elseif ($details -is [System.Collections.IDictionary]) { $list = @($details) }
        for ($index = 0; $index -lt $list.Count; $index++) {
            @{ Path = "then.details[$index]"; Entry = $list[$index] }
        }
    }
    $status = @{ Settled = $true }
    foreach ($item in @($items)) {
        $entry = $item.Entry
        $add = {
            param([string] $Operation, [AllowNull()] [string] $Value, [string] $State, [AllowNull()] [string] $Reason)
            $operations.Add(@{ Path = $item.Path; Operation = $Operation; Value = $Value; State = $State; Reason = $Reason })
            if ($State -in 'Unknown', 'Denied') {
                $status.Settled = $false
            }
        }
        if ($entry -isnot [System.Collections.IDictionary] -or $entry['field'] -isnot [string]) {
            & $add (Format-BylawEvaluatorValue $entry) $null 'Unknown' 'This isn''t an operation with a field.'
            continue
        }
        $field = [string] $entry['field']
        $kind = if ($Effect -eq 'Append') { 'append' } else { [string] $entry['operation'] }
        $kind = @('addOrReplace', 'add', 'remove', 'append' | Where-Object { $_ -ieq $kind }) | Select-Object -First 1
        $text = "$(if ($kind) { $kind } else { [string] $entry['operation'] }) $field"
        if (-not $kind) {
            & $add $text $null 'Unknown' "The operation $(Format-BylawEvaluatorValue $entry['operation']) isn't addOrReplace, add or remove."
            continue
        }
        # A field given by an expression, such as [concat('tags[', parameters('tagName'), ']')], as
        # the tag inheritance policies write it.
        if (Test-BylawEvaluatorExpression -Value $field) {
            try {
                $named = Resolve-BylawEvaluatorOperand -Value $field -Context $Context
            }
            catch [System.NotSupportedException] {
                & $add $text $null 'Unknown' "Its field couldn't be worked out: $($_.Exception.Message)"
                continue
            }
            if ($named -isnot [string] -or -not $named) {
                & $add $text $null 'Unknown' "Its field, $field, gives $(Format-BylawEvaluatorValue $named), not a field name."
                continue
            }
            $field = $named
            $text = "$kind $field"
        }

        # A value or condition that reads a field an earlier operation changed: Learn doesn't say
        # whether it sees the change.
        $reads = Get-BylawRemediationRead -Value $(if ($entry.ContainsKey('condition')) { @($entry['value'], $entry['condition']) } else { $entry['value'] }) -Context $Context
        $stale = @($reads | Where-Object { Test-BylawRemediationOverlap -Path $_ -Changed $changed }) | Select-Object -First 1
        if ($stale) {
            & $add $text $null 'Unknown' "It reads $stale, which an earlier operation changed, and whether it sees that change isn't recorded yet. $script:BylawRemediationPending"
            continue
        }

        if ($entry.ContainsKey('condition')) {
            # An expression that gives true or false, such as [equals(field('location'), 'x')].
            $state, $reason = 'Unknown', $null
            try {
                $decided = Resolve-BylawEvaluatorOperand -Value $entry['condition'] -Context $Context
                if ($decided -is [bool]) {
                    $state = if ($decided) { 'True' } else { 'False' }
                }
                elseif ($decided -is [string] -and $decided -in 'true', 'false') {
                    $state = if ($decided -eq 'true') { 'True' } else { 'False' }
                }
                else {
                    $reason = "it gives $(Format-BylawEvaluatorValue $decided), not true or false."
                }
            }
            catch [System.NotSupportedException] {
                $reason = $_.Exception.Message
            }
            if ($state -eq 'False') {
                & $add $text $null 'Skipped' 'Its condition is false.'
                continue
            }
            if ($state -eq 'Unknown') {
                & $add $text $null 'Unknown' "Its condition couldn't be decided: $reason"
                continue
            }
        }

        $value = $null
        if ($kind -ne 'remove') {
            try {
                $value = Resolve-BylawEvaluatorOperand -Value $entry['value'] -Context $Context
            }
            catch [System.NotSupportedException] {
                & $add $text $null 'Unknown' "Its value couldn't be read: $($_.Exception.Message)"
                continue
            }
        }
        $shown = if ($kind -eq 'remove') { $null } else { Format-BylawEvaluatorValue $value }
        $where = Resolve-BylawEvaluatorFieldPath -Field $field -Context $Context
        if (-not $where.ContainsKey('Tokens')) {
            $why = if ($where.Read.Kind -eq 'Unknown') { $where.Read.Reason } else { "It isn't a field of this resource's type, so the evaluator can't tell where to write it." }
            & $add $text $shown 'Unknown' $why
            continue
        }
        $written = Invoke-BylawRemediationWrite -Resource $copy -Tokens ([hashtable[]] $where.Tokens) -Kind $kind -Value $value
        & $add $text $shown $written.State $written.Reason
        if ($written.State -eq 'Applied') {
            $changed.Add((Format-BylawRemediationPath -Tokens ([hashtable[]] $where.Tokens)))
        }
    }
    @{ Remediated = $(if ($status.Settled) { $copy } else { $null }); Operations = [hashtable[]] $operations.ToArray() }
}

function Copy-BylawEvaluatorValue {
    # A deep copy of an evaluator value: dictionaries keep their case-insensitive keys.
    param([AllowNull()] [object] $Value)

    if ($Value -is [System.Collections.IDictionary]) {
        $copy = [System.Collections.Generic.Dictionary[string, object]]::new([System.StringComparer]::OrdinalIgnoreCase)
        foreach ($key in $Value.PSBase.Keys) {
            $copy[[string] $key] = Copy-BylawEvaluatorValue -Value $Value[$key]
        }
        return $copy
    }
    if ($Value -is [array]) {
        return , [object[]] @(foreach ($item in $Value) { , (Copy-BylawEvaluatorValue -Value $item) })
    }
    $Value
}

function Test-BylawEvaluatorSameValue {
    # Whether two values are the same, as Azure compares them: strings ignoring case, and objects
    # and arrays member by member.
    [OutputType([bool])]
    param([AllowNull()] [object] $Left, [AllowNull()] [object] $Right)

    if ($Left -is [System.Collections.IDictionary] -and $Right -is [System.Collections.IDictionary]) {
        if ($Left.Count -ne $Right.Count) {
            return $false
        }
        foreach ($key in $Left.PSBase.Keys) {
            $other = $null
            $found = if ($Right -is [System.Collections.Generic.Dictionary[string, object]]) { $Right.TryGetValue([string] $key, [ref] $other) } else { $Right.Contains($key) }
            if (-not $found) {
                return $false
            }
            if ($Right -isnot [System.Collections.Generic.Dictionary[string, object]]) {
                $other = $Right[$key]
            }
            if (-not (Test-BylawEvaluatorSameValue -Left $Left[$key] -Right $other)) {
                return $false
            }
        }
        return $true
    }
    if ($Left -is [array] -and $Right -is [array]) {
        if ($Left.Count -ne $Right.Count) {
            return $false
        }
        for ($index = 0; $index -lt $Left.Count; $index++) {
            if (-not (Test-BylawEvaluatorSameValue -Left $Left[$index] -Right $Right[$index])) {
                return $false
            }
        }
        return $true
    }
    if ($null -eq $Left -or $null -eq $Right) {
        return $null -eq $Left -and $null -eq $Right
    }
    (Test-BylawEvaluatorEqual -Left $Left -Right $Right) -eq 'True'
}

function Format-BylawRemediationPath {
    # A path's tokens as text, in lower case, for comparing paths: properties.ipRules[*].value.
    param([Parameter(Mandatory)] [AllowEmptyCollection()] [hashtable[]] $Tokens)

    $parts = foreach ($token in $Tokens) {
        switch ($token.Kind) {
            'Name' { ".$($token.Name.ToLowerInvariant())" }
            'Index' { "[$($token.Index)]" }
            'All' { '[*]' }
        }
    }
    (-join $parts).TrimStart('.')
}

function Test-BylawRemediationOverlap {
    # Whether a path read is one changed, or inside one, or holds one.
    [OutputType([bool])]
    param([Parameter(Mandatory)] [string] $Path, [Parameter(Mandatory)] [AllowEmptyCollection()] [System.Collections.Generic.List[string]] $Changed)

    foreach ($item in $Changed) {
        $short, $long = if ($item.Length -le $Path.Length) { $item, $Path } else { $Path, $item }
        if ($long -eq $short -or $long.StartsWith("$short.") -or $long.StartsWith("$short[")) {
            return $true
        }
    }
    $false
}

function Get-BylawRemediationRead {
    # The paths a value or condition reads: each field condition's field, and each field('...') in
    # an expression, as Format-BylawRemediationPath writes them.
    param([AllowNull()] [object] $Value, [Parameter(Mandatory)] [hashtable] $Context)

    $fields = [System.Collections.Generic.List[string]]::new()
    $walk = {
        param($Node)
        if ($Node -is [string]) {
            foreach ($match in [regex]::Matches($Node, "(?i)\bfield\(\s*'((?:[^']|'')*)'\s*\)")) {
                $fields.Add($match.Groups[1].Value.Replace("''", "'"))
            }
        }
        elseif ($Node -is [System.Collections.IDictionary]) {
            foreach ($key in @($Node.PSBase.Keys)) {
                if ([string] $key -ieq 'field' -and $Node[$key] -is [string]) {
                    $fields.Add([string] $Node[$key])
                }
                & $walk $Node[$key]
            }
        }
        elseif ($Node -is [System.Collections.IEnumerable]) {
            foreach ($item in $Node) {
                & $walk $item
            }
        }
    }
    & $walk $Value
    foreach ($field in $fields) {
        $where = Resolve-BylawEvaluatorFieldPath -Field $field -Context $Context
        if ($where.ContainsKey('Tokens')) {
            Format-BylawRemediationPath -Tokens ([hashtable[]] $where.Tokens)
        }
    }
}

function Invoke-BylawRemediationWrite {
    # One operation written to the copy, at a path's tokens: @{ State; Reason }. Kind is
    # addOrReplace, add, remove, or append for Append's values.
    param(
        [Parameter(Mandatory)] [System.Collections.IDictionary] $Resource,
        [Parameter(Mandatory)] [hashtable[]] $Tokens,
        [Parameter(Mandatory)] [string] $Kind,
        [AllowNull()] [object] $Value
    )

    $all = @(for ($index = 0; $index -lt $Tokens.Count; $index++) { if ($Tokens[$index].Kind -eq 'All') { $index } })
    if ($all.Count -gt 1) {
        return @{ State = 'Unknown'; Reason = "The field has more than one [*], and writing through nested arrays isn't covered. $script:BylawRemediationPending" }
    }
    if ($all.Count -eq 0) {
        return (Invoke-BylawRemediationWriteValue -Container $Resource -Tokens $Tokens -Kind $Kind -Value $Value)
    }

    # An array field: x[*], or x[*].property.
    $at = $all[0]
    $arrayTokens = [hashtable[]] @($Tokens | Select-Object -First $at)
    $memberTokens = [hashtable[]] @($Tokens | Select-Object -Skip ($at + 1))
    if ($arrayTokens.Count -eq 0) {
        return @{ State = 'Unknown'; Reason = 'The field''s [*] has no array before it.' }
    }
    $parent = Get-BylawRemediationParent -Container $Resource -Tokens $arrayTokens -Create:($Kind -eq 'append')
    if ($parent.ContainsKey('Reason')) {
        return @{ State = 'Unknown'; Reason = $parent.Reason }
    }
    $name = $arrayTokens[-1].Name
    $array = if ($null -ne $parent.Container) { Get-BylawRemediationMember -Container $parent.Container -Name $name } else { $null }
    if ($null -ne $array -and $array -isnot [array]) {
        return @{ State = 'Unknown'; Reason = "[*] writes to a list, and this is a $(Get-BylawEvaluatorKind $array)." }
    }

    if ($Kind -eq 'append') {
        if ($memberTokens.Count -gt 0) {
            return @{ State = 'Unknown'; Reason = "Append writes to a whole array member, x[*], and this field is a member's property. $script:BylawRemediationPending" }
        }
        if ($Value -is [array]) {
            return @{ State = 'Unknown'; Reason = "Whether Append adds a list value to x[*] as one member or as each of its members isn't recorded yet. $script:BylawRemediationPending" }
        }
        # Learn: Append to x[*] adds the member, and creates the array when it is missing.
        $members = if ($null -eq $array) { @() } else { @($array) }
        $parent.Container[$name] = [object[]] @($members + , (Copy-BylawEvaluatorValue -Value $Value))
        return @{ State = 'Applied'; Reason = $(if ($null -eq $array) { 'The array was missing, so it was created with the member.' } else { 'The member was added to the end of the array.' }) }
    }
    if ($Kind -eq 'remove') {
        return @{ State = 'Unknown'; Reason = "Remove on an array field isn't covered. $script:BylawRemediationPending" }
    }
    if ($null -eq $array -or $array.Count -eq 0) {
        $what = if ($null -eq $array) { 'missing' } else { 'empty' }
        return @{ State = 'Unknown'; Reason = "The array is $what, and what $Kind on [*] does then isn't recorded yet. $script:BylawRemediationPending" }
    }
    if ($memberTokens.Count -eq 0) {
        if ($Kind -eq 'add') {
            # Learn: add on x[*] appends the member.
            $parent.Container[$name] = [object[]] @(@($array) + , (Copy-BylawEvaluatorValue -Value $Value))
            return @{ State = 'Applied'; Reason = 'The member was added to the end of the array.' }
        }
        # Learn: addOrReplace on x[*] replaces every member with the value.
        $parent.Container[$name] = [object[]] @(foreach ($member in $array) { , (Copy-BylawEvaluatorValue -Value $Value) })
        return @{ State = 'Applied'; Reason = "Each of the array's $($array.Count) member(s) was replaced with the value." }
    }
    # x[*].property: written in every member, as Learn documents. Every member is checked before
    # any is written, so an Unknown leaves the copy as it was.
    foreach ($member in $array) {
        if ($member -isnot [System.Collections.IDictionary]) {
            return @{ State = 'Unknown'; Reason = "A member of the array is a $(Get-BylawEvaluatorKind $member), not an object, so it has no property to write." }
        }
    }
    $applied = 0
    foreach ($member in $array) {
        $written = Invoke-BylawRemediationWriteValue -Container $member -Tokens $memberTokens -Kind $Kind -Value $Value
        if ($written.State -eq 'Applied') {
            $applied++
        }
        elseif ($written.State -ne 'Skipped') {
            return $written
        }
    }
    if ($applied -eq 0) {
        return @{ State = 'Skipped'; Reason = 'Every member already has this value.' }
    }
    @{ State = 'Applied'; Reason = "Written in $applied of the array's $($array.Count) member(s)." }
}

function Get-BylawRemediationMember {
    # A dictionary's member by name, ignoring case; $null when it has none.
    param([Parameter(Mandatory)] [System.Collections.IDictionary] $Container, [Parameter(Mandatory)] [string] $Name)

    $value = $null
    if ($Container -is [System.Collections.Generic.Dictionary[string, object]]) {
        $null = $Container.TryGetValue($Name, [ref] $value)
        return , $value
    }
    , $Container[$Name]
}

function Get-BylawRemediationParent {
    # The object that holds a path's last name: @{ Container } or @{ Reason }. Objects missing on
    # the way are created with Create, or else Container is $null.
    param([Parameter(Mandatory)] [System.Collections.IDictionary] $Container, [Parameter(Mandatory)] [hashtable[]] $Tokens, [switch] $Create)

    $current = $Container
    for ($index = 0; $index -lt $Tokens.Count - 1; $index++) {
        $token = $Tokens[$index]
        if ($token.Kind -ne 'Name') {
            return @{ Reason = "The path goes through an array by index, and writing that isn't covered." }
        }
        $next = Get-BylawRemediationMember -Container $current -Name $token.Name
        if ($null -eq $next) {
            if (-not $Create) {
                return @{ Container = $null }
            }
            $next = [System.Collections.Generic.Dictionary[string, object]]::new([System.StringComparer]::OrdinalIgnoreCase)
            $current[$token.Name] = $next
        }
        elseif ($next -isnot [System.Collections.IDictionary]) {
            return @{ Reason = "$($token.Name) is a $(Get-BylawEvaluatorKind $next), so the evaluator can't write a property under it." }
        }
        $current = $next
    }
    if ($Tokens[-1].Kind -ne 'Name') {
        return @{ Reason = "The path ends with an array index, and writing that isn't covered." }
    }
    @{ Container = $current }
}

function Invoke-BylawRemediationWriteValue {
    # One value written at a path without [*]: @{ State; Reason }.
    param(
        [Parameter(Mandatory)] [System.Collections.IDictionary] $Container,
        [Parameter(Mandatory)] [hashtable[]] $Tokens,
        [Parameter(Mandatory)] [string] $Kind,
        [AllowNull()] [object] $Value
    )

    $parent = Get-BylawRemediationParent -Container $Container -Tokens $Tokens -Create:($Kind -ne 'remove')
    if ($parent.ContainsKey('Reason')) {
        return @{ State = 'Unknown'; Reason = $parent.Reason }
    }
    $name = $Tokens[-1].Name
    $existing = if ($null -ne $parent.Container) { Get-BylawRemediationMember -Container $parent.Container -Name $name } else { $null }
    switch ($Kind) {
        'addOrReplace' {
            $parent.Container[$name] = Copy-BylawEvaluatorValue -Value $Value
            return @{ State = 'Applied'; Reason = $null }
        }
        'remove' {
            if ($null -eq $existing) {
                return @{ State = 'Skipped'; Reason = "The field isn't there to remove. This is pending a sandbox recording (ADR-0069)." }
            }
            $null = $parent.Container.Remove($name)
            return @{ State = 'Applied'; Reason = $null }
        }
    }
    # add and append: set a missing value; the same value is left as it is.
    if ($null -eq $existing) {
        $parent.Container[$name] = Copy-BylawEvaluatorValue -Value $Value
        return @{ State = 'Applied'; Reason = $null }
    }
    if (Test-BylawEvaluatorSameValue -Left $existing -Right $Value) {
        return @{ State = 'Skipped'; Reason = 'The field already has this value.' }
    }
    if ($Kind -eq 'append') {
        # Learn: Append on a field that has another value acts as deny and rejects the request.
        return @{ State = 'Denied'; Reason = "The field has another value, $(Format-BylawEvaluatorValue $existing), so Azure denies the request rather than appending." }
    }
    @{ State = 'Unknown'; Reason = "The field has another value, $(Format-BylawEvaluatorValue $existing), and what add does then isn't recorded yet. $script:BylawRemediationPending" }
}
