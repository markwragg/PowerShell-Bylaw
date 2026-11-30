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
    # errors in red on the host, and warnings with Write-Warning. Errors aren't left to the error
    # view, which joins their lines for an error from a script, as in CI (ADR-0037). Write-Host, so
    # -InformationAction Ignore or 6>$null hides them, as it does the summary.
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '', Justification = 'The report is for people reading the console, as Pester''s is; scripts read the objects and exceptions.')]
    [CmdletBinding()]
    param([Parameter(Mandatory)] [AllowEmptyCollection()] [object[]] $Diagnostics)

    foreach ($diagnostic in $Diagnostics) {
        $text = (Format-BylawDiagnosticText -Diagnostic $diagnostic) + "`n"
        if ($diagnostic.Severity -eq [BylawSeverity]::Warning) {
            Write-Warning $text
        }
        else {
            Write-Host $text -ForegroundColor Red
        }
    }
}

function Format-BylawDiagnosticText {
    # A diagnostic as people read it (ADR-0037): a header with where it is and its code, then its
    # message and its section in the wiki, indented below. The file is shown relative to the current
    # folder when it is under it. A diagnostic's ToString() keeps the one-line form, with the full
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
    param([AllowNull()] [AllowEmptyString()] [string] $Path)

    if (-not $Path -or -not [System.IO.Path]::IsPathRooted($Path)) {
        return [string] $Path
    }
    $here = (Get-Location -PSProvider FileSystem).ProviderPath.TrimEnd([System.IO.Path]::DirectorySeparatorChar, [System.IO.Path]::AltDirectorySeparatorChar)
    $comparison = if ($IsWindows) { [System.StringComparison]::OrdinalIgnoreCase } else { [System.StringComparison]::Ordinal }
    if ($Path.StartsWith($here + [System.IO.Path]::DirectorySeparatorChar, $comparison)) {
        return [System.IO.Path]::GetRelativePath($here, $Path)
    }
    $Path
}
