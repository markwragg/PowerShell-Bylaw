# Alias resolution pass (ADR-0008).
#
# Sets FieldRef.Resolved (and ResourceScope.ResolvedType) on the DSL layer of a policy and returns
# diagnostics. Rules, in order:
#   1. Reserved fields (name, type, location, tags['x'], ...) pass through; not inside Each.
#   2. A full alias (contains '/') is validated against the snapshot.
#   3. A short name under Resource '<type>' matches '<type>/<name>' exactly, else the unique alias of
#      that type ending in '/<name>' (some aliases are not prefixed with the full type path).
#   4. Inside Each, names are relative to the array alias; Element is the element itself. Field
#      -Resource in -Where resolves as a top-level field, a field of the resource (ADR-0032).
#   5. Under Resource *, only reserved fields and full aliases are allowed.
#   6. [*] in a field outside Each is an error: negating it by swapping operators would be wrong.
#   7. Tag name is tags['name']; Tag (Param X) is [concat('tags[', parameters('x'), ']')] (ADR-0020).
#   8. Fields in Modify operations resolve as top-level fields, with one [*] allowed (ADR-0024).
#      So do Append fields (ADR-0029).
#   9. Fields in an existence condition resolve against the related resource's -Type (ADR-0030).
#   Value conditions (ADR-0025) test an expression and have no field to resolve.
#
# Names match the snapshot ignoring case, as Azure does. A resolved type keeps the author's
# spelling, and so do the type segments of a resolved alias; the property path after them takes
# the snapshot's. Azure's own data mixes 'Microsoft.Insights' and 'microsoft.insights' within one
# type, so copying the snapshot would mix them in the output too.

$script:BylawReservedFields = @(
    'name', 'fullName', 'kind', 'type', 'location', 'id',
    'identity.type', 'identity.userAssignedIdentities',
    'extendedLocation', 'extendedLocation.name', 'extendedLocation.type',
    'tags'
)

