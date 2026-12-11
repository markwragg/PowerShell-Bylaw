# Argument completion for keywords and the alias commands (ADR-0057).
#
# Keywords are private functions that exist only while a Policy block runs (ADR-0005), so PowerShell
# can't bind their parameters while someone is editing. A native completer is looked up by command
# name alone, so one is registered for every keyword name. It is given the command's syntax tree and
# works out the parameter being completed itself, from the keyword's parameter metadata, and the
# context, such as the resource type, by walking up the tree. Nothing in the file is run.
#
# When there is nothing to offer, the completer returns one empty string on PowerShell 7.7 and
# later, which stops PowerShell offering file names, which mean nothing for a keyword argument.
# Earlier versions don't know that answer: they fail the whole completion with "completionText is
# null". There the completer returns nothing, and PowerShell falls back to file names.

# Where completion reads aliases and roles, instead of the user cache or the bundled data. For tests.
$script:BylawCompletionAliasCachePath = $null
$script:BylawCompletionRoleCachePath = $null

# Whether one empty string tells PowerShell there is nothing to offer (from 7.7).
$script:BylawCompletionCanSayNothing = $PSVersionTable.PSVersion -ge [version] '7.7'

# Literal values that keyword parameters take, as Bylaw's examples write them.
$script:BylawCompletionValues = @{
    'Effect.Value'                     = { $script:BylawSupportedEffects }
    'Manual.DefaultState'              = { $script:BylawManualDefaultStates.Keys }
    'DenyAction.Action'                = { $script:BylawDenyActionNames }
    'DenyAction.CascadeBehavior'       = { $script:BylawCascadeBehaviors }
    'Modify.ConflictEffect'            = { $script:BylawConflictEffects }
    'AuditIfNotExists.ExistenceScope'  = { $script:BylawExistenceScopes }
    'DeployIfNotExists.ExistenceScope' = { $script:BylawExistenceScopes }
    'Parameter.Type'                   = { $script:BylawParameterTypes }
}

function Register-BylawArgumentCompleter {
    # Registers the keyword completers and the alias commands' completers. Called once at import.
    $native = {
        param($WordToComplete, $CommandAst, $CursorPosition)
        Get-BylawKeywordCompletion -WordToComplete $WordToComplete -CommandAst $CommandAst -CursorPosition $CursorPosition
    }
    Register-ArgumentCompleter -Native -CommandName $script:BylawKeywordNames -ScriptBlock $native

    $resourceType = {
        # The word to complete is the third argument: command, parameter, word, syntax tree.
        Get-BylawCommandCompletion -Kind ResourceType -WordToComplete $args[2]
    }
    Register-ArgumentCompleter -CommandName 'Get-BylawAlias', 'Update-BylawAliasCache' -ParameterName 'ResourceType' -ScriptBlock $resourceType

    $namespace = {
        # The word to complete is the third argument: command, parameter, word, syntax tree.
        Get-BylawCommandCompletion -Kind Namespace -WordToComplete $args[2]
    }
    Register-ArgumentCompleter -CommandName 'Update-BylawAliasCache' -ParameterName 'Namespace' -ScriptBlock $namespace
}

function Get-BylawCommandCompletion {
    # Resource types or namespaces from the alias snapshot, for the exported alias commands.
    param(
        [Parameter(Mandatory)] [ValidateSet('ResourceType', 'Namespace')] [string] $Kind,
        [AllowEmptyString()] [string] $WordToComplete
    )
    try {
        $word = Split-BylawCompletionWord -Word $WordToComplete
        $snapshot = Get-BylawCompletionSnapshot
        $names = if ($Kind -eq 'ResourceType') {
            $snapshot.GetTypeNames()
        }
        else {
            $snapshot.GetTypeNames() | ForEach-Object { $_.Split('/')[0] } | Sort-Object -Unique -Culture ([cultureinfo]::InvariantCulture)
        }
        $results = @(ConvertTo-BylawCompletionResult -Candidates $names -Word $word -Quote:($Kind -eq 'ResourceType'))
        if ($results.Count -gt 0) {
            return $results
        }
    }
    catch {
        Write-Verbose "Bylaw: no completion: $($_.Exception.Message)"
    }
    Get-BylawCompletionNothing
}

