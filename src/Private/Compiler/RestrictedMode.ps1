# Restricted mode (ADR-0047): a file is compiled only when its syntax tree holds nothing but Bylaw's
# keywords, literals, hashtables, arrays, [ordered], variables assigned those, keyword calls in
# parentheses, and script blocks whose contents follow the same rules. The check runs in the
# compile runspace before any of the file runs, and the checked tree is what runs, so the file
# can't change in between.
#
# The checks recurse per nesting level and stop at $script:BylawRestrictedMaxDepth, so a hostile
# file fails with BYL1069 rather than exhausting the stack.

# Hashtables, arrays, parentheses and script blocks, nested inside each other. No file in the
# repository nests more than 10 deep (2026-12-03).
$script:BylawRestrictedMaxDepth = 64

# Variables a file may not assign: PowerShell's automatic and preference variables, which change
# how the file or Bylaw runs. Names ending in Preference, and any starting with PS, are also refused.
$script:BylawRestrictedVariableNames = [System.Collections.Generic.HashSet[string]]::new(
    [string[]] @(
        '_', '$', '^', '?', 'args', 'ConsoleFileName', 'EnabledExperimentalFeatures', 'Error', 'Event', 'EventArgs',
        'EventSubscriber', 'ExecutionContext', 'false', 'foreach', 'HOME', 'Host', 'input', 'IsCoreCLR', 'IsLinux',
        'IsMacOS', 'IsWindows', 'LASTEXITCODE', 'Matches', 'MaximumHistoryCount', 'MyInvocation', 'NestedPromptLevel',
        'null', 'OFS', 'PID', 'PROFILE', 'PWD', 'Sender', 'ShellId', 'StackTrace', 'switch', 'this', 'true'
    ),
    [System.StringComparer]::OrdinalIgnoreCase
)

function Get-BylawRestrictedKeyword {
    # The commands a restricted file may call: Policy, Initiative and the keywords inside them.
    [OutputType([string])]
    param()

    @('Policy', 'Initiative') + $script:BylawKeywordNames
}

function Test-BylawRestrictedFile {
    # Parses a file and checks it against restricted mode's allowlist. Records BYL1068 for each
    # construct it doesn't allow, and BYL1069 for nesting past the limit, as front-end diagnostics.
    # Returns the syntax tree to run, or $null when the file failed the check. Parse errors are
    # returned as ParseErrors, for the runner to report as PowerShell would.
    [OutputType([pscustomobject])]
    param([Parameter(Mandatory)] [string] $File)

    $tokens = $null
    $parseErrors = $null
    try {
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($File, [ref] $tokens, [ref] $parseErrors)
    }
    catch [System.InsufficientExecutionStackException] {
        Add-BylawRestrictedDiagnostic -Code 'BYL1069' -File $File -Line 0 -Column 0 -Message (
            "The file is nested too deeply to parse. Restricted mode allows hashtables, arrays and script blocks nested $script:BylawRestrictedMaxDepth deep."
        )
        return [pscustomobject]@{ Ast = $null; ParseErrors = @() }
    }
    if ($parseErrors.Count -gt 0) {
        return [pscustomobject]@{ Ast = $null; ParseErrors = $parseErrors }
    }

    $state = [pscustomobject]@{
        File     = $File
        Keywords = [System.Collections.Generic.HashSet[string]]::new([string[]] (Get-BylawRestrictedKeyword), [System.StringComparer]::OrdinalIgnoreCase)
        Assigned = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
        Failed   = $false
        TooDeep  = $false
    }
    # #requires can import modules, and is a comment to the syntax tree, so it's found in the tokens.
    foreach ($token in $tokens) {
        if ($token.Kind -eq [System.Management.Automation.Language.TokenKind]::Comment -and $token.Text -match '^#requires\b') {
            $state.Failed = $true
            Add-BylawRestrictedDiagnostic -Code 'BYL1068' -File $File -Line $token.Extent.StartLineNumber -Column $token.Extent.StartColumnNumber -Message (
                "Restricted mode doesn't allow #requires, in: $($token.Text.Trim()). A restricted file uses only Bylaw's keywords, literals, hashtables, arrays, and variables assigned those."
            )
        }
    }
    Test-BylawRestrictedScriptBlock -Ast $ast -State $state -Depth 0
    [pscustomobject]@{ Ast = if ($state.Failed) { $null } else { $ast }; ParseErrors = @() }
}

