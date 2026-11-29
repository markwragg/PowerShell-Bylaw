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
        Files and folders of definitions. Folders are searched for *.json and *.jsonc files.

    .PARAMETER InputObject
        A definition as JSON text or a parsed dictionary, from the pipeline.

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
    }

    process {
        if ($PSBoundParameters.ContainsKey('InputObject') -and $null -ne $InputObject) {
            $inputs.Add([pscustomobject]@{ Source = 'input'; Relative = ''; Data = $InputObject })
        }
    }

    end {
        foreach ($item in @($Path | Where-Object { $_ })) {
            $resolved = @(Resolve-Path -Path $item -ErrorAction SilentlyContinue)
            if ($resolved.Count -eq 0) {
                Write-Error -Message (Add-BylawHelpLink -Text "BYL5040: Path '$item' was not found." -Code 'BYL5040') -Category ObjectNotFound
                continue
            }
            foreach ($entry in $resolved) {
                $full = $entry.ProviderPath
                if (Test-Path -LiteralPath $full -PathType Container) {
                    foreach ($file in Get-ChildItem -LiteralPath $full -Recurse -File | Where-Object Extension -In '.json', '.jsonc' | Sort-Object FullName) {
                        $relative = [System.IO.Path]::GetDirectoryName([System.IO.Path]::GetRelativePath($full, $file.FullName))
                        $inputs.Add([pscustomobject]@{ Source = $file.FullName; Relative = $relative; Data = $null })
                    }
                }
                else {
                    $inputs.Add([pscustomobject]@{ Source = $full; Relative = ''; Data = $null })
                }
            }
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
