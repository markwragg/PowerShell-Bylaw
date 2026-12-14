# Compiling one source file (ADR-0014).
#
# Invoke-BylawFileInRunspace runs in the caller. For each file it creates a fresh runspace, imports
# Bylaw there, runs the file by path, and calls Invoke-BylawFileCompile in that runspace's copy of
# the module. Several files can compile at once, each in its own runspace; results are returned
# in file order, so output doesn't depend on which finishes first. With -ReuseRunspace, for files
# Bylaw wrote itself, each runspace imports Bylaw once and compiles one file after another.
# Only plain data crosses back: each runspace defines its own copy of Bylaw's classes (ADR-0006).

# Runs in the new runspace. The file is invoked from outside the module, as an author would run it.
# A reused runspace already has Bylaw, imported by this script for an earlier file.
#
# In restricted mode (ADR-0047), Bylaw's commands other than Policy and Initiative are made
# private once imported, as the runspace's own commands already are, and the file is checked
# against the allowlist before any of it runs. The checked syntax tree is what runs, so the file
# can't change in between. A file that fails the check doesn't run. The runner is a script block
# of its own, since a private command can be called from a script but not by the host directly.
$script:BylawFileRunnerScript = @'
& {
param($ModuleManifest, $File, $SnapshotData, $RoleData, $AllowUnknownAlias, $Format, $DefinitionScope, $ProjectRoot, $Provenance)
Set-Location -LiteralPath ([System.IO.Path]::GetDirectoryName($File))
$module = Get-Module -Name Bylaw
if (-not $module) {
    $module = Import-Module -Name $ModuleManifest -PassThru -Force -ErrorAction Stop
    if ($ProjectRoot) {
        foreach ($command in $module.ExportedCommands.PSBase.Values) {
            if ($command.Name -notin 'Policy', 'Initiative') {
                $command.Visibility = [System.Management.Automation.SessionStateEntryVisibility]::Private
            }
        }
    }
}
& $module { param($Root) Reset-BylawFrontEnd -ProjectRoot $Root -Compiling } $ProjectRoot
$thrown = $null
try {
    if ($ProjectRoot) {
        $checked = & $module { param($File) Test-BylawRestrictedFile -File $File } $File
        if ($checked.ParseErrors.Count -gt 0) {
            throw [System.Management.Automation.ParseException]::new([System.Management.Automation.Language.ParseError[]] $checked.ParseErrors)
        }
        if ($null -ne $checked.Ast) {
            $null = & ($checked.Ast.GetScriptBlock())
        }
    }
    else {
        $null = & $File
    }
}
catch {
    $thrown = $_
}
& $module {
    param($File, $Thrown, $SnapshotData, $RoleData, $AllowUnknownAlias, $Format, $DefinitionScope, $Provenance)
    Invoke-BylawFileCompile -File $File -Thrown $Thrown -SnapshotData $SnapshotData -RoleData $RoleData -AllowUnknownAlias $AllowUnknownAlias -Format $Format -DefinitionScope $DefinitionScope -Provenance $Provenance
} $File $thrown $SnapshotData $RoleData $AllowUnknownAlias $Format $DefinitionScope $Provenance
} @args
'@

function Get-BylawDefaultThrottleLimit {
    # Files compiled at once by default: half the processors, at most 4 (ADR-0065). Each file's
    # runspace imports Bylaw afresh, and the garbage collection that costs is what limits a build,
    # not the processors: on GitHub's 4-processor runners, 151 files took 107s 2 at once and 337s
    # 4 at once.
    [OutputType([int])]
    param([int] $ProcessorCount = [Environment]::ProcessorCount)

    [int] [Math]::Max(1, [Math]::Min([Math]::Floor($ProcessorCount / 2), 4))
}