function Invoke-BylawAliasResolution {
    [CmdletBinding()]
    [OutputType([BylawDiagnostic])]
    param(
        [Parameter(Mandatory)] [BylawPolicy] $Policy,
        [Parameter(Mandatory)] [BylawAliasSnapshot] $Snapshot,
        # Build-wide override: unknown aliases are allowed, each reported as a warning.
        [switch] $AllowUnknownAlias
    )

    $scopes = @($Policy.ResourceScopes())
    if ($scopes.Count -eq 0) {
        return
    }
    $diagnostics = [System.Collections.Generic.List[object]]::new()

    # Each Resource block resolves its own fields against its own types (ADR-0055).
    foreach ($scope in $scopes) {
        foreach ($type in @(if (-not $scope.IsAnyType()) { $scope.AllTypes() })) {
            if (-not $Snapshot.GetTypeName($type)) {
                $severity = if ($AllowUnknownAlias) { [BylawSeverity]::Warning } else { [BylawSeverity]::Error }
                $diagnostics.Add([BylawDiagnostic]::new($severity, 'BYL2003', (
                            "Resource type '$type' is not in the alias snapshot ($($Snapshot.Description)). " +
                            'Check the spelling, refresh the snapshot with Update-BylawAliasCache, or use -AllowUnknownAlias.'
                        ), $scope.Location))
            }
        }
        if (-not $scope.IsAnyType()) {
            $scope.ResolvedType = $scope.Type
        }
        $context = Get-BylawResolutionContext -Policy $Policy -Snapshot $Snapshot -Types $(if ($scope.IsAnyType()) { @() } else { $scope.AllTypes() }) -AnyType:($scope.IsAnyType()) -AllowUnknownAlias:$AllowUnknownAlias -Diagnostics $diagnostics
        foreach ($applicability in $scope.When) {
            foreach ($child in $applicability.Children) {
                Resolve-BylawNodeAlias -Node $child -Context $context -ArrayAlias $null
            }
        }
        foreach ($requirement in $scope.Requirements) {
            foreach ($child in $requirement.Children) {
                Resolve-BylawNodeAlias -Node $child -Context $context -ArrayAlias $null
            }
        }
    }

    # The effect's fields that describe the resource itself, Modify and Append operations, resolve
    # against every type of every block, with the same rule as several types in one (ADR-0055).
    $types = @($Policy.ResourceTypes())
    $context = Get-BylawResolutionContext -Policy $Policy -Snapshot $Snapshot -Types $types -AnyType:($types.Count -eq 0) -AllowUnknownAlias:$AllowUnknownAlias -Diagnostics $diagnostics
    # Modify operation fields resolve like top-level fields, and may have one [*], at the end or
    # before a property, as Learn documents (in preview) for add and addOrReplace. More [*] levels
    # are left to validation (ADR-0024).
    if ($Policy.Effect -is [BylawModify]) {
        foreach ($operation in $Policy.Effect.Operations) {
            $levels = if ($operation.Field.Kind -eq [BylawFieldKind]::Field) { ([regex]::Matches($operation.Field.Name, '\[\*\]')).Count } else { 0 }
            if ($levels -gt 1) {
                continue
            }
            Resolve-BylawFieldAlias -Field $operation.Field -Context $context -ArrayAlias $null -AllowArrayField:($levels -eq 1)
        }
    }
    # Append fields resolve the same way, and may have one [*]: at the end, to add an array
    # element, or before a property, to add it to every element. More [*] levels are left to
    # validation (ADR-0029).
    if ($Policy.Effect -is [BylawAppend]) {
        foreach ($operation in $Policy.Effect.Operations) {
            $field = $operation.Field
            $levels = if ($field.Kind -eq [BylawFieldKind]::Field) { ([regex]::Matches($field.Name, '\[\*\]')).Count } else { 0 }
            if ($levels -gt 1) {
                continue
            }
            $isArray = $levels -eq 1 -and $field.Name.EndsWith('[*]')
            Resolve-BylawFieldAlias -Field $field -Context $context -ArrayAlias $null -IsArrayPath:$isArray -AllowArrayField:($levels -eq 1 -and -not $isArray)
        }
    }
    # The existence condition of AuditIfNotExists and DeployIfNotExists describes the related
    # resource, so its fields resolve against -Type (ADR-0030).
    if ($Policy.Effect -is [BylawIfNotExists] -and $Policy.Effect.Type) {
        $effect = $Policy.Effect
        $related = Get-BylawResolutionContext -Policy $Policy -Snapshot $Snapshot -Types @($effect.Type) -AllowUnknownAlias:$AllowUnknownAlias -Diagnostics $diagnostics
        $effect.ResolvedType = $effect.Type
        if (-not $related.TypeKnown) {
            $severity = if ($context.AllowUnknownAlias) { [BylawSeverity]::Warning } else { [BylawSeverity]::Error }
            $context.Diagnostics.Add([BylawDiagnostic]::new($severity, 'BYL2003', (
                        "Related resource type '$($effect.Type)' is not in the alias snapshot ($($Snapshot.Description)). " +
                        'Check the spelling, refresh the snapshot with Update-BylawAliasCache, or use -AllowUnknownAlias.'
                    ), $effect.Location))
        }
        foreach ($requirement in $effect.Requirements) {
            foreach ($child in $requirement.Children) {
                Resolve-BylawNodeAlias -Node $child -Context $related -ArrayAlias $null
            }
        }
    }

    foreach ($diagnostic in $diagnostics) {
        $diagnostic
    }
}

function Get-BylawResolutionContext {
    # What fields resolve against: the types of a Resource block, every block's for the effect, or
    # the related type of an existence condition. Type is the first, which suggestions and the
    # one-type rule use; Types is every one, for the shared rule of several (ADR-0055).
    param(
        [Parameter(Mandatory)] [BylawPolicy] $Policy,
        [Parameter(Mandatory)] [BylawAliasSnapshot] $Snapshot,
        [AllowEmptyCollection()] [string[]] $Types = @(),
        [switch] $AnyType,
        [switch] $AllowUnknownAlias,
        [Parameter(Mandatory)] [AllowEmptyCollection()] [System.Collections.Generic.List[object]] $Diagnostics
    )

    # $null under Resource *, from the caller's if, is no types.
    $Types = [string[]] @($Types | Where-Object { $_ })
    $first = if ($Types.Count -gt 0) { $Types[0] } else { $null }
    [pscustomobject]@{
        Policy            = $Policy
        Snapshot          = $Snapshot
        Type              = $first
        Types             = $Types
        TypeKnown         = [bool] ($first -and $Snapshot.GetTypeName($first))
        AnyType           = $AnyType.IsPresent
        AllowUnknownAlias = $AllowUnknownAlias.IsPresent
        Diagnostics       = $Diagnostics
    }
}

