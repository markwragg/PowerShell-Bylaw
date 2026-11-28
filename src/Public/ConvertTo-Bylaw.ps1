function ConvertTo-Bylaw {
    <#
    .SYNOPSIS
        Converts Azure Policy definition JSON into .bylaw.ps1 files that compile back to the same
        rule.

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

        This version converts policies whose effect is Audit, Deny, Disabled or a parameter for
        them. Effects with details, and initiatives, are reported as Failed.

    .PARAMETER Path
        Files and folders of definitions. Folders are searched for *.json and *.jsonc files.

    .PARAMETER InputObject
        A definition as JSON text or a parsed dictionary, from the pipeline.

    .PARAMETER OutputPath
        The folder to write .bylaw.ps1 files to, mirroring the input folders. Without it, nothing
        is written and the results are returned.

    .PARAMETER Force
        Overwrite existing .bylaw.ps1 files. Without it, an existing file is left as it is.

    .PARAMETER PassThru
        Return the results when writing files too.

    .PARAMETER AliasCachePath
        The alias snapshot to check and shorten field names with. Defaults to the bundled one.

    .EXAMPLE
        ConvertTo-Bylaw -Path ./Definitions/policyDefinitions -OutputPath ./policies

    .EXAMPLE
        ConvertTo-Bylaw -Path ./storage-tls.json | Select-Object Name, Status, Script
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
                Write-Error -Message "BYL5040: Path '$item' was not found." -Category ObjectNotFound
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
                    $record = [System.Management.Automation.ErrorRecord]::new([System.InvalidOperationException]::new([string] $diagnostic), "Bylaw$($diagnostic.Code)", [System.Management.Automation.ErrorCategory]::InvalidData, $result.Source)
                    $PSCmdlet.WriteError($record)
                }
                else {
                    Write-Warning ([string] $diagnostic)
                }
            }
            if ($OutputPath -and $result.Status -ne 'Failed') {
                $folder = if ($result.Relative) { Join-Path $OutputPath $result.Relative } else { $OutputPath }
                $file = Join-Path $folder "$($result.Name).bylaw.ps1"
                if ((Test-Path -LiteralPath $file) -and -not $Force) {
                    Write-Warning "$file BYL6006: The file already exists, so it wasn't overwritten. Use -Force to replace it."
                }
                elseif ($PSCmdlet.ShouldProcess($file, 'Write converted policy')) {
                    $null = New-Item -ItemType Directory -Path $folder -Force
                    [System.IO.File]::WriteAllText($file, $result.Script, [System.Text.UTF8Encoding]::new($false))
                    $result.OutputFile = $file
                    Write-Verbose "$($result.Status): $file"
                }
            }
            if (-not $OutputPath -or $PassThru) {
                [pscustomobject]@{
                    Name        = $result.Name
                    Source      = $result.Source
                    Status      = $result.Status
                    Script      = $result.Script
                    OutputFile  = $result.OutputFile
                    Diagnostics = $result.Diagnostics.ToArray()
                }
            }
        }
    }
}