function Invoke-BylawFileInRunspace {
    # Compiles files, each in its own fresh runspace, up to ThrottleLimit at once (ADR-0014).
    # Returns one result per file, in the order of -File: the plain result of
    # Invoke-BylawFileCompile, with diagnostics converted back to BylawDiagnostic.
    #
    # -ReuseRunspace keeps each runspace for the next file, so Bylaw is imported once per runspace
    # rather than once per file. Only for files Bylaw wrote itself, such as ConvertTo-Bylaw's proof:
    # an author's file could leave state behind for the next one (ADR-0014).
    #
    # -ProjectRoot, one folder per file, turns on restricted mode (ADR-0047): each file is checked
    # against the allowlist before it runs, keywords read files only under its root, and the
    # runspace's commands are private.
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)] [string[]] $File,
        [Parameter(Mandatory)] [hashtable] $SnapshotData,
        [Parameter(Mandatory)] [hashtable] $RoleData,
        [bool] $AllowUnknownAlias,
        [string] $Format = 'Epac',
        # The scope the build's policies are deployed at, for plain JSON initiatives (ADR-0035).
        [string] $DefinitionScope,
        [ValidateRange(1, 64)] [int] $ThrottleLimit = 1,
        # Progress, as each file finishes: the activity, and, when this is one of several batches,
        # how many files came before it and how many there are in all.
        [string] $Activity = 'Compiling',
        [int] $Offset = 0,
        [int] $Total = 0,
        [string] $Noun = 'files',
        [switch] $ReuseRunspace,
        # In restricted mode, the project root of each file, in the order of -File.
        [string[]] $ProjectRoot,
        # Writes metadata.generatedBy in every definition (ADR-0019).
        [bool] $Provenance
    )

    $restricted = $null -ne $ProjectRoot -and $ProjectRoot.Count -gt 0
    if ($restricted -and $ProjectRoot.Count -ne $File.Count) {
        throw [System.ArgumentException]::new('-ProjectRoot needs one folder for each file.')
    }
    if ($Total -lt $Offset + $File.Count) {
        $Total = $Offset + $File.Count
    }
    $finished = $Offset
    Write-BylawProgress -Activity $Activity -Done $finished -Total $Total -Noun $Noun
    $manifest = Join-Path -Path $ExecutionContext.SessionState.Module.ModuleBase -ChildPath 'Bylaw.psd1'
    # Use the caller's effective policy, e.g. a -ExecutionPolicy Bypass process.
    $executionPolicy = if ($IsWindows) { Get-ExecutionPolicy } else { $null }
    $results = [object[]]::new($File.Count)
    $running = [System.Collections.Generic.List[object]]::new()
    # Runspaces waiting for their next file, with -ReuseRunspace.
    $idle = [System.Collections.Generic.Stack[object]]::new()
    $next = 0
    try {
        while ($next -lt $File.Count -or $running.Count -gt 0) {
            while ($running.Count -lt $ThrottleLimit -and $next -lt $File.Count) {
                $reused = if ($idle.Count -gt 0) { $idle.Pop() } else { $null }
                $root = if ($restricted) { $ProjectRoot[$next] } else { $null }
                $running.Add((Start-BylawFileJob -Index $next -File $File[$next] -Manifest $manifest -ExecutionPolicy $executionPolicy -SnapshotData $SnapshotData -RoleData $RoleData -AllowUnknownAlias $AllowUnknownAlias -Format $Format -DefinitionScope $DefinitionScope -Runspace $reused -ProjectRoot $root -Provenance $Provenance))
                $next++
            }
            # Wait in short slices so Ctrl+C can stop the build.
            $handles = [System.Threading.WaitHandle[]] @($running | ForEach-Object { $_.Async.AsyncWaitHandle })
            $done = [System.Threading.WaitHandle]::WaitAny($handles, 200)
            if ($done -eq [System.Threading.WaitHandle]::WaitTimeout) {
                continue
            }
            $job = $running[$done]
            $running.RemoveAt($done)
            $keep = $ReuseRunspace -and $next -lt $File.Count
            $results[$job.Index] = Complete-BylawFileJob -Job $job -KeepRunspace:$keep
            if ($keep) {
                if ($job.Runspace.RunspaceStateInfo.State -eq [System.Management.Automation.Runspaces.RunspaceState]::Opened) {
                    $idle.Push($job.Runspace)
                }
                else {
                    $job.Runspace.Dispose()
                }
            }
            $finished++
            Write-BylawProgress -Activity $Activity -Done $finished -Total $Total -Noun $Noun
        }
    }
    finally {
        # Jobs are still running only when the build is stopped.
        foreach ($job in $running) {
            $job.Shell.Stop()
            $job.Shell.Dispose()
            $job.Runspace.Dispose()
        }
        foreach ($runspace in $idle) {
            $runspace.Dispose()
        }
    }
    foreach ($result in $results) {
        $result
    }
}

