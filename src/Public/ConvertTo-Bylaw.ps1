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

        Each result has a status: Converted, when the file uses only the language; EscapeHatch,
        when some conditions are written as raw JSON with Condition (ADR-0040); or Failed, with
        diagnostics saying why. Require blocks are named from their condition, because the JSON
        has no descriptions: rename them to say what they require.

        A definition that can't be converted is reported as a non-terminating error with its BYL6xxx
        code, so the others still convert; use -ErrorAction Stop to stop at the first. A definition
        without a name is named after its file, with a warning. Use -Verbose to list the files written.

        Every effect converts, with its details. A DeployIfNotExists template is written beside the
        file, as templates/<name>.json, and returned in the result's Templates.

        Initiatives convert too. In EPAC, a member referenced by policyDefinitionName becomes
        PolicyDefinition 'name', a policy in the build; a member referenced by ID keeps its ID, as
        the GUID alone for a built-in policy. A member too long for one line is splatted from a
        hashtable. In plain JSON, members from your own build keep their full IDs: to name them
        instead, set definitionScope (ADR-0035) and change them to PolicyDefinition 'name'.

    .PARAMETER Path
        Files and folders of definitions. Folders are searched for *.json and *.jsonc files. A file
        found there that is only part of a definition is skipped, since the full definition beside
        it is converted: a bare policy rule or parameters map, or a list of an initiative's members
        or groups, such as Community-Policy's azurepolicy.rules.json, azurepolicy.parameters.json,
        azurepolicyset.definitions.json and azurepolicyset.groups.json. So is one piped from Get-ChildItem, which is a search too.
        Use -Verbose to list the files skipped; a file named here is reported instead.

    .PARAMETER InputObject
        A definition as JSON text or a parsed dictionary, from the pipeline. A file or folder, as
        Get-ChildItem outputs, is converted as if it were given to -Path.

    .PARAMETER OutputPath
        The folder to write .bylaw.ps1 files to, mirroring the input folders. Without it, nothing
        is written and the results are returned.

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
        after it, so it is reported.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Position = 0)]
        [string[]] $Path,

        [Parameter(ValueFromPipeline)]
        [AllowNull()]
        [object] $InputObject,

        [string] $OutputPath,

        [switch] $Force,

        [switch] $PassThru,

        [string] $AliasCachePath
    )

    begin {
        $inputs = [System.Collections.Generic.List[object]]::new()
        $pipedPaths = [System.Collections.Generic.List[string]]::new()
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
        # A file is converted on its own; a folder's .json and .jsonc files are, mirroring its folders.
        # Found: a file a search turned up, rather than one named, so a part of a definition in it is
        # skipped rather than reported: every file in a folder, and every file piped from Get-ChildItem.
        $addPath = {
            param([string] $Full, [bool] $Found = $false)
            if (Test-Path -LiteralPath $Full -PathType Container) {
                foreach ($file in Get-ChildItem -LiteralPath $Full -Recurse -File | Where-Object Extension -In '.json', '.jsonc' | Sort-Object FullName) {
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
                Write-Error -Message (Add-BylawHelpLink -Text "BYL5040: Path '$item' was not found." -Code 'BYL5040') -Category ObjectNotFound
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
                Write-Error -Message (Add-BylawHelpLink -Text "BYL5040: Path '$full' was not found." -Code 'BYL5040') -Category ObjectNotFound
                continue
            }
            & $addPath $full $true
        }

        $snapshotPath = Resolve-BylawAliasSnapshotPath -AliasCachePath $AliasCachePath -SettingsAliasCache $null
        $snapshot = Get-BylawAliasSnapshot -Path $snapshotPath
        $results = foreach ($entry in $inputs) {
            ConvertTo-BylawConversion -Entry $entry -Snapshot $snapshot
        }
        $results = @($results)

        # Prove every converted file in one batch: compile it in the input's format, then compare.
        Confirm-BylawConversion -Result $results -SnapshotPath $snapshotPath

        foreach ($result in $results) {
            # A failure is an error, so it shows, sets $?, and stops the run with -ErrorAction Stop;
            # as a non-terminating error, the other definitions still convert.
            foreach ($diagnostic in $result.Diagnostics) {
                if ($diagnostic.Severity -eq [BylawSeverity]::Error) {
                    $exception = [System.InvalidOperationException]::new((Add-BylawHelpLink -Text ([string] $diagnostic) -Code $diagnostic.Code))
                    $exception.HelpLink = $diagnostic.HelpUri
                    $record = [System.Management.Automation.ErrorRecord]::new($exception, "Bylaw$($diagnostic.Code)", [System.Management.Automation.ErrorCategory]::InvalidData, $result.Source)
                    $PSCmdlet.WriteError($record)
                }
                else {
                    Write-Warning (Add-BylawHelpLink -Text ([string] $diagnostic) -Code $diagnostic.Code)
                }
            }
            if ($OutputPath -and $result.Status -ne 'Failed') {
                $folder = if ($result.Relative) { Join-Path $OutputPath $result.Relative } else { $OutputPath }
                $file = Join-Path $folder "$($result.Name).bylaw.ps1"
                # The script and its templates are written together, or not at all.
                $existing = @(@($file) + @($result.Templates.Keys | ForEach-Object { Join-Path $folder $_ }) | Where-Object { Test-Path -LiteralPath $_ })
                if ($existing.Count -gt 0 -and -not $Force) {
                    Write-Warning (Add-BylawHelpLink -Text "$($existing[0]) BYL6006: The file already exists, so $($result.Name) wasn't written. Use -Force to replace it." -Code 'BYL6006')
                }
                elseif ($PSCmdlet.ShouldProcess($file, 'Write converted policy')) {
                    $null = New-Item -ItemType Directory -Path $folder -Force
                    [System.IO.File]::WriteAllText($file, $result.Script, [System.Text.UTF8Encoding]::new($false))
                    Write-BylawConversionTemplate -Result $result -Folder $folder
                    $result.OutputFile = $file
                    Write-Verbose "$($result.Status): $file"
                    foreach ($relative in $result.Templates.Keys) {
                        Write-Verbose "Template: $(Join-Path $folder $relative)"
                    }
                }
            }
            if (-not $OutputPath -or $PassThru) {
                [pscustomobject]@{
                    Name        = $result.Name
                    Source      = $result.Source
                    Status      = $result.Status
                    Script      = $result.Script
                    Templates   = $result.Templates
                    OutputFile  = $result.OutputFile
                    Diagnostics = $result.Diagnostics.ToArray()
                }
            }
        }
    }
}
