# Source discovery and build errors (ADR-0013).

function Find-BylawSourceFile {
    # Source files for -Path: folders are searched recursively for *.bylaw.ps1; files are taken as
    # given. Each file has File (full path), Root (the folder output is mirrored from) and
    # Relative (its path below Root). Files keep the order of -Path, then ordinal order of Relative.
    # Returns @{ Files; Diagnostics }.
    [CmdletBinding()]
    [OutputType([hashtable])]
    param([Parameter(Mandatory)] [string[]] $Path)

    $files = [System.Collections.Generic.List[object]]::new()
    $diagnostics = [System.Collections.Generic.List[object]]::new()
    $seen = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)

    foreach ($item in $Path) {
        # A path that exists as written is taken literally, so a name with [ or ], such as a file
        # piped from Get-ChildItem, is found; otherwise it is a wildcard pattern.
        $matched = if (Test-Path -LiteralPath $item) { Resolve-Path -LiteralPath $item } else { Resolve-Path -Path $item -ErrorAction SilentlyContinue }
        $resolved = @($matched | Where-Object { $_.Provider.Name -eq 'FileSystem' })
        if ($resolved.Count -eq 0) {
            $diagnostics.Add([BylawDiagnostic]::new([BylawSeverity]::Error, 'BYL5040', "Path '$item' was not found.", [BylawSourceLocation]::new($item, 0, 0, $null)))
            continue
        }
        foreach ($entry in $resolved) {
            $full = $entry.ProviderPath
            $candidates = if ([System.IO.Directory]::Exists($full)) {
                $root = $full
                [System.IO.Directory]::EnumerateFiles($full, '*.bylaw.ps1', [System.IO.SearchOption]::AllDirectories) |
                    Where-Object { $_.EndsWith('.bylaw.ps1', [System.StringComparison]::OrdinalIgnoreCase) }
            }
            else {
                $root = [System.IO.Path]::GetDirectoryName($full)
                $full
            }
            $found = foreach ($file in $candidates) {
                [pscustomobject]@{
                    File     = $file
                    Root     = $root
                    Relative = [System.IO.Path]::GetRelativePath($root, $file)
                    SortKey  = [System.IO.Path]::GetRelativePath($root, $file).Replace('\', '/')
                }
            }
            $sorted = [System.Collections.Generic.List[object]]::new()
            foreach ($file in $found) {
                $sorted.Add($file)
            }
            $sorted.Sort([System.Comparison[object]] { param($left, $right) [string]::CompareOrdinal($left.SortKey, $right.SortKey) })
            foreach ($file in $sorted) {
                if ($seen.Add($file.File)) {
                    $files.Add($file)
                }
            }
        }
    }
    @{ Files = $files; Diagnostics = $diagnostics }
}

function New-BylawErrorRecord {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Creates an in-memory error record only.')]
    param(
        [Parameter(Mandatory)] [string] $Message,
        [Parameter(Mandatory)] [string] $Id,
        [System.Management.Automation.ErrorCategory] $Category = [System.Management.Automation.ErrorCategory]::NotSpecified
    )

    [System.Management.Automation.ErrorRecord]::new([System.InvalidOperationException]::new($Message), $Id, $Category, $null)
}

function New-BylawBuildErrorRecord {
    # One error for a failed build. The exception's message lists every error diagnostic one line
    # each (file:line [Keyword] CODE: message), for logs and scripts; what PowerShell shows is a
    # block per diagnostic, as Format-BylawDiagnosticText writes it (ADR-0037).
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Creates an in-memory error record only.')]
    param([Parameter(Mandatory)] [object[]] $Diagnostics)

    $exception = [BylawCompileException]::new($Diagnostics)
    $record = [System.Management.Automation.ErrorRecord]::new($exception, 'BylawBuildFailed', [System.Management.Automation.ErrorCategory]::InvalidData, $null)
    $count = $Diagnostics.Count
    $noun = if ($count -eq 1) { 'error' } else { 'errors' }
    # The blocks are written to the host first (Write-BylawDiagnosticBlock): PowerShell's error view
    # replaces line breaks with spaces for an error from a script, as in CI, so the record says
    # where to look in one line.
    $record.ErrorDetails = [System.Management.Automation.ErrorDetails]::new("Build failed with $count $noun, shown above.")
    $withLink = @($Diagnostics | Where-Object HelpUri)
    if ($withLink.Count -gt 0) {
        $exception.HelpLink = $withLink[0].HelpUri
    }
    $record
}

