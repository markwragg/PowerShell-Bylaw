# Build-Bylaw's steps, in the order it runs them. Each returns what the next needs, and diagnostics
# rather than throwing, so Build-Bylaw decides when the build stops.

function Resolve-BylawBuildOutputFolder {
    # The output folders, resolved as PowerShell resolves paths and checked before any compiling,
    # so one that can't be used fails fast (BYL5041). One that doesn't exist yet is created later.
    # Initiatives go to -InitiativeOutputPath, then initiativeOutputPath in bylaw.json, then the
    # policies' folder (ADR-0035). In restricted mode, a folder from bylaw.json has to be under
    # the project root, since the file comes with the project, where the parameters are the
    # pipeline's choice (ADR-0047, BYL5041). Returns OutputRoot, InitiativeRoot and Diagnostics.
    param(
        [Parameter(Mandatory)] [System.Management.Automation.PSCmdlet] $Cmdlet,
        [string] $OutputPath,
        [string] $InitiativeOutputPath,
        [Parameter(Mandatory)] [object] $Settings,
        [bool] $Restricted
    )

    $result = [pscustomobject]@{ OutputRoot = $null; InitiativeRoot = $null; Diagnostics = [System.Collections.Generic.List[object]]::new() }
    if ($OutputPath) {
        $resolved = Resolve-BylawOutputPath -Cmdlet $Cmdlet -Path $OutputPath -Parameter '-OutputPath'
        $result.OutputRoot = $resolved.Path
        if ($resolved.Diagnostic) { $result.Diagnostics.Add($resolved.Diagnostic) }
    }
    $initiativePath, $initiativeSource = if ($InitiativeOutputPath) { $InitiativeOutputPath, '-InitiativeOutputPath' } else { $Settings.InitiativeOutputPath, 'initiativeOutputPath in bylaw.json,' }
    $result.InitiativeRoot = $result.OutputRoot
    if ($initiativePath) {
        $resolved = Resolve-BylawOutputPath -Cmdlet $Cmdlet -Path $initiativePath -Parameter $initiativeSource
        $result.InitiativeRoot = $resolved.Path
        if ($resolved.Diagnostic) { $result.Diagnostics.Add($resolved.Diagnostic) }
        elseif ($Restricted -and -not $InitiativeOutputPath -and $Settings.Path) {
            $outside = Test-BylawProjectPath -FullPath $resolved.Path -ProjectRoot ([System.IO.Path]::GetDirectoryName($Settings.Path)) -Write
            if ($outside) {
                $message = "initiativeOutputPath in bylaw.json points outside the project. $outside Use a folder under the project root, or give -InitiativeOutputPath, which the pipeline chooses."
                $result.Diagnostics.Add([BylawDiagnostic]::new([BylawSeverity]::Error, 'BYL5041', $message, [BylawSourceLocation]::new($Settings.Path, 0, 0, $null)))
            }
        }
    }
    $result
}

