# Keyword host: front-end state, keyword scoping and diagnostics (ADR-0005).
#
# Inner keywords are private module functions. While a Policy block runs, they are defined in a
# fresh scope of the *caller's* session state, and the Policy body is dot-sourced into that scope.
# When the scope ends (normally or by exception) the keywords disappear with it, so nothing leaks.
#
# This needs a module-created scriptblock rebound to the caller's session state, which PowerShell
# only exposes through the internal ScriptBlock.SessionStateInternal property (Pester relies on the
# same property). tests/Unit/Keywords/KeywordHost.Tests.ps1 fails loudly if it ever disappears.

$script:BylawKeywordNames = @(
    'Properties', 'Parameter', 'Resource', 'When', 'Require', 'Each', 'AnyOf', 'AllOf',
    'Field', 'Element', 'Tag', 'ResourceGroupTag', 'Must', 'Effect', 'Param', 'Arm',
    'Modify', 'AddOrReplace', 'Add', 'Remove', 'DenyAction', 'Manual', 'Append', 'AuditIfNotExists',
    'DeployIfNotExists', 'Deployment', 'KeyVaultSecret', 'Count', 'Current', 'PolicyDefinition', 'DefinitionGroup', 'Condition',
    'Kubernetes', 'AddToNetworkGroup', 'Caller'
)

# Keywords that set the effect. A policy has exactly one (ADR-0017).
$script:BylawEffectKeywordNames = @('Effect', 'Modify', 'Append', 'DenyAction', 'Manual', 'AuditIfNotExists', 'DeployIfNotExists', 'Kubernetes', 'AddToNetworkGroup')

# Group keywords (ADR-0026). Keywords inside a group follow the rules of the block the group is in.
$script:BylawGroupKeywords = @('AnyOf', 'AllOf')

$script:BylawSessionStateProperty = [scriptblock].GetProperty(
    'SessionStateInternal',
    [System.Reflection.BindingFlags] 'NonPublic, Instance'
)

# Defines the keywords in its own scope, makes errors terminating so the Policy can report them as
# diagnostics, then dot-sources the body into the same scope. Variable names are prefixed to avoid
# colliding with the author's variables. Kept as a syntax tree, so each Policy gets a new script
# block from it without evaluating a string (ADR-0047).
$script:BylawWrapperAst = {
    param($__bylawDefinitions, $__bylawBody)
    foreach ($__bylawEntry in $__bylawDefinitions.GetEnumerator()) {
        Microsoft.PowerShell.Management\Set-Item -LiteralPath ('function:local:' + $__bylawEntry.Key) -Value $__bylawEntry.Value
    }
    $ErrorActionPreference = 'Stop'
    $null = . $__bylawBody
}.Ast

$script:BylawKeywordDefinitions = $null

function Reset-BylawFrontEnd {
    # Clears collected policies, diagnostics and the keyword frame stack. -ProjectRoot is given in
    # restricted mode: keywords read files only under it (ADR-0047). -Compiling marks a compile
    # runspace, where Policy and Initiative collect for the build; without it, a block run from a
    # .bylaw.ps1 file builds the file (ADR-0062).
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Resets in-memory module state only.')]
    param([string] $ProjectRoot, [switch] $Compiling)

    $script:BylawProjectRoot = $ProjectRoot
    $script:BylawCompiling = $Compiling.IsPresent
    # The file run a direct run last built, so its later blocks don't build it again (ADR-0062).
    $script:BylawDirectRun = $null
    $script:BylawCollectedPolicies = [System.Collections.Generic.List[object]]::new()
    $script:BylawCollectedInitiatives = [System.Collections.Generic.List[object]]::new()
    $script:BylawDiagnostics = [System.Collections.Generic.List[object]]::new()
    $script:BylawFrames = [System.Collections.Generic.List[object]]::new()
}

function Get-BylawCollectedPolicy {
    $script:BylawCollectedPolicies.ToArray()
}

function Get-BylawCollectedInitiative {
    $script:BylawCollectedInitiatives.ToArray()
}

function Get-BylawFrontEndDiagnostic {
    $script:BylawDiagnostics.ToArray()
}

function Add-BylawDiagnostic {
    param(
        [Parameter(Mandatory)] [BylawSeverity] $Severity,
        [Parameter(Mandatory)] [string] $Code,
        [Parameter(Mandatory)] [string] $Message,
        [BylawSourceLocation] $Location
    )
    $script:BylawDiagnostics.Add([BylawDiagnostic]::new($Severity, $Code, $Message, $Location))
}

