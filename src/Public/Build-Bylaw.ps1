function Build-Bylaw {
    <#
    .SYNOPSIS
        Compiles *.bylaw.ps1 files to Azure Policy definition files.

    .DESCRIPTION
        Finds *.bylaw.ps1 files under -Path (recursively), compiles each one in a fresh runspace,
        and writes one file per policy to -OutputPath, mirroring the source folder structure.
        Initiatives are written the same way, to -InitiativeOutputPath (ADR-0035).

        Every file is compiled and every error is reported before the build fails. If anything
        fails, no files are written.

        Each error and warning is shown as a block: where it is and its code, then the message and a
        link to its page on the documentation site. A build ends with one line saying what it
        built, where, and how many files it wrote. Both go to the host, out of the pipeline: -InformationAction Ignore
        hides them. The error itself, and -PassThru's results, are for scripts. While it compiles, a
        progress bar counts the files done; $ProgressPreference = 'SilentlyContinue' hides it.

        Compiling a policy file runs it: .bylaw.ps1 files are PowerShell scripts and run with your
        permissions. Don't build files you don't trust.

    .PARAMETER Path
        Source files or folders. Defaults to the current folder.

    .PARAMETER OutputPath
        Output folder. Required unless -PassThru is used. A relative path is relative to the current
        location. A folder that doesn't exist is created; one that is a file, or on a drive that
        doesn't exist, fails the build before anything is compiled (BYL5041).

    .PARAMETER Format
        Output format. Defaults to format in bylaw.json, then to PlainJson (ADR-0011):
          PlainJson writes { name, properties } definitions, as Azure publishes built-in ones,
          for New-AzPolicyDefinition, the Azure CLI, Bicep or Terraform (ADR-0027). The policy is
          emitted as written: a literal effect stays literal and nothing is generated.
          Epac writes EPAC policy definition files, with a $schema, and generates what EPAC
          requires, such as an effect parameter (ADR-0023). Set "format": "Epac" in bylaw.json
          to use it for every build of an EPAC project.

    .PARAMETER InitiativeOutputPath
        Folder for initiatives. Defaults to initiativeOutputPath in bylaw.json, then to -OutputPath.
        For EPAC, use its policySetDefinitions folder (ADR-0035).

    .PARAMETER DefinitionScope
        The scope the build's policies are deployed at, such as
        /providers/Microsoft.Management/managementGroups/contoso. Plain JSON initiatives need it to
        give their members from the build a full policyDefinitionId (ADR-0035). Defaults to
        definitionScope in bylaw.json.

    .PARAMETER PassThru
        Returns one result per policy and initiative: Kind, Name, SourceFile, SourceLine,
        OutputFile, Json, Warnings. Without -OutputPath, compiles in memory and writes nothing.

    .PARAMETER Settings
        Path to a bylaw.json settings file. By default, the nearest bylaw.json at or above -Path
        is used, up to the repository root.

    .PARAMETER AliasCachePath
        Alias snapshot to resolve and validate aliases against, instead of the default.

    .PARAMETER RoleCachePath
        Role map to resolve Modify -Role names against, instead of the default.

    .PARAMETER AllowUnknownAlias
        Reports unknown aliases as warnings instead of errors, for the whole build.

    .PARAMETER ThrottleLimit
        How many files to compile at once, each in its own fresh runspace. Defaults to the number
        of processors, at most 16. Use 1 to compile one file at a time. Output is the same either way.

    .PARAMETER WarningsAsErrors
        Fails the build when a warning that isn't suppressed remains, as an error does, so nothing is
        written. Information never fails it. "warningsAsErrors": true in bylaw.json does the same for
        every build (ADR-0054).

    .EXAMPLE
        Build-Bylaw -Path ./policies -OutputPath ./Definitions/policyDefinitions

    .EXAMPLE
        Build-Bylaw -Path ./policies/storage.bylaw.ps1 -PassThru | Select-Object Name, Json

    .EXAMPLE
        Get-ChildItem ./policies -Filter *.bylaw.ps1 -Recurse | Build-Bylaw -OutputPath ./out

        Builds the files Get-ChildItem finds. Piped files are compiled together, as one build, so
        names are checked for clashes across all of them and initiatives can include their policies.

    .EXAMPLE
        Build-Bylaw ./policies -OutputPath ./Definitions/policyDefinitions -InitiativeOutputPath ./Definitions/policySetDefinitions -Format Epac

        Builds EPAC files into an EPAC project's folders. To use EPAC for every build, set
        "format": "Epac" in bylaw.json instead.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType('Bylaw.BuildResult')]
    param(
        [Parameter(Position = 0, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [Alias('FullName')]
        [string[]] $Path = '.',

        [Parameter(Position = 1)]
        [string] $OutputPath,

        [string] $InitiativeOutputPath,

        [string] $DefinitionScope,

        [ValidateSet('Epac', 'PlainJson')]
        [string] $Format,

        [switch] $PassThru,

        [string] $Settings,

        [string] $AliasCachePath,

        [string] $RoleCachePath,

        [switch] $AllowUnknownAlias,

        [ValidateRange(1, 64)]
        [int] $ThrottleLimit,

        [switch] $WarningsAsErrors
    )

    begin {
        $paths = [System.Collections.Generic.List[string]]::new()
        $stopwatch = [System.Diagnostics.Stopwatch]::StartNew()
    }

    process {
        foreach ($item in $Path) {
            $paths.Add($item)
        }
    }

    end {
        if (-not $OutputPath -and -not $PassThru) {
            $PSCmdlet.ThrowTerminatingError((New-BylawErrorRecord -Message 'Specify -OutputPath, or -PassThru to compile in memory.' -Id 'BylawOutputPathRequired' -Category InvalidArgument))
        }
        if ($paths.Count -eq 0) {
            $paths.Add('.')
        }
        # Discovery (ADR-0013).
        $discovery = Find-BylawSourceFile -Path $paths.ToArray()
        if ($discovery.Diagnostics.Count -gt 0) {
            Write-BylawDiagnosticBlock -Diagnostics $discovery.Diagnostics
            $PSCmdlet.ThrowTerminatingError((New-BylawBuildErrorRecord -Diagnostics $discovery.Diagnostics))
        }
        $sources = $discovery.Files
        if ($sources.Count -eq 0) {
            Write-Warning "No *.bylaw.ps1 files found in: $($paths -join ', ')"
            return
        }

        # Settings (ADR-0012), alias snapshot (ADR-0008) and role map (ADR-0022), read once for the
        # whole build.
        $settingsPath = if ($Settings) { $Settings } else { Find-BylawSettingsFile -StartPath $sources[0].Root }
        $settingsResult = Read-BylawSettingsFile -Path $settingsPath
        if ($settingsResult.Diagnostics.Count -gt 0) {
            Write-BylawDiagnosticBlock -Diagnostics $settingsResult.Diagnostics
            $PSCmdlet.ThrowTerminatingError((New-BylawBuildErrorRecord -Diagnostics $settingsResult.Diagnostics))
        }
        if ($settingsResult.Settings.Path) {
            Write-Verbose "Settings: $($settingsResult.Settings.Path) (language version $($settingsResult.Settings.LanguageVersion))"
        }
        # The format: -Format, then format in bylaw.json, then plain JSON (ADR-0011).
        $formatName = if ($Format) { $Format } elseif ($settingsResult.Settings.Format) { $settingsResult.Settings.Format } else { 'PlainJson' }
        $emitter = Get-BylawEmitter -Format $formatName
        Write-Verbose "Format: $formatName"

        # The output folders, resolved as PowerShell resolves paths and checked before any compiling,
        # so one that can't be used fails fast (BYL5041). One that doesn't exist yet is created.
        $outputProblems = [System.Collections.Generic.List[object]]::new()
        $outputRoot = $null
        if ($OutputPath) {
            $resolvedOutput = Resolve-BylawOutputPath -Cmdlet $PSCmdlet -Path $OutputPath -Parameter '-OutputPath'
            $outputRoot = $resolvedOutput.Path
            if ($resolvedOutput.Diagnostic) { $outputProblems.Add($resolvedOutput.Diagnostic) }
        }
        $initiativePath, $initiativeSource = if ($InitiativeOutputPath) { $InitiativeOutputPath, '-InitiativeOutputPath' } else { $settingsResult.Settings.InitiativeOutputPath, 'initiativeOutputPath in bylaw.json,' }
        $initiativeRoot = $outputRoot
        if ($initiativePath) {
            $resolvedInitiative = Resolve-BylawOutputPath -Cmdlet $PSCmdlet -Path $initiativePath -Parameter $initiativeSource
            $initiativeRoot = $resolvedInitiative.Path
            if ($resolvedInitiative.Diagnostic) { $outputProblems.Add($resolvedInitiative.Diagnostic) }
        }
        if ($outputProblems.Count -gt 0) {
            Write-BylawDiagnosticBlock -Diagnostics $outputProblems
            $PSCmdlet.ThrowTerminatingError((New-BylawBuildErrorRecord -Diagnostics $outputProblems))
        }
        try {
            $snapshotPath = Resolve-BylawAliasSnapshotPath -AliasCachePath $AliasCachePath -SettingsAliasCache $settingsResult.Settings.AliasCache
            $snapshotData = Read-BylawAliasSnapshotData -Path $snapshotPath
        }
        catch {
            $PSCmdlet.ThrowTerminatingError((New-BylawErrorRecord -Message $_.Exception.Message -Id 'BylawAliasSnapshot' -Category ObjectNotFound))
        }
        Write-Verbose "Alias snapshot: $($snapshotData.Path)"
        try {
            $roleMapPath = Resolve-BylawRoleMapPath -RoleCachePath $RoleCachePath -SettingsRoleCache $settingsResult.Settings.RoleCache
            $roleData = Read-BylawRoleMapData -Path $roleMapPath
        }
        catch {
            $PSCmdlet.ThrowTerminatingError((New-BylawErrorRecord -Message $_.Exception.Message -Id 'BylawRoleMap' -Category ObjectNotFound))
        }
        Write-Verbose "Role map: $($roleData.Path)"

        # The scope for plain JSON initiatives' member IDs (ADR-0035).
        $scope = $settingsResult.Settings.DefinitionScope
        if ($PSBoundParameters.ContainsKey('DefinitionScope')) {
            $problem = Get-BylawDefinitionScopeProblem -Scope $DefinitionScope
            if ($problem) {
                $scopeError = [BylawDiagnostic]::new([BylawSeverity]::Error, 'BYL5006', "-DefinitionScope $problem", $null)
                Write-BylawDiagnosticBlock -Diagnostics $scopeError
                $record = New-BylawErrorRecord -Message $scopeError.ToString() -Id 'BylawDefinitionScope' -Category InvalidArgument
                $record.ErrorDetails = [System.Management.Automation.ErrorDetails]::new('Build failed with 1 error, shown above.')
                $PSCmdlet.ThrowTerminatingError($record)
            }
            $scope = $DefinitionScope
        }

        # Compile every file, one fresh runspace each, several at once (ADR-0014).
        # Results come back in file order, so output doesn't depend on which file finishes first.
        $throttle = if ($PSBoundParameters.ContainsKey('ThrottleLimit')) { $ThrottleLimit } else { Get-BylawDefaultThrottleLimit }
        $throttle = [Math]::Min($throttle, $sources.Count)
        Write-Verbose "Compiling $($sources.Count) file(s), up to $throttle at once"
        $results = @(Invoke-BylawFileInRunspace -File @($sources.File) -SnapshotData $snapshotData -RoleData $roleData -AllowUnknownAlias $AllowUnknownAlias.IsPresent -Format $emitter.Name -DefinitionScope $scope -ThrottleLimit $throttle)
        $diagnostics = [System.Collections.Generic.List[object]]::new()
        $compiled = [System.Collections.Generic.List[object]]::new()
        for ($index = 0; $index -lt $sources.Count; $index++) {
            $source = $sources[$index]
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

        # Names are unique across the build, ignoring case, for policies and initiatives together
        # (ADR-0013, ADR-0033).
        $names = [System.Collections.Generic.Dictionary[string, object]]::new([System.StringComparer]::OrdinalIgnoreCase)
        foreach ($entry in $compiled) {
            $name = $entry.Policy.Name
            if ($names.ContainsKey($name)) {
                $first = $names[$name]
                $diagnostics.Add([BylawDiagnostic]::new([BylawSeverity]::Error, 'BYL5020', "$($entry.Kind) name '$name' is already used by the $($first.Kind.ToLowerInvariant()) at $($first.Source.File):$($first.Policy.Line). Policy and initiative names must be unique across a build, ignoring case.", [BylawSourceLocation]::new($entry.Source.File, $entry.Policy.Line, 0, $entry.Kind)))
            }
            else {
                $names[$name] = $entry
            }
        }

        # Initiative members against the build's policies, once every file has compiled (ADR-0034).
        # Only when the files compiled cleanly: a policy with errors has nothing reliable to check.
        if (@($diagnostics | Where-Object Severity -EQ ([BylawSeverity]::Error)).Count -eq 0) {
            $policyResults = @($compiled | Where-Object Kind -EQ 'Policy' | ForEach-Object Policy)
            $initiativeResults = @($compiled | Where-Object Kind -EQ 'Initiative' | ForEach-Object {
                    [pscustomobject]@{ Name = $_.Policy.Name; File = $_.Source.File; Parameters = $_.Policy.Parameters; Members = $_.Policy.Members }
                })
            foreach ($diagnostic in Test-BylawInitiativeMemberSet -Policies $policyResults -Initiatives $initiativeResults) {
                $diagnostics.Add($diagnostic)
                # -PassThru reports warnings with the initiative they're about: the last one in the
                # file that starts at or before the member's line.
                $owner = $compiled | Where-Object { $_.Kind -eq 'Initiative' -and $_.Source.File -eq $diagnostic.Location.File -and $_.Policy.Line -le $diagnostic.Location.Line } |
                    Sort-Object { $_.Policy.Line } | Select-Object -Last 1
                if ($owner -and $diagnostic.Severity -ne [BylawSeverity]::Error) {
                    $owner.Policy.Diagnostics = @($owner.Policy.Diagnostics) + $diagnostic
                }
            }

            # Security rules and App Service settings checked one way only, with no policy in the
            # build checking the other (#77). -PassThru reports each with the policy it's about.
            $checked = @($compiled | Where-Object { $_.Kind -eq 'Policy' -and @($_.Policy.Checks).Count } | ForEach-Object {
                    [pscustomobject]@{ Name = $_.Policy.Name; File = $_.Source.File; Line = $_.Policy.Line; Checks = @($_.Policy.Checks); Result = $_.Policy }
                })
            foreach ($diagnostic in Test-BylawResourceCheckSet -Policies $checked) {
                $diagnostics.Add($diagnostic)
                $owner = $checked | Where-Object { $_.File -eq $diagnostic.Location.File -and $_.Line -eq $diagnostic.Location.Line } | Select-Object -First 1
                if ($owner) {
                    $owner.Result.Diagnostics = @($owner.Result.Diagnostics) + $diagnostic
                }
            }
        }

        # Suppressions (ADR-0054): bylaw-suppress comments in the files, and bylaw.json's suppress.
        # A comment that suppressed nothing is reported only when every file compiled cleanly.
        $comments = @(foreach ($source in $sources) { Get-BylawSuppressionComment -File $source.File })
        $clean = @($diagnostics | Where-Object Severity -EQ ([BylawSeverity]::Error)).Count -eq 0
        $suppression = Invoke-BylawSuppression -Diagnostics $diagnostics.ToArray() -Comments $comments -Project $settingsResult.Settings.Suppress -Report:$clean
        $suppressedSet = [System.Collections.Generic.HashSet[object]]::new([System.Collections.Generic.ReferenceEqualityComparer]::Instance)
        foreach ($item in $suppression.Suppressed) {
            $null = $suppressedSet.Add($item.Diagnostic)
        }
        foreach ($diagnostic in $suppression.Added) {
            $diagnostics.Add($diagnostic)
        }
        $reported = @($diagnostics | Where-Object { -not $suppressedSet.Contains($_) })

        $warnings = @($reported | Where-Object Severity -EQ ([BylawSeverity]::Warning))
        $errors = @($reported | Where-Object Severity -EQ ([BylawSeverity]::Error))
        # -WarningsAsErrors, or warningsAsErrors in bylaw.json: a warning that remains fails the build,
        # shown once, as an error (ADR-0054).
        $asErrors = ($WarningsAsErrors -or $settingsResult.Settings.WarningsAsErrors) -and $warnings.Count -gt 0
        if ($asErrors) {
            $errors = @($errors) + @($warnings | ForEach-Object { [BylawDiagnostic]::new([BylawSeverity]::Error, $_.Code, "$($_.Message) This is a warning, which fails the build with -WarningsAsErrors.", $_.Location) })
        }
        else {
            Write-BylawDiagnosticBlock -Diagnostics $warnings
        }
        $warningCount = $warnings.Count
        # Hidden unless asked for, with -InformationAction Continue (ADR-0053).
        $information = @($reported | Where-Object Severity -EQ ([BylawSeverity]::Information))
        Write-BylawDiagnosticBlock -Diagnostics $information
        if ($errors.Count -gt 0) {
            # No partial output: nothing is written when any file fails.
            Write-BylawDiagnosticBlock -Diagnostics $errors
            $PSCmdlet.ThrowTerminatingError((New-BylawBuildErrorRecord -Diagnostics $errors))
        }

        # Output, mirroring the source folders (ADR-0011). Initiatives go to their own folder, which
        # defaults to the policies' one (ADR-0035).
        # $outputRoot and $initiativeRoot were resolved and checked before compiling.
        foreach ($entry in $compiled) {
            $outputFile = $null
            $root = if ($entry.Kind -eq 'Initiative') { $initiativeRoot } else { $outputRoot }
            if ($outputRoot -and $root) {
                $folder = [System.IO.Path]::GetDirectoryName($entry.Source.Relative)
                $outputFile = [System.IO.Path]::GetFullPath([System.IO.Path]::Combine($root, $folder, $entry.Policy.Name + $emitter.FileExtension))
            }
            $entry | Add-Member -NotePropertyName OutputFile -NotePropertyValue $outputFile
        }

        if ($outputRoot) {
            $produced = [System.Collections.Generic.HashSet[string]]::new([string[]] @($compiled | ForEach-Object OutputFile), [System.StringComparer]::OrdinalIgnoreCase)
            # Files a policy reads, such as a deployment template (ADR-0031), are inputs, not stale output.
            foreach ($inputFile in @($compiled | Where-Object Kind -EQ 'Policy' | ForEach-Object { $_.Policy.Inputs })) {
                if ($inputFile) {
                    $null = $produced.Add([System.IO.Path]::GetFullPath($inputFile))
                }
            }
            # So is the settings file, when the build writes into the folder it is in.
            if ($settingsResult.Settings.Path) {
                $null = $produced.Add($settingsResult.Settings.Path)
            }
            # Both output folders, each once, and every file in them at most once.
            $roots = @($outputRoot, $initiativeRoot | Where-Object { $_ } | Sort-Object -Unique)
            $existing = [System.Collections.Generic.SortedSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
            foreach ($root in $roots) {
                if ([System.IO.Directory]::Exists($root)) {
                    foreach ($file in [System.IO.Directory]::GetFiles($root, '*' + $emitter.FileExtension, [System.IO.SearchOption]::AllDirectories)) {
                        $null = $existing.Add($file)
                    }
                }
            }
            foreach ($stale in $existing) {
                if (-not $produced.Contains($stale)) {
                    $warningCount++
                    Write-BylawDiagnosticBlock -Diagnostics ([BylawDiagnostic]::new([BylawSeverity]::Warning, 'BYL5030', 'This file was not produced by this build. Bylaw never deletes output; remove it if its policy or initiative is gone.', [BylawSourceLocation]::new($stale, 0, 0, $null)))
                }
            }
            $encoding = [System.Text.UTF8Encoding]::new($false)
            $written = 0
            $unchanged = 0
            foreach ($entry in $compiled) {
                $file = $entry.OutputFile
                if ([System.IO.File]::Exists($file) -and [System.IO.File]::ReadAllText($file, $encoding) -ceq $entry.Policy.Text) {
                    Write-Verbose "Unchanged $file"
                    $unchanged++
                    continue
                }
                $what = if ($entry.Kind -eq 'Initiative') { 'Write initiative definition' } else { 'Write policy definition' }
                if ($PSCmdlet.ShouldProcess($file, $what)) {
                    $null = [System.IO.Directory]::CreateDirectory([System.IO.Path]::GetDirectoryName($file))
                    [System.IO.File]::WriteAllText($file, $entry.Policy.Text, $encoding)
                }
                $written++
            }
        }

        if ($PassThru) {
            foreach ($entry in $compiled) {
                $all = @(@($entry.FileDiagnostics) + @($entry.Policy.Diagnostics))
                $shown = @($all | Where-Object { -not $suppressedSet.Contains($_) })
                $warnings = @($shown | Where-Object Severity -EQ ([BylawSeverity]::Warning) | ForEach-Object { $_.ToString() })
                $notes = @($shown | Where-Object Severity -EQ ([BylawSeverity]::Information) | ForEach-Object { $_.ToString() })
                # What a suppression hid, with its reason (ADR-0054).
                $hidden = @($suppression.Suppressed | Where-Object { $all -contains $_.Diagnostic } | ForEach-Object { "$($_.Diagnostic) (suppressed: $($_.Reason))" })
                [pscustomobject]@{
                    PSTypeName = 'Bylaw.BuildResult'
                    Kind       = $entry.Kind
                    Name       = $entry.Policy.Name
                    SourceFile = $entry.Source.File
                    SourceLine = $entry.Policy.Line
                    OutputFile = $entry.OutputFile
                    Json       = $entry.Policy.Text
                    Warnings   = [string[]] $warnings
                    # Information diagnostics, which the console hides unless asked for (ADR-0053).
                    Information = [string[]] $notes
                    Suppressed = [string[]] $hidden
                }
            }
        }

        # One line for people reading the console, as Pester ends with; -PassThru has the objects.
        $policies = @($compiled | Where-Object Kind -EQ 'Policy').Count
        $initiatives = @($compiled | Where-Object Kind -EQ 'Initiative').Count
        $folders = @(if ($outputRoot) { $outputRoot; if ($initiatives -gt 0 -and $initiativeRoot -ne $outputRoot) { $initiativeRoot } })
        $summary = @{
            Policies    = $policies
            Initiatives = $initiatives
            OutputPath  = $folders
            Source      = Get-BylawSourceText -Path @($paths | ForEach-Object { [System.IO.Path]::GetFullPath($PSCmdlet.GetUnresolvedProviderPathFromPSPath($_)) })
            Written     = $(if ($outputRoot) { $written } else { 0 })
            Unchanged   = $(if ($outputRoot) { $unchanged } else { 0 })
            Warnings    = $warningCount
            Information = $information.Count
            InformationShown = $InformationPreference -eq 'Continue'
            Suppressed  = @($suppression.Suppressed).Count
            Elapsed     = $stopwatch.Elapsed
            WouldWrite  = [bool] $WhatIfPreference
        }
        Write-BylawSummary -Text (Format-BylawBuildSummary @summary)
    }
}