function Get-BylawKeywordCompletion {
    # What a keyword's argument at the cursor can be, as CompletionResults, or one empty string when
    # Bylaw has nothing to offer there.
    param(
        [AllowEmptyString()] [string] $WordToComplete,
        [Parameter(Mandatory)] [System.Management.Automation.Language.CommandAst] $CommandAst,
        [int] $CursorPosition
    )
    try {
        $results = @(Get-BylawKeywordCandidate -WordToComplete $WordToComplete -CommandAst $CommandAst -CursorPosition $CursorPosition)
        if ($results.Count -gt 0) {
            return $results
        }
    }
    catch {
        Write-Verbose "Bylaw: no completion: $($_.Exception.Message)"
    }
    Get-BylawCompletionNothing
}

function Get-BylawKeywordCandidate {
    param(
        [AllowEmptyString()] [string] $WordToComplete,
        [Parameter(Mandatory)] [System.Management.Automation.Language.CommandAst] $CommandAst,
        [int] $CursorPosition
    )

    $keyword = $script:BylawKeywordNames | Where-Object { $_ -eq $CommandAst.GetCommandName() } | Select-Object -First 1
    if (-not $keyword) {
        return
    }
    $binding = Get-BylawCompletionBinding -CommandAst $CommandAst -CursorPosition $CursorPosition -Command (Get-Command -Name $keyword -CommandType Function)
    if (-not $binding.Target) {
        return
    }
    $word = Split-BylawCompletionWord -Word $WordToComplete

    $values = $script:BylawCompletionValues["$keyword.$($binding.Target)"]
    if ($values) {
        $candidates = @(& $values | ForEach-Object { ConvertTo-BylawCompletionCase -Value ([string] $_) })
        return ConvertTo-BylawCompletionResult -Candidates $candidates -Word $word
    }

    switch ("$keyword.$($binding.Target)") {
        { $_ -in 'Resource.Type', 'AuditIfNotExists.Type', 'DeployIfNotExists.Type' } {
            return ConvertTo-BylawCompletionResult -Candidates (Get-BylawCompletionSnapshot).GetTypeNames() -Word $word -Quote
        }
        { $_ -in 'Modify.Role', 'AuditIfNotExists.Role', 'DeployIfNotExists.Role' } {
            $path = if ($script:BylawCompletionRoleCachePath) { $script:BylawCompletionRoleCachePath } else { Resolve-BylawRoleMapPath }
            $roles = @((Read-BylawRoleMapData -Path $path).Roles.Keys | Sort-Object -Culture ([cultureinfo]::InvariantCulture))
            return ConvertTo-BylawCompletionResult -Candidates $roles -Word $word -Quote
        }
        'Caller.Name' {
            return ConvertTo-BylawCompletionResult -Candidates $script:BylawCallerNames -Word $word
        }
        'Caller.Claim' {
            # Azure reads these names in their exact casing (ADR-0044).
            return ConvertTo-BylawCompletionResult -Candidates $script:BylawCallerAcceptedClaims -Word $word -Quote
        }
        { $_ -in 'Must.Be', 'Must.BeIn' } {
            # After Caller Type, the types Learn documents (ADR-0044).
            if ((Get-BylawCompletionPipedCaller -CommandAst $CommandAst) -eq 'Type') {
                return ConvertTo-BylawCompletionResult -Candidates $script:BylawCallerTypes -Word $word -Quote
            }
        }
        'PolicyDefinition.Id' {
            return Get-BylawCompletionBuiltIn -Word $word
        }
        'Param.Name' {
            return ConvertTo-BylawCompletionResult -Candidates (Get-BylawCompletionParameterName -CommandAst $CommandAst) -Word $word
        }
        { $_ -in 'Field.Name', 'Each.Path', 'Count.Path' } {
            $kind = if ($keyword -eq 'Field') { 'Field' } else { $keyword }
            $fields = Get-BylawCompletionField -CommandAst $CommandAst -Kind $kind -ResourceField:($binding.Bound.ContainsKey('Resource'))
            if ($null -eq $fields) {
                return
            }
            return ConvertTo-BylawCompletionResult -Candidates $fields.Names -Word $word -ToolTips $fields.ToolTips
        }
    }
}