function Add-BylawRestrictedDiagnostic {
    param(
        [Parameter(Mandatory)] [string] $Code,
        [Parameter(Mandatory)] [string] $File,
        [int] $Line,
        [int] $Column,
        [Parameter(Mandatory)] [string] $Message
    )

    Add-BylawDiagnostic -Severity Error -Code $Code -Location ([BylawSourceLocation]::new($File, $Line, $Column, $null)) -Message $Message
}

function Add-BylawRestrictedRefusal {
    # BYL1068 for a construct restricted mode doesn't allow, naming it and quoting its first line.
    param([Parameter(Mandatory)] [System.Management.Automation.Language.Ast] $Ast, [Parameter(Mandatory)] [object] $State, [string] $What)

    if (-not $What) {
        $What = Get-BylawRestrictedConstructName -Ast $Ast
    }
    $text = ($Ast.Extent.Text -split '\r?\n')[0].Trim()
    if ($text.Length -gt 60) {
        $text = $text.Substring(0, 57) + '...'
    }
    $State.Failed = $true
    Add-BylawRestrictedDiagnostic -Code 'BYL1068' -File $State.File -Line $Ast.Extent.StartLineNumber -Column $Ast.Extent.StartColumnNumber -Message (
        "Restricted mode doesn't allow $What, in: $text. A restricted file uses only Bylaw's keywords, literals, hashtables, arrays, and variables assigned those."
    )
}

function Get-BylawRestrictedConstructName {
    # What a syntax tree node is, as a message names it.
    [OutputType([string])]
    param([Parameter(Mandatory)] [System.Management.Automation.Language.Ast] $Ast)

    switch ($Ast.GetType().Name) {
        'FunctionDefinitionAst' { 'a function definition' }
        'TypeDefinitionAst' { 'a class or enum definition' }
        'UsingStatementAst' { 'a using statement' }
        'ParamBlockAst' { 'a param block' }
        'IfStatementAst' { 'an if statement' }
        'ForEachStatementAst' { 'a foreach loop' }
        'ForStatementAst' { 'a for loop' }
        'WhileStatementAst' { 'a while loop' }
        'DoWhileStatementAst' { 'a do loop' }
        'DoUntilStatementAst' { 'a do loop' }
        'SwitchStatementAst' { 'a switch statement' }
        'TryStatementAst' { 'a try statement' }
        'TrapStatementAst' { 'a trap statement' }
        'DataStatementAst' { 'a data section' }
        'ThrowStatementAst' { 'throw' }
        'ReturnStatementAst' { 'return' }
        'ExitStatementAst' { 'exit' }
        'BreakStatementAst' { 'break' }
        'ContinueStatementAst' { 'continue' }
        'PipelineChainAst' { '&& or ||' }
        'MemberExpressionAst' { 'member access' }
        'InvokeMemberExpressionAst' { 'a method call' }
        'TypeExpressionAst' { 'a type literal' }
        'ConvertExpressionAst' { "a cast to [$($Ast.Type.TypeName.FullName)]" }
        'BinaryExpressionAst' { "the operator $($Ast.ErrorPosition.Text)" }
        'UnaryExpressionAst' { 'an operator' }
        'TernaryExpressionAst' { 'the ? : operator' }
        'IndexExpressionAst' { 'indexing' }
        'SubExpressionAst' { 'a subexpression, $( )' }
        'UsingExpressionAst' { 'a $using: variable' }
        'ExpandableStringExpressionAst' { 'a string that expands a variable or subexpression' }
        'AttributedExpressionAst' { 'an attribute' }
        default { "this kind of statement ($($Ast.GetType().Name -replace 'Ast$'))" }
    }
}

function Test-BylawRestrictedDepth {
    # $false after recording BYL1069, once per file, when the nesting is past the limit.
    param([Parameter(Mandatory)] [System.Management.Automation.Language.Ast] $Ast, [Parameter(Mandatory)] [object] $State, [int] $Depth)

    if ($Depth -le $script:BylawRestrictedMaxDepth) {
        return $true
    }
    $State.Failed = $true
    if (-not $State.TooDeep) {
        $State.TooDeep = $true
        Add-BylawRestrictedDiagnostic -Code 'BYL1069' -File $State.File -Line $Ast.Extent.StartLineNumber -Column $Ast.Extent.StartColumnNumber -Message (
            "Hashtables, arrays and script blocks are nested more than $script:BylawRestrictedMaxDepth deep here, which restricted mode doesn't allow."
        )
    }
    $false
}