function Write-BylawProgress {
    # A progress bar for a long step, such as compiling many files: "12 of 40 files". It closes when
    # the last one is done. $ProgressPreference or -ProgressAction SilentlyContinue hides it.
    param([Parameter(Mandatory)] [string] $Activity, [Parameter(Mandatory)] [int] $Done, [Parameter(Mandatory)] [int] $Total, [string] $Noun = 'files')

    if ($Total -le 0) {
        return
    }
    if ($Done -ge $Total) {
        Write-Progress -Id 1 -Activity $Activity -Completed
        return
    }
    Write-Progress -Id 1 -Activity $Activity -Status "$Done of $Total $Noun" -PercentComplete ([int] (100 * $Done / $Total))
}

function New-BylawCompileSessionState {
    # The initial state of a compile runspace. No profile is loaded. In restricted mode (ADR-0047),
    # as a second layer behind the allowlist: PowerShell's own modules are loaded up front, module
    # autoloading is off, and every command is private, so a command name that reached the runspace
    # from outside a script would find nothing to run. Bylaw's commands are made private once the
    # runner imports it.
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Creates an in-memory object only.')]
    [OutputType([System.Management.Automation.Runspaces.InitialSessionState])]
    param([switch] $Restricted)

    if (-not $Restricted) {
        return [System.Management.Automation.Runspaces.InitialSessionState]::CreateDefault2()
    }
    $initialState = [System.Management.Automation.Runspaces.InitialSessionState]::CreateDefault()
    $initialState.Variables.Add([System.Management.Automation.Runspaces.SessionStateVariableEntry]::new('PSModuleAutoLoadingPreference', [System.Management.Automation.PSModuleAutoLoadingPreference]::None, ''))
    foreach ($command in $initialState.Commands) {
        $command.Visibility = [System.Management.Automation.SessionStateEntryVisibility]::Private
    }
    $initialState
}

function Start-BylawFileJob {
    # Starts compiling one file in a new runspace, asynchronously.
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Starts an in-memory runspace only.')]
    param(
        [Parameter(Mandatory)] [int] $Index,
        [Parameter(Mandatory)] [string] $File,
        [Parameter(Mandatory)] [string] $Manifest,
        [AllowNull()] [object] $ExecutionPolicy,
        [Parameter(Mandatory)] [hashtable] $SnapshotData,
        [Parameter(Mandatory)] [hashtable] $RoleData,
        [bool] $AllowUnknownAlias,
        [string] $Format,
        [string] $DefinitionScope,
        # With -ReuseRunspace, an open runspace that compiled an earlier file; otherwise a new one.
        [AllowNull()] [System.Management.Automation.Runspaces.Runspace] $Runspace,
        # In restricted mode, the file's project root (ADR-0047).
        [string] $ProjectRoot,
        [bool] $Provenance
    )

    $runspace = $Runspace
    if ($null -eq $runspace) {
        $initialState = New-BylawCompileSessionState -Restricted:([bool] $ProjectRoot)
        if ($null -ne $ExecutionPolicy) {
            $initialState.ExecutionPolicy = $ExecutionPolicy
        }
        $runspace = [System.Management.Automation.Runspaces.RunspaceFactory]::CreateRunspace($initialState)
    }
    $shell = $null
    try {
        if ($runspace.RunspaceStateInfo.State -eq [System.Management.Automation.Runspaces.RunspaceState]::BeforeOpen) {
            $runspace.Open()
        }
        $shell = [powershell]::Create()
        $shell.Runspace = $runspace
        $null = $shell.AddScript($script:BylawFileRunnerScript)
        foreach ($argument in @($Manifest, $File, $SnapshotData, $RoleData, $AllowUnknownAlias, $Format, $DefinitionScope, $ProjectRoot, $Provenance)) {
            $null = $shell.AddArgument($argument)
        }
        $async = $shell.BeginInvoke()
    }
    catch {
        if ($shell) {
            $shell.Dispose()
        }
        $runspace.Dispose()
        throw
    }
    [pscustomobject]@{ Index = $Index; File = $File; Runspace = $runspace; Shell = $shell; Async = $async }
}

