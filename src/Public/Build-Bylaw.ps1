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
        permissions. Don't build files you don't trust. To build files you don't control, such as
        those in a pull request, use -Restricted, which runs only Bylaw's keywords (ADR-0047).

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
        give their members from the build a full policyDefinitionId (ADR-0035). It can also be a
        token your deployment replaces with a scope, such as {policyLocationResourceId}, which the
        IDs then keep. Defaults to definitionScope in bylaw.json.

    .PARAMETER PassThru
        Returns one result per policy and initiative: Kind, Name, SourceFile, SourceLine,
        OutputFile, Json, Warnings, Information and Suppressed. Warnings and Information are
        diagnostics, with Code, Severity, Message and Location, and Suppressed has each one a
        suppression hid, with its Reason; each prints as the line the console shows. Without
        -OutputPath, compiles in memory and writes nothing.

    .PARAMETER SettingsPath
        Path to a bylaw.json settings file. -Settings is an alias. By default, the nearest bylaw.json at or above -Path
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

    .PARAMETER Restricted
        Compiles only files made of Bylaw's keywords, literals, hashtables, arrays and variables
        assigned those, for pipelines that build files they can't trust (ADR-0047). Each file is
        checked before any of it runs, and one that uses anything else, such as a loop, a function or
        another command, fails with BYL1068 at its line and doesn't run. Keywords read template files
        only from under the project root: the folder holding bylaw.json, or the folder being built.
        "restricted": true in bylaw.json does the same for every build, and nothing in a file or in
        bylaw.json turns it off.

    .EXAMPLE
        Build-Bylaw -Path ./policies -OutputPath ./Definitions/policyDefinitions

    .EXAMPLE
        Build-Bylaw -Path ./policies -OutputPath ./out -Restricted

        Builds a pull request's files without running anything but Bylaw's keywords.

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

        [Alias('Settings')]
        [string] $SettingsPath,

        [string] $AliasCachePath,

        [string] $RoleCachePath,

        [switch] $AllowUnknownAlias,

        [ValidateRange(1, 64)]
        [int] $ThrottleLimit,

        [switch] $WarningsAsErrors,

        [switch] $Restricted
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

        # 1. The files to build (ADR-0013).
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

        # 2. What the whole build reads once: settings (ADR-0012), the format (ADR-0011), the output
        # folders, the alias snapshot (ADR-0008), the role map (ADR-0022) and the definition scope
        # (ADR-0035). Each is checked before any file is compiled, so a problem fails fast.
        $settingsPath = if ($SettingsPath) { $SettingsPath } else { Find-BylawSettingsFile -StartPath $sources[0].Root }
        $settingsResult = Read-BylawSettingsFile -Path $settingsPath
        if ($settingsResult.Diagnostics.Count -gt 0) {
            Write-BylawDiagnosticBlock -Diagnostics $settingsResult.Diagnostics
            $PSCmdlet.ThrowTerminatingError((New-BylawBuildErrorRecord -Diagnostics $settingsResult.Diagnostics))
        }
        if ($settingsResult.Settings.Path) {
            Write-Verbose "Settings: $($settingsResult.Settings.Path) (language version $($settingsResult.Settings.LanguageVersion))"
        }
        # -Format, then format in bylaw.json, then plain JSON.
        $formatName = if ($Format) { $Format } elseif ($settingsResult.Settings.Format) { $settingsResult.Settings.Format } else { 'PlainJson' }
        $emitter = Get-BylawEmitter -Format $formatName
        Write-Verbose "Format: $formatName"

        $folders = Resolve-BylawBuildOutputFolder -Cmdlet $PSCmdlet -OutputPath $OutputPath -InitiativeOutputPath $InitiativeOutputPath -Settings $settingsResult.Settings
        if ($folders.Diagnostics.Count -gt 0) {
            Write-BylawDiagnosticBlock -Diagnostics $folders.Diagnostics
            $PSCmdlet.ThrowTerminatingError((New-BylawBuildErrorRecord -Diagnostics $folders.Diagnostics))
        }
        $outputRoot = $folders.OutputRoot
        $initiativeRoot = $folders.InitiativeRoot

        try {
            $snapshotPath = Resolve-BylawAliasSnapshotPath -AliasCachePath $AliasCachePath -SettingsAliasCache $settingsResult.Settings.AliasCache
            $snapshotData = Read-BylawAliasSnapshotData -Path $snapshotPath
        }
        catch {
            $PSCmdlet.ThrowTerminatingError((New-BylawErrorRecord -Message $_.Exception.Message -Id 'BylawAliasSnapshot' -Category ObjectNotFound))
        }
        Write-Verbose "Alias snapshot: $($snapshotData.Description)"
        try {
            $roleMapPath = Resolve-BylawRoleMapPath -RoleCachePath $RoleCachePath -SettingsRoleCache $settingsResult.Settings.RoleCache
            $roleData = Read-BylawRoleMapData -Path $roleMapPath
        }
        catch {
            $PSCmdlet.ThrowTerminatingError((New-BylawErrorRecord -Message $_.Exception.Message -Id 'BylawRoleMap' -Category ObjectNotFound))
        }
        Write-Verbose "Role map: $($roleData.Path)"

        # The scope for plain JSON initiatives' member IDs: -DefinitionScope, then bylaw.json.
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

        # 3. Compile every file, each in its own runspace (ADR-0014).
        $throttle = if ($PSBoundParameters.ContainsKey('ThrottleLimit')) { $ThrottleLimit } else { Get-BylawDefaultThrottleLimit }
        $throttle = [Math]::Min($throttle, $sources.Count)
        # Restricted mode, from -Restricted or bylaw.json; neither can turn the other off (ADR-0047).
        $isRestricted = $Restricted.IsPresent -or $settingsResult.Settings.Restricted
        if ($isRestricted) {
            Write-Verbose 'Restricted mode: files may use only Bylaw''s keywords and literals'
        }
        $compile = Invoke-BylawBuildCompile -Sources @($sources) -SnapshotData $snapshotData -RoleData $roleData -AllowUnknownAlias $AllowUnknownAlias.IsPresent -Format $emitter.Name -DefinitionScope $scope -ThrottleLimit $throttle -Restricted $isRestricted -SettingsPath $settingsResult.Settings.Path -Provenance $settingsResult.Settings.Provenance
        $compiled = $compile.Compiled
        $diagnostics = $compile.Diagnostics

        # 4. The checks across the build: unique names, then, when every file compiled cleanly,
        # initiative members and resource checks against the build's policies.
        foreach ($diagnostic in Test-BylawBuildNameSet -Compiled @($compiled)) {
            $diagnostics.Add($diagnostic)
        }
        if (@($diagnostics | Where-Object Severity -EQ ([BylawSeverity]::Error)).Count -eq 0) {
            foreach ($diagnostic in Test-BylawBuildPolicySet -Compiled @($compiled)) {
                $diagnostics.Add($diagnostic)
            }
        }

        # 5. Suppressions (ADR-0054): bylaw-suppress comments in the files, and bylaw.json's suppress.
        # A comment that suppressed nothing is reported only when every file compiled cleanly.
        $comments = @(foreach ($source in $sources) { Get-BylawSuppressionComment -File $source.File })
        $clean = @($diagnostics | Where-Object Severity -EQ ([BylawSeverity]::Error)).Count -eq 0
        $suppression = Invoke-BylawSuppression -Diagnostics $diagnostics.ToArray() -Comments $comments -Project $settingsResult.Settings.Suppress -ProjectPath $settingsResult.Settings.Path -Report:$clean
        $suppressedSet = [System.Collections.Generic.HashSet[object]]::new([System.Collections.Generic.ReferenceEqualityComparer]::Instance)
        foreach ($item in $suppression.Suppressed) {
            $null = $suppressedSet.Add($item.Diagnostic)
        }
        foreach ($diagnostic in $suppression.Added) {
            $diagnostics.Add($diagnostic)
        }
        $reported = @($diagnostics | Where-Object { -not $suppressedSet.Contains($_) })

        # 6. Report what remains, and stop on any error: nothing is written when any file fails.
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
            Write-BylawDiagnosticBlock -Diagnostics $errors
            $PSCmdlet.ThrowTerminatingError((New-BylawBuildErrorRecord -Diagnostics $errors))
        }

        # 7. The output: a file for each policy and initiative, unless only -PassThru was asked for.
        Set-BylawBuildOutputFile -Compiled @($compiled) -OutputRoot $outputRoot -InitiativeRoot $initiativeRoot -Extension $emitter.FileExtension -FileSuffix:$settingsResult.Settings.FileSuffix
        $output = [pscustomobject]@{ Written = 0; Unchanged = 0; Stale = 0 }
        if ($outputRoot) {
            $output = Write-BylawBuildOutput -Compiled @($compiled) -OutputRoot $outputRoot -InitiativeRoot $initiativeRoot -Extension $emitter.FileExtension -SettingsPath $settingsResult.Settings.Path -FileSuffix:$settingsResult.Settings.FileSuffix
            $warningCount += $output.Stale
        }
        if ($PassThru) {
            ConvertTo-BylawBuildResult -Compiled @($compiled) -Suppression $suppression -SuppressedSet $suppressedSet
        }

        # 8. One line for people reading the console, as Pester ends with; -PassThru has the objects.
        $policies = @($compiled | Where-Object Kind -EQ 'Policy').Count
        $initiatives = @($compiled | Where-Object Kind -EQ 'Initiative').Count
        $outputFolders = @(if ($outputRoot) { $outputRoot; if ($initiatives -gt 0 -and $initiativeRoot -ne $outputRoot) { $initiativeRoot } })
        $summary = @{
            Policies         = $policies
            Initiatives      = $initiatives
            OutputPath       = $outputFolders
            Source           = Get-BylawSourceText -Path @($paths | ForEach-Object { [System.IO.Path]::GetFullPath($PSCmdlet.GetUnresolvedProviderPathFromPSPath($_)) })
            Written          = $output.Written
            Unchanged        = $output.Unchanged
            Warnings         = $warningCount
            Information      = $information.Count
            InformationShown = $InformationPreference -eq 'Continue'
            Suppressed       = @($suppression.Suppressed).Count
            Elapsed          = $stopwatch.Elapsed
            WouldWrite       = [bool] $WhatIfPreference
        }
        Write-BylawSummary -Text (Format-BylawBuildSummary @summary)
    }
}