function Test-BylawRestrictedScriptBlock {
    # The file, or a script block literal: statements only, with no param, begin, process or
    # clean block, using statement, #requires or trap.
    param([Parameter(Mandatory)] [System.Management.Automation.Language.ScriptBlockAst] $Ast, [Parameter(Mandatory)] [object] $State, [int] $Depth)

    if (-not (Test-BylawRestrictedDepth -Ast $Ast -State $State -Depth $Depth)) {
        return
    }
    foreach ($using in $Ast.UsingStatements) {
        Add-BylawRestrictedRefusal -Ast $using -State $State
    }
    foreach ($attribute in $Ast.Attributes) {
        Add-BylawRestrictedRefusal -Ast $attribute -State $State -What 'an attribute'
    }
    if ($Ast.ParamBlock) {
        Add-BylawRestrictedRefusal -Ast $Ast.ParamBlock -State $State
    }
    # A clean block is new in PowerShell 7.3.
    $clean = $Ast.PSObject.Properties['CleanBlock']
    foreach ($block in @($Ast.DynamicParamBlock, $Ast.BeginBlock, $Ast.ProcessBlock, $(if ($clean) { $clean.Value }))) {
        if ($block) {
            Add-BylawRestrictedRefusal -Ast $block -State $State -What "a $($block.BlockKind.ToString().ToLowerInvariant()) block"
        }
    }
    if (-not $Ast.EndBlock) {
        return
    }
    if ($Ast.EndBlock.Unnamed -eq $false) {
        Add-BylawRestrictedRefusal -Ast $Ast.EndBlock -State $State -What 'an end block'
        return
    }
    foreach ($trap in $Ast.EndBlock.Traps) {
        Add-BylawRestrictedRefusal -Ast $trap -State $State
    }
    foreach ($statement in $Ast.EndBlock.Statements) {
        Test-BylawRestrictedStatement -Ast $statement -State $State -Depth $Depth
    }
}

function Test-BylawRestrictedStatement {
    # A statement in a file or script block: a pipeline of keywords, or $name = <value>.
    param([Parameter(Mandatory)] [System.Management.Automation.Language.StatementAst] $Ast, [Parameter(Mandatory)] [object] $State, [int] $Depth)

    if ($Ast -is [System.Management.Automation.Language.AssignmentStatementAst]) {
        Test-BylawRestrictedAssignment -Ast $Ast -State $State -Depth $Depth
        return
    }
    if ($Ast -is [System.Management.Automation.Language.PipelineAst] -and $Ast.PipelineElements[0] -is [System.Management.Automation.Language.CommandAst]) {
        Test-BylawRestrictedPipeline -Ast $Ast -State $State -Depth $Depth
        return
    }
    $what = if ($Ast -isnot [System.Management.Automation.Language.PipelineAst]) { $null }
    elseif ($Ast.PipelineElements.Count -gt 1) { 'a value piped to a keyword' }
    else { 'a value on its own, outside a keyword or assignment' }
    Add-BylawRestrictedRefusal -Ast $Ast -State $State -What $what
}

function Test-BylawRestrictedAssignment {
    # $name = <value>, to a plain variable that isn't automatic or a preference.
    param([Parameter(Mandatory)] [System.Management.Automation.Language.AssignmentStatementAst] $Ast, [Parameter(Mandatory)] [object] $State, [int] $Depth)

    if ($Ast.Operator -ne [System.Management.Automation.Language.TokenKind]::Equals) {
        Add-BylawRestrictedRefusal -Ast $Ast -State $State -What "the operator $($Ast.ErrorPosition.Text)"
        return
    }
    $left = $Ast.Left
    if ($left -isnot [System.Management.Automation.Language.VariableExpressionAst] -or $left.Splatted -or -not $left.VariablePath.IsUnqualified) {
        Add-BylawRestrictedRefusal -Ast $left -State $State -What 'an assignment to anything but a plain variable'
        return
    }
    $name = $left.VariablePath.UserPath
    if ($script:BylawRestrictedVariableNames.Contains($name) -or $name -match '(?i)^PS|Preference$') {
        Add-BylawRestrictedRefusal -Ast $left -State $State -What "an assignment to `$$name, which PowerShell uses itself"
        return
    }
    Test-BylawRestrictedValueStatement -Ast $Ast.Right -State $State -Depth $Depth
    $null = $State.Assigned.Add($name)
}