function Complete-BylawFileJob {
    # Collects a finished file job's result and disposes its runspace, unless -KeepRunspace.
    param([Parameter(Mandatory)] [object] $Job, [switch] $KeepRunspace)

    $shell = $Job.Shell
    $runspace = $Job.Runspace
    $File = $Job.File
    try {
        $output = $null
        $failure = $null
        try {
            $output = @($shell.EndInvoke($Job.Async)) | Select-Object -Last 1
        }
        catch {
            $failure = $_.Exception.InnerException ?? $_.Exception
        }

        $result = ConvertFrom-BylawPlainFileResult -Plain $output
        $diagnostics = [System.Collections.Generic.List[object]]::new()
        $diagnostics.AddRange([object[]] @($result.Diagnostics))
        foreach ($record in $shell.Streams.Error) {
            $diagnostics.Add((ConvertTo-BylawErrorRecordDiagnostic -ErrorRecord $record -File $File -Code 'BYL5011' -Prefix 'The file wrote an error'))
        }
        if ($failure) {
            $diagnostics.Add([BylawDiagnostic]::new([BylawSeverity]::Error, 'BYL5012', "The file could not be compiled: $($failure.Message)", [BylawSourceLocation]::new($File, 0, 0, $null)))
        }
        [pscustomobject]@{
            Diagnostics = $diagnostics.ToArray()
            Policies    = $result.Policies
            Initiatives = $result.Initiatives
        }
    }
    finally {
        $shell.Dispose()
        if (-not $KeepRunspace) {
            $runspace.Dispose()
        }
    }
}