function Get-BylawCurrentFrame {
    if ($script:BylawFrames.Count -eq 0) {
        return $null
    }
    $script:BylawFrames[$script:BylawFrames.Count - 1]
}

function Enter-BylawFrame {
    param(
        [Parameter(Mandatory)] [string] $Keyword,
        [Parameter(Mandatory)] [BylawNode] $Node
    )
    $frame = [BylawFrame]::new($Keyword, $Node)
    $script:BylawFrames.Add($frame)
    $frame
}

function Exit-BylawFrame {
    # Pops the given frame and reports any Field that was never piped to Must (or, in Modify, to an
    # operation).
    param([Parameter(Mandatory)] [BylawFrame] $Frame)

    $index = $script:BylawFrames.LastIndexOf($Frame)
    if ($index -ge 0) {
        $script:BylawFrames.RemoveRange($index, $script:BylawFrames.Count - $index)
    }
    foreach ($field in $Frame.PendingFields) {
        $message = if ($field -is [BylawCount]) {
            "'{0}' is not piped to Must. A count is a number to test, e.g. {0} | Must -BeGreaterThan 0" -f $field
        }
        elseif ($field -is [BylawCaller]) {
            "'{0}' is not piped to Must. A claim of the caller is only tested, never used as a value, e.g. {0} | Must -BeIn (Param AllowedValues) (ADR-0044)." -f $field
        }
        elseif ($Frame.Keyword -eq 'Modify') {
            "Field '{0}' is not piped to an operation. Write: {0} | AddOrReplace ..., | Add ... or | Remove" -f $field
        }
        elseif ($Frame.Keyword -eq 'Append') {
            "Field '{0}' is not piped to Add. Write: {0} | Add ..." -f $field
        }
        else {
            "Field '{0}' is not piped to Must. Write: Field {0} | Must ..." -f $field
        }
        Add-BylawDiagnostic -Severity Error -Code 'BYL1007' -Location $field.Location -Message $message
    }
}

function Remove-BylawPendingField {
    # Forgets a field reference that was used, so Exit-BylawFrame doesn't also report it as
    # "not piped to Must".
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Changes in-memory front-end state only.')]
    # A Field, Tag, Element, or a Count (ADR-0032).
    param([Parameter(Mandatory)] [object] $Field)

    foreach ($frame in $script:BylawFrames) {
        $null = $frame.PendingFields.Remove($Field)
    }
}

function Test-BylawParent {
    # Returns the current frame when the keyword is used inside one of the allowed parents;
    # otherwise records a diagnostic and returns $null.
    param(
        [Parameter(Mandatory)] [string] $Keyword,
        [Parameter(Mandatory)] [string[]] $Allowed,
        [BylawSourceLocation] $Location
    )
    $frame = Get-BylawCurrentFrame
    if ($null -eq $frame) {
        Add-BylawDiagnostic -Severity Error -Code 'BYL1001' -Location $Location -Message (
            "'$Keyword' can only be used inside a Policy block."
        )
        return $null
    }
    if ($Allowed -notcontains $frame.Keyword) {
        $where = ($Allowed | ForEach-Object { "'$_'" }) -join ' or '
        Add-BylawDiagnostic -Severity Error -Code 'BYL1002' -Location $Location -Message (
            "'$Keyword' cannot be used inside '$($frame.Keyword)'. It must be directly inside $where."
        )
        return $null
    }
    $frame
}

