# Validation of Modify blocks (ADR-0022, ADR-0024). Called by Invoke-BylawValidation after alias
# resolution. Also resolves -Role values to role definition IDs.

$script:BylawIdentityTypeResourceTypes = @('Microsoft.Compute/virtualMachines', 'Microsoft.Compute/virtualMachineScaleSets')
# The role map, set by Invoke-BylawFileCompile for each file's runspace. $null outside a build.
$script:BylawRoleData = $null

function Test-BylawModify {
    param(
        [Parameter(Mandatory)] [BylawModify] $Modify,
        [Parameter(Mandatory)] [BylawPolicy] $Policy,
        [AllowNull()] [BylawAliasSnapshot] $Snapshot,
        [Parameter(Mandatory)] [scriptblock] $Add
    )

    Resolve-BylawEffectRole -Effect $Modify -Add $Add

    # Every type of every Resource block; empty under Resource * (ADR-0055).
    $types = @($Policy.ResourceTypes())
    # Resource groups and subscriptions, which Mode Indexed never evaluates (BYL3043), in every
    # Resource block.
    $scopes = @($Policy.ResourceScopes())
    $onlyIndexedExcluded = $scopes.Count -gt 0 -and @($scopes | Where-Object { -not (Test-BylawIndexedExcludedScope -Scope $_) }).Count -eq 0
    $mode = if ($Policy.Properties -and $Policy.Properties.Mode) { $Policy.Properties.Mode } else { 'All' }
    $checked = Get-BylawRequirementFieldName -Scope $Policy.ResourceScopes()
    $seen = @{}
    $tagModeWarned = $false
    $aliasOperation = $null

    foreach ($operation in $Modify.Operations) {
        $field = $operation.Field
        $location = $operation.Location
        Test-BylawModifyParameter -Operation $operation -Policy $Policy -Add $Add

        if ($operation.Condition -and $operation.Condition.Text -match '(?i)\b(field|resourceGroup|subscription)\s*\(') {
            & $Add 'BYL3068' "-Condition uses $($Matches[1])(), which Azure doesn't support in a Modify operation's condition. Use other policy functions, such as parameters() or requestContext()." $location
        }
        elseif ($operation.Condition -and $operation.Condition.Text -notmatch '(?i)\b(parameters|requestContext|policy|utcNow)\s*\(') {
            # Measured in a sandbox (ADR-0069): Azure refuses the definition, with
            # InvalidModifyOperationCondition, as it needs "at least one assignment-time or
            # evaluation-time" expression. policy() and utcNow() are such functions.
            & $Add 'BYL3177' "-Condition $($operation.Condition.Text) reads none of parameters(), requestContext(), policy() or utcNow(), so it is the same for every request, and Azure refuses the definition. Read a parameter or the request in it, or remove the condition or the operation." $location
        }

        $levels = if ($field.Kind -eq [BylawFieldKind]::Field) { ([regex]::Matches($field.Name, '\[\*\]')).Count } else { 0 }
        if ($levels -gt 1) {
            & $Add 'BYL3066' "Modify can't change '$($field.Name)': Learn documents one array level ([*]) in a Modify field, at the end or before a property, not more. Modify the outer array's elements, or the whole array." $location
            continue
        }
        $name = $field.Resolved
        if ($name -and $levels -eq 1 -and $operation.Operation -ne 'remove') {
            # Learn: modify with [*] aliases is in preview. addOrReplace on x[*] replaces every member.
            $replaces = if ($operation.Operation -eq 'addOrReplace' -and $name.EndsWith('[*]')) { ' AddOrReplace on an array''s [*] removes all its existing members, then adds this one.' } else { '' }
            & $Add 'BYL3075' "Modify changes the array elements of '$name', which Azure documents as in preview.$replaces" $location ([BylawSeverity]::Warning)
        }
        if (-not $name) {
            # Alias resolution already reported it.
            continue
        }

        $key = $name.ToLowerInvariant()
        if ($seen.ContainsKey($key)) {
            & $Add 'BYL3067' "'$name' is changed by more than one operation (first at line $($seen[$key].Line)). Use one operation per field." $location
            continue
        }
        $seen[$key] = $location

        $isTag = $field.Kind -eq [BylawFieldKind]::Tag -or $name -match '^tags(\[|\.)'
        if ($operation.Operation -eq 'remove' -and -not $isTag) {
            & $Add 'BYL3063' "Remove only works on tags: Azure can only remove tags. To change '$name', use AddOrReplace." $location
            continue
        }

        if ($isTag) {
            if (-not $tagModeWarned -and $mode -ne 'Indexed' -and -not $onlyIndexedExcluded) {
                & $Add 'BYL3069' "Modify changes the tag '$name' but Mode is $mode. Azure recommends Mode = 'Indexed' for Modify policies on tags, unless the resource type is a resource group or subscription, which only Mode All evaluates." $location ([BylawSeverity]::Warning)
                $tagModeWarned = $true
            }
        }
        elseif ($name -eq 'identity.type') {
            $skipped = @($types | Where-Object { $_ -notin $script:BylawIdentityTypeResourceTypes })
            if ($skipped.Count -gt 0) {
                & $Add 'BYL3065' "Modify can only change identity.type on virtual machines and virtual machine scale sets. Azure skips the operation for '$($skipped -join "', '")', so the policy would do nothing there." $location
                continue
            }
        }
        elseif (Get-BylawReservedField -Name $name) {
            & $Add 'BYL3064' "Modify can't change '$name'. It can change tags, identity.type and aliases marked Modifiable." $location
            continue
        }
        else {
            if ($Snapshot -and $Snapshot.FindAlias($name) -and -not $Snapshot.IsModifiable($name)) {
                & $Add 'BYL3064' "Alias '$name' isn't marked Modifiable in the alias snapshot ($($Snapshot.Description)), so Modify can't change it." $location
                continue
            }
            $aliasOperation = if ($aliasOperation) { $aliasOperation } else { $operation }
        }

        if (-not $checked.Contains($name)) {
            & $Add 'BYL3070' "Modify changes '$name', but no Require checks it, so a remediated resource still won't be compliant. Add a Require for '$name'." $location ([BylawSeverity]::Warning)
        }
    }

    if ($aliasOperation -and $Modify.ConflictEffect -ne 'audit') {
        $current = if ($Modify.ConflictEffect) { "-ConflictEffect $($Modify.ConflictEffect)" } else { 'no -ConflictEffect (Azure defaults to deny)' }
        & $Add 'BYL3071' "Modify changes '$($aliasOperation.Field.Resolved)', which isn't a tag, with $current. Azure recommends -ConflictEffect Audit when Modify changes aliases, so requests using API versions where the property isn't modifiable aren't denied." $Modify.Location ([BylawSeverity]::Warning)
    }
}