function Write-BylawDiagnosticBlock {
    # Shows diagnostics as blocks (Format-BylawDiagnosticText), each followed by a blank line:
    # errors in red on the host, warnings with Write-Warning, and Information with
    # Write-Information, so it is hidden unless asked for with -InformationAction Continue
    # (ADR-0053). Errors aren't left to the error view, which joins their lines for an error from a
    # script, as in CI (ADR-0037). Write-Host, so -InformationAction Ignore or 6>$null hides them,
    # as it does the summary.
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '', Justification = 'The report is for people reading the console, as Pester''s is; scripts read the objects and exceptions.')]
    [CmdletBinding()]
    param([Parameter(Mandatory)] [AllowEmptyCollection()] [object[]] $Diagnostics)

    foreach ($diagnostic in $Diagnostics) {
        $text = (Format-BylawDiagnosticText -Diagnostic $diagnostic) + "`n"
        if ($diagnostic.Severity -eq [BylawSeverity]::Warning) {
            Write-Warning $text
        }
        elseif ($diagnostic.Severity -eq [BylawSeverity]::Information) {
            Write-Information -MessageData $text -Tags 'Bylaw', 'Information'
        }
        else {
            Write-Host $text -ForegroundColor Red
        }
    }
}

function Format-BylawDiagnosticText {
    # A diagnostic as people read it (ADR-0037): a header with where it is and its code, then its
    # message and its section on the documentation site, indented below. The file is shown
    # relative to the current folder when it is under it. A diagnostic's ToString() keeps the one-line form, with the full
    # path, for logs and scripts. -Code and -Message (and -File) are for one written inline.
    [CmdletBinding(DefaultParameterSetName = 'Diagnostic')]
    param(
        [Parameter(Mandatory, ParameterSetName = 'Diagnostic')] [object] $Diagnostic,
        [Parameter(Mandatory, ParameterSetName = 'Parts')] [string] $Code,
        [Parameter(Mandatory, ParameterSetName = 'Parts')] [string] $Message,
        [Parameter(ParameterSetName = 'Parts')] [string] $File
    )

    if ($PSCmdlet.ParameterSetName -eq 'Parts') {
        $location = if ($File) { [BylawSourceLocation]::new($File, 0, 0, $null) } else { $null }
        $Diagnostic = [BylawDiagnostic]::new([BylawSeverity]::Error, $Code, $Message, $location)
    }
    $where = ''
    $location = $Diagnostic.Location
    if ($location) {
        $where = Get-BylawDisplayPath -Path $location.File
        if ($where -and $location.Line -gt 0) {
            $where += ":$($location.Line)"
        }
        if ($location.Keyword) {
            $where = "$where [$($location.Keyword)]".TrimStart()
        }
    }
    $lines = [System.Collections.Generic.List[string]]::new()
    $lines.Add("$where $($Diagnostic.Code)".TrimStart())
    $lines.Add("  $($Diagnostic.Message)")
    if ($Diagnostic.HelpUri) {
        $lines.Add("  See $($Diagnostic.HelpUri)")
    }
    $lines -join "`n"
}