function Test-BylawRestrictedPipeline {
    # Keywords by their bare name, piped to each other: Field x | Must -Be 'y'.
    param([Parameter(Mandatory)] [System.Management.Automation.Language.PipelineAst] $Ast, [Parameter(Mandatory)] [object] $State, [int] $Depth)

    if ($Ast.Background) {
        Add-BylawRestrictedRefusal -Ast $Ast -State $State -What 'a background job, &'
        return
    }
    foreach ($element in $Ast.PipelineElements) {
        if ($element -isnot [System.Management.Automation.Language.CommandAst]) {
            Add-BylawRestrictedRefusal -Ast $element -State $State -What 'a value piped to a keyword'
            continue
        }
        Test-BylawRestrictedCommand -Ast $element -State $State -Depth $Depth
    }
}

function Test-BylawRestrictedCommand {
    # One keyword call: its name as a bare word, and arguments that are allowed values.
    param([Parameter(Mandatory)] [System.Management.Automation.Language.CommandAst] $Ast, [Parameter(Mandatory)] [object] $State, [int] $Depth)

    $first = $Ast.CommandElements[0]
    $name = if ($first -is [System.Management.Automation.Language.StringConstantExpressionAst] -and $first.StringConstantType -eq [System.Management.Automation.Language.StringConstantType]::BareWord) { $first.Value } else { $null }
    if ($Ast.InvocationOperator -eq [System.Management.Automation.Language.TokenKind]::Dot) {
        Add-BylawRestrictedRefusal -Ast $Ast -State $State -What 'dot-sourcing'
        return
    }
    if ($Ast.InvocationOperator -eq [System.Management.Automation.Language.TokenKind]::Ampersand) {
        Add-BylawRestrictedRefusal -Ast $Ast -State $State -What 'a call with &'
        return
    }
    if (-not $name -or -not $State.Keywords.Contains($name)) {
        $what = if ($name) { "the command $name, which isn't a Bylaw keyword" } else { 'a command that isn''t called by a keyword''s name' }
        Add-BylawRestrictedRefusal -Ast $Ast -State $State -What $what
        return
    }
    foreach ($redirection in $Ast.Redirections) {
        Add-BylawRestrictedRefusal -Ast $redirection -State $State -What 'redirection'
    }
    for ($index = 1; $index -lt $Ast.CommandElements.Count; $index++) {
        $element = $Ast.CommandElements[$index]
        if ($element -is [System.Management.Automation.Language.CommandParameterAst]) {
            if ($element.Argument) {
                Test-BylawRestrictedValue -Ast $element.Argument -State $State -Depth $Depth
            }
            continue
        }
        Test-BylawRestrictedValue -Ast $element -State $State -Depth $Depth
    }
}

function Test-BylawRestrictedValueStatement {
    # A value where PowerShell takes a statement: the right of an assignment, a hashtable value, or
    # inside ( ) or @( ). Either one value, or a pipeline of keywords, such as Param Effect.
    param([Parameter(Mandatory)] [System.Management.Automation.Language.StatementAst] $Ast, [Parameter(Mandatory)] [object] $State, [int] $Depth)

    # The right of an assignment is a CommandExpressionAst of its own; elsewhere it's in a pipeline.
    if ($Ast -is [System.Management.Automation.Language.CommandExpressionAst]) {
        $elements = @($Ast)
    }
    elseif ($Ast -is [System.Management.Automation.Language.PipelineAst]) {
        $elements = $Ast.PipelineElements
    }
    else {
        Add-BylawRestrictedRefusal -Ast $Ast -State $State
        return
    }
    if ($elements.Count -eq 1 -and $elements[0] -is [System.Management.Automation.Language.CommandExpressionAst]) {
        if ($elements[0].Redirections.Count -gt 0) {
            Add-BylawRestrictedRefusal -Ast $elements[0].Redirections[0] -State $State -What 'redirection'
            return
        }
        Test-BylawRestrictedValue -Ast $elements[0].Expression -State $State -Depth $Depth
        return
    }
    if ($Ast -isnot [System.Management.Automation.Language.PipelineAst]) {
        Add-BylawRestrictedRefusal -Ast $Ast -State $State
        return
    }
    Test-BylawRestrictedPipeline -Ast $Ast -State $State -Depth $Depth
}