function Invoke-BylawBuildCompile {
    # Compiles every file, one fresh runspace each, several at once (ADR-0014). Results come back in
    # file order, so output doesn't depend on which file finishes first. Returns Compiled, one entry
    # per policy and initiative: Kind, Source, Policy (its compiled result) and FileDiagnostics; and
    # Diagnostics, every diagnostic from every file.
    param(
        [Parameter(Mandatory)] [object[]] $Sources,
        [Parameter(Mandatory)] [hashtable] $SnapshotData,
        [Parameter(Mandatory)] [hashtable] $RoleData,
        [bool] $AllowUnknownAlias,
        [Parameter(Mandatory)] [string] $Format,
        [string] $DefinitionScope,
        [Parameter(Mandatory)] [int] $ThrottleLimit,
        # From Get-BylawWorkerPlan: @{ Workers; ThrottleLimit } to compile in worker processes
        # (ADR-0066), or $null to compile in this process, ThrottleLimit at once.
        [AllowNull()] [hashtable] $Workers,
        # Restricted mode (ADR-0047). Each file's project root is its source's ProjectRoot, when it
        # has one, such as a file Test-Bylaw converted from JSON (ADR-0067); otherwise the folder
        # holding bylaw.json, or, without one, the folder it was found in.
        [bool] $Restricted,
        [string] $SettingsPath,
        # metadata.generatedBy in every definition (ADR-0019).
        [bool] $Provenance
    )

    $restriction = @{}
    if ($Restricted) {
        $restriction.ProjectRoot = [string[]] @(foreach ($source in $Sources) {
                if ($source.PSObject.Properties['ProjectRoot'] -and $source.ProjectRoot) { $source.ProjectRoot }
                elseif ($SettingsPath) { [System.IO.Path]::GetDirectoryName($SettingsPath) }
                else { $source.Root }
            })
    }
    $compile = @{
        File              = @($Sources.File)
        SnapshotData      = $SnapshotData
        RoleData          = $RoleData
        AllowUnknownAlias = $AllowUnknownAlias
        Format            = $Format
        DefinitionScope   = $DefinitionScope
        Provenance        = $Provenance
    }
    $results = $null
    if ($Workers) {
        Write-Verbose "Compiling $($Sources.Count) file(s) in $($Workers.Workers) worker process(es), up to $($Workers.ThrottleLimit) at once in each"
        try {
            $results = @(Invoke-BylawFileInWorker @compile @restriction -Workers $Workers.Workers -ThrottleLimit $Workers.ThrottleLimit)
        }
        catch [System.Management.Automation.PipelineStoppedException] {
            throw
        }
        catch {
            # A worker couldn't start, such as in a host without pwsh, or failed: the files compile
            # here instead, with the same results.
            Write-Verbose "Worker processes failed, so the files compile in this process: $($_.Exception.Message)"
            $results = $null
        }
    }
    if ($null -eq $results) {
        Write-Verbose "Compiling $($Sources.Count) file(s), up to $ThrottleLimit at once"
        $results = @(Invoke-BylawFileInRunspace @compile @restriction -ThrottleLimit $ThrottleLimit)
    }
    $diagnostics = [System.Collections.Generic.List[object]]::new()
    $compiled = [System.Collections.Generic.List[object]]::new()
    for ($index = 0; $index -lt $Sources.Count; $index++) {
        $source = $Sources[$index]
        $result = $results[$index]
        Write-Verbose "Compiled $($source.Relative)"
        $diagnostics.AddRange([object[]] @($result.Diagnostics))
        foreach ($policy in $result.Policies) {
            $diagnostics.AddRange([object[]] @($policy.Diagnostics))
            $compiled.Add([pscustomobject]@{ Kind = 'Policy'; Source = $source; Policy = $policy; FileDiagnostics = $result.Diagnostics })
        }
        # An initiative is handled like a policy from here on; only its output folder differs.
        foreach ($initiative in @($result.Initiatives)) {
            $diagnostics.AddRange([object[]] @($initiative.Diagnostics))
            $compiled.Add([pscustomobject]@{ Kind = 'Initiative'; Source = $source; Policy = $initiative; FileDiagnostics = $result.Diagnostics })
        }
        if ($result.Policies.Count -eq 0 -and @($result.Initiatives).Count -eq 0 -and $result.Diagnostics.Count -eq 0) {
            $diagnostics.Add([BylawDiagnostic]::new([BylawSeverity]::Warning, 'BYL5021', 'The file contains no Policy or Initiative blocks.', [BylawSourceLocation]::new($source.File, 0, 0, $null)))
        }
    }
    [pscustomobject]@{ Compiled = $compiled; Diagnostics = $diagnostics }
}

