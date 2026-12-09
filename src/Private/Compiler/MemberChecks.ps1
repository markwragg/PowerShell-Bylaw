# Checks of initiative members against the build's policies (ADR-0034), and of members by -Id against
# the snapshot of the built-in policies (ADR-0058).
#
# Each file compiles alone (ADR-0014), so the checks run in Build-Bylaw once every file has compiled,
# over plain data each file returns: for a policy, the parameters it emitted (which differ by format:
# EPAC generates an effect parameter for a literal effect) and its Version; for an initiative, its
# parameters and members.

function ConvertTo-BylawPlainParameterList {
    # The parameters of an emitted document, as plain hashtables: Name, Type, HasDefault, Default,
    # AllowedValues. Runs in the file's runspace.
    [OutputType([hashtable])]
    param([AllowNull()] [System.Collections.IDictionary] $Document)

    if ($null -eq $Document -or -not $Document['properties'].Contains('parameters')) {
        return
    }
    foreach ($entry in $Document['properties']['parameters'].GetEnumerator()) {
        $definition = $entry.Value
        @{
            Name          = [string] $entry.Key
            Type          = [string] $definition['type']
            HasDefault    = $definition.Contains('defaultValue')
            Default       = if ($definition.Contains('defaultValue')) { $definition['defaultValue'] } else { $null }
            AllowedValues = if ($definition.Contains('allowedValues')) { [object[]] @($definition['allowedValues']) } else { $null }
        }
    }
}

function ConvertTo-BylawPlainMemberList {
    # An initiative's members as plain hashtables, with each passed value's kind. Runs in the file's
    # runspace.
    [OutputType([hashtable])]
    param([Parameter(Mandatory)] [BylawInitiative] $Initiative)

    foreach ($member in $Initiative.Members) {
        $parameters = foreach ($entry in $member.Parameters.GetEnumerator()) {
            $value = $entry.Value
            if ($value -is [BylawLiteral]) {
                @{ Name = [string] $entry.Key; Kind = 'Literal'; Value = $value.Value }
            }
            elseif ($value -is [BylawParamRef]) {
                $parameter = $Initiative.FindParameter($value.Name)
                $jsonName = if ($parameter) { Get-BylawParameterJsonName -Name $parameter.Name -JsonName $parameter.JsonName } else { $value.Name }
                @{ Name = [string] $entry.Key; Kind = 'Param'; Parameter = $jsonName }
            }
            else {
                # Arm or ResourceGroupTag: only known when the policy is evaluated.
                @{ Name = [string] $entry.Key; Kind = 'Expression' }
            }
        }
        @{
            ReferenceId  = $member.ReferenceId
            PolicyName   = $member.PolicyName
            DefinitionId = $member.DefinitionId
            Version      = $member.Version
            Line         = if ($member.Location) { $member.Location.Line } else { 0 }
            Parameters   = [object[]] @($parameters)
        }
    }
}

