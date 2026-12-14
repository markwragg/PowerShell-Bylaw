# Compiling a large build in worker processes (ADR-0066).
#
# Each file's fresh runspace imports Bylaw (ADR-0014), and the garbage collection that causes, not
# the processors, limits how fast files compile in one process (ADR-0065). Server garbage collection
# scales with the processors, but a module can't turn it on for its own process: .NET reads
# DOTNET_gcServer when it starts. So a large build starts worker processes with it, the way
# Start-Job does, and each compiles its share of the files exactly as Invoke-BylawFileInRunspace
# does in the caller, in a fresh runspace each. Only plain data crosses back.

# Fewer files than this compile in the caller: a worker takes a few seconds to start and import
# Bylaw, and saves about a quarter of a second a file.
$script:BylawWorkerMinimumFiles = 40

# Runs in each worker process, in its out-of-process runspace: imports Bylaw from the caller's
# manifest, reads the build's data, compiles its files and returns their results, serialized.
$script:BylawWorkerScript = @'
param($Manifest, $File, $SnapshotPath, $RoleMapPath, $AllowUnknownAlias, $Format, $DefinitionScope, $ProjectRoot, $Provenance, $ThrottleLimit)
$module = Import-Module -Name $Manifest -PassThru -Force -ErrorAction Stop
& $module {
    param($File, $SnapshotPath, $RoleMapPath, $AllowUnknownAlias, $Format, $DefinitionScope, $ProjectRoot, $Provenance, $ThrottleLimit)
    $restriction = @{}
    if ($ProjectRoot) {
        $restriction.ProjectRoot = [string[]] $ProjectRoot
    }
    $snapshot = Read-BylawAliasSnapshotData -Path $SnapshotPath
    $roles = Read-BylawRoleMapData -Path $RoleMapPath
    $results = @(Invoke-BylawFileInRunspace -File $File -SnapshotData $snapshot -RoleData $roles -AllowUnknownAlias $AllowUnknownAlias -Format $Format -DefinitionScope $DefinitionScope -ThrottleLimit $ThrottleLimit -Provenance $Provenance @restriction)
    [System.Management.Automation.PSSerializer]::Serialize([object[]] @($results | ForEach-Object { ConvertTo-BylawPlainFileResult -Result $_ }), 64)
} $File $SnapshotPath $RoleMapPath $AllowUnknownAlias $Format $DefinitionScope $ProjectRoot $Provenance $ThrottleLimit
'@

function Get-BylawWorkerPlan {
    # How a build of FileCount files compiles by default: in worker processes, as
    # @{ Workers; ThrottleLimit }, or, returning nothing, in this process (ADR-0066). Workers need a
    # build big enough to repay starting them, and are no use when this process already collects
    # garbage on every processor, or has only one.
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory)] [int] $FileCount,
        [int] $ProcessorCount = [Environment]::ProcessorCount,
        [bool] $ServerGc = [System.Runtime.GCSettings]::IsServerGC
    )

    if ($ServerGc -or $ProcessorCount -lt 2 -or $FileCount -lt $script:BylawWorkerMinimumFiles) {
        return
    }
    # One worker for every 6 processors, at most 4, each compiling up to 4 files at once. On a
    # 4-processor runner that is 1 worker, 4 at once; on 12 processors, 2 workers.
    $workers = [Math]::Max(1, [Math]::Min([Math]::Floor($ProcessorCount / 6), 4))
    $workers = [Math]::Max(1, [Math]::Min($workers, [Math]::Floor($FileCount / $script:BylawWorkerMinimumFiles)))
    @{ Workers = [int] $workers; ThrottleLimit = [int] [Math]::Min($ProcessorCount, 4) }
}

