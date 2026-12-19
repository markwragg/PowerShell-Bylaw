function Test-Bylaw {
    <#
    .SYNOPSIS
        Checks *.bylaw.ps1 files, or Azure Policy JSON, without building them, and returns every
        diagnostic as an object.

    .DESCRIPTION
        Makes every check Build-Bylaw makes, with the same code (ADR-0061): finds the files,
        compiles each one in a fresh runspace, and checks the build as a whole. It writes no files
        and doesn't throw when it finds a problem. It returns each diagnostic as an object instead:
        errors, warnings and Information alike, ordered by file, line, column and code.

        Use it to check files in an editor, or in a pipeline that wants the problems as data, such
        as to annotate a pull request. Use -Quiet to ask only whether a build would succeed.

        Checking a file runs it, as building it does: .bylaw.ps1 files are PowerShell scripts and
        run with your permissions. To check files you don't control, use -Restricted (ADR-0047).

        It checks policy and initiative definitions in JSON too, in the EPAC format or as plain JSON:
        a .json or .jsonc file named in -Path, or, with -IncludeJson, each one in a folder (ADR-0067).
        Each is converted as ConvertTo-Bylaw converts it, proved to compile back to the same
        definition, and checked with the .bylaw.ps1 files by the same checks, so an initiative's
        members can be policies in either. Nothing is written beside them. A diagnostic about a JSON
        definition has its file, but no line or column, since the checks read the converted file,
        and names fields and parameters as Bylaw writes them. One that can't be converted is
        reported with its BYL6xxx code, as ConvertTo-Bylaw reports it, and isn't checked further.
        JSON doesn't run, so checking it is safe without -Restricted.

        Each object has Severity (Error, Warning or Information), Code, Message, File, Line, Column,
        Keyword, HelpUri, Suppressed and SuppressionReason. Line and Column start at 1, and are 0
        when not known; Column is where the keyword's call starts. File is empty for a problem with
        the command's input, such as -DefinitionScope. At the console they print as a table for each
        file, under its path from the current folder, and ToString() gives the line the console
        shows for each. Format-List shows every property.

    .PARAMETER Path
        Source files or folders. Defaults to the current folder. Folders are searched for
        *.bylaw.ps1 files, and, with -IncludeJson, for *.json and *.jsonc files too. A .json or .jsonc
        file named here is checked as a JSON definition.

    .PARAMETER IncludeJson
        Also searches the folders in -Path for policy and initiative definitions in JSON, *.json and
        *.jsonc apart from bylaw.json, and checks them (ADR-0067). A file found that is only part of
        a definition, such as Community-Policy's azurepolicy.rules.json, or an ARM deployment
        template, is skipped, as ConvertTo-Bylaw skips it. Any other JSON that isn't a definition is
        reported as BYL6001, so point it at the folders of definitions, not at a build's output
        beside its .bylaw.ps1 files, whose policies would be checked twice.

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
        then to Epac when every JSON definition checked is in the EPAC format, then to PlainJson.
        EPAC output has checks of its own (BYL4xxx).

    .PARAMETER DefinitionScope
        The scope the build's policies are deployed at, as for Build-Bylaw. Defaults to
        definitionScope in bylaw.json, then, for JSON whose initiatives' members are scoped by a token
        your deployment replaces, such as {policyLocationResourceId}, to that token (BYL6017).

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
        Test-Bylaw -Path ./Definitions/policyDefinitions -IncludeJson

        Checks an EPAC repository's policy definitions, in JSON, by the checks Bylaw makes.

    .EXAMPLE
        Get-ChildItem ./policies -Filter *.json | Test-Bylaw

        Checks the JSON definitions in a folder, given by the pipeline, and prints the problems under
        each file's name.

    .EXAMPLE
        Test-Bylaw -Path ./storage-tls.json, ./policies

        Checks a JSON definition together with a folder of .bylaw.ps1 files.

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

        [switch] $IncludeJson,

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

        # JSON definitions are converted and checked with the .bylaw.ps1 files (ADR-0067).
        $split = Split-BylawCheckPath -Path $paths.ToArray() -IncludeJson $IncludeJson.IsPresent
        $json = @($split.JsonEntries)
        $settingsStart = if ($json.Count -gt 0) { [System.IO.Path]::GetDirectoryName($json[0].Source) } else { '' }

        # The same steps as Build-Bylaw, without its output folders (ADR-0061).
        $source = Resolve-BylawBuildSource -Path @($split.BylawPaths) -SettingsPath $SettingsPath -Format $Format -SettingsStart $settingsStart
        if ($source.Diagnostics.Count -gt 0) {
            return (& $finish $source.Diagnostics)
        }
        if ($source.Sources.Count -eq 0 -and $json.Count -eq 0) {
            $what = if ($IncludeJson) { '*.bylaw.ps1 or JSON' } else { '*.bylaw.ps1' }
            Write-Warning "No $what files found in: $($paths -join ', ')"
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

        $sources = @($source.Sources)
        $emitter = $source.Emitter
        $converted = $null
        $borrowedScope = $false
        if ($json.Count -gt 0) {
            $snapshotPath = Resolve-BylawAliasSnapshotPath -AliasCachePath $AliasCachePath -SettingsAliasCache $settings.AliasCache
            $converted = ConvertTo-BylawCheckSource -Entries $json -SnapshotPath $snapshotPath
            $sources += @($converted.Sources)
            # EPAC definitions are checked as EPAC, unless -Format or bylaw.json says otherwise.
            if (-not $Format -and -not $settings.Format -and $converted.Formats.Count -eq 1 -and $converted.Formats[0] -eq 'Epac') {
                $emitter = Get-BylawEmitter -Format 'Epac'
            }
            # Members scoped by a token the deployment replaces are built with it as the scope (BYL6017).
            # The check writes no member IDs, so with more than one token any of them does. The scope
            # is only the converted files': a .bylaw.ps1 file's initiative still needs one of its own,
            # which is checked after the build.
            if (-not $data.DefinitionScope -and $converted.DefinitionScopes.Count -gt 0) {
                $data.DefinitionScope = $converted.DefinitionScopes[0]
                $borrowedScope = $true
            }
        }
        try {
            if ($sources.Count -gt 0) {
                $conversionDiagnostics = if ($converted) { @($converted.Diagnostics) } else { @() }
                $check = Invoke-BylawBuildCheck -Sources $sources -Settings $settings -Emitter $emitter -Data $data -AllowUnknownAlias $AllowUnknownAlias.IsPresent -ThrottleLimit $ThrottleLimit -Restricted $Restricted.IsPresent -Found $conversionDiagnostics
                $found = @($check.Reported)
                $hidden = @($check.Suppression.Suppressed)
                if ($borrowedScope -and $emitter.Name -eq 'PlainJson') {
                    # Built with a converted file's scope, so a .bylaw.ps1 initiative's members from the
                    # build weren't checked for one: they are here, as Build-Bylaw would (BYL4012).
                    $own = @($check.Compiled | Where-Object { $_.Kind -eq 'Initiative' -and -not $converted.Map.ContainsKey([string] $_.Source.File) })
                    $found += @(foreach ($entry in $own) {
                            $member = @($entry.Policy.Members) | Where-Object { $_.PolicyName } | Select-Object -First 1
                            if ($member) {
                                Get-BylawDefinitionScopeDiagnostic -ReferenceId $member.ReferenceId -Location ([BylawSourceLocation]::new([string] $entry.Source.File, [int] $member.Line, 0, 'PolicyDefinition'))
                            }
                        })
                }
            }
            else {
                # Every JSON definition failed to convert: their diagnostics, less what bylaw.json suppresses.
                $all = @($converted.Diagnostics)
                $suppression = Invoke-BylawSuppression -Diagnostics $all -Project $settings.Suppress -ProjectPath $settings.Path
                $suppressedSet = [System.Collections.Generic.HashSet[object]]::new([System.Collections.Generic.ReferenceEqualityComparer]::Instance)
                foreach ($item in $suppression.Suppressed) {
                    $null = $suppressedSet.Add($item.Diagnostic)
                }
                $found = @(@($all | Where-Object { -not $suppressedSet.Contains($_) }) + @($suppression.Added))
                $hidden = @($suppression.Suppressed)
            }
        }
        finally {
            if ($converted -and $converted.Folder) {
                Remove-Item -LiteralPath $converted.Folder -Recurse -Force -ErrorAction SilentlyContinue
            }
        }
        if ($converted -and $converted.Map.Count -gt 0) {
            # Each diagnostic about a converted file, at the JSON it came from.
            $found = @(foreach ($diagnostic in $found) { Restore-BylawCheckSource -Diagnostic $diagnostic -Map $converted.Map })
            $hidden = @(foreach ($item in $hidden) {
                    $restored = Restore-BylawCheckSource -Diagnostic $item.Diagnostic -Map $converted.Map
                    if ($restored) { [pscustomobject]@{ Diagnostic = $restored; Reason = $item.Reason } }
                })
        }
        if ($Partial) {
            # After suppressions, so a comment that suppresses one of them isn't reported as unused.
            $skip = { param($diagnostic) $script:BylawBuildWideDiagnostics[[string] $diagnostic.Code] -eq $true }
            $found = @($found | Where-Object { -not (& $skip $_) })
            $hidden = @($hidden | Where-Object { -not (& $skip $_.Diagnostic) })
        }
        & $finish $found $hidden ($WarningsAsErrors.IsPresent -or [bool] $settings.WarningsAsErrors)
    }
}
