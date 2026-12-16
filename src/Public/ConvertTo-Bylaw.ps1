function ConvertTo-Bylaw {
    <#
    .SYNOPSIS
        Converts Azure Policy definition and initiative JSON into .bylaw.ps1 files that compile back
        to the same definition.

    .DESCRIPTION
        Reads policy definitions in the EPAC format or as plain JSON, writes a .bylaw.ps1 file for
        each, and proves each file before writing it: the file is compiled in the input's format
        and compared with the input by meaning (ADR-0039, ADR-0041). A file that doesn't prove
        equivalent isn't written.

        Each result has a status: Converted, when the file uses only Bylaw's keywords; EscapeHatch,
        when some conditions are written as raw JSON with Condition (ADR-0040); or Failed, with
        diagnostics saying why. Require blocks are named from their condition, because the JSON
        has no descriptions: rename them to say what they require.

        A definition that can't be converted is reported as a non-terminating error with its BYL6xxx
        code, so the others still convert; use -ErrorAction Stop to stop at the first. A definition
        without a name is named after its file, with a warning, or after -Name. Use -Verbose to list the files written.
        Each error and warning is shown as a block with a link to its page on the documentation
        site, and a run ends with one line saying how many definitions converted. Both go to the host, out of the
        pipeline: -InformationAction Ignore hides them. A progress bar counts the definitions converted,
        then proved; $ProgressPreference = 'SilentlyContinue' hides it.

        Every effect converts, with its details. A DeployIfNotExists template is written beside the
        file, as templates/<name>.json, and returned in the result's Templates.

        A policy whose AuditIfNotExists or DeployIfNotExists related type is an expression of the
        resource's type, such as [if(equals(tolower(field('type')), ...), ...)], is split in one
        file into a policy for each type and an initiative with the definition's name that assigns
        them, each proved against a definition derived from the input (BYL6018, ADR-0068).

        A policy rule on its own, { "if": ..., "then": ... }, given directly rather than found in a
        folder, converts to the part of a file a rule is: its Resource block and effect, for a quick
        look at how a rule reads in Bylaw. It is proved as other conversions are, inside a definition
        with stand-ins you never see. Its result has Partial set, and it isn't a file Build-Bylaw can
        build, so it is returned, not written, even with -OutputPath (BYL6015). So is a rule
        wrapped only in policyRule, as in Microsoft Learn's examples, when it is piped without -Name.

        Initiatives convert too. In EPAC, a member referenced by policyDefinitionName becomes
        PolicyDefinition 'name', a policy in the build; a member referenced by ID keeps its ID, as
        the GUID alone for a built-in policy. A member or group too long for one line has its
        options in a hashtable, one per line. In plain JSON, members from your own build keep their
        full IDs: to name them instead, set definitionScope (ADR-0035) and change them to
        PolicyDefinition 'name'. A member whose ID is scoped by a token your deployment replaces,
        such as {policyLocationResourceId}/providers/Microsoft.Authorization/policyDefinitions/<name>,
        is written as PolicyDefinition 'name' already: build it with the token as definitionScope
        (BYL6017).

    .PARAMETER Path
        Files and folders of definitions. Folders are searched for *.json and *.jsonc files. A file
        found there that is only part of a definition is skipped, since the full definition beside
        it is converted: a bare policy rule or parameters map, or a list of an initiative's members
        or groups, such as Community-Policy's azurepolicy.rules.json, azurepolicy.parameters.json,
        azurepolicyset.definitions.json and azurepolicyset.groups.json. So is an ARM deployment
        template, such as one ConvertTo-Bylaw writes to templates, and so is a file piped from
        Get-ChildItem, which is a search too.
        Use -Verbose to list the files skipped; a file named here is reported instead.

    .PARAMETER InputObject
        A definition as JSON text or a parsed dictionary, from the pipeline. A file or folder, as
        Get-ChildItem outputs, is converted as if it were given to -Path.

    .PARAMETER OutputPath
        The folder to write .bylaw.ps1 files to, mirroring the input folders. Without it, nothing
        is written and the results are returned. A relative path is relative to the current
        location. A folder that doesn't exist is created; one that is a file, or on a drive that
        doesn't exist, fails before anything is converted (BYL5041). When it is inside a folder
        given to -Path, its files aren't read as input. Two definitions that would write the same
        file are reported as BYL6011, and only the first is written.

    .PARAMETER Name
        The name for a definition that has none, such as one copied from Microsoft Learn, in place
        of its file's name, so the result is a whole file. It takes one input, and it only fills a
        gap: a definition with a name of its own fails with BYL6002. A name Bylaw doesn't allow
        (ADR-0010) fails before anything is converted. With a rule on its own, nothing is named, so
        it has no effect on the result.

    .PARAMETER Force
        Overwrite existing .bylaw.ps1 files and templates. Without it, a definition whose file or
        template exists is left as it is.

    .PARAMETER PassThru
        Return the results when writing files too.

    .PARAMETER AliasCachePath
        The alias snapshot to check and shorten field names with. Defaults to the bundled one.

    .EXAMPLE
        ConvertTo-Bylaw -Path ./Definitions/policyDefinitions -OutputPath ./policies

    .EXAMPLE
        ConvertTo-Bylaw -Path ./storage-tls.json | Select-Object Name, Status, Script

    .EXAMPLE
        ConvertTo-Bylaw -Path ./Definitions -OutputPath ./policies -PassThru -ErrorAction SilentlyContinue |
            Where-Object Status -NE 'Converted' | Select-Object Name, Status, Diagnostics

        Converts a folder, and lists the definitions that needed Condition or couldn't be converted,
        with why.

    .EXAMPLE
        Get-ChildItem ./samples -Filter azurepolicy.json -Recurse | ConvertTo-Bylaw -OutputPath ./policies

        Converts the files Get-ChildItem finds, as -Path would. Each file is named after its
        definition, so files with the same name in different folders don't overwrite each other.

    .EXAMPLE
        Get-Content ./storage-tls.json -Raw | ConvertTo-Bylaw

        Converts JSON from the pipeline. Without a file, a definition without a name can't be named
        after it, so it is reported: give it one with -Name.

    .EXAMPLE
        Get-Content ./learn-example.json -Raw | ConvertTo-Bylaw -Name 'allowed-locations'

        Converts a definition without a name, such as one copied from Microsoft Learn, to a whole
        file named allowed-locations.

    .EXAMPLE
        '{ "if": { "field": "type", "notLike": "Microsoft.Network/*" }, "then": { "effect": "deny" } }' | ConvertTo-Bylaw | Select-Object -ExpandProperty Script

        Shows how a rule on its own reads in Bylaw: its Resource block and effect.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType('Bylaw.ConversionResult')]
    param(
        [Parameter(Position = 0)]
        [string[]] $Path,

        [Parameter(ValueFromPipeline)]
        [AllowNull()]
        [object] $InputObject,

        [string] $OutputPath,

        [string] $Name,

        [switch] $Force,

        [switch] $PassThru,

        [string] $AliasCachePath
    )

    begin {
        $inputs = [System.Collections.Generic.List[object]]::new()
        $pipedPaths = [System.Collections.Generic.List[string]]::new()
        $stopwatch = [System.Diagnostics.Stopwatch]::StartNew()
    }

    process {
        if (-not $PSBoundParameters.ContainsKey('InputObject') -or $null -eq $InputObject) {
            return
        }
        # A file or folder from Get-ChildItem is a path to convert, as with -Path; anything else is
        # a definition, as JSON text or a parsed dictionary.
        if ($InputObject -is [System.IO.FileSystemInfo]) {
            $pipedPaths.Add($InputObject.FullName)
        }
        else {
            $inputs.Add([pscustomobject]@{ Source = 'input'; Relative = ''; Data = $InputObject; Searched = $false })
        }
    }

    end {
        # An error: its block on the host, then a non-terminating error, so -ErrorAction Stop and $?
        # work and the other definitions still convert. The exception keeps the one-line form, for
        # logs and scripts; what PowerShell shows is the block's header, as its error view joins the
        # lines of an error from a script (ADR-0037).
        $newErrorRecord = {
            param([object] $Diagnostic, [object] $Target, [System.Management.Automation.ErrorCategory] $Category)
            Write-BylawDiagnosticBlock -Diagnostics $Diagnostic
            $exception = [System.InvalidOperationException]::new([string] $Diagnostic)
            $exception.HelpLink = $Diagnostic.HelpUri
            $record = [System.Management.Automation.ErrorRecord]::new($exception, "Bylaw$($Diagnostic.Code)", $Category, $Target)
            $header = ((Format-BylawDiagnosticText -Diagnostic $Diagnostic) -split "`n")[0]
            $record.ErrorDetails = [System.Management.Automation.ErrorDetails]::new("$header, shown above.")
            $record
        }
        $reportError = {
            param([object] $Diagnostic, [object] $Target, [System.Management.Automation.ErrorCategory] $Category)
            $PSCmdlet.WriteError((& $newErrorRecord $Diagnostic $Target $Category))
        }

        # -Name names one definition that has none (ADR-0039): a name Bylaw doesn't allow (ADR-0010)
        # fails before any work.
        $throwArgument = {
            param([string] $Message, [string] $Id)
            $PSCmdlet.ThrowTerminatingError([System.Management.Automation.ErrorRecord]::new([System.ArgumentException]::new($Message, 'Name'), $Id, [System.Management.Automation.ErrorCategory]::InvalidArgument, $Name))
        }
        if ($PSBoundParameters.ContainsKey('Name')) {
            $nameProblem = Get-BylawNameProblem -Name $Name
            if ($nameProblem) {
                & $throwArgument "-Name '$Name' $nameProblem." 'BylawInvalidName'
            }
        }

        # The output folder, resolved as PowerShell resolves paths, so a relative one is relative to
        # the current location, and checked before any work, so one that can't be used fails fast
        # (BYL5041). One that doesn't exist yet is created.
        $outputRoot = $null
        if ($OutputPath) {
            $resolvedOutput = Resolve-BylawOutputPath -Cmdlet $PSCmdlet -Path $OutputPath -Parameter '-OutputPath'
            if ($resolvedOutput.Diagnostic) {
                $PSCmdlet.ThrowTerminatingError((& $newErrorRecord $resolvedOutput.Diagnostic $OutputPath ([System.Management.Automation.ErrorCategory]::InvalidArgument)))
            }
            $outputRoot = $resolvedOutput.Path
        }
        # A folder's files under the output folder aren't searched, so files written by an earlier
        # run into a folder inside the input aren't read as input.
        $outputPrefix = if ($outputRoot) { $outputRoot.TrimEnd([System.IO.Path]::DirectorySeparatorChar, [System.IO.Path]::AltDirectorySeparatorChar) + [System.IO.Path]::DirectorySeparatorChar } else { $null }
        # A file is converted on its own; a folder's .json and .jsonc files are, mirroring its folders.
        # Found: a file a search turned up, rather than one named, so a part of a definition in it is
        # skipped rather than reported: every file in a folder, and every file piped from Get-ChildItem.
        $addPath = {
            param([string] $Full, [bool] $Found = $false)
            if (Test-Path -LiteralPath $Full -PathType Container) {
                $searchRoot = $Full.TrimEnd([System.IO.Path]::DirectorySeparatorChar, [System.IO.Path]::AltDirectorySeparatorChar) + [System.IO.Path]::DirectorySeparatorChar
                $skipOutput = $outputPrefix -and $outputPrefix.Length -gt $searchRoot.Length -and $outputPrefix.StartsWith($searchRoot, [System.StringComparison]::OrdinalIgnoreCase)
                foreach ($file in Get-ChildItem -LiteralPath $Full -Recurse -File | Where-Object Extension -In '.json', '.jsonc' | Sort-Object FullName) {
                    if ($skipOutput -and $file.FullName.StartsWith($outputPrefix, [System.StringComparison]::OrdinalIgnoreCase)) {
                        Write-Verbose "Skipped: $($file.FullName), which is in the output folder."
                        continue
                    }
                    $relative = [System.IO.Path]::GetDirectoryName([System.IO.Path]::GetRelativePath($Full, $file.FullName))
                    $inputs.Add([pscustomobject]@{ Source = $file.FullName; Relative = $relative; Data = $null; Searched = $true })
                }
            }
            else {
                $inputs.Add([pscustomobject]@{ Source = $Full; Relative = ''; Data = $null; Searched = $Found })
            }
        }
        foreach ($item in @($Path | Where-Object { $_ })) {
            # As written when it exists, so [ and ] in a name work; otherwise a wildcard pattern.
            $resolved = @(if (Test-Path -LiteralPath $item) { Resolve-Path -LiteralPath $item } else { Resolve-Path -Path $item -ErrorAction SilentlyContinue })
            if ($resolved.Count -eq 0) {
                & $reportError ([BylawDiagnostic]::new([BylawSeverity]::Error, 'BYL5040', "Path '$item' was not found.", $null)) $item ([System.Management.Automation.ErrorCategory]::ObjectNotFound)
                continue
            }
            foreach ($entry in $resolved) {
                & $addPath $entry.ProviderPath
            }
        }
        # Piped files and folders by their literal names, which can contain [ and ]. Get-ChildItem is
        # itself a search, so a piped file is found, as one in a folder is.
        foreach ($full in $pipedPaths) {
            if (-not (Test-Path -LiteralPath $full)) {
                & $reportError ([BylawDiagnostic]::new([BylawSeverity]::Error, 'BYL5040', "Path '$full' was not found.", $null)) $full ([System.Management.Automation.ErrorCategory]::ObjectNotFound)
                continue
            }
            & $addPath $full $true
        }

        # One name can't identify two definitions, so -Name takes one input.
        if ($Name -and $inputs.Count -gt 1) {
            & $throwArgument "-Name names one definition, but there are $($inputs.Count) inputs. Convert them one at a time, or leave -Name out." 'BylawNameForManyInputs'
        }

        $snapshotPath = Resolve-BylawAliasSnapshotPath -AliasCachePath $AliasCachePath -SettingsAliasCache $null
        $snapshot = Get-BylawAliasSnapshot -Path $snapshotPath
        $converted = 0
        $results = foreach ($entry in $inputs) {
            Write-BylawProgress -Activity 'Converting' -Done $converted -Total $inputs.Count -Noun 'definitions'
            ConvertTo-BylawConversion -Entry $entry -Snapshot $snapshot -Name $Name
            $converted++
        }
        Write-BylawProgress -Activity 'Converting' -Done $converted -Total $inputs.Count -Noun 'definitions'
        $results = @($results)

        # Prove every converted file in one batch: compile it in the input's format, then compare.
        # An error in the proof itself stops it, whatever the caller's -ErrorAction, and every
        # result it didn't decide fails: only a proved file is written (ADR-0039).
        $proofError = $null
        try {
            & {
                $ErrorActionPreference = 'Stop'
                Confirm-BylawConversion -Result $results -SnapshotPath $snapshotPath
            }
        }
        catch {
            $proofError = $_
        }
        foreach ($result in @($results | Where-Object Status -EQ 'Pending')) {
            $reason = if ($proofError) { $proofError.Exception.Message } else { 'the proof returned no result for it' }
            $result.Status = 'Failed'
            $result.Diagnostics.Add([BylawDiagnostic]::new([BylawSeverity]::Error, 'BYL6003', "The converted file couldn't be proved, which is a ConvertTo-Bylaw bug, so it wasn't kept: $reason", [BylawSourceLocation]::new($result.Source, 0, 0, 'ConvertTo-Bylaw')))
        }

        # A rule on its own (ADR-0039): the caller gets its Resource block and effect, never the
        # stand-ins it was proved with. It isn't a file Build-Bylaw can build, so it is returned
        # rather than written (BYL6015).
        foreach ($result in @($results | Where-Object Partial)) {
            $result.Script = $result.PartialScript
            if ($outputRoot -and $result.Status -ne 'Failed') {
                $result.Diagnostics.Add([BylawDiagnostic]::new([BylawSeverity]::Warning, 'BYL6015', 'It is a policy rule on its own, which converts to a Resource block and an effect rather than a file Build-Bylaw can build, so it was returned, not written. Put it in a Policy block with Properties, or convert the whole definition.', [BylawSourceLocation]::new($result.Source, 0, 0, 'ConvertTo-Bylaw')))
            }
        }

        # Two definitions that would write the same file (BYL6011): the first is written, and the
        # others fail, rather than one replacing the other.
        $claimed = [System.Collections.Generic.Dictionary[string, object]]::new([System.StringComparer]::OrdinalIgnoreCase)
        if ($outputRoot) {
            foreach ($result in @($results | Where-Object { $_.Status -ne 'Failed' -and -not $_.Partial })) {
                $file = [System.IO.Path]::Combine($outputRoot, $result.Relative, "$($result.Name).bylaw.ps1")
                if ($claimed.ContainsKey($file)) {
                    $message = "$($result.Name) would be written to $(Get-BylawDisplayPath -Path $file), as $(Get-BylawDisplayPath -Path $claimed[$file].Source) is, so it wasn't written. Definitions in one folder need different names."
                    $result.Diagnostics.Add([BylawDiagnostic]::new([BylawSeverity]::Error, 'BYL6011', $message, [BylawSourceLocation]::new($result.Source, 0, 0, 'ConvertTo-Bylaw')))
                    $result.Status = 'Failed'
                }
                else {
                    $claimed[$file] = $result
                }
            }
        }

        foreach ($result in $results) {
            # A failure is an error, so it shows, sets $?, and stops the run with -ErrorAction Stop;
            # as a non-terminating error, the other definitions still convert.
            foreach ($diagnostic in $result.Diagnostics) {
                if ($diagnostic.Severity -eq [BylawSeverity]::Error) {
                    & $reportError $diagnostic $result.Source ([System.Management.Automation.ErrorCategory]::InvalidData)
                }
                else {
                    Write-BylawDiagnosticBlock -Diagnostics $diagnostic
                }
            }
            if ($outputRoot -and $result.Status -ne 'Failed' -and -not $result.Partial) {
                $folder = if ($result.Relative) { Join-Path $outputRoot $result.Relative } else { $outputRoot }
                $file = Join-Path $folder "$($result.Name).bylaw.ps1"
                # The script and its templates are written together, or not at all.
                $existing = @(@($file) + @($result.Templates.PSBase.Keys | ForEach-Object { Join-Path $folder $_ }) | Where-Object { Test-Path -LiteralPath $_ })
                if ($existing.Count -gt 0 -and -not $Force) {
                    Write-BylawDiagnosticBlock -Diagnostics ([BylawDiagnostic]::new([BylawSeverity]::Warning, 'BYL6006', "The file already exists, so $($result.Name) wasn't written. Use -Force to replace it.", [BylawSourceLocation]::new($existing[0], 0, 0, $null)))
                }
                elseif ($PSCmdlet.ShouldProcess($file, 'Write converted policy')) {
                    $null = New-Item -ItemType Directory -Path $folder -Force
                    [System.IO.File]::WriteAllText($file, $result.Script, [System.Text.UTF8Encoding]::new($false))
                    Write-BylawConversionTemplate -Result $result -Folder $folder
                    $result.OutputFile = $file
                    Write-Verbose "$($result.Status): $file"
                    foreach ($relative in $result.Templates.PSBase.Keys) {
                        Write-Verbose "Template: $(Join-Path $folder $relative)"
                    }
                }
            }
            # A partial is returned even with -OutputPath, since it isn't written.
            if (-not $OutputPath -or $PassThru -or $result.Partial) {
                [pscustomobject]@{
                    PSTypeName  = 'Bylaw.ConversionResult'
                    Name        = $result.Name
                    Source      = $result.Source
                    Status      = $result.Status
                    Partial     = $result.Partial
                    Script      = $result.Script
                    Templates   = $result.Templates
                    OutputFile  = $result.OutputFile
                    Diagnostics = $result.Diagnostics.ToArray()
                }
            }
        }

        # One line for people reading the console, as Build-Bylaw ends with.
        # An input with no result is one skipped as only part of a definition.
        if ($inputs.Count -gt 0) {
            $summary = @{
                Skipped     = $inputs.Count - $results.Count
                Converted   = @($results | Where-Object Status -EQ 'Converted').Count
                EscapeHatch = @($results | Where-Object Status -EQ 'EscapeHatch').Count
                Failed      = @($results | Where-Object Status -EQ 'Failed').Count
                Elapsed     = $stopwatch.Elapsed
                Source      = Get-BylawSourceText -Path (@($Path | Where-Object { $_ } | ForEach-Object { [System.IO.Path]::GetFullPath($PSCmdlet.GetUnresolvedProviderPathFromPSPath($_)) }) + @($pipedPaths))
                OutputPath  = $(if ($outputRoot) { $outputRoot } else { '' })
            }
            Write-BylawSummary -Text (Format-BylawConversionSummary @summary)
        }
    }
}