function Resolve-BylawEffectRole {
    # Sets RoleDefinitionIds from -Role (ADR-0022), in the order written, for Modify,
    # DeployIfNotExists and AuditIfNotExists.
    param([Parameter(Mandatory)] [BylawEffect] $Effect, [Parameter(Mandatory)] [scriptblock] $Add)

    $roleData = $script:BylawRoleData
    if ($null -eq $roleData) {
        # Outside Build-Bylaw (e.g. in tests), use the bundled map.
        $roleData = Read-BylawRoleMapData -Path (Get-BylawBundledRoleMapPath)
    }
    $ids = [System.Collections.Generic.List[string]]::new()
    $written = @{}
    foreach ($role in $Effect.Roles) {
        $resolved = Resolve-BylawRoleDefinitionId -Role $role -RoleData $roleData
        if (-not $resolved.Id) {
            & $Add 'BYL3060' $resolved.Message $Effect.Location
            continue
        }
        $key = $resolved.Id.ToLowerInvariant()
        if ($written.ContainsKey($key)) {
            & $Add 'BYL3061' "Role '$role' is the same role as '$($written[$key])'. Give each role once." $Effect.Location
            continue
        }
        $written[$key] = $role
        $ids.Add($resolved.Id)
    }
    $Effect.RoleDefinitionIds = $ids.ToArray()
}

function Test-BylawModifyParameter {
    # Parameters used by an operation must be declared; a tag-name parameter must be a String.
    param(
        [Parameter(Mandatory)] [BylawModifyOperation] $Operation,
        [Parameter(Mandatory)] [BylawPolicy] $Policy,
        [Parameter(Mandatory)] [scriptblock] $Add
    )

    $tagNames = [System.Collections.Generic.List[object]]::new()
    if ($Operation.Field.Kind -eq [BylawFieldKind]::Tag) {
        $tagNames.Add($Operation.Field.TagName)
    }
    if ($Operation.Value -is [BylawResourceGroupTag]) {
        $tagNames.Add($Operation.Value.TagName)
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
    if ($Operation.Value -is [BylawParamRef] -and $null -eq $Policy.FindParameter($Operation.Value.Name)) {
        & $Add 'BYL3020' "Parameter '$($Operation.Value.Name)' is used but not declared. Add a Parameter $($Operation.Value.Name) declaration." $Operation.Value.Location
    }
}

function Get-BylawRequirementFieldName {
    # The resolved names of the fields that Require blocks check, ignoring case, including the
    # array paths of Each blocks and Count (such as 'x/ipRules[*]'), and the fields in a Count's
    # -Where. Across every Resource block given (ADR-0055).
    param([Parameter(Mandatory)] [AllowEmptyCollection()] [object[]] $Scope)

    $names = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    $queue = [System.Collections.Generic.List[object]]::new()
    foreach ($one in $Scope) {
        foreach ($requirement in $one.Requirements) {
            $queue.AddRange($requirement.Children)
        }
    }
    $index = 0
    while ($index -lt $queue.Count) {
        $node = $queue[$index]
        $index++
        if ($node -is [BylawEach] -or $node -is [BylawConditionGroup]) {
            $queue.AddRange($node.Children)
            if ($node -is [BylawEach] -and $node.Field.Resolved) {
                $null = $names.Add($node.Field.Resolved)
            }
            if ($node -is [BylawEach] -and $null -ne $node.Where) {
                $queue.AddRange($node.Where.Children)
            }
        }
        elseif ($node -is [BylawAssertion] -and $node.Subject -is [BylawCount]) {
            # Count path[*] checks the array, and its -Where the element fields (ADR-0032).
            if ($null -ne $node.Subject.Field -and $node.Subject.Field.Resolved) {
                $null = $names.Add($node.Subject.Field.Resolved)
            }
            $queue.AddRange($node.Subject.Children)
        }
        elseif ($node -is [BylawAssertion] -and $null -ne $node.Field -and $node.Field.Resolved) {
            $null = $names.Add($node.Field.Resolved)
        }
        elseif ($node -is [BylawRawCondition]) {
            foreach ($name in Get-BylawRawConditionField -Condition $node.Condition) {
                $null = $names.Add($name)
            }
        }
    }
    , $names
}