function Invoke-BylawFileCompile {
    # Runs in the file's runspace, after the file has run: compiles and emits every collected
    # policy. Returns plain data: @{ Diagnostics; Policies = @{ Name; Line; Text; Diagnostics } }.
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)] [string] $File,
        [AllowNull()] [System.Management.Automation.ErrorRecord] $Thrown,
        [Parameter(Mandatory)] [hashtable] $SnapshotData,
        [Parameter(Mandatory)] [hashtable] $RoleData,
        [bool] $AllowUnknownAlias,
        [string] $Format = 'Epac',
        [string] $DefinitionScope,
        [bool] $Provenance
    )

    # Read by the Modify checks (ADR-0022). One runspace compiles one file, so a module variable
    # is safe here.
    $script:BylawRoleData = $RoleData
    # Read by the emitters, which then write metadata.generatedBy (ADR-0019).
    $script:BylawProvenance = $Provenance

    $fileDiagnostics = [System.Collections.Generic.List[object]]::new()
    foreach ($diagnostic in Get-BylawFrontEndDiagnostic) {
        $fileDiagnostics.Add($diagnostic)
    }
    if ($Thrown) {
        # Explain the one way the Param keyword clashes with PowerShell's param block, before
        # PowerShell's own parse errors.
        if ($Thrown.Exception -is [System.Management.Automation.ParseException]) {
            foreach ($hint in Get-BylawParamKeywordHint -File $File) {
                $fileDiagnostics.Add($hint)
            }
        }
        $fileDiagnostics.Add((ConvertTo-BylawErrorRecordDiagnostic -ErrorRecord $Thrown -File $File -Code 'BYL5010' -Prefix 'The file failed'))
    }

    $policies = [System.Collections.Generic.List[object]]::new()
    $frontEndFailed = @($fileDiagnostics | Where-Object Severity -EQ ([BylawSeverity]::Error)).Count -gt 0
    $snapshot = $null
    foreach ($policy in Get-BylawCollectedPolicy) {
        $diagnostics = [System.Collections.Generic.List[object]]::new()
        $text = $null
        $parameters = @()
        $checks = @()
        # After a front-end error the IR may be incomplete, so compiling would only add noise.
        if (-not $frontEndFailed) {
            if ($null -eq $snapshot) {
                $snapshot = New-BylawAliasSnapshot -Data $SnapshotData
            }
            foreach ($diagnostic in Invoke-BylawCompilerPass -Policy $policy -Snapshot $snapshot -AllowUnknownAlias:$AllowUnknownAlias) {
                $diagnostics.Add($diagnostic)
            }
            if ($null -ne $policy.Rule -and @($diagnostics | Where-Object Severity -EQ ([BylawSeverity]::Error)).Count -eq 0) {
                $emitted = Invoke-BylawEmitter -Policy $policy -Format $Format
                foreach ($diagnostic in $emitted.Diagnostics) {
                    $diagnostics.Add($diagnostic)
                }
                $text = $emitted.Text
                # The parameters as emitted, for the checks of initiative members (ADR-0034).
                $parameters = @(ConvertTo-BylawPlainParameterList -Document $emitted.Document)
                # What it checks that has another way in, for the checks across the build (ADR-0053).
                $checks = @(Get-BylawPolicyResourceCheck -Policy $policy -Snapshot $snapshot)
            }
        }
        $policies.Add([pscustomobject]@{
                Name          = $policy.Name
                Line          = if ($policy.Location) { $policy.Location.Line } else { 0 }
                Text          = $text
                # Files the policy reads, such as a deployment template (ADR-0031). They are inputs, never stale output.
                Inputs        = @(Get-BylawPolicyInputFile -Policy $policy)
                Version       = if ($policy.Properties) { $policy.Properties.Version } else { $null }
                PolicyVersion = if ($policy.Properties) { $policy.Properties.PolicyVersion } else { $null }
                Parameters    = $parameters
                Checks        = [string[]] $checks
                Diagnostics   = @($diagnostics | ForEach-Object { ConvertTo-BylawPlainDiagnostic -Diagnostic $_ })
            })
    }

    # Initiatives are checked on their own and emitted here (ADR-0033, ADR-0035). The checks against
    # the build's policies come after every file has compiled (ADR-0034).
    $initiatives = [System.Collections.Generic.List[object]]::new()
    foreach ($initiative in Get-BylawCollectedInitiative) {
        $diagnostics = [System.Collections.Generic.List[object]]::new()
        $text = $null
        $parameters = @()
        if (-not $frontEndFailed) {
            foreach ($diagnostic in Invoke-BylawInitiativeValidation -Initiative $initiative) {
                $diagnostics.Add($diagnostic)
            }
            if (@($diagnostics | Where-Object Severity -EQ ([BylawSeverity]::Error)).Count -eq 0) {
                $emitted = Invoke-BylawInitiativeEmitter -Initiative $initiative -Format $Format -DefinitionScope $DefinitionScope
                foreach ($diagnostic in $emitted.Diagnostics) {
                    $diagnostics.Add($diagnostic)
                }
                $text = $emitted.Text
                $parameters = @(ConvertTo-BylawPlainParameterList -Document $emitted.Document)
            }
        }
        $initiatives.Add([pscustomobject]@{
                Name        = $initiative.Name
                Line        = if ($initiative.Location) { $initiative.Location.Line } else { 0 }
                Text        = $text
                Parameters  = $parameters
                Members     = @(ConvertTo-BylawPlainMemberList -Initiative $initiative)
                Diagnostics = @($diagnostics | ForEach-Object { ConvertTo-BylawPlainDiagnostic -Diagnostic $_ })
            })
    }

    [pscustomobject]@{
        Diagnostics = @($fileDiagnostics | ForEach-Object { ConvertTo-BylawPlainDiagnostic -Diagnostic $_ })
        Policies    = $policies.ToArray()
        Initiatives = $initiatives.ToArray()
    }
}