function Get-BylawDisplayPath {
    # A path relative to the current folder when it is under it, as people would type it; otherwise
    # as it is.
    param([AllowNull()] [AllowEmptyString()] [string] $Path, [switch] $Folder)

    if (-not $Path -or -not [System.IO.Path]::IsPathRooted($Path)) {
        return [string] $Path
    }
    $here = (Get-Location -PSProvider FileSystem).ProviderPath.TrimEnd([System.IO.Path]::DirectorySeparatorChar, [System.IO.Path]::AltDirectorySeparatorChar)
    $comparison = if ($IsWindows) { [System.StringComparison]::OrdinalIgnoreCase } else { [System.StringComparison]::Ordinal }
    if ($Folder -and [string]::Equals($Path.TrimEnd([System.IO.Path]::DirectorySeparatorChar, [System.IO.Path]::AltDirectorySeparatorChar), $here, $comparison)) {
        return '.'
    }
    if ($Path.StartsWith($here + [System.IO.Path]::DirectorySeparatorChar, $comparison)) {
        # With its separator back: trimmed, / is empty, which GetRelativePath refuses, and C:\ is C:,
        # which means the process's current folder on that drive.
        return [System.IO.Path]::GetRelativePath($here + [System.IO.Path]::DirectorySeparatorChar, $Path)
    }
    $Path
}

function Write-BylawSummary {
    # The one line a build or conversion ends with, for people reading the console, as Pester's
    # summary is (ADR-0037). Write-Host, so -InformationAction Ignore or 6>$null hides it, and it
    # stays out of the pipeline, where -PassThru's objects go.
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '', Justification = 'The summary is for people reading the console, as Pester''s is; scripts read -PassThru''s objects.')]
    [CmdletBinding()]
    param([Parameter(Mandatory)] [string] $Text)

    Write-Host $Text
}

function Format-BylawCount {
    # '1 policy', '2 policies'.
    param([Parameter(Mandatory)] [int] $Count, [Parameter(Mandatory)] [string] $One, [Parameter(Mandatory)] [string] $Many)
    if ($Count -eq 1) { "1 $One" } else { "$Count $Many" }
}

function Format-BylawElapsed {
    param([Parameter(Mandatory)] [timespan] $Elapsed)
    $Elapsed.TotalSeconds.ToString('0.0', [cultureinfo]::InvariantCulture) + 's'
}

function Get-BylawSourceText {
    # What a run read, for its summary: the path, when there's one, as people would type it; or
    # 'N files', or 'N paths' when they aren't all files. '' for none, such as JSON piped in.
    param([AllowEmptyCollection()] [string[]] $Path = @())

    $paths = @($Path | Where-Object { $_ })
    if ($paths.Count -eq 0) {
        return ''
    }
    if ($paths.Count -eq 1) {
        return Get-BylawDisplayPath -Path $paths[0] -Folder
    }
    if (@($paths | Where-Object { -not [System.IO.File]::Exists($_) }).Count -eq 0) {
        return "$($paths.Count) files"
    }
    "$($paths.Count) paths"
}

function Format-BylawBuildSummary {
    # 'Built 6 policies and 1 initiative from policies into out: 2 written, 4 unchanged, with 1
    # warning, in 2.1s.' Source is Get-BylawSourceText's; when it is the output folder, 'in out'.
    # Without an output folder, 'Compiled ...'; with -WouldWrite, for -WhatIf, 'would be written'.
    param(
        [Parameter(Mandatory)] [int] $Policies,
        [Parameter(Mandatory)] [int] $Initiatives,
        [AllowEmptyCollection()] [string[]] $OutputPath = @(),
        [string] $Source,
        [int] $Written,
        [int] $Unchanged,
        [int] $Warnings,
        # Information diagnostics, and whether they were shown (ADR-0053).
        [int] $Information,
        [switch] $InformationShown,
        # Diagnostics a suppression hid (ADR-0054).
        [int] $Suppressed,
        [Parameter(Mandatory)] [timespan] $Elapsed,
        [switch] $WouldWrite
    )

    $what = @(
        if ($Policies -gt 0 -or $Initiatives -eq 0) { Format-BylawCount -Count $Policies -One 'policy' -Many 'policies' }
        if ($Initiatives -gt 0) { Format-BylawCount -Count $Initiatives -One 'initiative' -Many 'initiatives' }
    ) -join ' and '
    $text = if (@($OutputPath).Count -gt 0) {
        $folders = @($OutputPath | ForEach-Object { Get-BylawDisplayPath -Path $_ -Folder }) -join ' and '
        $files = if ($WouldWrite) { "$Written would be written" } else { "$Written written" }
        $where = if ($Source -and $Source -eq $folders) { "in $folders" } elseif ($Source) { "from $Source into $folders" } else { "into $folders" }
        "Built $what ${where}: $files, $Unchanged unchanged"
    }
    else {
        "Compiled $what$(if ($Source) { " from $Source" })"
    }
    $counts = @(
        if ($Warnings -gt 0) { Format-BylawCount -Count $Warnings -One 'warning' -Many 'warnings' }
        if ($Information -gt 0) {
            $notes = Format-BylawCount -Count $Information -One 'information message' -Many 'information messages'
            if ($InformationShown) { $notes } else { "$notes (-InformationAction Continue shows them)" }
        }
    )
    if ($counts.Count -gt 0) {
        $text += ", with $($counts -join ' and ')"
    }
    if ($Suppressed -gt 0) {
        $text += ", $Suppressed suppressed"
    }
    "$text, in $(Format-BylawElapsed $Elapsed)."
}