function Test-BylawRestrictedValue {
    # A value: a number or string that doesn't expand, $true, $false, $null, a variable assigned
    # earlier, a hashtable, [ordered] hashtable, array, keyword call in parentheses, or script block.
    param([Parameter(Mandatory)] [System.Management.Automation.Language.ExpressionAst] $Ast, [Parameter(Mandatory)] [object] $State, [int] $Depth)

    switch ($Ast) {
        { $_ -is [System.Management.Automation.Language.StringConstantExpressionAst] -or $_ -is [System.Management.Automation.Language.ConstantExpressionAst] } {
            return
        }
        { $_ -is [System.Management.Automation.Language.VariableExpressionAst] } {
            $name = $Ast.VariablePath.UserPath
            if ($Ast.Splatted) {
                Add-BylawRestrictedRefusal -Ast $Ast -State $State -What 'splatting'
            }
            elseif (-not $Ast.VariablePath.IsUnqualified) {
                Add-BylawRestrictedRefusal -Ast $Ast -State $State -What "the variable `$$name, which has a scope or drive"
            }
            elseif ($name -notin 'true', 'false', 'null' -and -not $State.Assigned.Contains($name)) {
                Add-BylawRestrictedRefusal -Ast $Ast -State $State -What "the variable `$$name, which isn't assigned earlier in the file"
            }
            return
        }
        { $_ -is [System.Management.Automation.Language.UnaryExpressionAst] } {
            # ,'a' makes an array of one, and -1 a negative number.
            $isArray = $Ast.TokenKind -eq [System.Management.Automation.Language.TokenKind]::Comma
            $isSign = $Ast.TokenKind -in [System.Management.Automation.Language.TokenKind]::Minus, [System.Management.Automation.Language.TokenKind]::Plus -and $Ast.Child -is [System.Management.Automation.Language.ConstantExpressionAst] -and $Ast.Child -isnot [System.Management.Automation.Language.StringConstantExpressionAst]
            if ($isArray) {
                Test-BylawRestrictedValue -Ast $Ast.Child -State $State -Depth ($Depth + 1)
            }
            elseif (-not $isSign) {
                Add-BylawRestrictedRefusal -Ast $Ast -State $State -What "the operator $($Ast.TokenKind)"
            }
            return
        }
        { $_ -is [System.Management.Automation.Language.ConvertExpressionAst] } {
            if ($Ast.Type.TypeName.FullName -eq 'ordered' -and $Ast.Child -is [System.Management.Automation.Language.HashtableAst]) {
                Test-BylawRestrictedValue -Ast $Ast.Child -State $State -Depth $Depth
            }
            else {
                Add-BylawRestrictedRefusal -Ast $Ast -State $State
            }
            return
        }
    }

    if (-not (Test-BylawRestrictedDepth -Ast $Ast -State $State -Depth ($Depth + 1))) {
        return
    }
    $next = $Depth + 1
    switch ($Ast) {
        { $_ -is [System.Management.Automation.Language.HashtableAst] } {
            foreach ($pair in $Ast.KeyValuePairs) {
                if ($pair.Item1 -isnot [System.Management.Automation.Language.ConstantExpressionAst]) {
                    Add-BylawRestrictedRefusal -Ast $pair.Item1 -State $State -What 'a hashtable key that isn''t a name, string or number'
                }
                Test-BylawRestrictedValueStatement -Ast $pair.Item2 -State $State -Depth $next
            }
        }
        { $_ -is [System.Management.Automation.Language.ArrayLiteralAst] } {
            foreach ($element in $Ast.Elements) {
                Test-BylawRestrictedValue -Ast $element -State $State -Depth $next
            }
        }
        { $_ -is [System.Management.Automation.Language.ArrayExpressionAst] } {
            foreach ($trap in $Ast.SubExpression.Traps) {
                Add-BylawRestrictedRefusal -Ast $trap -State $State
            }
            foreach ($statement in $Ast.SubExpression.Statements) {
                Test-BylawRestrictedValueStatement -Ast $statement -State $State -Depth $next
            }
        }
        { $_ -is [System.Management.Automation.Language.ParenExpressionAst] } {
            if ($Ast.Pipeline -is [System.Management.Automation.Language.StatementAst]) {
                Test-BylawRestrictedValueStatement -Ast $Ast.Pipeline -State $State -Depth $next
            }
            else {
                Add-BylawRestrictedRefusal -Ast $Ast.Pipeline -State $State
            }
        }
        { $_ -is [System.Management.Automation.Language.ScriptBlockExpressionAst] } {
            Test-BylawRestrictedScriptBlock -Ast $Ast.ScriptBlock -State $State -Depth $next
        }
        default {
            Add-BylawRestrictedRefusal -Ast $Ast -State $State
        }
    }
}