function Resolve-BylawCountAlias {
    # A field count's path resolves like an Each path: relative to the element inside Each, and its
    # -Where fields relative to its own element. A value count's -Where fields resolve as they would
    # around it (ADR-0032).
    param(
        [Parameter(Mandatory)] [BylawCount] $Count,
        [Parameter(Mandatory)] [pscustomobject] $Context,
        [AllowNull()] [string] $ArrayAlias
    )

    $whereAlias = $ArrayAlias
    if ($Count.IsFieldCount()) {
        # A path may cross more than one array, a[*].b[*]: Azure counts the innermost elements
        # across all the outer ones (ADR-0032). Each stays one level per block.
        $whereAlias = Resolve-BylawFieldAlias -Field $Count.Field -Context $Context -ArrayAlias $ArrayAlias -IsArrayPath -AllowArrayField -PassThru
        if (-not $whereAlias) {
            # The array itself didn't resolve; its -Where would only repeat the error.
            return
        }
    }
    foreach ($child in $Count.Children) {
        Resolve-BylawNodeAlias -Node $child -Context $Context -ArrayAlias $whereAlias
    }
}

function Resolve-BylawNodeAlias {
    param(
        [Parameter(Mandatory)] [BylawNode] $Node,
        [Parameter(Mandatory)] [pscustomobject] $Context,
        [AllowNull()] [string] $ArrayAlias
    )

    if ($Node -is [BylawAssertion]) {
        # A value condition tests an expression, so it has no field to resolve (ADR-0025).
        if ($null -ne $Node.Field) {
            Resolve-BylawFieldAlias -Field $Node.Field -Context $Context -ArrayAlias $ArrayAlias
        }
        elseif ($Node.Subject -is [BylawCount]) {
            Resolve-BylawCountAlias -Count $Node.Subject -Context $Context -ArrayAlias $ArrayAlias
        }
        return
    }
    if ($Node -is [BylawConditionGroup]) {
        # A group doesn't change the scope: fields resolve as they would outside it.
        foreach ($child in $Node.Children) {
            Resolve-BylawNodeAlias -Node $child -Context $Context -ArrayAlias $ArrayAlias
        }
        return
    }
    if ($Node -is [BylawRawCondition]) {
        Resolve-BylawRawConditionAlias -Condition $Node.Condition -Context $Context -ArrayAlias $ArrayAlias
        return
    }
    if ($Node -is [BylawEach]) {
        $resolved = Resolve-BylawFieldAlias -Field $Node.Field -Context $Context -ArrayAlias $ArrayAlias -IsArrayPath -PassThru
        if (-not $resolved) {
            # The array itself didn't resolve; its children would only repeat the error.
            return
        }
        # The -Where selection shares the Each's field, so only its statements need resolving.
        $statements = @($Node.Children) + @(if ($null -ne $Node.Where) { $Node.Where.Children })
        foreach ($child in $statements) {
            Resolve-BylawNodeAlias -Node $child -Context $Context -ArrayAlias $resolved
        }
    }
}

function Resolve-BylawFieldAlias {
    # Resolves one field reference in place. With -PassThru, returns the resolved name ('' on error).
    param(
        [Parameter(Mandatory)] [BylawFieldRef] $Field,
        [Parameter(Mandatory)] [pscustomobject] $Context,
        [AllowNull()] [string] $ArrayAlias,
        [switch] $IsArrayPath,
        [switch] $PassThru,

        # A Modify operation may change array elements (ADR-0024).
        [switch] $AllowArrayField
    )

    $resolved = Get-BylawResolvedAlias -Field $Field -Context $Context -ArrayAlias $ArrayAlias -IsArrayPath:$IsArrayPath -AllowArrayField:$AllowArrayField
    if ($resolved) {
        $Field.Resolved = $resolved
    }
    if ($PassThru) {
        $resolved
    }
}