function Format-BylawConversionSummary {
    # 'Converted 2 of 3 definitions from Definitions into policies, 1 with Condition, 1 failed, in 4.2s.' A count that
    # is 0 is left out, as the build's warnings are.
    param(
        [Parameter(Mandatory)] [int] $Converted,
        [Parameter(Mandatory)] [int] $EscapeHatch,
        [Parameter(Mandatory)] [int] $Failed,
        [Parameter(Mandatory)] [timespan] $Elapsed,
        [string] $OutputPath,
        [string] $Source,
        # Files found that are only part of a definition, such as a bare rule, which aren't converted.
        [int] $Skipped
    )

    $total = $Converted + $EscapeHatch + $Failed
    $text = "Converted $($Converted + $EscapeHatch) of $(Format-BylawCount -Count $total -One 'definition' -Many 'definitions')"
    if ($Source) {
        $text += " from $Source"
    }
    if ($OutputPath) {
        $text += " into $(Get-BylawDisplayPath -Path $OutputPath -Folder)"
    }
    if ($EscapeHatch -gt 0) {
        $text += ", $EscapeHatch with Condition"
    }
    if ($Failed -gt 0) {
        $text += ", $Failed failed"
    }
    if ($Skipped -gt 0) {
        $text += ", $(Format-BylawCount -Count $Skipped -One 'part of a definition' -Many 'parts of definitions') skipped"
    }
    "$text, in $(Format-BylawElapsed $Elapsed)."
}

function Resolve-BylawOutputPath {
    # An output folder as a full path, resolved as PowerShell resolves paths, against the current
    # location: .NET resolves a relative path against the process's directory, which can differ, so
    # every write uses this. Checked before any work, so a path that can't be used fails fast with
    # BYL5041: one whose drive doesn't exist, or an existing file. A folder that doesn't exist yet
    # is fine; it is created. Returns Path, and Diagnostic when it can't be used.
    param(
        [Parameter(Mandatory)] [System.Management.Automation.PSCmdlet] $Cmdlet,
        [Parameter(Mandatory)] [string] $Path,
        [Parameter(Mandatory)] [string] $Parameter
    )

    $problem = $null
    $full = $null
    try {
        $full = [System.IO.Path]::GetFullPath($Cmdlet.GetUnresolvedProviderPathFromPSPath($Path))
    }
    catch {
        $problem = "$Parameter '$Path' can't be used: $($_.Exception.InnerException.Message ?? $_.Exception.Message)"
    }
    if (-not $problem) {
        $root = [System.IO.Path]::GetPathRoot($full)
        if ($root -and -not [System.IO.Directory]::Exists($root)) {
            $problem = "$Parameter '$Path' is on $root, which doesn't exist."
        }
        elseif ([System.IO.File]::Exists($full)) {
            $problem = "$Parameter '$Path' is a file. It must be a folder, or one that can be created."
        }
    }
    $diagnostic = if ($problem) { [BylawDiagnostic]::new([BylawSeverity]::Error, 'BYL5041', $problem, $null) } else { $null }
    [pscustomobject]@{ Path = $full; Diagnostic = $diagnostic }
}