function Resolve-BylawRealPath {
    # A full path with every link along it resolved, as the file system would follow it, so a
    # path can be compared with the project root. Parts that don't exist are kept as written.
    [OutputType([string])]
    param([Parameter(Mandatory)] [string] $Path, [int] $Hops = 0)

    $full = [System.IO.Path]::GetFullPath($Path)
    $root = [System.IO.Path]::GetPathRoot($full)
    $current = $root
    $parts = $full.Substring($root.Length).Split([char[]] @([System.IO.Path]::DirectorySeparatorChar, [System.IO.Path]::AltDirectorySeparatorChar), [System.StringSplitOptions]::RemoveEmptyEntries)
    foreach ($part in $parts) {
        $next = [System.IO.Path]::Combine($current, $part)
        $info = if ([System.IO.Directory]::Exists($next)) { [System.IO.DirectoryInfo]::new($next) } elseif ([System.IO.File]::Exists($next)) { [System.IO.FileInfo]::new($next) } else { $null }
        if ($null -ne $info -and $null -ne $info.LinkTarget) {
            if ($Hops -ge 32) {
                throw [System.IO.IOException]::new("Too many links to follow in '$Path'.")
            }
            $target = $info.ResolveLinkTarget($true)
            if ($null -ne $target) {
                $next = Resolve-BylawRealPath -Path $target.FullName -Hops ($Hops + 1)
            }
        }
        $current = $next
    }
    $current
}

function Test-BylawProjectPath {
    # In restricted mode, whether a path is under the project root, after links are resolved
    # (ADR-0047). Returns $null when it may be used, or the reason it may not. Outside restricted
    # mode, every path may be used. A keyword that reads a file asks about the root its runspace
    # was given. The build isn't in one, so for a folder it writes, it gives -ProjectRoot and
    # -Write: the project root itself may be written to, but isn't a file to read.
    [OutputType([string])]
    param(
        [Parameter(Mandatory)] [string] $FullPath,
        [string] $ProjectRoot = $script:BylawProjectRoot,
        [switch] $Write
    )

    if (-not $ProjectRoot) {
        return $null
    }
    $comparison = if ($IsLinux) { [System.StringComparison]::Ordinal } else { [System.StringComparison]::OrdinalIgnoreCase }
    try {
        $real = Resolve-BylawRealPath -Path $FullPath
        $root = (Resolve-BylawRealPath -Path $ProjectRoot).TrimEnd([System.IO.Path]::DirectorySeparatorChar, [System.IO.Path]::AltDirectorySeparatorChar)
    }
    catch {
        return "Restricted mode couldn't resolve '$FullPath': $($_.Exception.Message)"
    }
    if ($real.StartsWith($root + [System.IO.Path]::DirectorySeparatorChar, $comparison)) {
        return $null
    }
    if ($Write) {
        if ($real.TrimEnd([System.IO.Path]::DirectorySeparatorChar, [System.IO.Path]::AltDirectorySeparatorChar).Equals($root, $comparison)) {
            return $null
        }
        return "Restricted mode writes only under the project root, $root, and this is $real."
    }
    "Restricted mode reads only files under the project root, $root, and this is $real."
}