function Get-BylawResolvedAlias {
    param(
        [Parameter(Mandatory)] [BylawFieldRef] $Field,
        [Parameter(Mandatory)] [pscustomobject] $Context,
        [AllowNull()] [string] $ArrayAlias,
        [switch] $IsArrayPath,

        # A raw condition may use [*] fields outside Each (ADR-0040).
        [switch] $AllowArrayField
    )

    $snapshot = $Context.Snapshot
    $location = $Field.Location

    if ($Field.Kind -eq [BylawFieldKind]::Element) {
        return $ArrayAlias
    }
    if ($Field.Kind -eq [BylawFieldKind]::Tag) {
        return Get-BylawTagFieldName -Field $Field -Policy $Context.Policy
    }
    if ($Field.Resource) {
        # A field of the resource, or of the related resource in an existence condition.
        $ArrayAlias = $null
    }

    $name = $Field.Name
    $withoutOwnArray = if ($IsArrayPath) { $name.Substring(0, $name.Length - 3) } else { $name }
    if (-not $AllowArrayField -and $withoutOwnArray.Contains('[*]')) {
        $arrayPath = $name.Substring(0, $name.IndexOf('[*]') + 3)
        $elementField = $name.Substring($name.IndexOf('[*]') + 3).TrimStart('.')
        # The element itself when the path ends at [*], and a field of it otherwise.
        $subject = if ($elementField) { "Field $elementField" } else { 'Element' }
        $hint = if ($IsArrayPath -or $elementField.Contains('[*]')) {
            $countPath = $name.Substring(0, $name.LastIndexOf('[*]') + 3)
            "Nest one Each per array level instead, or count the innermost elements across them all: Count $countPath -Where { ... } | Must ... (ADR-0032)."
        }
        else {
            "Wrap it in Each, e.g. Each $arrayPath { $subject | Must ... }, or count the elements: Count $arrayPath -Where { $subject | Must ... } | Must -BeGreaterThan 0 (ADR-0032)."
        }
        Add-BylawResolutionDiagnostic -Context $Context -Code 'BYL2005' -Location $location -Message (
            "Field '$name' uses [*] outside Each. Azure evaluates a [*] field condition for every element, so it can't be inverted safely. $hint"
        )
        return ''
    }

    # Inside Each: relative to the array alias.
    if ($ArrayAlias) {
        $candidate = "$ArrayAlias.$name"
        $canonical = $snapshot.FindAlias($candidate)
        if ($canonical) {
            return ConvertTo-BylawAliasTypeCasing -Alias $canonical -Type (Get-BylawAliasTypePart -Alias $ArrayAlias)
        }
        $prefix = "$ArrayAlias."
        $elementNames = @($snapshot.GetAliases($Context.Type).Values | Where-Object {
                $_.StartsWith($prefix, [System.StringComparison]::OrdinalIgnoreCase) -and -not $_.Substring($prefix.Length).Contains('[*]')
            } | ForEach-Object { $_.Substring($prefix.Length) })
        return Resolve-BylawUnknownAlias -Field $Field -Context $Context -Candidate $candidate -Suggestions $elementNames -Description "Element field '$name' of '$ArrayAlias'"
    }

    # Reserved fields.
    $reserved = Get-BylawReservedField -Name $name
    if ($reserved) {
        return $reserved
    }

    # Full alias.
    if ($name.Contains('/')) {
        $canonical = $snapshot.FindAlias($name)
        if ($canonical) {
            return ConvertTo-BylawAliasTypeCasing -Alias $canonical -Type (Get-BylawAliasTypePart -Alias $name)
        }
        $typeAliases = if ($Context.TypeKnown) { @($snapshot.GetAliases($Context.Type).Values) } else { @() }
        return Resolve-BylawUnknownAlias -Field $Field -Context $Context -Candidate $name -Suggestions $typeAliases -Description "Alias '$name'"
    }

    # Short name.
    if ($Context.AnyType) {
        Add-BylawResolutionDiagnostic -Context $Context -Code 'BYL2004' -Location $location -Message (
            "Field '$name' needs a full alias under Resource *, because there is no resource type to resolve it against (e.g. 'Microsoft.Storage/storageAccounts/$name')."
        )
        return ''
    }
    if (@($Context.Types).Count -gt 1) {
        return Get-BylawSharedShortAlias -Field $Field -Context $Context
    }
    if (-not $Context.TypeKnown) {
        # The unknown type was already reported once; only build names if unknown aliases are allowed.
        if ($Context.AllowUnknownAlias -or $Field.AllowUnknownAlias) {
            return "$($Context.Type)/$name"
        }
        return ''
    }

    $aliases = $snapshot.GetAliases($Context.Type)
    $exact = "$($Context.Type)/$name"
    $canonical = $null
    if ($aliases.TryGetValue($exact, [ref] $canonical)) {
        return ConvertTo-BylawAliasTypeCasing -Alias $canonical -Type $Context.Type
    }
    $suffix = "/$name"
    $suffixMatches = @($aliases.PSBase.Values | Where-Object { $_.EndsWith($suffix, [System.StringComparison]::OrdinalIgnoreCase) })
    if ($suffixMatches.Count -eq 1) {
        return ConvertTo-BylawAliasTypeCasing -Alias $suffixMatches[0] -Type $Context.Type
    }
    if ($suffixMatches.Count -gt 1) {
        Add-BylawResolutionDiagnostic -Context $Context -Code 'BYL2002' -Location $location -Message (
            "Field '$name' matches more than one alias of '$($Context.Type)': $(($suffixMatches | Sort-Object) -join ', '). Use the full alias."
        )
        return ''
    }

    # A short name that is also a reserved field would resolve to the reserved field, so suggest
    # the full alias for those.
    $shortNames = @($aliases.PSBase.Values | Where-Object { -not $_.Contains('[*]') } | ForEach-Object {
            $short = if ($_.StartsWith("$($Context.Type)/", [System.StringComparison]::OrdinalIgnoreCase)) { $_.Substring($Context.Type.Length + 1) } else { $_.Substring($_.LastIndexOf('/') + 1) }
            if (Get-BylawReservedField -Name $short) { ConvertTo-BylawAliasTypeCasing -Alias $_ -Type $Context.Type } else { $short }
        })
    $hint = Get-BylawReservedAliasHint -Name $name -Type $Context.Type -Aliases $aliases
    Resolve-BylawUnknownAlias -Field $Field -Context $Context -Candidate $exact -Suggestions $shortNames -Hint $hint -Description "Field '$name' of '$($Context.Type)'"
}

