# Modify and Append applied to a copy of the resource (ADR-0069), so a test can check what
# remediation leaves, not only that Azure would act. Each operation is traced: Applied, Skipped,
# Denied (Azure rejects the request) or Unknown, with a reason. What Learn doesn't document was
# measured in a sandbox (build/verify-modify, tests/Conformance/modify-results.json); what neither
# decides is Unknown, so the copy is never a guess: when any operation is Unknown or Denied, there
# is no copy.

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
        if ($kind -eq 'remove' -and $field -notmatch '^(?i)tags(\[|\.|$)') {
            # Measured on 2026-12-18 (build/verify-modify): "'Remove' operations are only supported
            # for tags", so the policy never acts. Bylaw reports it as BYL3063.
            & $add $text $null 'Unknown' "Azure refuses a definition that removes anything but a tag (InvalidPolicyRuleModifyDetails), so it never acts on a request."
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
    }
    if ($Effect -eq 'Modify' -and $details -is [System.Collections.IDictionary] -and $null -ne $details['conflictEffect']) {
        # Measured on 2026-12-18 (build/verify-modify): Azure refuses a conflictEffect other than
        # audit or deny, such as disabled, so the policy never acts.
        $given = $details['conflictEffect']
        try { $given = Resolve-BylawEvaluatorOperand -Value $given -Context $Context } catch [System.NotSupportedException] { $given = $null }
        if ($null -ne $given -and "$given" -notin 'audit', 'deny') {
            foreach ($operation in $operations) {
                $operation.State = 'Unknown'
                $operation.Reason = "Azure refuses a definition whose conflictEffect is $(Format-BylawEvaluatorValue $given): only audit and deny are allowed (InvalidPolicyRuleModifyDetails), so it never acts on a request."
            }
            return @{ Remediated = $null; Operations = [hashtable[]] $operations.ToArray() }
        }
    }
    $conflict = @($operations | Where-Object { $_.State -eq 'Conflict' }) | Select-Object -First 1
    if ($conflict) {
        # Measured (build/verify-modify): an operation that conflicts stops all of the policy's
        # operations. With conflictEffect audit the request goes through unchanged, and with deny,
        # the default, Azure denies it.
        $conflictEffect = if ($details -is [System.Collections.IDictionary] -and $null -ne $details['conflictEffect']) { $details['conflictEffect'] } else { 'deny' }
        try {
            $conflictEffect = [string] (Resolve-BylawEvaluatorOperand -Value $conflictEffect -Context $Context)
        }
        catch [System.NotSupportedException] {
            $conflictEffect = $null
        }
        foreach ($operation in $operations) {
            # Every operation that conflicts is decided the same way, not only the first: Conflict
            # is internal, and isn't one of the states the trace documents.
            if ($operation.State -eq 'Conflict') {
                if ($conflictEffect -ieq 'deny') {
                    $operation.State = 'Denied'
                    $operation.Reason = "$($operation.Reason) The policy's conflictEffect is deny, so Azure denies the request."
                }
                elseif ($conflictEffect -ieq 'audit') {
                    $operation.State = 'Skipped'
                    $operation.Reason = "$($operation.Reason) The policy's conflictEffect is audit, so Azure applies none of its operations, and audits the request."
                }
                else {
                    $operation.State = 'Unknown'
                    $operation.Reason = "$($operation.Reason) What a conflictEffect of $(Format-BylawEvaluatorValue $conflictEffect) does then isn't recorded. $script:BylawRemediationPending"
                }
            }
            elseif ($operation.State -eq 'Applied') {
                $operation.State = 'Skipped'
                $operation.Reason = "Not applied: $($conflict.Path) conflicts, so Azure applies none of the policy's operations."
            }
        }
        $status.Settled = $conflictEffect -ieq 'audit' -and @($operations | Where-Object { $_.State -in 'Unknown', 'Denied' }).Count -eq 0
        # Nothing was applied, so the copy is the resource as it was.
        $copy = Copy-BylawEvaluatorValue -Value $Context.Resource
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
        if ($Left.PSBase.Count -ne $Right.PSBase.Count) {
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
        return (Invoke-BylawRemediationWriteNested -Resource $Resource -Tokens $Tokens -At $all[0] -Kind $Kind -Value $Value)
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
    # A missing array is created to hold a whole member, not a member's property.
    $parent = Get-BylawRemediationParent -Container $Resource -Tokens $arrayTokens -Create:($memberTokens.Count -eq 0 -and $Kind -ne 'remove')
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
            # Measured (build/verify-modify): Append to x[*].property is denied when a member has
            # another value. Members without the property, or no members, aren't recorded.
            # Assigned, not from an if, which would unroll an array of one.
            $members = @()
            if ($null -ne $array) { $members = @($array) }
            $same = 0
            foreach ($member in $members) {
                $current = if ($member -is [System.Collections.IDictionary]) { Get-BylawRemediationValue -Container $member -Tokens $memberTokens } else { $null }
                if ($null -eq $current) { continue }
                if (-not (Test-BylawEvaluatorSameValue -Left $current -Right $Value)) {
                    return @{ State = 'Denied'; Reason = "A member has another value, $(Format-BylawEvaluatorValue $current), so Azure denies the request rather than appending." }
                }
                $same++
            }
            if ($members.Count -gt 0 -and $same -eq $members.Count) {
                return @{ State = 'Skipped'; Reason = 'Every member already has this value.' }
            }
            if ($members.Count -eq 0) {
                return @{ State = 'Unknown'; Reason = "Append to a member's property, where the array is missing or empty, isn't recorded yet. $script:BylawRemediationPending" }
            }
            # Measured on 2026-12-18 (build/verify-modify): a member without the property, beside
            # ones with the same value, isn't denied, and is stored with the value, as Learn says
            # Append writes it in each member. The member is written only when every member is an
            # object, so an Unknown leaves the copy as it was.
            if (@($members | Where-Object { $_ -isnot [System.Collections.IDictionary] }).Count) {
                return @{ State = 'Unknown'; Reason = 'A member of the array isn''t an object, so it has no property to write.' }
            }
            $written = 0
            foreach ($member in $members) {
                if ($null -eq (Get-BylawRemediationValue -Container $member -Tokens $memberTokens)) {
                    $null = Invoke-BylawRemediationWriteValue -Container $member -Tokens $memberTokens -Kind 'append' -Value $Value
                    $written++
                }
            }
            return @{ State = 'Applied'; Reason = "Written in the $written member(s) without it; the others already have this value." }
        }
        if ($Value -is [array]) {
            # Measured (build/verify-modify): Append of a list to x[*] is denied when the array has
            # members, and fails the request as invalid JSON when it is missing or empty.
            if ($null -ne $array -and $array.Count -gt 0) {
                return @{ State = 'Denied'; Reason = 'The array has members, and Azure denies appending a list to it.' }
            }
            $what = if ($null -eq $array) { 'missing' } else { 'empty' }
            return @{ State = 'Denied'; Reason = "The array is $what, and appending a list to it makes Azure reject the request as invalid JSON." }
        }
        # Learn: Append to x[*] adds the member, and creates the array when it is missing.
        # Assigned, not from an if, which would unroll an array of one.
        $members = @()
        if ($null -ne $array) { $members = @($array) }
        $parent.Container[$name] = [object[]] @($members + , (Copy-BylawEvaluatorValue -Value $Value))
        return @{ State = 'Applied'; Reason = $(if ($null -eq $array) { 'The array was missing, so it was created with the member.' } else { 'The member was added to the end of the array.' }) }
    }
    if ($Kind -eq 'remove') {
        # Unreachable for an alias, which Azure refuses to remove; tags have no [*].
        return @{ State = 'Unknown'; Reason = 'Azure refuses a definition that removes anything but a tag (InvalidPolicyRuleModifyDetails).' }
    }
    if ($null -eq $array -or $array.Count -eq 0) {
        # Measured (build/verify-modify): add and addOrReplace on x[*] create the array with the
        # member, and on x[*].property write nothing, as there are no members.
        $what = if ($null -eq $array) { 'missing' } else { 'empty' }
        if ($memberTokens.Count -gt 0) {
            return @{ State = 'Skipped'; Reason = "The array is $what, so there are no members to write to." }
        }
        $parent.Container[$name] = [object[]] @(, (Copy-BylawEvaluatorValue -Value $Value))
        return @{ State = 'Applied'; Reason = "The array was $what, so it now has the member." }
    }
    if ($memberTokens.Count -eq 0) {
        if ($Kind -eq 'add') {
            # Learn: add on x[*] appends the member.
            $parent.Container[$name] = [object[]] @(@($array) + , (Copy-BylawEvaluatorValue -Value $Value))
            return @{ State = 'Applied'; Reason = 'The member was added to the end of the array.' }
        }
        # Measured on 2026-12-18 (build/verify-modify): addOrReplace on x[*] makes the array the one
        # member, whatever it held, not a copy of the value for each member.
        $parent.Container[$name] = [object[]] @(, (Copy-BylawEvaluatorValue -Value $Value))
        return @{ State = 'Applied'; Reason = "The array's $($array.Count) member(s) were replaced with the one member." }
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

function Invoke-BylawRemediationWriteNested {
    # A field through more than one [*], such as corsRules[*].allowedMethods[*]: @{ State; Reason }.
    # Measured on 2026-12-18 (build/verify-modify): add and addOrReplace write the rest of the path
    # in each member of the outer array, as they do in one array, so add appends to each inner array
    # and addOrReplace replaces each with the value. Recorded only where the outer array has members
    # and each has the inner array; anything else is Unknown.
    param(
        [Parameter(Mandatory)] [System.Collections.IDictionary] $Resource,
        [Parameter(Mandatory)] [hashtable[]] $Tokens,
        [Parameter(Mandatory)] [int] $At,
        [Parameter(Mandatory)] [string] $Kind,
        [AllowNull()] [object] $Value
    )

    if ($Kind -notin 'add', 'addOrReplace') {
        return @{ State = 'Unknown'; Reason = "The field has more than one [*], and only add and addOrReplace through nested arrays are recorded. $script:BylawRemediationPending" }
    }
    $arrayTokens = [hashtable[]] @($Tokens | Select-Object -First $At)
    $memberTokens = [hashtable[]] @($Tokens | Select-Object -Skip ($At + 1))
    $array = if ($arrayTokens.Count) { Get-BylawRemediationValue -Container $Resource -Tokens $arrayTokens } else { $null }
    if ($array -isnot [array] -or $array.Count -eq 0) {
        return @{ State = 'Unknown'; Reason = "The field has more than one [*], and the outer array is missing or empty, which isn't recorded. $script:BylawRemediationPending" }
    }
    # The inner array's path in a member: the names before its [*].
    $next = @(for ($index = 0; $index -lt $memberTokens.Count; $index++) { if ($memberTokens[$index].Kind -eq 'All') { $index } })[0]
    $innerTokens = [hashtable[]] @($memberTokens | Select-Object -First $next)
    # Every member is checked before any is written, so an Unknown leaves the copy as it was.
    foreach ($member in $array) {
        $inner = if ($member -is [System.Collections.IDictionary] -and $innerTokens.Count) { Get-BylawRemediationValue -Container $member -Tokens $innerTokens } else { $null }
        if ($inner -isnot [array] -or $inner.Count -eq 0) {
            return @{ State = 'Unknown'; Reason = "The field has more than one [*], and a member's inner array is missing or empty, which isn't recorded. $script:BylawRemediationPending" }
        }
    }
    $applied = 0
    foreach ($member in $array) {
        $written = Invoke-BylawRemediationWrite -Resource $member -Tokens $memberTokens -Kind $Kind -Value $Value
        if ($written.State -eq 'Applied') { $applied++ }
        elseif ($written.State -ne 'Skipped') { return $written }
    }
    if ($applied -eq 0) {
        return @{ State = 'Skipped'; Reason = 'Every member already has this value.' }
    }
    @{ State = 'Applied'; Reason = "Written in $applied of the outer array's $($array.Count) member(s)." }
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

function Get-BylawRemediationValue {
    # The value at a path of names under a container, or $null when any of it is missing.
    param([Parameter(Mandatory)] [System.Collections.IDictionary] $Container, [Parameter(Mandatory)] [hashtable[]] $Tokens)

    $current = $Container
    foreach ($token in $Tokens) {
        if ($token.Kind -ne 'Name' -or $current -isnot [System.Collections.IDictionary]) {
            return $null
        }
        $current = Get-BylawRemediationMember -Container $current -Name $token.Name
    }
    , $current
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
                return @{ State = 'Skipped'; Reason = "The field isn't there to remove." }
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
    # Measured (build/verify-modify): add on a field with another value is a conflict, which
    # decides the whole policy by its conflictEffect.
    @{ State = 'Conflict'; Reason = "The field has another value, $(Format-BylawEvaluatorValue $existing), so add conflicts." }
}
