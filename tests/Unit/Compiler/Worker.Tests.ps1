# Worker processes for large builds (ADR-0066): when a build uses them, and that a build in them
# gives exactly what the same build gives in the caller's process.

BeforeAll {
    Import-Module -Name (Join-Path $PSScriptRoot '../../../src/Bylaw.psd1') -Force
    $PSDefaultParameterValues['Build-Bylaw:InformationAction'] = 'Ignore'
    $script:Examples = Join-Path $PSScriptRoot '../../../examples'

    function script:New-TestProject {
        # A project folder in TestDrive with a .git folder and the given files: @{ 'relative/path' = 'content' }.
        param([hashtable] $Files)
        $root = Join-Path $TestDrive ([guid]::NewGuid().ToString('n').Substring(0, 8))
        $null = New-Item -ItemType Directory -Force -Path (Join-Path $root '.git')
        foreach ($relative in $Files.Keys) {
            $path = Join-Path $root $relative
            $null = New-Item -ItemType Directory -Force -Path (Split-Path $path)
            [System.IO.File]::WriteAllText($path, $Files[$relative])
        }
        $root
    }

    function script:Get-TestPolicyText {
        param([string] $Name, [string] $Body = "Require 'r' { Field publicNetworkAccess | Must -Be 'Disabled' }", [string] $Extra = '')
        @"
Policy '$Name' {
    Properties @{ DisplayName = 'Test policy'; Category = 'Storage'; Mode = 'Indexed'; Version = '1.2.0' }
    Parameter Tier -AllowedValues Hot, Cool
    Parameter Locations -Type Array -Default @('uksouth')
    $Extra
    Resource 'Microsoft.Storage/storageAccounts' {
        $Body
        Require 'tier' { Field accessTier | Must -Be (Param Tier) }
        Require 'where' { Field location | Must -BeIn (Param Locations) }
    }
    Effect Deny
}
"@
    }

    function script:Invoke-TestBylaw {
        # Test-Bylaw on Path, in worker processes with -Workers, as JSON, so two runs compare as text.
        param([Parameter(Mandatory)] [string] $Path, [switch] $Workers, [hashtable] $Extra = @{})
        if ($Workers) {
            Mock -ModuleName Bylaw Get-BylawWorkerPlan { @{ Workers = 2; ThrottleLimit = 2 } }
            Mock -ModuleName Bylaw Invoke-BylawFileInRunspace { throw 'compiled in the caller' } -ParameterFilter { $File.Count -gt 1 }
        }
        else {
            Mock -ModuleName Bylaw Get-BylawWorkerPlan { }
        }
        @(Test-Bylaw -Path $Path @Extra) | ConvertTo-Json -Depth 8
    }

    function script:Invoke-TestBuild {
        # Build-Bylaw -PassThru on Path, in worker processes with -Workers: the results as JSON and
        # every output file with its contents.
        param([Parameter(Mandatory)] [string] $Path, [Parameter(Mandatory)] [string] $Out, [switch] $Workers)
        if ($Workers) {
            Mock -ModuleName Bylaw Get-BylawWorkerPlan { @{ Workers = 3; ThrottleLimit = 2 } }
            Mock -ModuleName Bylaw Invoke-BylawFileInRunspace { throw 'compiled in the caller' } -ParameterFilter { $File.Count -gt 1 }
        }
        else {
            Mock -ModuleName Bylaw Get-BylawWorkerPlan { }
        }
        $results = @(Build-Bylaw -Path $Path -OutputPath $Out -PassThru -WarningAction SilentlyContinue)
        $files = @(Get-ChildItem -LiteralPath $Out -Recurse -File | Sort-Object FullName | ForEach-Object {
                [System.IO.Path]::GetRelativePath($Out, $_.FullName) + "`n" + [System.IO.File]::ReadAllText($_.FullName)
            })
        [pscustomobject]@{ Results = $results | Select-Object -ExcludeProperty OutputFile | ConvertTo-Json -Depth 8; Files = $files }
    }
}

Describe 'Get-BylawWorkerPlan' {
    It 'on <Processors> processor(s), <Files> files: <Expected>' -ForEach @(
        @{ Processors = 4; Files = 39; Server = $false; Expected = 'none' }
        @{ Processors = 4; Files = 40; Server = $false; Expected = '1 x 4' }
        @{ Processors = 2; Files = 200; Server = $false; Expected = '1 x 2' }
        @{ Processors = 1; Files = 200; Server = $false; Expected = 'none' }
        @{ Processors = 12; Files = 151; Server = $false; Expected = '2 x 4' }
        @{ Processors = 12; Files = 60; Server = $false; Expected = '1 x 4' }
        @{ Processors = 64; Files = 1000; Server = $false; Expected = '4 x 4' }
        @{ Processors = 12; Files = 151; Server = $true; Expected = 'none' }
    ) {
        $plan = InModuleScope Bylaw -Parameters @{ Processors = $Processors; Files = $Files; Server = $Server } {
            param($Processors, $Files, $Server)
            Get-BylawWorkerPlan -FileCount $Files -ProcessorCount $Processors -ServerGc $Server
        }
        $text = if ($plan) { "$($plan.Workers) x $($plan.ThrottleLimit)" } else { 'none' }
        $text | Should -Be $Expected
    }
}