function Get-BylawShortAliasCandidate {
    # Every alias of a type that a short name could be: the ones whose property path is the name,
    # '<type>/<name>' and any other such as 'Microsoft.Compute/imagePublisher' under
    # 'Microsoft.Compute/virtualMachines', as the snapshot spells them.
    param(
        [Parameter(Mandatory)] [string] $Name,
        [Parameter(Mandatory)] [string] $Type,
        [Parameter(Mandatory)] [BylawAliasSnapshot] $Snapshot
    )

    $suffix = "/$Name"
    @($Snapshot.GetAliases($Type).Values | Where-Object { $_.EndsWith($suffix, [System.StringComparison]::OrdinalIgnoreCase) } | Sort-Object)
}

function Get-BylawSharedShortAlias {
    # A short name under several types (ADR-0055): the one alias, of those it could be, that every
    # type has, ignoring case. A virtual machine has both Microsoft.Compute/virtualMachines/
    # imagePublisher and Microsoft.Compute/imagePublisher, and a scale set only the second, so
    # imagePublisher under both is the second. Spelled as the first type gives it. Otherwise
    # BYL2021, saying what it could be on each type. A type not in the snapshot was already
    # reported (BYL2003); with unknown aliases allowed, it and a type without the name don't count
    # against the others.
    param(
        [Parameter(Mandatory)] [BylawFieldRef] $Field,
        [Parameter(Mandatory)] [pscustomobject] $Context
    )

    $name = $Field.Name
    $allowUnknown = $Context.AllowUnknownAlias -or $Field.AllowUnknownAlias
    $known = [System.Collections.Generic.List[object]]::new()
    foreach ($type in $Context.Types) {
        if (-not $Context.Snapshot.GetTypeName($type)) {
            if (-not $allowUnknown) {
                return ''
            }
            continue
        }
        $known.Add([pscustomobject]@{ Type = $type; Candidates = @(Get-BylawShortAliasCandidate -Name $name -Type $type -Snapshot $Context.Snapshot) })
    }
    $having = @($known | Where-Object { $_.Candidates.Count -gt 0 })
    if ($having.Count -eq 0) {
        # No type has it: an unknown alias, as under one type.
        return Resolve-BylawUnknownAlias -Field $Field -Context $Context -Candidate "$($Context.Type)/$name" -Description "Field '$name' of '$($Context.Types -join "', '")'"
    }
    $missing = @($known | Where-Object { $_.Candidates.Count -eq 0 } | ForEach-Object { $_.Type })
    # With unknown aliases allowed, a type without the name is taken to have it in a newer snapshot.
    $counted = if ($allowUnknown) { $having } else { @($known) }
    $common = $null
    foreach ($one in $counted) {
        $set = [System.Collections.Generic.HashSet[string]]::new([string[]] $one.Candidates, [System.StringComparer]::OrdinalIgnoreCase)
        if ($null -eq $common) {
            $common = $set
        }
        else {
            $common.IntersectWith($set)
        }
    }
    $shared = @($having[0].Candidates | Where-Object { $common.Contains($_) })

    if ($shared.Count -eq 1) {
        if ($missing.Count -gt 0 -and -not $Field.AllowUnknownAlias) {
            Add-BylawResolutionDiagnostic -Context $Context -Code 'BYL2006' -Severity Warning -Location $Field.Location -Message (
                "Field '$name' is not an alias of '$($missing -join "', '")' in the alias snapshot; using '$($shared[0])' because -AllowUnknownAlias is set."
            )
        }
        return ConvertTo-BylawAliasTypeCasing -Alias $shared[0] -Type $having[0].Type
    }
    if ($shared.Count -gt 1) {
        Add-BylawResolutionDiagnostic -Context $Context -Code 'BYL2021' -Location $Field.Location -Message (
            "Field '$name' matches more than one alias that every type in Resource has: $($shared -join ', '). Use the full alias."
        )
        return ''
    }
    $parts = foreach ($one in $known) {
        if ($one.Candidates.Count -eq 0) {
            "'$($one.Type)' has no such alias"
        }
        else {
            "on '$($one.Type)' it is $(($one.Candidates | ForEach-Object { "'$_'" }) -join ' or ')"
        }
    }
    Add-BylawResolutionDiagnostic -Context $Context -Code 'BYL2021' -Location $Field.Location -Message (
        "Field '$name' isn't an alias that every type in Resource has: $(@($parts) -join '; '). " +
        'Use the full alias of the type it is for, or a Resource block for each type.'
    )
    ''
}

