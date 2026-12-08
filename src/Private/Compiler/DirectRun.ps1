# Running a .bylaw.ps1 file builds it (ADR-0062).
#
# A file run directly, such as ./storage.bylaw.ps1 at a prompt or F5 in an editor, runs in the
# author's session, where nothing reads what Policy and Initiative collect. So the first block of
# the run builds the whole file, with the same steps Build-Bylaw and Test-Bylaw take (ADR-0061),
# and returns its JSON. The later blocks of the run do nothing. A block is in a direct run when the
# module isn't compiling and the call stack has a .bylaw.ps1 script's frame.

function Get-BylawDirectRun {
    # The InvocationInfo of the .bylaw.ps1 file a Policy or Initiative is a direct run of, or $null
    # when it isn't one: in a compile runspace, which Reset-BylawFrontEnd -Compiling marks, or
    # called from anything but a .bylaw.ps1 file, such as the prompt or a Pester test. When a
    # .bylaw.ps1 file dot-sources or calls another, the outermost one is the file run. Each run of
    # a file has its own frame, so its InvocationInfo identifies the run.
    [OutputType([System.Management.Automation.InvocationInfo])]
    param()

    if ($script:BylawCompiling) {
        return $null
    }
    $run = $null
    foreach ($frame in Get-PSCallStack) {
        $command = if ($frame.InvocationInfo) { $frame.InvocationInfo.MyCommand } else { $null }
        if ($command -is [System.Management.Automation.ExternalScriptInfo] -and $command.Path.EndsWith('.bylaw.ps1', [System.StringComparison]::OrdinalIgnoreCase)) {
            # Frames come innermost first, so the last match is the outermost file.
            $run = $frame.InvocationInfo
        }
    }
    $run
}

function Invoke-BylawDirectRun {
    # Builds the file of a direct run, once per run, and returns one JSON string per policy and
    # initiative, in the order a build writes them. Warnings and Information are shown as a build
    # shows them. An error is thrown as Build-Bylaw throws it, but stops the file too, so the rest
    # of it doesn't run. Writes nothing to disk.
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)] [System.Management.Automation.InvocationInfo] $Run,
        # The block that found the run, for the error about arguments.
        [Parameter(Mandatory)] [BylawSourceLocation] $Location
    )

    if ([object]::ReferenceEquals($script:BylawDirectRun, $Run)) {
        # A later block of a run already built.
        return
    }
    $script:BylawDirectRun = $Run
    $file = $Run.MyCommand.Path

    # A build passes a file no arguments, so JSON built from them couldn't be reproduced, and JSON
    # built without them wouldn't be what was asked for.
    if ($Run.BoundParameters.Count -gt 0 -or @($Run.UnboundArguments).Count -gt 0) {
        $diagnostic = [BylawDiagnostic]::new([BylawSeverity]::Error, 'BYL5014', (
                "The file was run with arguments, but a build passes a .bylaw.ps1 file none, so its JSON couldn't reflect them. " +
                'Run it without arguments. For a value that changes per environment, declare a policy Parameter, which each assignment sets.'
            ), [BylawSourceLocation]::new($file, $Location.Line, 0, $Location.Keyword))
        Write-BylawDiagnosticBlock -Diagnostics $diagnostic
        throw (New-BylawBuildErrorRecord -Diagnostics $diagnostic)
    }

    # The same steps as Test-Bylaw, for this file only (ADR-0061). Anything that stops them stops
    # the file: an error PowerShell would treat as ending only this statement is thrown again.
    try {
        $source = Resolve-BylawBuildSource -Path @($file)
        if ($source.Diagnostics.Count -gt 0) {
            Write-BylawDiagnosticBlock -Diagnostics $source.Diagnostics
            throw (New-BylawBuildErrorRecord -Diagnostics $source.Diagnostics)
        }
        $settings = $source.Settings
        $data = Resolve-BylawBuildData -Cmdlet $PSCmdlet -Settings $settings
        $check = Invoke-BylawBuildCheck -Sources @($source.Sources) -Settings $settings -Emitter $source.Emitter -Data $data -ThrottleLimit 1
    }
    catch {
        throw $_
    }

    # Only this file is built, so the checks whose finding rests on something being absent from
    # the build are left out, as Test-Bylaw -Partial leaves them out.
    $reported = @($check.Reported | Where-Object { $script:BylawBuildWideDiagnostics[[string] $_.Code] -ne $true })
    $report = Write-BylawBuildReport -Reported $reported -WarningsAsErrors ([bool] $settings.WarningsAsErrors)
    if ($report.Errors.Count -gt 0) {
        throw (New-BylawBuildErrorRecord -Diagnostics $report.Errors)
    }
    foreach ($entry in $check.Compiled) {
        $entry.Policy.Text
    }
}