function Get-BylawCompletionPipedCaller {
    # The name given to a Caller piped into this command, such as Type in Caller Type | Must, or
    # $null when the command before it in the pipeline isn't Caller.
    param([Parameter(Mandatory)] [System.Management.Automation.Language.CommandAst] $CommandAst)

    $pipeline = $CommandAst.Parent
    if ($pipeline -isnot [System.Management.Automation.Language.PipelineAst]) {
        return $null
    }
    $index = $pipeline.PipelineElements.IndexOf($CommandAst)
    if ($index -lt 1) {
        return $null
    }
    $previous = $pipeline.PipelineElements[$index - 1]
    if ($previous -isnot [System.Management.Automation.Language.CommandAst] -or $previous.GetCommandName() -ne 'Caller' -or $previous.CommandElements.Count -lt 2) {
        return $null
    }
    $name = $previous.CommandElements[1]
    if ($name -is [System.Management.Automation.Language.StringConstantExpressionAst]) {
        return $name.Value
    }
    $null
}

function Get-BylawCompletionBinding {
    # Binds a command's elements before the cursor to its parameters, as PowerShell would: a named
    # parameter takes the next element unless it is a switch or given as -Name:value, and the rest
    # take the positional parameters in order. Returns @{ Bound = parameter -> element; Target =
    # the parameter the cursor is in, or $null }.
    param(
        [Parameter(Mandatory)] [System.Management.Automation.Language.CommandAst] $CommandAst,
        [int] $CursorPosition,
        [Parameter(Mandatory)] [System.Management.Automation.CommandInfo] $Command
    )

    $parameters = $Command.Parameters.Values | Where-Object { $_.Name -notin [System.Management.Automation.PSCmdlet]::CommonParameters }
    $positional = [System.Collections.Generic.List[string]]::new()
    foreach ($parameter in $parameters | Sort-Object { ($_.ParameterSets.PSBase.Values | Select-Object -First 1).Position }) {
        $position = ($parameter.ParameterSets.PSBase.Values | Select-Object -First 1).Position
        if ($position -ge 0) {
            $positional.Add($parameter.Name)
        }
    }

    $bound = @{}
    $pending = $null
    $elements = $CommandAst.CommandElements
    for ($index = 1; $index -lt $elements.Count; $index++) {
        $element = $elements[$index]
        $extent = $element.Extent
        $atCursor = $extent.StartOffset -le $CursorPosition -and $CursorPosition -le $extent.EndOffset
        if (-not $atCursor -and $extent.StartOffset -gt $CursorPosition) {
            break
        }
        if ($element -is [System.Management.Automation.Language.CommandParameterAst]) {
            if ($atCursor -and $null -eq $element.Argument) {
                # A parameter name: Bylaw doesn't complete those (ADR-0057).
                return @{ Bound = $bound; Target = $null }
            }
            $name = Resolve-BylawCompletionParameterName -Parameters $parameters -Name $element.ParameterName
            $pending = $null
            if ($null -ne $element.Argument) {
                if ($name) {
                    $bound[$name] = $element.Argument
                }
                if ($atCursor) {
                    return @{ Bound = $bound; Target = $name }
                }
                continue
            }
            $isSwitch = $name -and $Command.Parameters[$name].ParameterType -eq [switch]
            if ($name -and $isSwitch) {
                $bound[$name] = $element
            }
            elseif ($name) {
                $pending = $name
            }
            continue
        }
        $name = if ($pending) { $pending } else { $positional | Where-Object { -not $bound.ContainsKey($_) } | Select-Object -First 1 }
        $pending = $null
        if ($atCursor) {
            return @{ Bound = $bound; Target = $name }
        }
        if ($name) {
            $bound[$name] = $element
        }
    }
    # The cursor is in the space after the elements before it: a new argument.
    $target = if ($pending) { $pending } else { $positional | Where-Object { -not $bound.ContainsKey($_) } | Select-Object -First 1 }
    @{ Bound = $bound; Target = $target }
}