function Get-BylawParamKeywordHint {
    # 'param' is a PowerShell keyword at the start of a script block, so Param(Enabled) or
    # Param ('Enabled') as the first statement of a When or Require block is read as a parameter
    # declaration, and the file fails to parse. A real declaration starts with a variable, a type
    # or an attribute, so 'param (' followed by a name or a string is this mistake.
    [OutputType([BylawDiagnostic])]
    param([Parameter(Mandatory)] [string] $File)

    $tokens = $null
    $null = [System.Management.Automation.Language.Parser]::ParseFile($File, [ref] $tokens, [ref] $null)
    $significant = @($tokens | Where-Object { $_.Kind -notin 'NewLine', 'LineContinuation', 'Comment' })
    $nameKinds = @('Identifier', 'Generic', 'StringLiteral', 'StringExpandable')
    for ($index = 0; $index -lt $significant.Count - 2; $index++) {
        if ($significant[$index].Kind -ne 'Param' -or $significant[$index + 1].Kind -ne 'LParen' -or $significant[$index + 2].Kind -notin $nameKinds) {
            continue
        }
        $name = $significant[$index + 2].Text.Trim("'", '"')
        $location = [BylawSourceLocation]::new($File, $significant[$index].Extent.StartLineNumber, $significant[$index].Extent.StartColumnNumber, 'Param')
        [BylawDiagnostic]::new([BylawSeverity]::Error, 'BYL5013', (
                "PowerShell reads 'Param(' at the start of a block as a parameter declaration, so the file can't be parsed. " +
                "To reference the Bylaw parameter, write Param $name without brackets, or (Param $name)."
            ), $location)
    }
}

function ConvertTo-BylawErrorRecordDiagnostic {
    # A diagnostic for a PowerShell error raised by the file outside any Policy block.
    param(
        [Parameter(Mandatory)] [System.Management.Automation.ErrorRecord] $ErrorRecord,
        [Parameter(Mandatory)] [string] $File,
        [Parameter(Mandatory)] [string] $Code,
        [Parameter(Mandatory)] [string] $Prefix
    )

    $invocation = $ErrorRecord.InvocationInfo
    $line = 0
    $column = 0
    $parseErrors = @(if ($ErrorRecord.Exception -is [System.Management.Automation.ParseException]) { $ErrorRecord.Exception.Errors })
    if ($parseErrors.Count -gt 0 -and $parseErrors[0].Extent) {
        # A syntax error: where the parser found the first one, so an editor can underline it
        # (ADR-0061). The message still lists them all.
        $line = $parseErrors[0].Extent.StartLineNumber
        $column = $parseErrors[0].Extent.StartColumnNumber
    }
    elseif ($invocation -and $invocation.ScriptName -and [string]::Equals($invocation.ScriptName, $File, [System.StringComparison]::OrdinalIgnoreCase)) {
        $line = $invocation.ScriptLineNumber
    }
    [BylawDiagnostic]::new([BylawSeverity]::Error, $Code, "${Prefix}: $($ErrorRecord.Exception.Message)", [BylawSourceLocation]::new($File, $line, $column, $null))
}

function ConvertTo-BylawPlainDiagnostic {
    param([Parameter(Mandatory)] [BylawDiagnostic] $Diagnostic)

    $location = $Diagnostic.Location
    [pscustomobject]@{
        Severity = $Diagnostic.Severity.ToString()
        Code     = $Diagnostic.Code
        Message  = $Diagnostic.Message
        File     = if ($location) { $location.File } else { $null }
        Line     = if ($location) { $location.Line } else { 0 }
        Column   = if ($location) { $location.Column } else { 0 }
        Keyword  = if ($location) { $location.Keyword } else { $null }
    }
}