function Resolve-BylawOptionTable {
    # A keyword's options in the hashtable form (ADR-0021, ADR-0033): Keyword 'name' @{ Key = ... },
    # or Keyword @{ Name = 'name'; Key = ... }. Returns the options by their canonical names, with
    # Name when one is given, or $null after a diagnostic. Without a hashtable, it returns the bound
    # parameters as they are, so a keyword reads its options from one place in every form. With
    # -NoName, for a keyword that has no name, such as Deployment, the hashtable is its only
    # argument: Keyword @{ Key = ... }.
    param(
        [Parameter(Mandatory)] [string] $Keyword,
        [Parameter(Mandatory)] [string] $Code,
        [Parameter(Mandatory)] [System.Collections.IDictionary] $Bound,
        # The option names, without Name, in the order the keyword's help gives them.
        [Parameter(Mandatory)] [string[]] $ValidKeys,
        # A short example of the hashtable form, for the messages.
        [Parameter(Mandatory)] [string] $Example,
        [BylawSourceLocation] $Location,
        [switch] $NoName
    )

    $nameIsTable = $Bound['Name'] -is [System.Collections.IDictionary]
    # $PSBoundParameters is a generic dictionary, which has ContainsKey but not Contains.
    $hasOptions = @($Bound.Keys) -contains 'Options'
    $options = [ordered]@{}
    if (-not $nameIsTable -and -not $hasOptions) {
        foreach ($key in $Bound.Keys) {
            $options[$key] = $Bound[$key]
        }
        return $options
    }

    $table = $null
    $form = if ($nameIsTable) { 'Name' } else { 'Options' }
    $extra = @($Bound.Keys | Where-Object { $_ -notin 'Name', $form })
    $after = if ($NoName) { '' } else { ' after the name' }
    $message = if ($nameIsTable -and $hasOptions) {
        "$Keyword takes one hashtable: give the name before it, or inside it as Name, e.g. $Example."
    }
    elseif ($hasOptions -and $Bound['Options'] -isnot [System.Collections.IDictionary]) {
        "$Keyword takes its options as named parameters or as one hashtable$after, e.g. $Example."
    }
    elseif ($extra.Count -gt 0) {
        "$Keyword takes its options either as a hashtable or as named parameters, not both (found -$($extra -join ', -'))."
    }
    else {
        $table = $Bound[$form]
        $null
    }

    $allowed = if ($NoName) { @($ValidKeys) } else { @('Name') + $ValidKeys }
    if ($null -ne $table) {
        foreach ($key in $table.PSBase.Keys) {
            $canonical = $allowed | Where-Object { $_ -eq [string] $key } | Select-Object -First 1
            if (-not $canonical) {
                $message = "Unknown $Keyword key '$key'. Valid keys: $($allowed -join ', ')."
                break
            }
            if ($hasOptions -and $canonical -eq 'Name') {
                $message = "$Keyword '$($Bound['Name'])' has its name twice. Give it before the hashtable or as the Name key, not both."
                break
            }
            $options[$canonical] = $table[$key]
        }
    }
    if ($message) {
        Add-BylawDiagnostic -Severity Error -Code $Code -Location $Location -Message $message
        return $null
    }
    if ($hasOptions -and -not $NoName) {
        $options['Name'] = $Bound['Name']
    }
    $options
}

function ConvertTo-BylawOptionString {
    # An option that is a string, as a [string] parameter would bind it: a string or a number, not a
    # hashtable, block or list. Hashtable values aren't bound by PowerShell, so the keyword checks
    # them. Returns $true and sets $Result.Value, or returns $false.
    param([AllowNull()] [object] $Value, [Parameter(Mandatory)] [ref] $Result)

    if ($null -eq $Value -or $Value -is [string] -or $Value -is [ValueType]) {
        $Result.Value = [string] $Value
        return $true
    }
    $false
}

function Get-BylawConditionContext {
    # The keyword of the innermost When, Require or Each block, looking through AnyOf and AllOf
    # groups (ADR-0026). Missing-field switches and Element follow the rules of that block.
    [OutputType([string])]
    param()

    for ($index = $script:BylawFrames.Count - 1; $index -ge 0; $index--) {
        $keyword = $script:BylawFrames[$index].Keyword
        if ($script:BylawGroupKeywords -notcontains $keyword) {
            return $keyword
        }
    }
    $null
}

function Test-BylawConditionContext {
    # For keywords allowed inside groups: returns $true when the block the groups are in is one
    # of the allowed ones; otherwise records the same diagnostic as Test-BylawParent.
    param(
        [Parameter(Mandatory)] [string] $Keyword,
        [Parameter(Mandatory)] [string[]] $Allowed,
        [BylawSourceLocation] $Location
    )
    $context = Get-BylawConditionContext
    if ($Allowed -contains $context) {
        return $true
    }
    $where = ($Allowed | ForEach-Object { "'$_'" }) -join ' or '
    Add-BylawDiagnostic -Severity Error -Code 'BYL1002' -Location $Location -Message (
        "'$Keyword' cannot be used inside '$context', even inside AnyOf or AllOf. It must be inside $where."
    )
    $false
}

function Test-BylawSingleton {
    # Records a diagnostic and returns $false when the keyword already appeared in this frame.
    param(
        [Parameter(Mandatory)] [BylawFrame] $Frame,
        [Parameter(Mandatory)] [string] $Keyword,
        [BylawSourceLocation] $Location
    )
    if ($Frame.Singletons.ContainsKey($Keyword)) {
        $first = $Frame.Singletons[$Keyword]
        Add-BylawDiagnostic -Severity Error -Code 'BYL1004' -Location $Location -Message (
            "'$Keyword' can only appear once in '$($Frame.Keyword)' (first used at line $($first.Line))."
        )
        return $false
    }
    $Frame.Singletons[$Keyword] = $Location
    $true
}