function Resolve-BylawCompletionParameterName {
    # A parameter's full name from what was typed: the name, an alias, or a unique prefix.
    param([Parameter(Mandatory)] [object[]] $Parameters, [Parameter(Mandatory)] [string] $Name)

    $exact = $Parameters | Where-Object { $_.Name -eq $Name -or $_.Aliases -contains $Name } | Select-Object -First 1
    if ($exact) {
        return $exact.Name
    }
    $prefixed = @($Parameters | Where-Object { $_.Name.StartsWith($Name, [System.StringComparison]::OrdinalIgnoreCase) })
    if ($prefixed.Count -eq 1) {
        return $prefixed[0].Name
    }
    $null
}

function Get-BylawCompletionSnapshot {
    $path = if ($script:BylawCompletionAliasCachePath) { $script:BylawCompletionAliasCachePath } else { Resolve-BylawAliasSnapshotPath }
    Get-BylawAliasSnapshot -Path $path
}

function Get-BylawCompletionLiteral {
    # The strings an argument holds when it is written out, such as 'a' or 'a', 'b', or $null when
    # it isn't, such as a variable: completion never runs anything.
    param([AllowNull()] [System.Management.Automation.Language.Ast] $Ast)

    if ($Ast -is [System.Management.Automation.Language.StringConstantExpressionAst]) {
        return , @($Ast.Value)
    }
    if ($Ast -is [System.Management.Automation.Language.ArrayLiteralAst]) {
        $values = foreach ($element in $Ast.Elements) {
            if ($element -isnot [System.Management.Automation.Language.StringConstantExpressionAst]) {
                return $null
            }
            $element.Value
        }
        return , @($values)
    }
    $null
}

function Get-BylawCompletionArgument {
    # The element bound to a parameter of an enclosing keyword, and whether the command at the
    # cursor is inside it.
    param(
        [Parameter(Mandatory)] [System.Management.Automation.Language.CommandAst] $Keyword,
        [Parameter(Mandatory)] [string] $Parameter
    )
    $command = Get-Command -Name $Keyword.GetCommandName() -CommandType Function -ErrorAction SilentlyContinue
    if (-not $command) {
        return $null
    }
    # A cursor past the end, so every element is bound.
    $binding = Get-BylawCompletionBinding -CommandAst $Keyword -CursorPosition ([int]::MaxValue) -Command $command
    $binding.Bound[$Parameter]
}

function Test-BylawCompletionInside {
    param([AllowNull()] [System.Management.Automation.Language.Ast] $Outer, [Parameter(Mandatory)] [System.Management.Automation.Language.Ast] $Inner)
    $null -ne $Outer -and $Outer.Extent.StartOffset -le $Inner.Extent.StartOffset -and $Inner.Extent.EndOffset -le $Outer.Extent.EndOffset
}