function Test-BylawInitiativeMemberSet {
    # The cross-file checks for every initiative in the build. Policies: build results with Name,
    # Version and Parameters. Initiatives: build results with Name, File, Parameters and Members.
    [CmdletBinding()]
    [OutputType([BylawDiagnostic])]
    param(
        [AllowEmptyCollection()] [object[]] $Policies = @(),
        [AllowEmptyCollection()] [object[]] $Initiatives = @(),
        # The snapshot of the built-in policies (Get-BylawBuiltInSnapshot), for members by -Id
        # (ADR-0058). Without it they are checked only for the shape of their ID.
        [AllowNull()] [hashtable] $BuiltIns
    )

    $index = [System.Collections.Generic.Dictionary[string, object]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($policy in $Policies) {
        if (-not $index.ContainsKey($policy.Name)) {
            $index[$policy.Name] = $policy
        }
    }
    $policyNames = [string[]] @($index.PSBase.Keys)

    foreach ($initiative in $Initiatives) {
        $initiativeParameters = [System.Collections.Generic.Dictionary[string, object]]::new([System.StringComparer]::OrdinalIgnoreCase)
        foreach ($parameter in @($initiative.Parameters)) {
            $initiativeParameters[$parameter.Name] = $parameter
        }
        foreach ($member in @($initiative.Members)) {
            $location = [BylawSourceLocation]::new($initiative.File, $member.Line, 0, 'PolicyDefinition')
            $new = {
                param([string] $Code, [string] $Message, [BylawSeverity] $Severity = [BylawSeverity]::Error)
                [BylawDiagnostic]::new($Severity, $Code, $Message, $location)
            }
            if (-not $member.PolicyName) {
                foreach ($problem in Test-BylawBuiltInMember -Member $member -BuiltIns $BuiltIns -InitiativeParameters $initiativeParameters) {
                    & $new $problem.Code $problem.Message $problem.Severity
                }
                continue
            }

            if (-not $index.ContainsKey($member.PolicyName)) {
                $suggestion = if ($policyNames.Count -gt 0) { Get-BylawClosestMatch -Value $member.PolicyName -Candidates $policyNames } else { $null }
                $hint = if ($suggestion) { " Did you mean '$suggestion'?" } else { '' }
                & $new 'BYL3120' "Initiative '$($initiative.Name)' includes policy '$($member.PolicyName)', which isn't in this build.$hint For a policy outside the build, use PolicyDefinition -Id."
                continue
            }
            $policy = $index[$member.PolicyName]
            if ($policy.Name -cne $member.PolicyName) {
                & $new 'BYL3127' "PolicyDefinition '$($member.PolicyName)' is emitted as written, but the policy is named '$($policy.Name)'. Write the name as the policy does, so tools that match it exactly find it." ([BylawSeverity]::Warning)
            }

            foreach ($problem in Get-BylawMemberParameterProblem -Member $member -Parameters @($policy.Parameters) -PolicyLabel "policy '$($policy.Name)'" -InitiativeParameters $initiativeParameters) {
                & $new $problem.Code $problem.Message $problem.Severity
            }

            $policyVersion = if ($policy.PSObject.Properties['PolicyVersion']) { $policy.PolicyVersion } else { $null }
            if ($member.Version -and $policyVersion) {
                # Azure matches definitionVersion against the top-level version, PolicyVersion.
                if (-not (Test-BylawDefinitionVersionMatch -Pattern $member.Version -Version $policyVersion)) {
                    & $new 'BYL3126' "PolicyDefinition '$($member.ReferenceId)' asks for version $($member.Version), but policy '$($policy.Name)' has PolicyVersion $policyVersion, so the assignment would use a version this build doesn't produce."
                }
            }
            elseif ($member.Version) {
                # Azure matches definitionVersion against a definition's top-level version, which
                # Bylaw emits only from PolicyVersion (ADR-0016).
                & $new 'BYL3129' "PolicyDefinition '$($member.ReferenceId)' pins version $($member.Version), but Azure matches definitionVersion against a definition's top-level version, which policy '$($policy.Name)' doesn't have: Version goes to metadata.version, and PolicyVersion, for plain JSON, to the top-level version (ADR-0016). The pin may not select the version you expect." ([BylawSeverity]::Warning)
                if (-not $policy.Version) {
                    & $new 'BYL3126' "PolicyDefinition '$($member.ReferenceId)' asks for version $($member.Version), but policy '$($policy.Name)' has no Version. Add Version to its Properties, or remove -Version."
                }
                elseif (-not (Test-BylawDefinitionVersionMatch -Pattern $member.Version -Version $policy.Version)) {
                    & $new 'BYL3126' "PolicyDefinition '$($member.ReferenceId)' asks for version $($member.Version), but policy '$($policy.Name)' is version $($policy.Version), so the assignment would use a version this build doesn't produce."
                }
            }
        }
    }
}

function Get-BylawMemberParameterProblem {
    # The parameters a member passes, against its policy's: @{ Code; Message; Severity } for a name
    # that isn't a parameter, a value that doesn't fit, and a parameter without a default that isn't
    # passed (ADR-0034). PolicyLabel names the policy in messages, such as "policy 'name'".
    param(
        [Parameter(Mandatory)] [object] $Member,
        [Parameter(Mandatory)] [AllowEmptyCollection()] [object[]] $Parameters,
        [Parameter(Mandatory)] [string] $PolicyLabel,
        [Parameter(Mandatory)] [System.Collections.Generic.Dictionary[string, object]] $InitiativeParameters
    )

    $byName = [System.Collections.Generic.Dictionary[string, object]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($parameter in $Parameters) {
        $byName[$parameter.Name] = $parameter
    }
    $passed = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($value in @($Member.Parameters)) {
        $null = $passed.Add($value.Name)
        if (-not $byName.ContainsKey($value.Name)) {
            $known = if ($byName.Count -gt 0) { " Its parameters: $(@($Parameters | ForEach-Object { $_.Name }) -join ', ')." } else { ' It has no parameters.' }
            @{ Code = 'BYL3121'; Severity = [BylawSeverity]::Error; Message = "PolicyDefinition '$($Member.ReferenceId)' passes '$($value.Name)', which is not a parameter of $PolicyLabel.$known" }
            continue
        }
        foreach ($problem in Get-BylawPassedValueProblem -Value $value -Parameter $byName[$value.Name] -InitiativeParameters $InitiativeParameters) {
            $severity = if ($problem.ContainsKey('Warning')) { [BylawSeverity]::Warning } else { [BylawSeverity]::Error }
            @{ Code = $problem.Code; Severity = $severity; Message = "PolicyDefinition '$($Member.ReferenceId)' passes $($problem.Message)" }
        }
    }
    foreach ($parameter in $Parameters) {
        if (-not $parameter.HasDefault -and -not $passed.Contains($parameter.Name)) {
            @{ Code = 'BYL3122'; Severity = [BylawSeverity]::Error; Message = "PolicyDefinition '$($Member.ReferenceId)' doesn't pass '$($parameter.Name)', which $PolicyLabel requires: it has no default. Add it to -Parameters." }
        }
    }
}

function Test-BylawBuiltInMember {
    # A member by -Id against the snapshot of the built-in policies (ADR-0058): @{ Code; Message;
    # Severity } for each problem. A definition at a management group or subscription is a custom
    # one outside the build, and isn't checked.
    param(
        [Parameter(Mandatory)] [object] $Member,
        [AllowNull()] [hashtable] $BuiltIns,
        [Parameter(Mandatory)] [System.Collections.Generic.Dictionary[string, object]] $InitiativeParameters
    )

    $name = Get-BylawBuiltInPolicyName -DefinitionId $Member.DefinitionId
    if (-not $BuiltIns -or -not $name) {
        return
    }
    $policy = Get-BylawBuiltInPolicy -Snapshot $BuiltIns -Name $name
    if (-not $policy) {
        @{ Code = 'BYL3131'; Severity = [BylawSeverity]::Warning; Message = "PolicyDefinition '$($Member.ReferenceId)' includes built-in policy '$name', which isn't in Bylaw's snapshot of the public cloud's built-in policies$(Get-BylawBuiltInSnapshotLabel -Snapshot $BuiltIns), so it isn't checked. Check the ID: the policy may be newer than the snapshot, or only in another cloud." }
        return
    }
    $label = "built-in policy '$($policy.DisplayName)' ($($policy.Name))"
    if ($policy.Deprecated) {
        @{ Code = 'BYL3132'; Severity = [BylawSeverity]::Warning; Message = "PolicyDefinition '$($Member.ReferenceId)' includes $label, which is deprecated: Microsoft no longer maintains it. Use the policy that replaces it, often named in its display name, or remove the member." }
    }
    elseif ($policy.Preview) {
        @{ Code = 'BYL3133'; Severity = [BylawSeverity]::Information; Message = "PolicyDefinition '$($Member.ReferenceId)' includes $label, which is in preview: it may change before it's generally available." }
    }

    # What would be an error for a member from the build is a warning here, BYL3134: the snapshot
    # can be older than the built-in, and an error couldn't be suppressed until a release brought a
    # newer one (ADR-0054).
    $asOf = " Checked against Bylaw's snapshot of the built-in policies$(Get-BylawBuiltInSnapshotLabel -Snapshot $BuiltIns): if the policy has changed since, suppress this until a newer release."
    if ($Member.Version) {
        $matching = @($policy.Versions | Where-Object { Test-BylawDefinitionVersionMatch -Pattern $Member.Version -Version $_ })
        if ($matching.Count -eq 0) {
            @{ Code = 'BYL3134'; Severity = [BylawSeverity]::Warning; Message = "PolicyDefinition '$($Member.ReferenceId)' asks for version $($Member.Version), but $label has versions $($policy.Versions -join ', '), so Azure would reject the initiative.$asOf" }
            return
        }
        if (-not (Test-BylawDefinitionVersionMatch -Pattern $Member.Version -Version $policy.Version)) {
            # The snapshot has the latest version's parameters only, and this member uses an older one.
            return
        }
    }
    foreach ($problem in Get-BylawMemberParameterProblem -Member $Member -Parameters @($policy.Parameters) -PolicyLabel $label -InitiativeParameters $InitiativeParameters) {
        if ($problem.Severity -eq [BylawSeverity]::Error) {
            @{ Code = 'BYL3134'; Severity = [BylawSeverity]::Warning; Message = "$($problem.Message)$asOf" }
        }
        else {
            $problem
        }
    }
}

function Get-BylawBuiltInSnapshotLabel {
    # " at Azure/azure-policy <commit>", for messages, or nothing when the snapshot doesn't say.
    [OutputType([string])]
    param([Parameter(Mandatory)] [hashtable] $Snapshot)

    if ($Snapshot.Commit) { " at Azure/azure-policy $($Snapshot.Commit.Substring(0, [Math]::Min(7, $Snapshot.Commit.Length)))" } else { '' }
}
function Get-BylawPassedValueProblem {
    # Why a passed value doesn't fit the member's parameter: @{ Code; Message; Warning? }, for each
    # problem.
    param(
        [Parameter(Mandatory)] [hashtable] $Value,
        [Parameter(Mandatory)] [hashtable] $Parameter,
        [Parameter(Mandatory)] [System.Collections.Generic.Dictionary[string, object]] $InitiativeParameters
    )

    $name = $Parameter.Name
    $allowed = $Parameter.AllowedValues
    $isArray = $Parameter.Type -eq 'Array'
    # Values as JSON, so an empty array reads [] and a number 5 rather than '5'.
    $show = { param($Values) @($Values | ForEach-Object { Format-BylawDiagnosticValue -Value $_ }) -join ', ' }
    $allowedText = if ($null -ne $allowed) { Format-BylawDiagnosticValue -Value ([object[]] $allowed) }
    $outside = {
        param($Candidate)
        $items = if ($isArray) { @($Candidate) } else { , $Candidate }
        @($items | Where-Object { -not (Test-BylawValueIn -Value $_ -Values $allowed) })
    }

    if ($Value.Kind -eq 'Literal') {
        if (-not (Test-BylawParameterValueType -Value $Value.Value -Type $Parameter.Type)) {
            @{ Code = 'BYL3123'; Message = "$(Format-BylawDiagnosticValue -Value $Value.Value) to '$name', which is of type $($Parameter.Type)." }
        }
        elseif ($allowed) {
            $bad = @(& $outside $Value.Value)
            if ($bad.Count -gt 0) {
                @{ Code = 'BYL3123'; Message = "$(& $show $bad) to '$name', which allows only $allowedText." }
            }
        }
        return
    }
    if ($Value.Kind -ne 'Param') {
        return
    }
    if (-not $InitiativeParameters.ContainsKey($Value.Parameter)) {
        # The initiative's own checks report an undeclared parameter.
        return
    }
    $source = $InitiativeParameters[$Value.Parameter]
    if ($source.Type -ne $Parameter.Type) {
        @{ Code = 'BYL3124'; Message = "initiative parameter '$($source.Name)', of type $($source.Type), to '$name', which is of type $($Parameter.Type)." }
        return
    }
    if (-not $allowed) {
        return
    }
    if ($source.HasDefault) {
        $bad = @(& $outside $source.Default)
        if ($bad.Count -gt 0) {
            @{ Code = 'BYL3125'; Message = "initiative parameter '$($source.Name)', whose default $(& $show $bad) isn't one of the values '$name' allows, $allowedText." }
        }
    }
    if ($source.AllowedValues) {
        $bad = @($source.AllowedValues | Where-Object { -not (Test-BylawValueIn -Value $_ -Values $allowed) })
        if ($bad.Count -gt 0) {
            @{ Code = 'BYL3125'; Message = "initiative parameter '$($source.Name)', which allows $(& $show $bad), to '$name', which doesn't: it allows $allowedText. An assignment could pass a value the policy rejects." }
        }
    }
    elseif ($null -ne $allowed) {
        @{ Code = 'BYL3128'; Warning = $true; Message = "initiative parameter '$($source.Name)', which allows any value, to '$name', which allows only $allowedText. Give '$($source.Name)' -AllowedValues within those, so an assignment can't pass a value the policy rejects." }
    }
}

function Test-BylawDefinitionVersionMatch {
    # True when a version such as 1.4.0 matches a definitionVersion pattern such as 1.*.* or 1.4. A
    # -preview suffix on either is ignored. The patch is always * or left out (BYL1053), so it matches.
    [OutputType([bool])]
    param([Parameter(Mandatory)] [string] $Pattern, [Parameter(Mandatory)] [string] $Version)

    $wanted = ($Pattern -replace '-preview$', '').Split('.')
    $actual = ($Version -replace '-preview$', '').Split('.')
    for ($index = 0; $index -lt [Math]::Min(2, [Math]::Min($wanted.Count, $actual.Count)); $index++) {
        if ($wanted[$index] -ne '*' -and $wanted[$index] -ne $actual[$index]) {
            return $false
        }
    }
    $true
}
