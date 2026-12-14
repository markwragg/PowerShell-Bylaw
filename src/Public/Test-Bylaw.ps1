function Test-Bylaw {
    <#
    .SYNOPSIS
        Checks *.bylaw.ps1 files without building them, and returns every diagnostic as an object.

    .DESCRIPTION
        Makes every check Build-Bylaw makes, with the same code (ADR-0061): finds the files,
        compiles each one in a fresh runspace, and checks the build as a whole. It writes no files
        and doesn't throw when it finds a problem. It returns each diagnostic as an object instead:
        errors, warnings and Information alike, ordered by file, line, column and code.

        Use it to check files in an editor, or in a pipeline that wants the problems as data, such
        as to annotate a pull request. Use -Quiet to ask only whether a build would succeed.

        Checking a file runs it, as building it does: .bylaw.ps1 files are PowerShell scripts and
        run with your permissions. To check files you don't control, use -Restricted (ADR-0047).

        Each object has Severity (Error, Warning or Information), Code, Message, File, Line, Column,
        Keyword, HelpUri, Suppressed and SuppressionReason. Line and Column start at 1, and are 0
        when not known; Column is where the keyword's call starts. File is empty for a problem with
        the command's input, such as -DefinitionScope. Each prints as the line the console shows
        for it.

    .PARAMETER Path
        Source files or folders. Defaults to the current folder.

    .PARAMETER Quiet
        Returns $true when a build of the same files would succeed, and $false when it would fail,
        instead of the diagnostics. A build fails on an error, and, with -WarningsAsErrors or
        "warningsAsErrors": true in bylaw.json, on a warning.

    .PARAMETER Partial
        Says the files given are part of a larger build, such as the one file an editor has just
        saved. The checks whose finding rests on something being absent from the build are left
        out, since the rest of the project isn't checked: BYL3120, a member by name that isn't in
        the build, and BYL3145 and BYL3146, a policy with no partner checking the other way. A full
        check, such as in CI, makes them.

    .PARAMETER Restricted
        Checks only files made of Bylaw's keywords, literals, hashtables, arrays and variables
        assigned those, as Build-Bylaw -Restricted builds them (ADR-0047). A file that uses anything
        else fails with BYL1068 at its line and doesn't run. "restricted": true in bylaw.json does
        the same, and nothing turns it off.

    .PARAMETER WarningsAsErrors
        With -Quiet, a warning that isn't suppressed means the build would fail, as it does for
        Build-Bylaw -WarningsAsErrors. The diagnostics themselves keep their severity.

    .PARAMETER IncludeSuppressed
        Also returns the diagnostics a bylaw-suppress comment or bylaw.json's suppress hid
        (ADR-0054), with Suppressed set and the suppression's reason.

    .PARAMETER Format
        The output format whose checks to make: PlainJson, Epac or Bicep. Defaults to format in bylaw.json,
        then to PlainJson. EPAC output has checks of its own (BYL4xxx).

    .PARAMETER DefinitionScope
        The scope the build's policies are deployed at, as for Build-Bylaw. Defaults to
        definitionScope in bylaw.json.

    .PARAMETER SettingsPath
        Path to a bylaw.json settings file. -Settings is an alias. By default, the nearest bylaw.json
        at or above -Path is used, up to the repository root.

    .PARAMETER AliasCachePath
        Alias snapshot to resolve and validate aliases against, instead of the default.

    .PARAMETER RoleCachePath
        Role map to resolve Modify -Role names against, instead of the default.

    .PARAMETER AllowUnknownAlias
        Reports unknown aliases as warnings instead of errors.

    .PARAMETER ThrottleLimit
        How many files to compile at once, each in its own fresh runspace, in this process. Without
        it, half the number of processors at once, at most 4, and a build of 40 or more files
        compiles in separate PowerShell processes, which use more of the processors (ADR-0066).
        Use 1 to compile one file at a time. Output is the same either way.

    .EXAMPLE
        Test-Bylaw -Path ./policies

        Lists every problem in the policies, without building them.

    .EXAMPLE
        if (-not (Test-Bylaw -Path ./policies -Quiet -WarningsAsErrors)) { throw 'Fix the policies first.' }

        Stops a script when a build would fail, counting warnings.

    .EXAMPLE
        Test-Bylaw -Path ./policies/storage.bylaw.ps1 -Partial -Restricted

        Checks one file of a project, as an editor does when it is saved, without reporting the
        members and partner policies it can't see.

    .EXAMPLE
        Test-Bylaw ./policies | ForEach-Object {
            $level = @{ Error = 'error'; Warning = 'warning'; Information = 'notice' }[$_.Severity]
            "::$level file=$($_.File),line=$($_.Line),col=$($_.Column)::$($_.Code) $($_.Message)"
        }

        Annotates a GitHub pull request with each problem, in a workflow step.
    #>
    [CmdletBinding()]
    [OutputType('Bylaw.Diagnostic', [bool])]
    param(
        [Parameter(Position = 0, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [Alias('FullName')]
        [string[]] $Path = '.',

        [switch] $Quiet,

        [switch] $Partial,

        [switch] $Restricted,

        [switch] $WarningsAsErrors,

        [switch] $IncludeSuppressed,

        [ValidateSet('Epac', 'PlainJson', 'Bicep')]
        [string] $Format,

        [string] $DefinitionScope,

        [Alias('Settings')]
        [string] $SettingsPath,

        [string] $AliasCachePath,

        [string] $RoleCachePath,

        [switch] $AllowUnknownAlias,

        [ValidateRange(1, 64)]
        [int] $ThrottleLimit
    )

    begin {
        $paths = [System.Collections.Generic.List[string]]::new()
    }

    process {
        foreach ($item in $Path) {
            $paths.Add($item)
        }
    }

    end {
        if ($paths.Count -eq 0) {
            $paths.Add('.')
        }
        # What the command found, and what it returns: the objects, or with -Quiet whether a build
        # would succeed.
        $finish = {
            param([object[]] $Found, [object[]] $Hidden = @(), [bool] $FailOnWarning)
            if ($Quiet) {
                $failed = @($Found | Where-Object { $_.Severity -eq [BylawSeverity]::Error -or ($FailOnWarning -and $_.Severity -eq [BylawSeverity]::Warning) }).Count -gt 0
                return -not $failed
            }
            $records = @(foreach ($diagnostic in $Found) { ConvertTo-BylawDiagnosticRecord -Diagnostic $diagnostic })
            if ($IncludeSuppressed) {
                $records += @(foreach ($item in $Hidden) { ConvertTo-BylawDiagnosticRecord -Diagnostic $item.Diagnostic -SuppressionReason $item.Reason })
            }
            $records | Sort-Object -Property @{ Expression = { "$($_.File)" } }, Line, Column, Code
        }

        # The same steps as Build-Bylaw, without its output folders (ADR-0061).
        $source = Resolve-BylawBuildSource -Path $paths.ToArray() -SettingsPath $SettingsPath -Format $Format
        if ($source.Diagnostics.Count -gt 0) {
            return (& $finish $source.Diagnostics)
        }
        if ($source.Sources.Count -eq 0) {
            Write-Warning "No *.bylaw.ps1 files found in: $($paths -join ', ')"
            if ($Quiet) {
                return $true
            }
            return
        }
        $settings = $source.Settings
        $data = Resolve-BylawBuildData -Cmdlet $PSCmdlet -Settings $settings -AliasCachePath $AliasCachePath -RoleCachePath $RoleCachePath -DefinitionScope $DefinitionScope -HasDefinitionScope $PSBoundParameters.ContainsKey('DefinitionScope')
        if ($data.ScopeDiagnostic) {
            return (& $finish @($data.ScopeDiagnostic))
        }
        $check = Invoke-BylawBuildCheck -Sources @($source.Sources) -Settings $settings -Emitter $source.Emitter -Data $data -AllowUnknownAlias $AllowUnknownAlias.IsPresent -ThrottleLimit $ThrottleLimit -Restricted $Restricted.IsPresent

        $found = @($check.Reported)
        $hidden = @($check.Suppression.Suppressed)
        if ($Partial) {
            # After suppressions, so a comment that suppresses one of them isn't reported as unused.
            $skip = { param($diagnostic) $script:BylawBuildWideDiagnostics[[string] $diagnostic.Code] -eq $true }
            $found = @($found | Where-Object { -not (& $skip $_) })
            $hidden = @($hidden | Where-Object { -not (& $skip $_.Diagnostic) })
        }
        & $finish $found $hidden ($WarningsAsErrors.IsPresent -or [bool] $settings.WarningsAsErrors)
    }
}