function Get-BylawCompletionField {
    # The field names Field, Each or Count can take at the command, for the type in context, as
    # @{ Names; ToolTips }; $null when the type can't be told without running the file.
    #   Field: names without [*], and reserved fields outside an array; in Modify and Append, one [*].
    #   Each: an array one level down, ending in [*]. Count: an array at any depth.
    param(
        [Parameter(Mandatory)] [System.Management.Automation.Language.CommandAst] $CommandAst,
        [Parameter(Mandatory)] [ValidateSet('Field', 'Each', 'Count')] [string] $Kind,
        # Field -Resource: a field of the resource, not of the element (ADR-0032).
        [switch] $ResourceField
    )

    # Walk up to what fields resolve against, collecting the arrays on the way, innermost first.
    $arrays = [System.Collections.Generic.List[string]]::new()
    $types = $null
    $anyType = $false
    $operation = $false
    $node = $CommandAst.Parent
    while ($null -ne $node -and $null -eq $types) {
        if ($node -is [System.Management.Automation.Language.CommandAst]) {
            $name = $node.GetCommandName()
            switch ($name) {
                'Each' {
                    if (-not $ResourceField) {
                        $path = Get-BylawCompletionLiteral -Ast (Get-BylawCompletionArgument -Keyword $node -Parameter 'Path')
                        if ($null -eq $path -or $path.Count -ne 1) {
                            return $null
                        }
                        $arrays.Add($path[0])
                    }
                }
                'Count' {
                    $where = Get-BylawCompletionArgument -Keyword $node -Parameter 'Where'
                    $pathAst = Get-BylawCompletionArgument -Keyword $node -Parameter 'Path'
                    if (-not $ResourceField -and $null -ne $pathAst -and (Test-BylawCompletionInside -Outer $where -Inner $CommandAst)) {
                        $path = Get-BylawCompletionLiteral -Ast $pathAst
                        if ($null -eq $path -or $path.Count -ne 1) {
                            return $null
                        }
                        $arrays.Add($path[0])
                    }
                }
                { $_ -in 'AuditIfNotExists', 'DeployIfNotExists' } {
                    $types = Get-BylawCompletionLiteral -Ast (Get-BylawCompletionArgument -Keyword $node -Parameter 'Type')
                    if ($null -eq $types) {
                        return $null
                    }
                }
                'Resource' {
                    $types = Get-BylawCompletionLiteral -Ast (Get-BylawCompletionArgument -Keyword $node -Parameter 'Type')
                    if ($null -eq $types) {
                        return $null
                    }
                }
                { $_ -in 'Modify', 'Append' } {
                    # The effect's fields resolve against every Resource block's types (ADR-0055).
                    $operation = $true
                    $policy = $node.Parent
                    while ($null -ne $policy -and -not ($policy -is [System.Management.Automation.Language.CommandAst] -and $policy.GetCommandName() -eq 'Policy')) {
                        $policy = $policy.Parent
                    }
                    if ($null -eq $policy) {
                        return $null
                    }
                    $types = [System.Collections.Generic.List[string]]::new()
                    $resources = $policy.FindAll({
                            param($ast)
                            $ast -is [System.Management.Automation.Language.CommandAst] -and $ast.GetCommandName() -eq 'Resource'
                        }, $true)
                    foreach ($resource in $resources) {
                        $resourceTypes = Get-BylawCompletionLiteral -Ast (Get-BylawCompletionArgument -Keyword $resource -Parameter 'Type')
                        if ($null -eq $resourceTypes) {
                            return $null
                        }
                        $types.AddRange([string[]] $resourceTypes)
                    }
                }
                'Policy' {
                    return $null
                }
            }
        }
        $node = $node.Parent
    }
    if ($null -eq $types) {
        return $null
    }
    $types = @($types | Select-Object -Unique)
    if ($types -contains '*') {
        $anyType = $true
    }

    $snapshot = Get-BylawCompletionSnapshot
    $arrays.Reverse()
    # The names each type offers, intersected: a short name must resolve in every type (ADR-0055).
    $shared = $null
    $toolTips = @{}
    foreach ($type in @(if (-not $anyType) { $types })) {
        $canonical = $snapshot.GetTypeName($type)
        if (-not $canonical) {
            return $null
        }
        $names = Get-BylawCompletionTypeField -Snapshot $snapshot -Type $canonical -Arrays $arrays -Kind $Kind -Operation:$operation -ToolTips $toolTips
        if ($null -eq $names) {
            return $null
        }
        $set = [System.Collections.Generic.HashSet[string]]::new([string[]] @($names), [System.StringComparer]::OrdinalIgnoreCase)
        if ($null -eq $shared) {
            $shared = $set
        }
        else {
            $shared.IntersectWith($set)
        }
    }
    $result = [System.Collections.Generic.List[string]]::new()
    if ($null -ne $shared) {
        $result.AddRange([string[]] @($shared | Sort-Object -Culture ([cultureinfo]::InvariantCulture)))
    }
    if ($Kind -eq 'Field' -and $arrays.Count -eq 0) {
        foreach ($reserved in $script:BylawReservedFields) {
            $result.Add($reserved)
            $toolTips[$reserved] = "$reserved (a field every resource has)"
        }
    }
    @{ Names = $result.ToArray(); ToolTips = $toolTips }
}