function Get-BylawReservedAliasHint {
    # A property named like a reserved field, such as an extension's own 'type', is reachable only
    # by its full alias, because the short name is the reserved field. When an unknown short name
    # ends in one ('extensions.type'), name that alias. '' when there is none.
    param(
        [Parameter(Mandatory)] [string] $Name,
        [Parameter(Mandatory)] [string] $Type,
        [Parameter(Mandatory)] $Aliases
    )

    # Longest first, so 'identity.type' wins over 'type'.
    foreach ($reserved in ($script:BylawReservedFields | Sort-Object -Property Length -Descending)) {
        if (-not $Name.EndsWith(".$reserved", [System.StringComparison]::OrdinalIgnoreCase)) {
            continue
        }
        $canonical = $null
        if ($Aliases.TryGetValue("$Type/$reserved", [ref] $canonical)) {
            $alias = ConvertTo-BylawAliasTypeCasing -Alias $canonical -Type $Type
            return " Did you mean '$alias'? Field $reserved on its own is the resource's reserved '$reserved' field, so this property needs its full alias."
        }
    }
    ''
}

function ConvertTo-BylawAliasTypeCasing {
    # The alias with its leading segments spelled as in Type, for as long as they match it ignoring
    # case. The last segment is the alias's property path, which keeps the snapshot's spelling.
    param(
        [Parameter(Mandatory)] [string] $Alias,
        [AllowEmptyString()] [string] $Type
    )

    if (-not $Type) {
        return $Alias
    }
    $typeSegments = $Type.Split('/')
    $aliasSegments = $Alias.Split('/')
    $count = [Math]::Min($typeSegments.Count, $aliasSegments.Count - 1)
    for ($i = 0; $i -lt $count; $i++) {
        if (-not [string]::Equals($typeSegments[$i], $aliasSegments[$i], [System.StringComparison]::OrdinalIgnoreCase)) {
            break
        }
        $aliasSegments[$i] = $typeSegments[$i]
    }
    $aliasSegments -join '/'
}