function Invoke-BylawFileInWorker {
    # Compiles files in worker processes with server garbage collection (ADR-0066), each worker
    # compiling its share in fresh runspaces, ThrottleLimit at once, as Invoke-BylawFileInRunspace
    # does. Returns one result per file, in the order of -File, as Invoke-BylawFileInRunspace does.
    # Throws when a worker can't start or fails, so the caller can compile in this process instead.
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)] [string[]] $File,
        [Parameter(Mandatory)] [hashtable] $SnapshotData,
        [Parameter(Mandatory)] [hashtable] $RoleData,
        [bool] $AllowUnknownAlias,
        [string] $Format = 'Epac',
        [string] $DefinitionScope,
        [ValidateRange(1, 16)] [int] $Workers = 1,
        [ValidateRange(1, 64)] [int] $ThrottleLimit = 1,
        [string] $Activity = 'Compiling',
        [string] $Noun = 'files',
        # In restricted mode, the project root of each file, in the order of -File (ADR-0047).
        [string[]] $ProjectRoot,
        [bool] $Provenance
    )

    $restricted = $null -ne $ProjectRoot -and $ProjectRoot.Count -gt 0
    if ($restricted -and $ProjectRoot.Count -ne $File.Count) {
        throw [System.ArgumentException]::new('-ProjectRoot needs one folder for each file.')
    }
    $manifest = Join-Path -Path $ExecutionContext.SessionState.Module.ModuleBase -ChildPath 'Bylaw.psd1'
    # The caller's effective policy, e.g. a -ExecutionPolicy Bypass process, which a new process
    # wouldn't otherwise have.
    $executionPolicy = if ($IsWindows) { Get-ExecutionPolicy } else { $null }
    $Workers = [Math]::Min($Workers, $File.Count)
    $results = [object[]]::new($File.Count)
    $jobs = [System.Collections.Generic.List[object]]::new()
    Write-BylawProgress -Activity $Activity -Done 0 -Total $File.Count -Noun $Noun
    try {
        for ($worker = 0; $worker -lt $Workers; $worker++) {
            # Every Workers-th file, so each worker gets a share of the build's folders.
            $indexes = [int[]] @(for ($index = $worker; $index -lt $File.Count; $index += $Workers) { $index })
            $instance = [System.Management.Automation.Runspaces.PowerShellProcessInstance]::new($PSVersionTable.PSVersion, $null, $null, $false)
            $instance.Process.StartInfo.Environment['DOTNET_gcServer'] = '1'
            if ($null -ne $executionPolicy) {
                $instance.Process.StartInfo.Environment['PSExecutionPolicyPreference'] = [string] $executionPolicy
            }
            $runspace = [System.Management.Automation.Runspaces.RunspaceFactory]::CreateOutOfProcessRunspace($null, $instance)
            $shell = [powershell]::Create()
            $jobs.Add([pscustomobject]@{ Indexes = $indexes; Instance = $instance; Runspace = $runspace; Shell = $shell; Async = $null; Done = $false })
            $runspace.Open()
            $shell.Runspace = $runspace
            $roots = if ($restricted) { [string[]] @($indexes | ForEach-Object { $ProjectRoot[$_] }) } else { $null }
            $null = $shell.AddScript($script:BylawWorkerScript)
            foreach ($argument in @($manifest, [string[]] @($indexes | ForEach-Object { $File[$_] }), $SnapshotData.Path, $RoleData.Path, $AllowUnknownAlias, $Format, $DefinitionScope, $roots, $Provenance, $ThrottleLimit)) {
                $null = $shell.AddArgument($argument)
            }
            $jobs[-1].Async = $shell.BeginInvoke()
        }

        $finished = 0
        while (@($jobs | Where-Object { -not $_.Done }).Count -gt 0) {
            $waiting = @($jobs | Where-Object { -not $_.Done })
            # Wait in short slices so Ctrl+C can stop the build, and to show progress.
            $handles = [System.Threading.WaitHandle[]] @($waiting | ForEach-Object { $_.Async.AsyncWaitHandle })
            $done = [System.Threading.WaitHandle]::WaitAny($handles, 200)
            if ($done -ne [System.Threading.WaitHandle]::WaitTimeout) {
                $job = $waiting[$done]
                $output = @($job.Shell.EndInvoke($job.Async)) | Select-Object -Last 1
                if ($output -isnot [string]) {
                    throw [System.InvalidOperationException]::new('A worker process returned no results.')
                }
                $plain = @([System.Management.Automation.PSSerializer]::Deserialize($output))
                if ($plain.Count -ne $job.Indexes.Count) {
                    throw [System.InvalidOperationException]::new("A worker process returned $($plain.Count) results for $($job.Indexes.Count) files.")
                }
                for ($item = 0; $item -lt $plain.Count; $item++) {
                    $results[$job.Indexes[$item]] = ConvertFrom-BylawPlainFileResult -Plain $plain[$item]
                }
                $job.Done = $true
            }
            # Each worker reports progress once before its first file and once after each, so its
            # progress records, less one, are the files it has finished.
            $finished = 0
            foreach ($job in $jobs) {
                $finished += if ($job.Done) { $job.Indexes.Count } else { [Math]::Max(0, $job.Shell.Streams.Progress.Count - 1) }
            }
            Write-BylawProgress -Activity $Activity -Done ([Math]::Min($finished, $File.Count)) -Total $File.Count -Noun $Noun
        }
    }
    finally {
        # Workers are still running only when the build is stopped or a worker failed. Disposing
        # the process instance ends the process, which closing the runspace alone may not.
        foreach ($job in $jobs) {
            if (-not $job.Done -and $null -ne $job.Async) {
                $job.Shell.Stop()
            }
            $job.Shell.Dispose()
            $job.Runspace.Dispose()
            $job.Instance.Dispose()
        }
    }
    foreach ($result in $results) {
        $result
    }
}