Describe 'Compiling in worker processes' {
    It 'compiles files in worker processes with server garbage collection' {
        $project = New-TestProject @{
            'a.bylaw.ps1' = "Policy 'probe' { Properties @{ DisplayName = ([System.Runtime.GCSettings]::IsServerGC).ToString() + ' ' + `$PID; Category = 'Storage' }; Resource 'Microsoft.Storage/storageAccounts' { Require 'r' { Field publicNetworkAccess | Must -Be 'Disabled' } }; Effect Deny }"
            'b.bylaw.ps1' = (Get-TestPolicyText -Name 'other')
        }
        $results = InModuleScope Bylaw -Parameters @{ Files = @((Join-Path $project 'a.bylaw.ps1'), (Join-Path $project 'b.bylaw.ps1')) } {
            param($Files)
            $snapshot = Read-BylawAliasSnapshotData -Path (Get-BylawBundledAliasSnapshotPath)
            $roles = Read-BylawRoleMapData -Path (Get-BylawBundledRoleMapPath)
            Invoke-BylawFileInWorker -File $Files -SnapshotData $snapshot -RoleData $roles -Format PlainJson -Workers 2 -ThrottleLimit 1
        }
        $results.Count | Should -Be 2
        $displayName = ($results[0].Policies[0].Text | ConvertFrom-Json).properties.displayName
        $displayName | Should -BeLike 'True *'
        $displayName | Should -Not -Be "True $PID"
        $results[1].Policies[0].Name | Should -Be 'other'
        $results[0].Diagnostics.ForEach({ $_.GetType().Name }) | Should -Not -Contain 'PSCustomObject'
    }

    It 'builds the examples exactly as the caller''s process does' {
        $inProcess = Invoke-TestBuild -Path $Examples -Out (Join-Path $TestDrive 'examples-here')
        $inWorkers = Invoke-TestBuild -Path $Examples -Out (Join-Path $TestDrive 'examples-workers') -Workers
        $inWorkers.Files.Count | Should -BeGreaterThan 20
        $inWorkers.Files | Should -Be $inProcess.Files
        $inWorkers.Results | Should -Be $inProcess.Results
    }

    It 'reports <Case> exactly as the caller''s process does' -ForEach @(
        @{
            Case  = 'errors and warnings in files'
            Codes = 'BYL2', 'BYL5010', 'BYL5011', 'BYL5021'
            Files = { @{
                    'good.bylaw.ps1'    = Get-TestPolicyText -Name 'good'
                    'broken.bylaw.ps1'  = Get-TestPolicyText -Name 'broken' -Body "Require 'r' { Field nope | Must -Be 'x' }"
                    'throws.bylaw.ps1'  = "throw 'on purpose'"
                    'syntax.bylaw.ps1'  = "Policy 'syntax' { Properties @{ DisplayName = 'x' "
                    'writes.bylaw.ps1'  = "Write-Error 'an error'`n" + (Get-TestPolicyText -Name 'writes')
                    'empty.bylaw.ps1'   = '# nothing'
                    'warns.bylaw.ps1'   = Get-TestPolicyText -Name 'warns' -Extra "Parameter Unused -Default 'x'"
                } }
        }
        @{
            Case  = 'initiative members that don''t fit'
            Codes = 'BYL3120', 'BYL3121', 'BYL3123', 'BYL3124', 'BYL3125'
            Files = { @{
                    'bylaw.json'           = '{ "format": "Epac" }'
                    'policy.bylaw.ps1'     = Get-TestPolicyText -Name 'storage-tier'
                    'initiative.bylaw.ps1' = @"
Initiative 'storage-baseline' {
    Properties @{ DisplayName = 'Storage baseline'; Category = 'Storage'; Version = '1.0.0' }
    Parameter Locations -Type String -Default 'uksouth'
    Parameter Tier -AllowedValues Hot, Archive
    PolicyDefinition 'storage-tier' -Parameters @{ Tier = (Param Tier); Locations = (Param Locations); Missing = 'x' }
    PolicyDefinition 'storage-tier' -Reference 'second' -Parameters @{ Tier = 'Archive' }
    PolicyDefinition 'storage-tiers'
}
"@
                } }
        }
        @{
            Case  = 'initiative members that fit, with default and allowed values'
            Codes = @()
            Files = { @{
                    'bylaw.json'           = '{ "format": "Epac" }'
                    'policy.bylaw.ps1'     = Get-TestPolicyText -Name 'storage-tier'
                    'initiative.bylaw.ps1' = @"
Initiative 'storage-baseline' {
    Properties @{ DisplayName = 'Storage baseline'; Category = 'Storage'; Version = '1.0.0' }
    Parameter Locations -Type Array -Default @('uksouth', 'ukwest')
    Parameter Tier -AllowedValues Hot, Cool -Default Hot
    PolicyDefinition 'storage-tier' -Version 1.* -Parameters @{ Tier = (Param Tier); Locations = (Param Locations) }
    PolicyDefinition 'storage-tier' -Reference 'second' -Parameters @{ Tier = 'Cool'; Locations = @('uksouth') }
}
"@
                } }
        }
    ) {
        # Files is a script block, since the helpers it calls exist only once the tests run.
        $project = New-TestProject (& $Files)
        $inProcess = Invoke-TestBylaw -Path $project
        $inWorkers = Invoke-TestBylaw -Path $project -Workers
        $inWorkers | Should -Be $inProcess
        $inProcess | Should -Not -BeNullOrEmpty
        foreach ($code in $Codes) {
            $inProcess | Should -BeLike "*$code*"
        }
    }

    It 'checks files in restricted mode as the caller''s process does' {
        $project = New-TestProject @{
            'good.bylaw.ps1' = Get-TestPolicyText -Name 'good'
            'loop.bylaw.ps1' = "foreach (`$i in 1..2) { }`n" + (Get-TestPolicyText -Name 'loop')
        }
        $inProcess = Invoke-TestBylaw -Path $project -Extra @{ Restricted = $true }
        $inWorkers = Invoke-TestBylaw -Path $project -Workers -Extra @{ Restricted = $true }
        $inWorkers | Should -Be $inProcess
        $inProcess | Should -BeLike '*BYL1068*'
    }

    It 'ends its worker processes when the build is stopped' {
        $files = @(Get-ChildItem -LiteralPath $Examples -Filter *.bylaw.ps1 -Recurse).FullName
        $shell = [powershell]::Create()
        $null = $shell.AddScript({
                param($Manifest, $Files)
                $module = Import-Module -Name $Manifest -PassThru -Force
                & $module {
                    param($Files)
                    $snapshot = Read-BylawAliasSnapshotData -Path (Get-BylawBundledAliasSnapshotPath)
                    $roles = Read-BylawRoleMapData -Path (Get-BylawBundledRoleMapPath)
                    Invoke-BylawFileInWorker -File $Files -SnapshotData $snapshot -RoleData $roles -Format Epac -Workers 2 -ThrottleLimit 1
                } $Files
            }).AddArgument((Join-Path $PSScriptRoot '../../../src/Bylaw.psd1')).AddArgument([string[]] $files)
        try {
            $async = $shell.BeginInvoke()
            $workers = @()
            $deadline = [DateTime]::UtcNow.AddSeconds(60)
            while ($workers.Count -lt 2 -and -not $async.IsCompleted -and [DateTime]::UtcNow -lt $deadline) {
                Start-Sleep -Milliseconds 200
                $workers = @(Get-Process -Name pwsh | Where-Object { $parent = $_.Parent; $null -ne $parent -and $parent.Id -eq $PID })
            }
            $workers.Count | Should -Be 2
            $shell.Stop()
            $shell.InvocationStateInfo.State | Should -Be 'Stopped'
            foreach ($worker in $workers) {
                $worker.WaitForExit(10000) | Should -BeTrue
            }
        }
        finally {
            $shell.Dispose()
        }
    }

    It 'compiles in the caller''s process when a worker fails' {
        Mock -ModuleName Bylaw Get-BylawWorkerPlan { @{ Workers = 2; ThrottleLimit = 2 } }
        Mock -ModuleName Bylaw Invoke-BylawFileInWorker { throw 'no pwsh here' }
        $project = New-TestProject @{ 'a.bylaw.ps1' = Get-TestPolicyText -Name 'a'; 'b.bylaw.ps1' = Get-TestPolicyText -Name 'b' }
        $verbose = Build-Bylaw -Path $project -PassThru -Verbose -WarningAction SilentlyContinue 4>&1
        @($verbose | Where-Object { $_ -isnot [System.Management.Automation.VerboseRecord] }).Name | Should -Be @('a', 'b')
        ($verbose | Where-Object { $_ -is [System.Management.Automation.VerboseRecord] }).Message | Should -Contain 'Worker processes failed, so the files compile in this process: no pwsh here'
    }

    It 'compiles in the caller''s process, -ThrottleLimit at once, when -ThrottleLimit is given' {
        Mock -ModuleName Bylaw Get-BylawWorkerPlan { @{ Workers = 2; ThrottleLimit = 2 } }
        Mock -ModuleName Bylaw Invoke-BylawFileInWorker { throw 'not expected' }
        $project = New-TestProject @{ 'a.bylaw.ps1' = Get-TestPolicyText -Name 'a'; 'b.bylaw.ps1' = Get-TestPolicyText -Name 'b' }
        (Build-Bylaw -Path $project -PassThru -ThrottleLimit 2).Name | Should -Be @('a', 'b')
        Should -Invoke -ModuleName Bylaw Get-BylawWorkerPlan -Times 0 -Exactly
        Should -Invoke -ModuleName Bylaw Invoke-BylawFileInWorker -Times 0 -Exactly
    }
}