function Test-BylawBuildNameSet {
    # Names are unique across the build, ignoring case, for policies and initiatives together
    # (ADR-0013, ADR-0033): BYL5020 for each one already used.
    param([Parameter(Mandatory)] [AllowEmptyCollection()] [object[]] $Compiled)

    $names = [System.Collections.Generic.Dictionary[string, object]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($entry in $Compiled) {
        $name = $entry.Policy.Name
        if ($names.ContainsKey($name)) {
            $first = $names[$name]
            [BylawDiagnostic]::new([BylawSeverity]::Error, 'BYL5020', "$($entry.Kind) name '$name' is already used by the $($first.Kind.ToLowerInvariant()) at $($first.Source.File):$($first.Policy.Line). Policy and initiative names must be unique across a build, ignoring case.", [BylawSourceLocation]::new($entry.Source.File, $entry.Policy.Line, 0, $entry.Kind))
        }
        else {
            $names[$name] = $entry
        }
    }
}

function Test-BylawBuildPolicySet {
    # The checks that need every policy in the build, once every file has compiled cleanly: a
    # policy with errors has nothing reliable to check. Returns their diagnostics, and adds each one
    # that isn't an error to the result it's about, for -PassThru.
    param([Parameter(Mandatory)] [AllowEmptyCollection()] [object[]] $Compiled)

    # Initiative members against the build's policies (ADR-0034).
    $policyResults = @($Compiled | Where-Object Kind -EQ 'Policy' | ForEach-Object { $_.Policy })
    $initiativeResults = @($Compiled | Where-Object Kind -EQ 'Initiative' | ForEach-Object {
            [pscustomobject]@{ Name = $_.Policy.Name; File = $_.Source.File; Parameters = $_.Policy.Parameters; Members = $_.Policy.Members }
        })
    # The snapshot of the built-in policies, read only when a member is a built-in (ADR-0058).
    $builtIns = $null
    $hasBuiltIn = @($initiativeResults | ForEach-Object { @($_.Members) } | Where-Object { Get-BylawBuiltInPolicyName -DefinitionId $_.DefinitionId }).Count -gt 0
    if ($hasBuiltIn) {
        $builtIns = Get-BylawBuiltInSnapshot
    }
    foreach ($diagnostic in Test-BylawInitiativeMemberSet -Policies $policyResults -Initiatives $initiativeResults -BuiltIns $builtIns) {
        $diagnostic
        # The initiative a warning is about: the last one in the file that starts at or before the
        # member's line.
        $owner = $Compiled | Where-Object { $_.Kind -eq 'Initiative' -and $_.Source.File -eq $diagnostic.Location.File -and $_.Policy.Line -le $diagnostic.Location.Line } |
            Sort-Object { $_.Policy.Line } | Select-Object -Last 1
        if ($owner -and $diagnostic.Severity -ne [BylawSeverity]::Error) {
            $owner.Policy.Diagnostics = @($owner.Policy.Diagnostics) + $diagnostic
        }
    }

    # Security rules and App Service settings checked one way only, with no policy in the build
    # checking the other (ADR-0053).
    $checked = @($Compiled | Where-Object { $_.Kind -eq 'Policy' -and @($_.Policy.Checks).Count } | ForEach-Object {
            [pscustomobject]@{ Name = $_.Policy.Name; File = $_.Source.File; Line = $_.Policy.Line; Checks = @($_.Policy.Checks); Result = $_.Policy }
        })
    foreach ($diagnostic in Test-BylawResourceCheckSet -Policies $checked) {
        $diagnostic
        $owner = $checked | Where-Object { $_.File -eq $diagnostic.Location.File -and $_.Line -eq $diagnostic.Location.Line } | Select-Object -First 1
        if ($owner) {
            $owner.Result.Diagnostics = @($owner.Result.Diagnostics) + $diagnostic
        }
    }
}

function Get-BylawOutputExtension {
    # An output file's extension: the format's, such as .json, or with "fileSuffix": true in
    # bylaw.json, .policy.json or .initiative.json, so policies and initiatives can be told apart
    # in a shared folder, and editors can match a schema by name.
    [OutputType([string])]
    param([Parameter(Mandatory)] [string] $Kind, [Parameter(Mandatory)] [string] $Extension, [switch] $FileSuffix)

    if ($FileSuffix) {
        return ".$($Kind.ToLowerInvariant())$Extension"
    }
    $Extension
}
function Set-BylawBuildOutputFile {
    # Gives each entry its OutputFile, mirroring the source folders (ADR-0011): under the
    # initiatives' folder for an initiative (ADR-0035), the policies' one otherwise. $null when the
    # build writes nothing. With -FileSuffix, from "fileSuffix": true in bylaw.json, the name is
    # <name>.policy.json or <name>.initiative.json.
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Sets a property on in-memory objects only.')]
    param(
        [Parameter(Mandatory)] [AllowEmptyCollection()] [object[]] $Compiled,
        [string] $OutputRoot,
        [string] $InitiativeRoot,
        [Parameter(Mandatory)] [string] $Extension,
        [switch] $FileSuffix
    )

    foreach ($entry in $Compiled) {
        $outputFile = $null
        $root = if ($entry.Kind -eq 'Initiative') { $InitiativeRoot } else { $OutputRoot }
        if ($OutputRoot -and $root) {
            $folder = [System.IO.Path]::GetDirectoryName($entry.Source.Relative)
            $outputFile = [System.IO.Path]::GetFullPath([System.IO.Path]::Combine($root, $folder, $entry.Policy.Name + (Get-BylawOutputExtension -Kind $entry.Kind -Extension $Extension -FileSuffix:$FileSuffix)))
        }
        $entry | Add-Member -NotePropertyName OutputFile -NotePropertyValue $outputFile
    }
}

function Complete-BylawBicepOutput {
    # Gives each entry its OutputText, its file as Bicep (ADR-0064), from the plain JSON its file's
    # runspace emitted. An initiative's members from the build are modules, by their path from the
    # initiative's file. A build that writes nothing lays the files out as it would under one
    # folder, so -PassThru gives the text a build would write there. Returns BYL5016 for each
    # initiative whose policies' files have no relative path from it, as on another drive, which
    # Bicep can't use as a module path.
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Sets a property on in-memory objects only.')]
    param(
        [Parameter(Mandatory)] [AllowEmptyCollection()] [object[]] $Compiled,
        [Parameter(Mandatory)] [string] $TargetScope,
        [Parameter(Mandatory)] [string] $Extension,
        [switch] $FileSuffix
    )

    $layoutRoot = [System.IO.Path]::GetFullPath([System.IO.Path]::Combine([System.IO.Path]::GetTempPath(), 'bylaw-layout'))
    $files = [string[]]::new($Compiled.Count)
    $policyFiles = [System.Collections.Generic.Dictionary[string, string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    for ($index = 0; $index -lt $Compiled.Count; $index++) {
        $entry = $Compiled[$index]
        $file = $entry.OutputFile
        if (-not $file) {
            $name = $entry.Policy.Name + (Get-BylawOutputExtension -Kind $entry.Kind -Extension $Extension -FileSuffix:$FileSuffix)
            $file = [System.IO.Path]::GetFullPath([System.IO.Path]::Combine($layoutRoot, [System.IO.Path]::GetDirectoryName($entry.Source.Relative), $name))
        }
        $files[$index] = $file
        if ($entry.Kind -eq 'Policy') {
            $policyFiles[$entry.Policy.Name] = $file
        }
    }
    for ($index = 0; $index -lt $Compiled.Count; $index++) {
        $entry = $Compiled[$index]
        $document = ConvertFrom-BylawJson -Json $entry.Policy.Text
        $memberPath = @{}
        if ($entry.Kind -eq 'Initiative') {
            $folder = [System.IO.Path]::GetDirectoryName($files[$index])
            foreach ($member in @($document['properties']['policyDefinitions'])) {
                $name = $member['policyDefinitionName']
                if ($name -and $policyFiles.ContainsKey($name)) {
                    $relative = [System.IO.Path]::GetRelativePath($folder, $policyFiles[$name])
                    if ([System.IO.Path]::IsPathRooted($relative)) {
                        [BylawDiagnostic]::new([BylawSeverity]::Error, 'BYL5016', "Initiative '$($entry.Policy.Name)' deploys policy '$name' as a Bicep module, which needs a relative path from $($files[$index]) to $($policyFiles[$name]), and there is none. Put -OutputPath and -InitiativeOutputPath on the same drive.", [BylawSourceLocation]::new($entry.Source.File, $entry.Policy.Line, 0, 'Initiative'))
                        continue
                    }
                    $memberPath[$name] = $relative.Replace('\', '/')
                }
            }
        }
        $text = ConvertTo-BylawBicep -Document $document -Kind $entry.Kind -SourceFile $entry.Source.Relative -TargetScope $TargetScope -MemberPath $memberPath
        $entry | Add-Member -NotePropertyName OutputText -NotePropertyValue $text -Force
    }
}

function Write-BylawBuildOutput {
    # Warns about each file in the output folders this build didn't produce (BYL5030), since Bylaw
    # never deletes output, then writes each entry's file, skipping one that is unchanged. Returns
    # Written, Unchanged and Stale, the number of warnings about files not produced. -WhatIf and
    # -Confirm on Build-Bylaw apply to each file.
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)] [AllowEmptyCollection()] [object[]] $Compiled,
        [Parameter(Mandatory)] [string] $OutputRoot,
        [string] $InitiativeRoot,
        [Parameter(Mandatory)] [string] $Extension,
        # The settings file, which isn't stale output when the build writes into its folder.
        [string] $SettingsPath,
        # With "fileSuffix": true, only files named as Bylaw names them can be stale output.
        [switch] $FileSuffix
    )

    $produced = [System.Collections.Generic.HashSet[string]]::new([string[]] @($Compiled | ForEach-Object { $_.OutputFile }), [System.StringComparer]::OrdinalIgnoreCase)
    # Files a policy reads, such as a deployment template (ADR-0031), are inputs, not stale output.
    foreach ($inputFile in @($Compiled | Where-Object Kind -EQ 'Policy' | ForEach-Object { $_.Policy.Inputs })) {
        if ($inputFile) {
            $null = $produced.Add([System.IO.Path]::GetFullPath($inputFile))
        }
    }
    if ($SettingsPath) {
        $null = $produced.Add($SettingsPath)
    }
    # Both output folders, each once, and every file in them at most once.
    $roots = @($OutputRoot, $InitiativeRoot | Where-Object { $_ } | Sort-Object -Unique)
    $existing = [System.Collections.Generic.SortedSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($root in $roots) {
        if ([System.IO.Directory]::Exists($root)) {
            $patterns = if ($FileSuffix) { @('Policy', 'Initiative' | ForEach-Object { '*' + (Get-BylawOutputExtension -Kind $_ -Extension $Extension -FileSuffix) }) } else { @('*' + $Extension) }
            foreach ($pattern in $patterns) {
                foreach ($file in [System.IO.Directory]::GetFiles($root, $pattern, [System.IO.SearchOption]::AllDirectories)) {
                    $null = $existing.Add($file)
                }
            }
        }
    }
    $stale = 0
    foreach ($file in $existing) {
        if (-not $produced.Contains($file)) {
            $stale++
            Write-BylawDiagnosticBlock -Diagnostics ([BylawDiagnostic]::new([BylawSeverity]::Warning, 'BYL5030', 'This file was not produced by this build. Bylaw never deletes output; remove it if its policy or initiative is gone.', [BylawSourceLocation]::new($file, 0, 0, $null)))
        }
    }

    $encoding = [System.Text.UTF8Encoding]::new($false)
    $written = 0
    $unchanged = 0
    foreach ($entry in $Compiled) {
        $file = $entry.OutputFile
        $text = Get-BylawBuildOutputText -Entry $entry
        if ([System.IO.File]::Exists($file) -and [System.IO.File]::ReadAllText($file, $encoding) -ceq $text) {
            Write-Verbose "Unchanged $file"
            $unchanged++
            continue
        }
        $what = if ($entry.Kind -eq 'Initiative') { 'Write initiative definition' } else { 'Write policy definition' }
        if ($PSCmdlet.ShouldProcess($file, $what)) {
            $null = [System.IO.Directory]::CreateDirectory([System.IO.Path]::GetDirectoryName($file))
            [System.IO.File]::WriteAllText($file, $text, $encoding)
        }
        $written++
    }
    [pscustomobject]@{ Written = $written; Unchanged = $unchanged; Stale = $stale }
}

function Get-BylawBuildOutputText {
    # What an entry's file holds: its Bicep (ADR-0064), or else its JSON.
    [OutputType([string])]
    param([Parameter(Mandatory)] [object] $Entry)

    if ($Entry.PSObject.Properties['OutputText'] -and $null -ne $Entry.OutputText) {
        return $Entry.OutputText
    }
    $Entry.Policy.Text
}

function ConvertTo-BylawBuildResult {
    # -PassThru's result for each policy and initiative, with the warnings and Information about it
    # that weren't suppressed, as diagnostics, and what a suppression hid, with its reason
    # (ADR-0054). Each prints as the line the console shows, so a script can read it as text.
    param(
        [Parameter(Mandatory)] [AllowEmptyCollection()] [object[]] $Compiled,
        [Parameter(Mandatory)] [object] $Suppression,
        [Parameter(Mandatory)] [AllowEmptyCollection()] [System.Collections.Generic.HashSet[object]] $SuppressedSet
    )

    foreach ($entry in $Compiled) {
        $all = @(@($entry.FileDiagnostics) + @($entry.Policy.Diagnostics))
        $shown = @($all | Where-Object { -not $SuppressedSet.Contains($_) })
        $warnings = @($shown | Where-Object Severity -EQ ([BylawSeverity]::Warning))
        $notes = @($shown | Where-Object Severity -EQ ([BylawSeverity]::Information))
        $hidden = @($Suppression.Suppressed | Where-Object { $all -contains $_.Diagnostic } | ForEach-Object {
                $item = [pscustomobject]@{ PSTypeName = 'Bylaw.SuppressedDiagnostic'; Code = $_.Diagnostic.Code; Diagnostic = $_.Diagnostic; Reason = $_.Reason }
                $item | Add-Member -MemberType ScriptMethod -Name ToString -Value { "$($this.Diagnostic) (suppressed: $($this.Reason))" } -Force -PassThru
            })
        [pscustomobject]@{
            PSTypeName  = 'Bylaw.BuildResult'
            Kind        = $entry.Kind
            Name        = $entry.Policy.Name
            SourceFile  = $entry.Source.File
            SourceLine  = $entry.Policy.Line
            OutputFile  = $entry.OutputFile
            # The definition as JSON in every format, for Test-BylawCompliance and other tools;
            # Text is what the file holds, which for Bicep isn't JSON (ADR-0064).
            Json        = $entry.Policy.Text
            Text        = Get-BylawBuildOutputText -Entry $entry
            Warnings    = [object[]] $warnings
            # Information diagnostics, which the console hides unless asked for (ADR-0053).
            Information = [object[]] $notes
            Suppressed  = [object[]] $hidden
        }
    }
}