function Get-BylawAliasTypePart {
    # The segments of a full alias before its property path, e.g. 'Microsoft.Insights/diagnosticSettings'
    # for 'Microsoft.Insights/diagnosticSettings/logs[*]'.
    param([Parameter(Mandatory)] [string] $Alias)

    $slash = $Alias.LastIndexOf('/')
    if ($slash -lt 0) {
        return ''
    }
    $Alias.Substring(0, $slash)
}

function Resolve-BylawUnknownAlias {
    # An alias that isn't in the snapshot: allowed by override (per field, or build-wide with a
    # warning), otherwise an error with the closest known names.
    param(
        [Parameter(Mandatory)] [BylawFieldRef] $Field,
        [Parameter(Mandatory)] [pscustomobject] $Context,
        [Parameter(Mandatory)] [string] $Candidate,
        [AllowEmptyCollection()] [string[]] $Suggestions = @(),

        # Replaces the closest-name suggestion when the caller knows better.
        [AllowEmptyString()] [string] $Hint = '',
        [Parameter(Mandatory)] [string] $Description
    )

    if ($Field.AllowUnknownAlias) {
        return $Candidate
    }
    if ($Context.AllowUnknownAlias) {
        Add-BylawResolutionDiagnostic -Context $Context -Code 'BYL2006' -Severity Warning -Location $Field.Location -Message (
            "$Description is not in the alias snapshot; using '$Candidate' because -AllowUnknownAlias is set."
        )
        return $Candidate
    }

    $hint = $Hint
    # An empty list binds as $null.
    if (-not $hint -and @($Suggestions | Where-Object { $_ }).Count -gt 0) {
        $closest = Get-BylawClosestMatch -Value $Field.Name -Candidates $Suggestions
        if ($closest) {
            $hint = " Did you mean '$closest'?"
        }
    }
    # Under a limited cache, which snapshot it looked in, since part of it is the bundled one (ADR-0008).
    $where = if ($Context.Snapshot.Description -ne $Context.Snapshot.Path) { " ($($Context.Snapshot.Description))" } else { '' }
    Add-BylawResolutionDiagnostic -Context $Context -Code 'BYL2001' -Location $Field.Location -Message (
        "$Description is not in the alias snapshot$where.$hint Use Field <name> -AllowUnknownAlias if the alias is newer than the snapshot, or refresh it with Update-BylawAliasCache."
    )
    ''
}

function Get-BylawTagFieldName {
    # The field name for Tag (ADR-0020): tags['name'], or for a parameter the form Azure's built-in
    # tag policies use, [concat('tags[', parameters('tagName'), ']')]. An undeclared parameter
    # gives '', and validation reports it.
    param([Parameter(Mandatory)] [BylawFieldRef] $Field, [Parameter(Mandatory)] [BylawPolicy] $Policy)

    if ($Field.TagName -isnot [BylawParamRef]) {
        return "tags['$($Field.TagName.Value)']"
    }
    $parameter = $Policy.FindParameter($Field.TagName.Name)
    if ($null -eq $parameter) {
        return ''
    }
    $jsonName = Get-BylawParameterJsonName -Name $parameter.Name -JsonName $parameter.JsonName
    "[concat('tags[', parameters('$jsonName'), ']')]"
}

function Get-BylawReservedField {
    # Canonical reserved field name, or '' when Name is not a reserved field.
    param([Parameter(Mandatory)] [string] $Name)

    foreach ($reserved in $script:BylawReservedFields) {
        if ([string]::Equals($reserved, $Name, [System.StringComparison]::OrdinalIgnoreCase)) {
            return $reserved
        }
    }
    # tags['name'], tags[name] and tags.name keep the tag name exactly as written.
    if ($Name -match '^(?i:tags)(?<rest>\[.+\]|\..+)$') {
        return 'tags' + $Matches.rest
    }
    ''
}

function Add-BylawResolutionDiagnostic {
    param(
        [Parameter(Mandatory)] [pscustomobject] $Context,
        [Parameter(Mandatory)] [string] $Code,
        [Parameter(Mandatory)] [string] $Message,
        [BylawSourceLocation] $Location,
        [BylawSeverity] $Severity = [BylawSeverity]::Error
    )
    $Context.Diagnostics.Add([BylawDiagnostic]::new($Severity, $Code, $Message, $Location))
}