function Test-BylawEffectKeyword {
    # Records a diagnostic and returns $false when the policy already has an effect from another
    # keyword (BYL1026) or from this one (BYL1004).
    param(
        [Parameter(Mandatory)] [BylawFrame] $Frame,
        [Parameter(Mandatory)] [string] $Keyword,
        [BylawSourceLocation] $Location
    )
    foreach ($other in $script:BylawEffectKeywordNames) {
        if ($other -eq $Keyword -or -not $Frame.Singletons.ContainsKey($other)) {
            continue
        }
        $setter = if ($Keyword -eq 'Effect') { $other } elseif ($other -eq 'Effect') { $Keyword } else { $null }
        $hint = if ($setter) { " $setter sets the effect itself; use $setter -Effect (Param Effect) to make it a parameter." } else { '' }
        Add-BylawDiagnostic -Severity Error -Code 'BYL1026' -Location $Location -Message (
            "A policy has one effect, set by one of $($script:BylawEffectKeywordNames -join ', '). $other already sets it at line $($Frame.Singletons[$other].Line).$hint"
        )
        return $false
    }
    Test-BylawSingleton -Frame $Frame -Keyword $Keyword -Location $Location
}

function Get-BylawKeywordDefinition {
    if ($null -eq $script:BylawKeywordDefinitions) {
        $definitions = @{}
        foreach ($name in $script:BylawKeywordNames) {
            $definitions[$name] = (Get-Item -LiteralPath "function:$name").ScriptBlock
        }
        $script:BylawKeywordDefinitions = $definitions
    }
    $script:BylawKeywordDefinitions
}

function Invoke-BylawPolicyBody {
    # Runs a Policy body in the caller's session state with the inner keywords in scope.
    param([Parameter(Mandatory)] [scriptblock] $Body)

    $wrapper = $script:BylawWrapperAst.GetScriptBlock()
    $script:BylawSessionStateProperty.SetValue($wrapper, $script:BylawSessionStateProperty.GetValue($Body))
    & $wrapper (Get-BylawKeywordDefinition) $Body
}

function Invoke-BylawBlock {
    # Runs a nested keyword block (Resource, When, Require, Each). The body is bound to the caller,
    # so it runs in the caller's scope chain, where the keywords are visible.
    param([Parameter(Mandatory)] [scriptblock] $Body)

    $null = & $Body
}

function ConvertTo-BylawLocation {
    # Location of a PowerShell error raised while running a Policy body: the first place in the
    # author's code, not in Bylaw's own module files (errors are re-raised through nested blocks).
    param([Parameter(Mandatory)] [System.Management.Automation.ErrorRecord] $ErrorRecord)

    $moduleBase = $ExecutionContext.SessionState.Module.ModuleBase
    $isAuthorFile = {
        param([string] $Path)
        $Path -and -not $Path.StartsWith($moduleBase, [System.StringComparison]::OrdinalIgnoreCase)
    }

    $candidates = @()
    if ($ErrorRecord.Exception -is [System.Management.Automation.IContainsErrorRecord] -and $ErrorRecord.Exception.ErrorRecord) {
        $candidates += $ErrorRecord.Exception.ErrorRecord.InvocationInfo
    }
    $candidates += $ErrorRecord.InvocationInfo
    foreach ($invocation in $candidates) {
        if ($invocation -and (& $isAuthorFile $invocation.ScriptName)) {
            $keyword = if ($invocation.MyCommand) { $invocation.MyCommand.Name } else { $null }
            return [BylawSourceLocation]::FromInvocation($invocation, $keyword)
        }
    }

    # Fall back to the script stack trace: "at <ScriptBlock>, C:\path\file.bylaw.ps1: line 12".
    foreach ($line in ([string] $ErrorRecord.ScriptStackTrace) -split "`n") {
        if ($line -match ', (?<file>.+): line (?<line>\d+)\s*$' -and (& $isAuthorFile $Matches.file)) {
            return [BylawSourceLocation]::new($Matches.file, [int] $Matches.line, 0, $null)
        }
    }
    [BylawSourceLocation]::new($null, 0, 0, $null)
}

Reset-BylawFrontEnd
