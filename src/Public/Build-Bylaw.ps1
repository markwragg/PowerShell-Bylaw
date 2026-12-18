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
          Bicep writes .bicep files that deploy the plain JSON definitions, one resource each, with
          an initiative deploying its policies from the build as modules (ADR-0064). Deploy them
          with az deployment mg create, or New-AzManagementGroupDeployment.

    .PARAMETER TargetScope
        The scope Bicep files target: managementGroup, the default, or subscription. Defaults to
        targetScope in bylaw.json. Other formats ignore it.

    .PARAMETER InitiativeOutputPath
        Folder for initiatives. Defaults to initiativeOutputPath in bylaw.json, then to -OutputPath.
        For EPAC, use its policySetDefinitions folder (ADR-0035). With -Restricted, the setting has
        to be under the project root; this parameter can be anywhere.

    .PARAMETER DefinitionScope
        The scope the build's policies are deployed at, such as
        /providers/Microsoft.Management/managementGroups/contoso. Plain JSON initiatives need it to
        give their members from the build a full policyDefinitionId (ADR-0035). It can also be a
        token your deployment replaces with a scope, such as {policyLocationResourceId}, which the
        IDs then keep. Defaults to definitionScope in bylaw.json.

    .PARAMETER PassThru
        Returns one result per policy and initiative: Kind, Name, SourceFile, SourceLine,
        OutputFile, Json, Text, Warnings, Information and Suppressed. Json is the definition as
        JSON, in every format, so Test-BylawCompliance can test it; Text is what its file holds,
        which is the same but for Bicep. Warnings and Information are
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
        How many files to compile at once, each in its own fresh runspace, in this process. Without
        it, half the number of processors at once, at most 4, and a build of 40 or more files
        compiles in separate PowerShell processes, which use more of the processors (ADR-0066).
        Use 1 to compile one file at a time. Output is the same either way.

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
        An initiativeOutputPath in bylaw.json has to be under it too (BYL5041), where -OutputPath
        and -InitiativeOutputPath are yours to choose. "restricted": true in bylaw.json does the
        same for every build, and nothing in a file or in bylaw.json turns it off.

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

        [ValidateSet('Epac', 'PlainJson', 'Bicep')]
        [string] $Format,

        [ValidateSet('managementGroup', 'subscription')]
        [string] $TargetScope,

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

        # 1. The files to build (ADR-0013), the settings (ADR-0012) and the format (ADR-0011). Each
        # step is checked before any file is compiled, so a problem fails fast. Test-Bylaw makes
        # the same steps (ADR-0061).
        $source = Resolve-BylawBuildSource -Path $paths.ToArray() -SettingsPath $SettingsPath -Format $Format
        if ($source.Diagnostics.Count -gt 0) {
            Write-BylawDiagnosticBlock -Diagnostics $source.Diagnostics
            $PSCmdlet.ThrowTerminatingError((New-BylawBuildErrorRecord -Diagnostics $source.Diagnostics))
        }
        $sources = $source.Sources
        if ($sources.Count -eq 0) {
            Write-Warning "No *.bylaw.ps1 files found in: $($paths -join ', ')"
            return
        }
        $settings = $source.Settings
        $emitter = $source.Emitter

        # 2. The output folders, then what the whole build reads once: the alias snapshot, the role
        # map and the definition scope.
        $folders = Resolve-BylawBuildOutputFolder -Cmdlet $PSCmdlet -OutputPath $OutputPath -InitiativeOutputPath $InitiativeOutputPath -Settings $settings -Restricted ($Restricted.IsPresent -or [bool] $settings.Restricted)
        if ($folders.Diagnostics.Count -gt 0) {
            Write-BylawDiagnosticBlock -Diagnostics $folders.Diagnostics
            $PSCmdlet.ThrowTerminatingError((New-BylawBuildErrorRecord -Diagnostics $folders.Diagnostics))
        }
        $outputRoot = $folders.OutputRoot
        $initiativeRoot = $folders.InitiativeRoot
        $data = Resolve-BylawBuildData -Cmdlet $PSCmdlet -Settings $settings -AliasCachePath $AliasCachePath -RoleCachePath $RoleCachePath -DefinitionScope $DefinitionScope -HasDefinitionScope $PSBoundParameters.ContainsKey('DefinitionScope')
        if ($data.ScopeDiagnostic) {
            Write-BylawDiagnosticBlock -Diagnostics $data.ScopeDiagnostic
            $record = New-BylawErrorRecord -Message $data.ScopeDiagnostic.ToString() -Id 'BylawDefinitionScope' -Category InvalidArgument
            $record.ErrorDetails = [System.Management.Automation.ErrorDetails]::new('Build failed with 1 error, shown above.')
            $PSCmdlet.ThrowTerminatingError($record)
        }

        # 3-5. Compile every file, each in its own runspace (ADR-0014); the checks across the build;
        # and suppressions (ADR-0054).
        $check = Invoke-BylawBuildCheck -Sources @($sources) -Settings $settings -Emitter $emitter -Data $data -AllowUnknownAlias $AllowUnknownAlias.IsPresent -ThrottleLimit $ThrottleLimit -Restricted $Restricted.IsPresent
        $compiled = $check.Compiled
        $suppression = $check.Suppression
        $suppressedSet = $check.SuppressedSet
        $reported = $check.Reported

        # 6. Report what remains, and stop on any error: nothing is written when any file fails.
        # -WarningsAsErrors, or warningsAsErrors in bylaw.json: a warning that remains fails the
        # build, shown once, as an error (ADR-0054).
        $report = Write-BylawBuildReport -Reported @($reported) -WarningsAsErrors ([bool] ($WarningsAsErrors -or $settings.WarningsAsErrors))
        $warningCount = $report.Warnings.Count
        $information = $report.Information
        if ($report.Errors.Count -gt 0) {
            $PSCmdlet.ThrowTerminatingError((New-BylawBuildErrorRecord -Diagnostics $report.Errors))
        }

        # 7. The output: a file for each policy and initiative, unless only -PassThru was asked for.
        Set-BylawBuildOutputFile -Compiled @($compiled) -OutputRoot $outputRoot -InitiativeRoot $initiativeRoot -Extension $emitter.FileExtension -FileSuffix:$settings.FileSuffix
        if ($emitter.Name -eq 'Bicep') {
            # -TargetScope, then targetScope in bylaw.json, then a management group (ADR-0064).
            # ValidateSet ignores case, and Bicep doesn't, so -TargetScope ManagementGroup is written
            # as Bicep spells it.
            $scope = if ($TargetScope) { $script:BylawBicepTargetScopes | Where-Object { $_ -eq $TargetScope } } elseif ($settings.TargetScope) { $settings.TargetScope } else { 'managementGroup' }
            $layout = @(Complete-BylawBicepOutput -Compiled @($compiled) -TargetScope $scope -Extension $emitter.FileExtension -FileSuffix:$settings.FileSuffix)
            if ($layout.Count -gt 0) {
                Write-BylawDiagnosticBlock -Diagnostics $layout
                $PSCmdlet.ThrowTerminatingError((New-BylawBuildErrorRecord -Diagnostics $layout))
            }
        }
        $output = [pscustomobject]@{ Written = 0; Unchanged = 0; Stale = 0 }
        if ($outputRoot) {
            $output = Write-BylawBuildOutput -Compiled @($compiled) -OutputRoot $outputRoot -InitiativeRoot $initiativeRoot -Extension $emitter.FileExtension -SettingsPath $settings.Path -FileSuffix:$settings.FileSuffix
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