function ConvertFrom-BylawPlainDiagnostic {
    param([Parameter(Mandatory)] [object] $Plain)

    $location = [BylawSourceLocation]::new($Plain.File, $Plain.Line, $Plain.Column, $Plain.Keyword)
    [BylawDiagnostic]::new([BylawSeverity] $Plain.Severity, $Plain.Code, $Plain.Message, $location)
}

function ConvertFrom-BylawPlainFileResult {
    # A file's result as plain data, from its runspace (Invoke-BylawFileCompile) or a worker process
    # (ConvertTo-BylawPlainFileResult), with its diagnostics as BylawDiagnostic again. $null, when
    # the file failed before it compiled, gives a result with nothing in it.
    param([AllowNull()] [object] $Plain)

    $diagnostics = [System.Collections.Generic.List[object]]::new()
    $policies = @()
    $initiatives = @()
    if ($null -ne $Plain) {
        foreach ($item in $Plain.Diagnostics) {
            $diagnostics.Add((ConvertFrom-BylawPlainDiagnostic -Plain $item))
        }
        $policies = @(foreach ($policy in $Plain.Policies) {
                [pscustomobject]@{
                    Name          = $policy.Name
                    Line          = $policy.Line
                    Text          = $policy.Text
                    Inputs        = @($policy.Inputs)
                    Version       = $policy.Version
                    PolicyVersion = $policy.PolicyVersion
                    Parameters    = @($policy.Parameters)
                    Checks        = @($policy.Checks)
                    Diagnostics   = @($policy.Diagnostics | ForEach-Object { ConvertFrom-BylawPlainDiagnostic -Plain $_ })
                }
            })
        $initiatives = @(foreach ($initiative in $Plain.Initiatives) {
                [pscustomobject]@{
                    Name        = $initiative.Name
                    Line        = $initiative.Line
                    Text        = $initiative.Text
                    Parameters  = @($initiative.Parameters)
                    Members     = @($initiative.Members)
                    Diagnostics = @($initiative.Diagnostics | ForEach-Object { ConvertFrom-BylawPlainDiagnostic -Plain $_ })
                }
            })
    }
    [pscustomobject]@{
        Diagnostics = $diagnostics.ToArray()
        Policies    = $policies
        Initiatives = $initiatives
    }
}

function ConvertTo-BylawPlainFileResult {
    # A file's compiled result, from Invoke-BylawFileInRunspace, with its diagnostics as plain data,
    # so it can cross to another process (ADR-0066).
    param([Parameter(Mandatory)] [object] $Result)

    [pscustomobject]@{
        Diagnostics = @($Result.Diagnostics | ForEach-Object { ConvertTo-BylawPlainDiagnostic -Diagnostic $_ })
        Policies    = @(foreach ($policy in $Result.Policies) {
                $plain = $policy.PSObject.Copy()
                $plain.Diagnostics = @($policy.Diagnostics | ForEach-Object { ConvertTo-BylawPlainDiagnostic -Diagnostic $_ })
                $plain
            })
        Initiatives = @(foreach ($initiative in $Result.Initiatives) {
                $plain = $initiative.PSObject.Copy()
                $plain.Diagnostics = @($initiative.Diagnostics | ForEach-Object { ConvertTo-BylawPlainDiagnostic -Diagnostic $_ })
                $plain
            })
    }
}

function Get-BylawPolicyInputFile {
    # Full paths of the files a policy reads besides its source: a DeployIfNotExists template file,
    # or a Kubernetes template or mutation file.
    [OutputType([string])]
    param([Parameter(Mandatory)] [BylawPolicy] $Policy)

    if ($Policy.Effect -is [BylawDeployIfNotExists] -and $null -ne $Policy.Effect.Deployment -and $Policy.Effect.Deployment.TemplateFile) {
        $Policy.Effect.Deployment.TemplateFile
    }
    # A Kubernetes constraint template or mutation file (ADR-0051).
    if ($Policy.Effect -is [BylawKubernetes] -and $Policy.Effect.File) {
        $Policy.Effect.File
    }
}