function Get-BylawCompletionTypeField {
    # One type's field names inside the arrays given, outermost first, or $null when an array isn't
    # one of the type's aliases.
    param(
        [Parameter(Mandatory)] [BylawAliasSnapshot] $Snapshot,
        [Parameter(Mandatory)] [string] $Type,
        [AllowEmptyCollection()] [System.Collections.Generic.List[string]] $Arrays,
        [Parameter(Mandatory)] [string] $Kind,
        [switch] $Operation,
        [Parameter(Mandatory)] [hashtable] $ToolTips
    )

    # Each alias by the name Field takes under Resource '<type>' (ADR-0008).
    $prefix = "$Type/"
    $byName = [System.Collections.Generic.Dictionary[string, string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($alias in $Snapshot.GetAliases($Type).Values) {
        $name = if ($alias.StartsWith($prefix, [System.StringComparison]::OrdinalIgnoreCase)) { $alias.Substring($prefix.Length) } else { $alias }
        $byName[$name] = $alias
    }

    # Inside arrays, names are relative to the innermost one's alias.
    $base = $null
    foreach ($array in $Arrays) {
        $candidate = if ($null -eq $base) { $array } else { "$base.$array" }
        if (-not $byName.ContainsKey($candidate)) {
            return $null
        }
        $base = $candidate
    }

    $names = foreach ($entry in $byName.GetEnumerator()) {
        $name = $entry.Key
        if ($null -ne $base) {
            if (-not $name.StartsWith("$base.", [System.StringComparison]::OrdinalIgnoreCase)) {
                continue
            }
            $name = $name.Substring($base.Length + 1)
        }
        $levels = ([regex]::Matches($name, '\[\*\]')).Count
        $keep = switch ($Kind) {
            'Field' { if ($Operation) { $levels -le 1 } else { $levels -eq 0 } }
            'Each' { $levels -eq 1 -and $name.EndsWith('[*]') }
            'Count' { $levels -ge 1 -and $name.EndsWith('[*]') }
        }
        if ($keep) {
            $ToolTips[$name] = $entry.Value
            $name
        }
    }
    # Kept as a list when empty, so the caller can tell it from an array that isn't the type's.
    , @($names)
}

function Get-BylawCompletionParameterName {
    # The parameters the enclosing Policy or Initiative declares with Parameter 'name'.
    param([Parameter(Mandatory)] [System.Management.Automation.Language.CommandAst] $CommandAst)

    $root = $CommandAst.Parent
    while ($null -ne $root -and -not ($root -is [System.Management.Automation.Language.CommandAst] -and $root.GetCommandName() -in 'Policy', 'Initiative')) {
        $root = $root.Parent
    }
    if ($null -eq $root) {
        return
    }
    $declared = $root.FindAll({
            param($ast)
            $ast -is [System.Management.Automation.Language.CommandAst] -and $ast.GetCommandName() -eq 'Parameter'
        }, $true)
    $names = foreach ($parameter in $declared) {
        $nameAst = Get-BylawCompletionArgument -Keyword $parameter -Parameter 'Name'
        $literal = Get-BylawCompletionLiteral -Ast $nameAst
        if ($null -ne $literal -and $literal.Count -eq 1) {
            $literal[0]
        }
        elseif ($nameAst -is [System.Management.Automation.Language.HashtableAst]) {
            # Parameter @{ Name = 'x'; ... } (ADR-0021).
            foreach ($pair in $nameAst.KeyValuePairs) {
                if ($pair.Item1 -is [System.Management.Automation.Language.StringConstantExpressionAst] -and $pair.Item1.Value -eq 'Name') {
                    $value = $pair.Item2
                    if ($value -is [System.Management.Automation.Language.PipelineAst]) {
                        $value = $value.GetPureExpression()
                    }
                    $nested = Get-BylawCompletionLiteral -Ast $value
                    if ($null -ne $nested -and $nested.Count -eq 1) {
                        $nested[0]
                    }
                }
            }
        }
    }
    @($names | Select-Object -Unique)
}

function Get-BylawCompletionBuiltIn {
    # Built-in policies for PolicyDefinition -Id (ADR-0058): those whose display name contains what
    # was typed, or whose name starts with it, leaving out deprecated ones. Each is the quoted GUID
    # with its display name in a comment after it: PowerShell Editor Services filters completions
    # by the text they insert, so without the name, typing part of it would hide every match.
    param([Parameter(Mandatory)] [hashtable] $Word)

    $snapshot = Get-BylawBuiltInSnapshot
    if (-not $snapshot) {
        return
    }
    $typed = $Word.Text
    $found = foreach ($entry in $snapshot.Policies.GetEnumerator()) {
        $policy = $entry.Value
        if ($policy['deprecated'] -eq $true) {
            continue
        }
        $displayName = [string] $policy['displayName']
        if (-not $typed -or $displayName.IndexOf($typed, [System.StringComparison]::OrdinalIgnoreCase) -ge 0 -or $entry.Key.StartsWith($typed, [System.StringComparison]::OrdinalIgnoreCase)) {
            [pscustomobject]@{ Name = [string] $entry.Key; DisplayName = $displayName; Policy = $policy }
        }
    }
    foreach ($match in @($found | Sort-Object -Property DisplayName, Name -Culture ([cultureinfo]::InvariantCulture))) {
        $policy = $match.Policy
        $comment = $match.DisplayName.Replace('#>', '# >')
        $id = if ($Word.Quote -eq '"') { """$($match.Name)""" } else { "'$($match.Name)'" }
        $state = @(
            "version $($policy['version'])"
            if (@($policy['effects']).Count) { @($policy['effects']) -join ', ' }
            if ($policy['preview'] -eq $true) { 'preview' }
        ) -join " $([char]0x00B7) "
        $toolTip = "$($match.DisplayName)`n$($match.Name) $([char]0x00B7) $state"
        [System.Management.Automation.CompletionResult]::new("$id <# $comment #>", $match.DisplayName, [System.Management.Automation.CompletionResultType]::ParameterValue, $toolTip)
    }
}
function Split-BylawCompletionWord {
    # What has been typed, without an opening quote, and the quote, so a completion keeps it.
    param([AllowEmptyString()] [AllowNull()] [string] $Word)

    $quote = ''
    $text = [string] $Word
    if ($text.Length -gt 0 -and $text[0] -in "'", '"') {
        $quote = [string] $text[0]
        $text = $text.Substring(1)
        if ($text.EndsWith($quote)) {
            $text = $text.Substring(0, $text.Length - 1)
        }
    }
    @{ Text = $text; Quote = $quote }
}

function ConvertTo-BylawCompletionCase {
    # A value as the examples write it: 'deny' as Deny.
    param([Parameter(Mandatory)] [string] $Value)
    $Value.Substring(0, 1).ToUpperInvariant() + $Value.Substring(1)
}

function ConvertTo-BylawCompletionResult {
    # CompletionResults for the candidates that start with what was typed, ignoring case. -Quote
    # puts each in single quotes, as Bylaw's examples write resource types and role names; the rest
    # are quoted only when PowerShell needs it, or when the author started with a quote.
    param(
        [AllowEmptyCollection()] [AllowNull()] [string[]] $Candidates,
        [Parameter(Mandatory)] [hashtable] $Word,
        [switch] $Quote,
        [hashtable] $ToolTips = @{}
    )

    foreach ($candidate in $Candidates) {
        if (-not $candidate -or -not $candidate.StartsWith($Word.Text, [System.StringComparison]::OrdinalIgnoreCase)) {
            continue
        }
        $quoteWith = $Word.Quote
        if (-not $quoteWith -and ($Quote -or $candidate -notmatch '^[\w.\[\]*/-]+$' -or $candidate.StartsWith('-'))) {
            $quoteWith = "'"
        }
        $text = if ($quoteWith -eq "'") {
            ConvertTo-BylawSourceString -Text $candidate
        }
        elseif ($quoteWith) {
            # PowerShell reads the curly double quotes U+201C to U+201E as " too.
            '"' + ($candidate -replace '([`"$\u201C\u201D\u201E])', '`$1') + '"'
        }
        else {
            $candidate
        }
        $toolTip = if ($ToolTips.ContainsKey($candidate) -and $ToolTips[$candidate]) { $ToolTips[$candidate] } else { $candidate }
        [System.Management.Automation.CompletionResult]::new($text, $candidate, [System.Management.Automation.CompletionResultType]::ParameterValue, $toolTip)
    }
}

function Get-BylawCompletionNothing {
    # What a completer returns when it has nothing to offer: one empty string where PowerShell reads
    # that as nothing, and no output where it would fail on it.
    if ($script:BylawCompletionCanSayNothing) {
        ''
    }
}
