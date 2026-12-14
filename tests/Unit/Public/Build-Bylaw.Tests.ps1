BeforeAll {
    Import-Module -Name (Join-Path $PSScriptRoot '../../../src/Bylaw.psd1') -Force
    # Bylaw's console report (errors as blocks, and the summary) isn't what these tests read (ADR-0037).
    $PSDefaultParameterValues['Build-Bylaw:InformationAction'] = 'Ignore'
    $PSDefaultParameterValues['ConvertTo-Bylaw:InformationAction'] = 'Ignore'

    function script:Get-TestPolicyText {
        # A valid, EPAC-ready policy. Body replaces the Require block.
        param(
            [string] $Name = 'test-policy',
            [string] $Body = "Require 'r' { Field publicNetworkAccess | Must -Be 'Disabled' }",
            [string] $Before = ''
        )
        @"
$Before
Policy '$Name' {
    Properties @{ DisplayName = 'Test policy'; Category = 'Storage'; Version = '1.0.0' }
    Resource 'Microsoft.Storage/storageAccounts' {
        $Body
    }
    Effect Deny
}
"@
    }

    function script:New-TestProject {
        # A project folder in TestDrive with a .git folder (so no settings file above it is found)
        # and the given files: @{ 'relative/path' = 'content' }.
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

    function script:Get-BuildError([scriptblock] $Build) {
        # The error record of a failed build.
        try {
            & $Build
        }
        catch {
            return $_
        }
        throw 'The build did not fail.'
    }
}

AfterAll {
    Remove-Module -Name Bylaw -Force -ErrorAction SilentlyContinue
}

Describe 'Build-Bylaw output' {
    BeforeAll {
        $script:Project = New-TestProject @{
            'src/storage/public.bylaw.ps1' = Get-TestPolicyText -Name 'storage-public'
            'src/top.bylaw.ps1'            = Get-TestPolicyText -Name 'top-policy'
            'src/storage/helper.ps1'       = 'throw "helper scripts are not compiled"'
        }
        $script:Out = Join-Path $Project 'out'
        $script:Results = @(Build-Bylaw -Path (Join-Path $Project 'src') -OutputPath $Out -PassThru)
    }

    It 'writes one file per policy, mirroring the source folders' {
        Test-Path -LiteralPath (Join-Path $Out 'storage/storage-public.json') | Should -BeTrue
        Test-Path -LiteralPath (Join-Path $Out 'top-policy.json') | Should -BeTrue
        @(Get-ChildItem -LiteralPath $Out -Recurse -File).Count | Should -Be 2
    }

    It 'keeps the case and spaces of a name in the definition and the file name (ADR-0010)' {
        $project = New-TestProject @{ 'a.bylaw.ps1' = Get-TestPolicyText -Name 'Deny-Storage minTLS' }
        $out = Join-Path $project 'out'
        $result = Build-Bylaw -Path $project -OutputPath $out -PassThru
        $result.Json | Should -BeLike '*"name": "Deny-Storage minTLS"*'
        [System.IO.Path]::GetFileName($result.OutputFile) | Should -BeExactly 'Deny-Storage minTLS.json'
        Test-Path -LiteralPath $result.OutputFile | Should -BeTrue
    }

    It 'does not report a deployment template inside -OutputPath as stale output (ADR-0031)' {
        $policy = @'
Policy 'deploy-policy' {
    Properties @{ DisplayName = 'x'; Category = 'Compute'; Version = '1.0.0'; Mode = 'Indexed' }
    Resource 'Microsoft.Compute/virtualMachines' { }
    DeployIfNotExists -Type 'Microsoft.Compute/virtualMachines/extensions' -Role 'Contributor' {
        Deployment -TemplateFile ./templates/t.json
    }
}
'@
        $project = New-TestProject @{
            'a.bylaw.ps1'      = $policy
            'templates/t.json' = '{ "resources": [] }'
            'stale.json'       = '{}'
        }
        $null = Build-Bylaw -Path $project -OutputPath $project -WarningVariable warnings -WarningAction SilentlyContinue
        $text = $warnings -join "`n"
        $text | Should -BeLike '*stale.json BYL5030*'
        $text | Should -Not -BeLike '*t.json BYL5030*'
        Test-Path -LiteralPath (Join-Path $project 'deploy-policy.json') | Should -BeTrue
    }

    It 'shows progress as each file compiles, and closes it' {
        $project = New-TestProject @{ 'one.bylaw.ps1' = (Get-TestPolicyText -Name 'progress-one'); 'two.bylaw.ps1' = (Get-TestPolicyText -Name 'progress-two') }
        Mock -ModuleName Bylaw Write-Progress { }
        $null = Build-Bylaw -Path $project -PassThru
        Should -Invoke -ModuleName Bylaw Write-Progress -ParameterFilter { $Activity -eq 'Compiling' -and $Status -eq '0 of 2 files' }
        Should -Invoke -ModuleName Bylaw Write-Progress -ParameterFilter { $Activity -eq 'Compiling' -and $Status -eq '1 of 2 files' }
        Should -Invoke -ModuleName Bylaw Write-Progress -ParameterFilter { $Activity -eq 'Compiling' -and $Completed }
    }

    It 'ends with a one-line summary on the host, out of the pipeline' {
        $project = New-TestProject @{ 'one.bylaw.ps1' = (Get-TestPolicyText -Name 'summary-one'); 'two.bylaw.ps1' = (Get-TestPolicyText -Name 'summary-two') }
        $out = Join-Path $project 'out'
        $output = @(Build-Bylaw -Path $project -OutputPath $out -InformationAction Continue 6>&1)
        $output.Count | Should -Be 1 -Because 'only the summary is written, and nothing is in the pipeline without -PassThru'
        "$($output[0].MessageData)" | Should -BeLike "Built 2 policies from * into *: 2 written, 0 unchanged, in *s."
        # Run again, nothing changes; and -InformationAction Ignore silences it.
        "$(@(Build-Bylaw -Path $project -OutputPath $out -InformationAction Continue 6>&1)[0].MessageData)" | Should -BeLike '*: 0 written, 2 unchanged, in *'
        @(Build-Bylaw -Path $project -OutputPath $out -InformationAction Ignore 6>&1).Count | Should -Be 0
    }

    It 'finishes, with its warning, when no file has a policy' {
        $project = New-TestProject @{ 'empty.bylaw.ps1' = "# no policy`n" }
        $output = @(Build-Bylaw -Path $project -OutputPath (Join-Path $project 'out') -WarningAction SilentlyContinue -InformationAction Continue 6>&1)
        "$($output[-1].MessageData)" | Should -BeLike 'Built 0 policies from * into *: 0 written, 0 unchanged, with 1 warning, in *s.'
    }

    It 'builds the files Get-ChildItem pipes in, including from a folder named with [ and ]' {
        # A name that exists as written is taken literally; otherwise -Path is a wildcard pattern.
        $root = Join-Path $TestDrive 'piped'
        $folder = [System.IO.Directory]::CreateDirectory((Join-Path $root 'b[1]')).FullName
        $null = [System.IO.Directory]::CreateDirectory((Join-Path $root '.git'))
        [System.IO.File]::WriteAllText((Join-Path $folder 'one.bylaw.ps1'), (Get-TestPolicyText -Name 'piped-one'))
        [System.IO.File]::WriteAllText((Join-Path $folder 'two.bylaw.ps1'), (Get-TestPolicyText -Name 'piped-two'))
        $built = @(Get-ChildItem -LiteralPath $folder -Filter *.bylaw.ps1 | Build-Bylaw -PassThru -WarningAction SilentlyContinue)
        @($built.Name | Sort-Object) | Should -Be @('piped-one', 'piped-two')
        @(Build-Bylaw -Path (Join-Path $root 'b?1?') -PassThru -WarningAction SilentlyContinue).Count | Should -Be 2
    }

    It 'ignores .ps1 files that are not *.bylaw.ps1' {
        $Results.Name | Should -Not -Contain 'helper'
    }

    It 'returns results in ordinal order of the relative path' {
        $Results.Name | Should -Be @('storage-public', 'top-policy')
    }

    It 'returns Name, SourceFile, SourceLine, OutputFile, Json and Warnings' {
        $result = $Results[0]
        $result.PSObject.TypeNames | Should -Contain 'Bylaw.BuildResult'
        $result.SourceFile | Should -Be ([System.IO.Path]::GetFullPath((Join-Path $Project 'src/storage/public.bylaw.ps1')))
        $result.SourceLine | Should -Be 2
        $result.OutputFile | Should -Be ([System.IO.Path]::GetFullPath((Join-Path $Out 'storage/storage-public.json')))
        $result.Json | Should -BeLike '*"name": "storage-public"*'
    }

    It 'returns warnings as diagnostics, which print as the line the console shows' {
        # No Require block: BYL3041.
        $project = New-TestProject @{ 'a.bylaw.ps1' = Get-TestPolicyText -Body '' }
        $result = Build-Bylaw -Path $project -PassThru -WarningAction SilentlyContinue
        $warning = @($result.Warnings | Where-Object { $_.Code -eq 'BYL3041' })
        $warning.Count | Should -Be 1
        $warning[0].GetType().Name | Should -Be 'BylawDiagnostic'
        $warning[0].Severity | Should -Be 'Warning'
        "$($warning[0])" | Should -BeLike '*BYL3041: *'
    }

    It 'writes the JSON as UTF-8 without BOM, exactly as returned' {
        $bytes = [System.IO.File]::ReadAllBytes($Results[0].OutputFile)
        $bytes[0] | Should -Not -Be 0xEF
        [System.Text.Encoding]::UTF8.GetString($bytes) | Should -BeExactly $Results[0].Json
    }

    It 'leaves an unchanged file alone' {
        $file = $Results[0].OutputFile
        $stamp = [datetime]::new(2020, 1, 1, 0, 0, 0, [DateTimeKind]::Utc)
        [System.IO.File]::SetLastWriteTimeUtc($file, $stamp)
        $null = Build-Bylaw -Path (Join-Path $Project 'src') -OutputPath $Out
        [System.IO.File]::GetLastWriteTimeUtc($file) | Should -Be $stamp
    }

    It 'warns about output files it did not produce, and keeps them' {
        $stale = Join-Path $Out 'storage/old-policy.json'
        Set-Content -LiteralPath $stale -Value '{}'
        $null = Build-Bylaw -Path (Join-Path $Project 'src') -OutputPath $Out -WarningVariable warnings -WarningAction SilentlyContinue
        ($warnings -join "`n") | Should -BeLike '*old-policy.json BYL5030*'
        Test-Path -LiteralPath $stale | Should -BeTrue
        Remove-Item -LiteralPath $stale
    }

    It 'writes nothing with -WhatIf' {
        $out = Join-Path $Project 'whatif'
        Build-Bylaw -Path (Join-Path $Project 'src') -OutputPath $out -WhatIf
        Test-Path -LiteralPath $out | Should -BeFalse
    }

    It 'compiles in memory with -PassThru and no -OutputPath' {
        $project = New-TestProject @{ 'a.bylaw.ps1' = Get-TestPolicyText -Name 'in-memory' }
        $result = Build-Bylaw -Path $project -PassThru
        $result.OutputFile | Should -BeNullOrEmpty
        $result.Json | Should -Not -BeNullOrEmpty
        @(Get-ChildItem -LiteralPath $project -Recurse -File -Filter '*.json').Count | Should -Be 0
    }

    It 'fails before compiling when <Name> is a file (BYL5041)' -ForEach @(
        @{ Name = '-OutputPath' }
        @{ Name = '-InitiativeOutputPath' }
    ) {
        Mock -ModuleName Bylaw Invoke-BylawFileInRunspace { }
        $file = Join-Path $Project 'src/top.bylaw.ps1'
        $arguments = @{ Path = (Join-Path $Project 'src'); OutputPath = $file }
        if ($Name -eq '-InitiativeOutputPath') {
            $arguments = @{ Path = (Join-Path $Project 'src'); OutputPath = (Join-Path $Project 'out'); InitiativeOutputPath = $file }
        }
        { Build-Bylaw @arguments } | Should -Throw "*BYL5041*$Name '$file' is a file*"
        Should -Invoke -ModuleName Bylaw Invoke-BylawFileInRunspace -Times 0 -Exactly
    }

    It 'writes to a relative -OutputPath under the current location, not the process''s folder' {
        $processFolder = [System.Environment]::CurrentDirectory
        Push-Location -LiteralPath $Project
        try {
            [System.Environment]::CurrentDirectory = [System.IO.Path]::GetTempPath()
            $null = Build-Bylaw -Path 'src' -OutputPath 'relative-out'
        }
        finally {
            Pop-Location
            [System.Environment]::CurrentDirectory = $processFolder
        }
        Test-Path -LiteralPath (Join-Path $Project 'relative-out/top-policy.json') | Should -BeTrue
    }

    It 'requires -OutputPath or -PassThru' {
        { Build-Bylaw -Path $Project } | Should -Throw '*Specify -OutputPath, or -PassThru*'
    }
}

Describe 'Build-Bylaw parallel compilation' {
    BeforeAll {
        # Later files finish first: the earlier a file sorts, the longer it sleeps.
        $files = @{}
        foreach ($index in 1..8) {
            $sleep = (9 - $index) * 40
            $files["p$index.bylaw.ps1"] = Get-TestPolicyText -Name "policy-$index" -Before "Start-Sleep -Milliseconds $sleep"
        }
        $files['p5.bylaw.ps1'] = Get-TestPolicyText -Name 'policy-5' -Body "Require 'r' { Field nope | Must -Be 'x' }"
        $script:ParallelProject = New-TestProject $files
        $files.Remove('p5.bylaw.ps1')
        $script:ParallelGood = New-TestProject $files
    }

    It 'produces the same results in the same order at any -ThrottleLimit' {
        $one = @(Build-Bylaw -Path $ParallelGood -PassThru -ThrottleLimit 1)
        $many = @(Build-Bylaw -Path $ParallelGood -PassThru -ThrottleLimit 8)
        $many.Name | Should -Be $one.Name
        $many.Json | Should -Be $one.Json
        $one.Name | Should -Be @(1, 2, 3, 4, 6, 7, 8 | ForEach-Object { "policy-$_" })
    }

    It 'reports errors in file order at any -ThrottleLimit' {
        $one = Get-BuildError { Build-Bylaw -Path $ParallelProject -PassThru -ThrottleLimit 1 }
        $many = Get-BuildError { Build-Bylaw -Path $ParallelProject -PassThru -ThrottleLimit 8 }
        $many.Exception.Message | Should -Be $one.Exception.Message
        $many.Exception.Message | Should -BeLike '*p5.bylaw.ps1*'
    }

    It 'compiles <Expected> file(s) at once by default on <Processors> processor(s)' -ForEach @(
        @{ Processors = 1; Expected = 1 }
        @{ Processors = 2; Expected = 1 }
        @{ Processors = 4; Expected = 2 }
        @{ Processors = 6; Expected = 3 }
        @{ Processors = 12; Expected = 4 }
        @{ Processors = 64; Expected = 4 }
    ) {
        # Half the processors, at most 4 (ADR-0065).
        InModuleScope Bylaw -Parameters @{ Processors = $Processors } {
            param($Processors)
            Get-BylawDefaultThrottleLimit -ProcessorCount $Processors
        } | Should -Be $Expected
    }

    It 'rejects a -ThrottleLimit of <Value>' -ForEach @(@{ Value = 0 }, @{ Value = 65 }) {
        { Build-Bylaw -Path $ParallelGood -PassThru -ThrottleLimit $Value } | Should -Throw
    }
}

Describe 'Build-Bylaw discovery' {
    It 'accepts files and folders, several of each, and pipeline input' {
        $project = New-TestProject @{
            'one/a.bylaw.ps1'  = Get-TestPolicyText -Name 'policy-a'
            'two/b.bylaw.ps1'  = Get-TestPolicyText -Name 'policy-b'
            'three.bylaw.ps1'  = Get-TestPolicyText -Name 'policy-c'
        }
        $names = (Build-Bylaw -Path (Join-Path $project 'three.bylaw.ps1'), (Join-Path $project 'two') -PassThru).Name
        $names | Should -Be @('policy-c', 'policy-b')
        (Get-ChildItem -LiteralPath (Join-Path $project 'one') -Filter '*.bylaw.ps1' | Build-Bylaw -PassThru).Name | Should -Be @('policy-a')
    }

    It 'compiles a file only once when paths overlap' {
        $project = New-TestProject @{ 'a.bylaw.ps1' = Get-TestPolicyText -Name 'policy-a' }
        @(Build-Bylaw -Path $project, (Join-Path $project 'a.bylaw.ps1') -PassThru).Count | Should -Be 1
    }

    It 'compiles several policies from one file' {
        $text = (Get-TestPolicyText -Name 'first-policy') + (Get-TestPolicyText -Name 'second-policy')
        $project = New-TestProject @{ 'two.bylaw.ps1' = $text }
        $results = @(Build-Bylaw -Path $project -OutputPath (Join-Path $project 'out') -PassThru)
        $results.Name | Should -Be @('first-policy', 'second-policy')
        $results[1].SourceLine | Should -BeGreaterThan $results[0].SourceLine
    }

    It 'warns about a file with no Policy blocks' {
        $project = New-TestProject @{ 'a.bylaw.ps1' = Get-TestPolicyText -Name 'policy-a'; 'empty.bylaw.ps1' = '$x = 1' }
        $null = Build-Bylaw -Path $project -PassThru -WarningVariable warnings -WarningAction SilentlyContinue
        ($warnings -join "`n") | Should -BeLike '*empty.bylaw.ps1 BYL5021*'
        $version = (Get-Module -Name Bylaw).Version
        ($warnings -join "`n") | Should -BeLike "*BYL5021`n  The file contains no Policy or Initiative blocks.`n  See https://bylaw.cloud/$($version.Major).$($version.Minor)/reference/Diagnostics-BYL5xxx/#byl5021*"
    }

    It 'warns when no files are found' {
        $project = New-TestProject @{ 'readme.md' = 'x' }
        $result = Build-Bylaw -Path $project -PassThru -WarningVariable warnings -WarningAction SilentlyContinue
        $result | Should -BeNullOrEmpty
        ($warnings -join "`n") | Should -BeLike '*No `*.bylaw.ps1 files found*'
    }

    It 'fails for a path that does not exist' {
        $record = Get-BuildError { Build-Bylaw -Path (Join-Path $TestDrive 'nowhere') -PassThru }
        $record.Exception.Diagnostics.Code | Should -Be @('BYL5040')
    }
}

Describe 'Build-Bylaw errors' {
    It 'reports errors from every file together and writes no output' {
        $project = New-TestProject @{
            'a-good.bylaw.ps1' = Get-TestPolicyText -Name 'good-policy'
            'b-bad.bylaw.ps1'  = Get-TestPolicyText -Name 'bad-policy' -Body "Require 'r' { Field publicNetworkAcess | Must -Be 'Disabled' }"
            'c-bad.bylaw.ps1'  = Get-TestPolicyText -Name 'Bad:Name'
        }
        $out = Join-Path $project 'out'
        # The host output too (6>&1), where each error is shown as a block.
        $shown = [System.Collections.Generic.List[string]]::new()
        $record = Get-BuildError { Build-Bylaw -Path $project -OutputPath $out -InformationAction Continue 6>&1 | ForEach-Object { $shown.Add("$($_.MessageData)") } }
        $record.FullyQualifiedErrorId | Should -BeLike 'BylawBuildFailed*'
        $record.Exception.Diagnostics.Code | Should -Be @('BYL2001', 'BYL3001')
        # The error says where to look in one line, as the error view joins the lines of an error from a script.
        $record.ErrorDetails.Message | Should -Be 'Build failed with 2 errors, shown above.'
        # The exception keeps one line per diagnostic, for logs and scripts.
        $record.Exception.Message | Should -BeLike "*b-bad.bylaw.ps1:5 ``[Field``] BYL2001: Field 'publicNetworkAcess'*"
        # A block per error: the header, then the message and its section on the documentation site
        # for this version, indented, and a blank line (ADR-0037, ADR-0048).
        $version = (Get-Module -Name Bylaw).Version
        $site = "https://bylaw.cloud/$($version.Major).$($version.Minor)/reference"
        $shown.Count | Should -Be 2
        $shown[0] | Should -BeLike "*b-bad.bylaw.ps1:5 ``[Field``] BYL2001`n  Field 'publicNetworkAcess'*`n  See $site/Diagnostics-BYL2xxx/#byl2001`n"
        $shown[1] | Should -BeLike "*BYL3001`n*`n  See $site/Diagnostics-BYL3xxx/#byl3001`n"
        $record.Exception.HelpLink | Should -Be "$site/Diagnostics-BYL2xxx/#byl2001"
        Test-Path -LiteralPath $out | Should -BeFalse
    }

    It 'reports duplicate names across files, ignoring case, with both locations' {
        $project = New-TestProject @{
            'a.bylaw.ps1' = Get-TestPolicyText -Name 'same-name'
            'b.bylaw.ps1' = Get-TestPolicyText -Name 'Same-Name'
        }
        $record = Get-BuildError { Build-Bylaw -Path $project -PassThru }
        $diagnostic = $record.Exception.Diagnostics | Where-Object Code -EQ 'BYL5020'
        $diagnostic.Location.File | Should -BeLike '*b.bylaw.ps1'
        $diagnostic.Message | Should -BeLike '*a.bylaw.ps1:2*'
    }

    It 'reports names that differ only in case within one file' {
        $project = New-TestProject @{
            'a.bylaw.ps1' = (Get-TestPolicyText -Name 'Deny-Storage-minTLS') + (Get-TestPolicyText -Name 'deny-storage-mintls')
        }
        $record = Get-BuildError { Build-Bylaw -Path $project -PassThru }
        @($record.Exception.Diagnostics.Code) | Should -Be @('BYL5020')
    }

    It 'reports an error thrown outside Policy with its line' {
        $project = New-TestProject @{ 'a.bylaw.ps1' = "`$x = 1`nthrow 'broken file'`n" }
        $record = Get-BuildError { Build-Bylaw -Path $project -PassThru }
        $diagnostic = $record.Exception.Diagnostics | Select-Object -First 1
        $diagnostic.Code | Should -Be 'BYL5010'
        $diagnostic.Location.Line | Should -Be 2
        $diagnostic.Message | Should -BeLike '*broken file*'
    }

    It 'explains <Written> at the start of a block before the parse errors' -ForEach @(
        @{ Written = 'Param(Enabled)' }
        @{ Written = "Param ('Enabled')" }
        @{ Written = 'Param ("Enabled")' }
    ) {
        $text = "Policy 'p' {`n    Resource * {`n        When {`n            $Written | Must -Be `$true`n        }`n    }`n    Effect Audit`n}`n"
        $project = New-TestProject @{ 'a.bylaw.ps1' = $text }
        $record = Get-BuildError { Build-Bylaw -Path $project -PassThru }
        $codes = @($record.Exception.Diagnostics | ForEach-Object Code)
        $codes | Should -Be @('BYL5013', 'BYL5010')
        $hint = $record.Exception.Diagnostics[0]
        $hint.Location.Line | Should -Be 4
        $hint.Message | Should -BeLike '*write Param Enabled without brackets, or (Param Enabled).'
    }

    It 'gives no Param hint for a parse error elsewhere, even with param blocks in helper functions' {
        $text = "function Get-Value { param([string] `$Name, `$Default) `$Default }`nfunction Get-Other {`n    param(`$x)`n    `$x`n}`n`$broken = (1 +`n"
        $project = New-TestProject @{ 'a.bylaw.ps1' = $text }
        $record = Get-BuildError { Build-Bylaw -Path $project -PassThru }
        @($record.Exception.Diagnostics | ForEach-Object Code) | Should -Be @('BYL5010')
    }

    It 'reports an error written outside Policy' {
        $project = New-TestProject @{ 'a.bylaw.ps1' = (Get-TestPolicyText -Name 'policy-a' -Before "Write-Error 'something is wrong'") }
        $record = Get-BuildError { Build-Bylaw -Path $project -PassThru }
        $record.Exception.Diagnostics.Code | Should -Be @('BYL5011')
        $record.Exception.Diagnostics[0].Message | Should -BeLike '*something is wrong*'
    }

    It 'reports a DSL error with the line in the source file' {
        $project = New-TestProject @{ 'a.bylaw.ps1' = Get-TestPolicyText -Name 'policy-a' -Body "Require 'r' {`n            Field publicNetworkAccess | Must -BeWrong 'x'`n        }" }
        $record = Get-BuildError { Build-Bylaw -Path $project -PassThru }
        $location = $record.Exception.Diagnostics[0].Location
        $location.File | Should -Be ([System.IO.Path]::GetFullPath((Join-Path $project 'a.bylaw.ps1')))
        $location.Line | Should -Be 6
    }
}

Describe 'Build-Bylaw isolation' {
    It 'runs each file in its own runspace, in its own folder' {
        $leaky = Get-TestPolicyText -Name 'policy-a' -Before "`$global:BylawLeak = 'a'; function global:Get-BylawLeak { }; `$shared = 'a'"
        $check = Get-TestPolicyText -Name 'policy-b' -Before @'
if ($global:BylawLeak -or $shared -or (Get-Command Get-BylawLeak -ErrorAction SilentlyContinue)) { throw 'state leaked from another file' }
if ((Get-Location).ProviderPath -ne $PSScriptRoot) { throw "working folder is $((Get-Location).ProviderPath)" }
'@
        $project = New-TestProject @{ 'a.bylaw.ps1' = $leaky; 'sub/b.bylaw.ps1' = $check }
        # One at a time, so file a has run before file b checks for its state.
        (Build-Bylaw -Path $project -PassThru -ThrottleLimit 1).Name | Should -Be @('policy-a', 'policy-b')
    }

    It 'runs each file in its own runspace when compiling several at once' {
        $files = @{}
        foreach ($index in 1..6) {
            $before = "if (`$global:BylawParallelLeak) { throw 'state leaked' }; `$global:BylawParallelLeak = $index; Start-Sleep -Milliseconds 50"
            $files["f$index.bylaw.ps1"] = Get-TestPolicyText -Name "policy-$index" -Before $before
        }
        $project = New-TestProject $files
        (Build-Bylaw -Path $project -PassThru -ThrottleLimit 3).Name | Should -Be @(1..6 | ForEach-Object { "policy-$_" })
    }

    It 'keeps working after PowerShell flushes its script cache' {
        # PowerShell clears its process-wide script cache when it grows past about 1000 entries,
        # so the next import parses Bylaw's classes again (see tests/Meta/Repository.Tests.ps1).
        $project = New-TestProject @{ 'a.bylaw.ps1' = Get-TestPolicyText -Name 'policy-a' }
        $null = Build-Bylaw -Path $project -PassThru
        foreach ($index in 1..1500) {
            $null = [scriptblock]::Create("'flush $index'")
        }
        (Build-Bylaw -Path $project -PassThru).Name | Should -Be 'policy-a'
        (Build-Bylaw -Path $project -PassThru).Name | Should -Be 'policy-a'
    }

    It 'with -ReuseRunspace, for files Bylaw wrote, compiles several files in one runspace, resetting the front end between them' {
        # ConvertTo-Bylaw's proof (ADR-0014). File 2 sees file 1's global, so the runspace was
        # reused; each result has only its own file's policy and diagnostics.
        $files = [ordered]@{
            'f1.bylaw.ps1' = Get-TestPolicyText -Name 'policy-1' -Before "`$global:BylawReuseMarker = 'f1'"
            'f2.bylaw.ps1' = Get-TestPolicyText -Name 'policy-2' -Body "Require 'r' { Field nope | Must -Be 'x' }" -Before "if (`$global:BylawReuseMarker -ne 'f1') { throw 'not reused' }"
            'f3.bylaw.ps1' = Get-TestPolicyText -Name 'policy-3'
        }
        $project = New-TestProject $files
        $paths = @($files.Keys | ForEach-Object { Join-Path $project $_ })
        $results = InModuleScope Bylaw -Parameters @{ Paths = $paths } {
            param($Paths)
            $snapshot = Read-BylawAliasSnapshotData -Path (Get-BylawBundledAliasSnapshotPath)
            $roles = Read-BylawRoleMapData -Path (Get-BylawBundledRoleMapPath)
            Invoke-BylawFileInRunspace -File $Paths -SnapshotData $snapshot -RoleData $roles -Format PlainJson -ThrottleLimit 1 -ReuseRunspace
        }
        $results.Count | Should -Be 3
        $results.ForEach({ @($_.Policies).Count }) | Should -Be @(1, 1, 1)
        $results.ForEach({ $_.Policies[0].Name }) | Should -Be @('policy-1', 'policy-2', 'policy-3')
        @($results[1].Policies[0].Diagnostics | Where-Object Code -Like 'BYL2*').Count | Should -BeGreaterThan 0
        @($results[1].Diagnostics | Where-Object Code -EQ 'BYL5010') | Should -BeNullOrEmpty
        @($results[2].Diagnostics) + @($results[2].Policies[0].Diagnostics) | Where-Object { $_.Severity -eq 'Error' } | Should -BeNullOrEmpty
        Get-Variable -Name BylawReuseMarker -Scope Global -ErrorAction SilentlyContinue | Should -BeNullOrEmpty
    }

    It 'leaves the caller session untouched' {
        $project = New-TestProject @{ 'a.bylaw.ps1' = Get-TestPolicyText -Name 'policy-a' -Before "`$global:BylawCallerLeak = 'a'" }
        $before = (Get-Location).ProviderPath
        $null = Build-Bylaw -Path $project -PassThru
        Get-Variable -Name BylawCallerLeak -Scope Global -ErrorAction SilentlyContinue | Should -BeNullOrEmpty
        (Get-Location).ProviderPath | Should -Be $before
        Get-Item -LiteralPath 'function:Require' -ErrorAction SilentlyContinue | Should -BeNullOrEmpty
    }
}

Describe 'Build-Bylaw settings and aliases' {
    It 'fails on invalid settings before compiling' {
        $project = New-TestProject @{ 'bylaw.json' = '{ "languageVersion": "9.9" }'; 'a.bylaw.ps1' = Get-TestPolicyText }
        $record = Get-BuildError { Build-Bylaw -Path $project -PassThru }
        $record.Exception.Diagnostics.Code | Should -Be @('BYL5004')
    }

    It 'uses -SettingsPath over a discovered bylaw.json, and -Settings as its alias' {
        $project = New-TestProject @{ 'bylaw.json' = '{ "bad": 1 }'; 'good.json' = '{ "languageVersion": "1.0" }'; 'a.bylaw.ps1' = Get-TestPolicyText }
        (Build-Bylaw -Path $project -SettingsPath (Join-Path $project 'good.json') -PassThru).Name | Should -Be 'test-policy'
        (Build-Bylaw -Path $project -Settings (Join-Path $project 'good.json') -PassThru).Name | Should -Be 'test-policy'
    }

    It 'builds <Expected> with <Case> (ADR-0011)' -ForEach @(
        @{ Case = 'no format given'; Settings = $null; Format = $null; Expected = 'PlainJson' }
        @{ Case = 'format in bylaw.json'; Settings = '{ "format": "Epac" }'; Format = $null; Expected = 'Epac' }
        @{ Case = '-Format over format in bylaw.json'; Settings = '{ "format": "Epac" }'; Format = 'PlainJson'; Expected = 'PlainJson' }
        @{ Case = '-Format and no bylaw.json'; Settings = $null; Format = 'Epac'; Expected = 'Epac' }
    ) {
        $files = @{ 'a.bylaw.ps1' = Get-TestPolicyText }
        if ($Settings) {
            $files['bylaw.json'] = $Settings
        }
        $project = New-TestProject $files
        $arguments = @{ Path = $project; PassThru = $true }
        if ($Format) {
            $arguments.Format = $Format
        }
        $json = (Build-Bylaw @arguments).Json
        # EPAC files name their schema; plain JSON files don't.
        $json.Contains('"$schema"') | Should -Be ($Expected -eq 'Epac')
    }

    It 'fails before compiling on an unknown format in bylaw.json (BYL5007)' {
        Mock -ModuleName Bylaw Invoke-BylawFileInRunspace { }
        $project = New-TestProject @{ 'bylaw.json' = '{ "format": "Terraform" }'; 'a.bylaw.ps1' = Get-TestPolicyText }
        { Build-Bylaw -Path $project -PassThru } | Should -Throw '*BYL5007*'
        Should -Invoke -ModuleName Bylaw Invoke-BylawFileInRunspace -Times 0 -Exactly
    }

    It 'doesn''t report bylaw.json as stale output when the build writes into its folder' {
        $project = New-TestProject @{ 'bylaw.json' = '{ "languageVersion": "1.0" }'; 'a.bylaw.ps1' = Get-TestPolicyText }
        $warnings = $null
        $null = Build-Bylaw -Path $project -OutputPath $project -WarningVariable warnings -WarningAction SilentlyContinue
        @($warnings | Where-Object { "$_" -like '*BYL5030*' }) | Should -BeNullOrEmpty
    }

    It 'uses the aliasCache from bylaw.json' {
        $snapshot = '{ "schemaVersion": 1, "generatedAt": "2026-01-01T00:00:00Z", "types": { "Microsoft.Storage/storageAccounts": { "aliases": { "Microsoft.Storage/storageAccounts/allowSharedKeyAccess": {} } } } }'
        $project = New-TestProject @{ 'bylaw.json' = '{ "aliasCache": "aliases.json" }'; 'aliases.json' = $snapshot; 'a.bylaw.ps1' = Get-TestPolicyText }
        # publicNetworkAccess is in the bundled snapshot but not in this one.
        $record = Get-BuildError { Build-Bylaw -Path $project -PassThru }
        $record.Exception.Diagnostics.Code | Should -Be @('BYL2001')
    }

    It 'fails when -AliasCachePath does not exist' {
        $project = New-TestProject @{ 'a.bylaw.ps1' = Get-TestPolicyText }
        { Build-Bylaw -Path $project -PassThru -AliasCachePath (Join-Path $project 'missing.json') } | Should -Throw '*BYL2010*'
    }

    It 'reads the role map from <Source>' -ForEach @(
        @{ Source = '-RoleCachePath'; UseSettings = $false }
        @{ Source = 'bylaw.json roleCache'; UseSettings = $true }
    ) {
        $files = @{ 'a.bylaw.ps1' = Get-TestPolicyText; 'roles.json' = '{ "schemaVersion": 1, "roles": { "Reader": "acdd72a7-3385-48ef-bd42-f606fba81ae7" } }' }
        if ($UseSettings) {
            $files['bylaw.json'] = '{ "roleCache": "roles.json" }'
        }
        $project = New-TestProject $files
        $buildArguments = @{ Path = $project; PassThru = $true; Verbose = $true }
        if (-not $UseSettings) {
            $buildArguments['RoleCachePath'] = Join-Path $project 'roles.json'
        }
        $verbose = Build-Bylaw @buildArguments 4>&1 | Where-Object { $_ -is [System.Management.Automation.VerboseRecord] }
        $verbose.Message | Should -Contain "Role map: $([System.IO.Path]::GetFullPath((Join-Path $project 'roles.json')))"
    }

    It 'fails before compiling when the role map from <Source> is missing or invalid' -ForEach @(
        @{ Source = '-RoleCachePath'; Files = @{}; PathArguments = @{ RoleCachePath = 'missing.json' }; Message = '*BYL2020*-RoleCachePath*' }
        @{ Source = 'bylaw.json'; Files = @{ 'bylaw.json' = '{ "roleCache": "missing.json" }' }; PathArguments = @{}; Message = "*BYL2020*bylaw.json 'roleCache'*" }
        @{ Source = 'an invalid file'; Files = @{ 'roles.json' = '{ "schemaVersion": 1 }' }; PathArguments = @{ RoleCachePath = 'roles.json' }; Message = '*BYL2020*not a Bylaw role map*' }
    ) {
        $project = New-TestProject (@{ 'a.bylaw.ps1' = Get-TestPolicyText } + $Files)
        $buildArguments = @{ Path = $project; PassThru = $true }
        foreach ($key in $PathArguments.Keys) {
            $buildArguments[$key] = Join-Path $project $PathArguments[$key]
        }
        { Build-Bylaw @buildArguments } | Should -Throw $Message
    }

    It 'turns unknown aliases into warnings with -AllowUnknownAlias' {
        $project = New-TestProject @{ 'a.bylaw.ps1' = Get-TestPolicyText -Body "Require 'r' { Field notAnAlias | Must -Be 'x' }" }
        $result = Build-Bylaw -Path $project -PassThru -AllowUnknownAlias -WarningAction SilentlyContinue
        $result.Json | Should -Not -BeNullOrEmpty
        ($result.Warnings -join "`n") | Should -BeLike '*BYL2006*'
    }
}

Describe 'Build-Bylaw initiatives (ADR-0035)' {
    BeforeAll {
        $script:InitiativeText = @'
Initiative 'storage-baseline' {
    Properties @{ DisplayName = 'Storage baseline'; Category = 'Storage'; Version = '1.0.0' }
    PolicyDefinition 'test-policy'
}
'@
        $script:Scope = '/providers/Microsoft.Management/managementGroups/contoso'
        # These are about EPAC's layout, where members from the build are named, not given a full ID.
        # A test that passes -Format PlainJson still gets plain JSON.
        $PSDefaultParameterValues['Build-Bylaw:Format'] = 'Epac'
    }

    AfterAll {
        $PSDefaultParameterValues.Remove('Build-Bylaw:Format')
    }

    It 'writes initiatives beside policies by default, mirroring the source folders' {
        $project = New-TestProject @{ 'src/storage/a.bylaw.ps1' = (Get-TestPolicyText) + "`n" + $InitiativeText }
        $out = Join-Path $project 'out'
        $results = @(Build-Bylaw -Path (Join-Path $project 'src') -OutputPath $out -PassThru)
        $results.Kind | Should -Be @('Policy', 'Initiative')
        $results.Name | Should -Be @('test-policy', 'storage-baseline')
        Test-Path -LiteralPath (Join-Path $out 'storage/storage-baseline.json') | Should -BeTrue
        $results[1].OutputFile | Should -Be ([System.IO.Path]::GetFullPath((Join-Path $out 'storage/storage-baseline.json')))
        $results[1].Json | Should -BeLike '*"policyDefinitionName": "test-policy"*'
    }

    It 'writes initiatives to <Source>' -ForEach @(
        @{ Source = '-InitiativeOutputPath' }
        @{ Source = 'initiativeOutputPath in bylaw.json' }
    ) {
        $files = @{ 'a.bylaw.ps1' = (Get-TestPolicyText) + "`n" + $InitiativeText }
        if ($Source -like '*bylaw.json') {
            $files['bylaw.json'] = '{ "initiativeOutputPath": "Definitions/policySetDefinitions" }'
        }
        $project = New-TestProject $files
        $arguments = @{ Path = $project; OutputPath = (Join-Path $project 'Definitions/policyDefinitions') }
        if ($Source -eq '-InitiativeOutputPath') {
            $arguments.InitiativeOutputPath = Join-Path $project 'Definitions/policySetDefinitions'
        }
        $null = Build-Bylaw @arguments
        Test-Path -LiteralPath (Join-Path $project 'Definitions/policyDefinitions/test-policy.json') | Should -BeTrue
        Test-Path -LiteralPath (Join-Path $project 'Definitions/policySetDefinitions/storage-baseline.json') | Should -BeTrue
        Test-Path -LiteralPath (Join-Path $project 'Definitions/policyDefinitions/storage-baseline.json') | Should -BeFalse
    }

    It 'warns about stale files in both output folders' {
        $project = New-TestProject @{
            'a.bylaw.ps1'                          = (Get-TestPolicyText) + "`n" + $InitiativeText
            'policies/old-policy.json'             = '{}'
            'initiatives/nested/old-initiative.json' = '{}'
        }
        $null = Build-Bylaw -Path $project -OutputPath (Join-Path $project 'policies') -InitiativeOutputPath (Join-Path $project 'initiatives') -WarningVariable warnings -WarningAction SilentlyContinue
        $text = $warnings -join "`n"
        $text | Should -BeLike '*old-policy.json BYL5030*'
        $text | Should -BeLike '*old-initiative.json BYL5030*'
        @($warnings | Where-Object { "$_" -like '*storage-baseline.json*' }).Count | Should -Be 0
    }

    It 'reports a policy and an initiative with the same name, ignoring case (BYL5020)' {
        $project = New-TestProject @{
            'a.bylaw.ps1' = Get-TestPolicyText -Name 'storage-baseline'
            'b.bylaw.ps1' = $InitiativeText.Replace("PolicyDefinition 'test-policy'", "PolicyDefinition 'storage-baseline'").Replace("'storage-baseline' {", "'Storage-Baseline' {")
        }
        $record = Get-BuildError { Build-Bylaw -Path $project -PassThru }
        $diagnostic = $record.Exception.Diagnostics | Where-Object Code -EQ 'BYL5020'
        $diagnostic.Message | Should -BeLike "Initiative name 'Storage-Baseline' is already used by the policy at *a.bylaw.ps1:2*"
    }

    It 'gives plain JSON members from the build an ID at <Source>' -ForEach @(
        @{ Source = '-DefinitionScope' }
        @{ Source = 'definitionScope in bylaw.json' }
    ) {
        $files = @{ 'a.bylaw.ps1' = (Get-TestPolicyText) + "`n" + $InitiativeText }
        $arguments = @{ PassThru = $true; Format = 'PlainJson' }
        if ($Source -eq '-DefinitionScope') {
            $arguments.DefinitionScope = $Scope
        }
        else {
            $files['bylaw.json'] = "{ ""definitionScope"": ""$Scope"" }"
        }
        $project = New-TestProject $files
        $result = Build-Bylaw -Path $project @arguments | Where-Object Kind -EQ 'Initiative'
        $result.Json | Should -BeLike "*""policyDefinitionId"": ""$Scope/providers/Microsoft.Authorization/policyDefinitions/test-policy""*"
    }

    It 'keeps a definition scope that is a token in the member IDs, for the deployment to replace, from <Source>' -ForEach @(
        # AzPolicyFactory's initiatives name their members this way.
        @{ Source = '-DefinitionScope' }
        @{ Source = 'definitionScope in bylaw.json' }
    ) {
        $files = @{ 'a.bylaw.ps1' = (Get-TestPolicyText) + "`n" + $InitiativeText }
        $arguments = @{ PassThru = $true; Format = 'PlainJson' }
        if ($Source -eq '-DefinitionScope') {
            $arguments.DefinitionScope = '{policyLocationResourceId}'
        }
        else {
            $files['bylaw.json'] = '{ "definitionScope": "{policyLocationResourceId}" }'
        }
        $project = New-TestProject $files
        $result = Build-Bylaw -Path $project @arguments | Where-Object Kind -EQ 'Initiative'
        $result.Json | Should -BeLike '*"policyDefinitionId": "{policyLocationResourceId}/providers/Microsoft.Authorization/policyDefinitions/test-policy"*'
    }

    It 'rejects a -DefinitionScope token in another form, <Scope> (BYL5006)' -ForEach @(
        @{ Scope = '#{policyLocationResourceId}#' }
        @{ Scope = '{policy-location}' }
        @{ Scope = '{policyLocationResourceId}/providers/Microsoft.Management/managementGroups/x' }
    ) {
        $project = New-TestProject @{ 'a.bylaw.ps1' = Get-TestPolicyText }
        { Build-Bylaw -Path $project -PassThru -DefinitionScope $Scope } | Should -Throw '*BYL5006*'
    }

    It 'fails plain JSON with a member from the build and no definition scope (BYL4012)' {
        $project = New-TestProject @{ 'a.bylaw.ps1' = (Get-TestPolicyText) + "`n" + $InitiativeText }
        $record = Get-BuildError { Build-Bylaw -Path $project -PassThru -Format PlainJson }
        @($record.Exception.Diagnostics.Code) | Should -Be @('BYL4012')
    }

    It 'rejects a -DefinitionScope that is not a management group or subscription (BYL5006)' {
        $project = New-TestProject @{ 'a.bylaw.ps1' = Get-TestPolicyText }
        { Build-Bylaw -Path $project -PassThru -DefinitionScope '/subscriptions/x/resourceGroups/rg' } | Should -Throw '*BYL5006*'
    }

    It 'reports an initiative''s errors with its file and line, and writes nothing' {
        $project = New-TestProject @{ 'a.bylaw.ps1' = (Get-TestPolicyText) + "`n" + $InitiativeText.Replace("PolicyDefinition 'test-policy'", "PolicyDefinition 'test-policy' -Group Missing") }
        $out = Join-Path $project 'out'
        $record = Get-BuildError { Build-Bylaw -Path $project -OutputPath $out }
        @($record.Exception.Diagnostics.Code) | Should -Be @('BYL3113')
        $record.Exception.Message | Should -BeLike '*a.bylaw.ps1:11 `[PolicyDefinition`] BYL3113*'
        Test-Path -LiteralPath $out | Should -BeFalse
    }

    It 'does not warn about a file with only initiatives' {
        $project = New-TestProject @{ 'a.bylaw.ps1' = Get-TestPolicyText; 'b.bylaw.ps1' = $InitiativeText }
        $null = Build-Bylaw -Path $project -PassThru -WarningVariable warnings -WarningAction SilentlyContinue
        ($warnings -join "`n") | Should -Not -BeLike '*BYL5021*'
    }
}

Describe 'Build-Bylaw Information diagnostics (ADR-0053)' {
    BeforeAll {
        # BYL3150, Information: a description that repeats the display name.
        $script:InfoPolicy = @'
Policy 'repeats-name' {
    Properties @{ DisplayName = 'Storage needs TLS 1.2'; Description = 'storage needs TLS 1.2 '; Category = 'Storage'; Version = '1.0.0' }
    Resource 'Microsoft.Storage/storageAccounts' {
        Require 'r' { Field minimumTlsVersion | Must -Be 'TLS1_2' }
    }
    Effect Deny
}
'@
    }

    It 'hides Information by default, and says how to show it in the summary' {
        $project = New-TestProject @{ 'info.bylaw.ps1' = $InfoPolicy }
        $output = @(Build-Bylaw -Path $project -OutputPath (Join-Path $project 'out') -InformationAction SilentlyContinue -WarningVariable warnings -WarningAction SilentlyContinue 6>&1)
        # Redirection captures it either way. What hides it is that it's an information record, not
        # Write-Host's, which PowerShell tags PSHOST and always shows.
        $record = @($output | Where-Object { "$($_.MessageData)" -match 'BYL3150' })
        $record.Count | Should -Be 1
        $record[0].Tags | Should -Not -Contain 'PSHOST' -Because 'only Write-Host output is shown by default'
        @($output | Where-Object { $_.Tags -contains 'PSHOST' -and "$($_.MessageData)" -match 'BYL3150' }) | Should -BeNullOrEmpty
        @($warnings) | Should -BeNullOrEmpty -Because 'Information is not a warning'
        "$(@($output)[-1].MessageData)" | Should -BeLike '*, with 1 information message (-InformationAction Continue shows them), in *s.'
    }

    It 'shows Information with -InformationAction Continue, and leaves the hint out of the summary' {
        $project = New-TestProject @{ 'info.bylaw.ps1' = $InfoPolicy }
        $output = @(Build-Bylaw -Path $project -OutputPath (Join-Path $project 'out') -InformationAction Continue 6>&1)
        $block = @($output | Where-Object { "$($_.MessageData)" -match 'BYL3150' })
        $block.Count | Should -Be 1
        $block[0].Tags | Should -Contain 'Information'
        "$($block[0].MessageData)" | Should -BeLike '*BYL3150*Description repeats DisplayName*'
        "$(@($output)[-1].MessageData)" | Should -BeLike '*, with 1 information message, in *s.'
    }

    It 'returns Information with -PassThru, apart from warnings, and builds the policy' {
        $project = New-TestProject @{ 'info.bylaw.ps1' = $InfoPolicy }
        $result = @(Build-Bylaw -Path $project -OutputPath (Join-Path $project 'out') -PassThru)
        $result.Count | Should -Be 1
        $result[0].Json | Should -Not -BeNullOrEmpty
        @($result[0].Information).Count | Should -Be 1
        $result[0].Information[0] | Should -BeLike '*BYL3150*'
        @($result[0].Warnings) | Should -BeNullOrEmpty
    }
}

Describe 'Build-Bylaw suppressions (ADR-0054)' {
    BeforeAll {
        # BYL3041 (no Require) at the Resource line, and BYL3029 (an unused parameter) at each Parameter.
        $script:Accepted = @'
Policy 'accepted' {
    Properties @{ DisplayName = 'Accepted'; Category = 'Network'; Version = '1.0.0' }
    Parameter Spare -Default 'x' # bylaw-suppress BYL3029: kept for assignments that set it
    Parameter Other -Default 'y'
    # bylaw-suppress BYL3041: denies every public IP address, by design
    Resource 'Microsoft.Network/publicIPAddresses'
    Effect Deny
}
'@
        function script:Invoke-SuppressionBuild {
            param([hashtable] $Files, [hashtable] $Build = @{})
            $project = New-TestProject $Files
            $warnings = $null
            $results = @(Build-Bylaw -Path $project -OutputPath (Join-Path $project 'out') -PassThru -WarningVariable warnings -WarningAction SilentlyContinue @Build)
            [pscustomobject]@{ Results = $results; Warnings = @($warnings | ForEach-Object { "$_" }); Project = $project }
        }
    }

    It 'suppresses a warning at the line a comment is on, or the line below it, and keeps the others' {
        $build = Invoke-SuppressionBuild @{ 'accepted.bylaw.ps1' = $Accepted }
        @($build.Warnings | Where-Object { $_ -match 'BYL3041' }) | Should -BeNullOrEmpty
        @($build.Warnings | Where-Object { $_ -match 'BYL3029' }).Count | Should -Be 1 -Because 'Other is still unused'
        $build.Warnings -join "`n" | Should -BeLike "*Parameter 'Other'*"
        $suppressed = @($build.Results[0].Suppressed)
        $suppressed.Count | Should -Be 2
        $suppressed -join "`n" | Should -BeLike '*BYL3041*(suppressed: denies every public IP address, by design)*'
        $suppressed -join "`n" | Should -BeLike "*BYL3029: Parameter 'Spare'*(suppressed: kept for assignments that set it)*"
        # Objects a script can filter, as well as text.
        ($suppressed | Where-Object Code -EQ 'BYL3029').Reason | Should -Be 'kept for assignments that set it'
        @($build.Results[0].Warnings).Count | Should -Be 1
    }

    It 'says how many were suppressed in the summary' {
        $project = New-TestProject @{ 'accepted.bylaw.ps1' = $Accepted }
        $output = @(Build-Bylaw -Path $project -OutputPath (Join-Path $project 'out') -InformationAction Continue -WarningAction SilentlyContinue 6>&1)
        "$(@($output)[-1].MessageData)" | Should -BeLike '*, with 1 warning, 2 suppressed, in *s.'
    }

    It 'takes several codes in one comment' {
        $policy = $Accepted.Replace('# bylaw-suppress BYL3041: denies', '# bylaw-suppress BYL3040, BYL3041: denies')
        $build = Invoke-SuppressionBuild @{ 'accepted.bylaw.ps1' = $policy }
        @($build.Warnings | Where-Object { $_ -match 'BYL3041' }) | Should -BeNullOrEmpty
    }

    It 'suppresses a diagnostic checked across the build, with a comment above Policy' {
        $nsg = @'
# bylaw-suppress BYL3145: rules are only ever created in the group, by our pipeline
Policy 'nsg' {
    Properties @{ DisplayName = 'NSG'; Mode = 'All' }
    Resource 'Microsoft.Network/networkSecurityGroups' {
        Require 'r' { Each 'securityRules[*]' { Field sourceAddressPrefix | Must -Not -Be 'Internet' } }
    }
    Effect Deny
}
'@
        $build = Invoke-SuppressionBuild @{ 'nsg.bylaw.ps1' = $nsg }
        @($build.Warnings | Where-Object { $_ -match 'BYL3145' }) | Should -BeNullOrEmpty
        @($build.Results[0].Suppressed) -join "`n" | Should -BeLike '*BYL3145*(suppressed: rules are only ever created in the group, by our pipeline)*'
    }

    It 'warns (BYL5050) about a comment with <Case>' -ForEach @(
        @{ Case = 'no reason'; Comment = '# bylaw-suppress BYL3041'; Message = '*needs the codes, a colon, then the reason*' }
        @{ Case = 'a code that isn''t a Bylaw code'; Comment = '# bylaw-suppress PSAvoidUsingWriteHost: not ours'; Message = "*names 'PSAVOIDUSINGWRITEHOST', which isn't a Bylaw diagnostic code*" }
    ) {
        $policy = $Accepted.Replace('# bylaw-suppress BYL3041: denies every public IP address, by design', $Comment)
        $build = Invoke-SuppressionBuild @{ 'accepted.bylaw.ps1' = $policy }
        @($build.Warnings | Where-Object { $_ -match 'BYL5050' }).Count | Should -Be 1
        @($build.Warnings | Where-Object { $_ -match 'BYL5050' })[0] | Should -BeLike $Message
        # BYL5050's own example names BYL3041, so its line isn't counted.
        @($build.Warnings | Where-Object { $_ -match 'BYL3041' -and $_ -notmatch 'BYL5050' }).Count | Should -Be 1 -Because 'the comment suppresses nothing'
    }

    It 'reports a comment that suppressed nothing as Information (BYL5051)' {
        $project = New-TestProject @{ 'stale.bylaw.ps1' = (Get-TestPolicyText -Name 'stale' -Before '# bylaw-suppress BYL3029: nothing to suppress') }
        $output = @(Build-Bylaw -Path $project -OutputPath (Join-Path $project 'out') -InformationAction Continue -WarningAction SilentlyContinue 6>&1)
        $stale = @($output | Where-Object { "$($_.MessageData)" -match 'BYL5051' })
        $stale.Count | Should -Be 1
        "$($stale[0].MessageData)" | Should -BeLike '*for BYL3029 suppressed nothing at line*'
        $stale[0].Tags | Should -Contain 'Information'
    }

    It 'says a comment naming a retired code suppresses nothing because the code is retired' {
        $project = New-TestProject @{ 'retired.bylaw.ps1' = (Get-TestPolicyText -Name 'retired' -Before '# bylaw-suppress BYL3161: several types, by design') }
        $output = @(Build-Bylaw -Path $project -OutputPath (Join-Path $project 'out') -InformationAction Continue -WarningAction SilentlyContinue 6>&1)
        $stale = @($output | Where-Object { "$($_.MessageData)" -match 'BYL5051' })
        "$($stale[0].MessageData)" | Should -BeLike '*BYL3161 was retired on 2026-12-03, when any policy could name several resource types (ADR-0055), so it is never reported*'
    }

    It 'reports a retired code in bylaw.json''s suppress as Information (BYL5053), and builds' {
        $project = New-TestProject @{ 'a.bylaw.ps1' = Get-TestPolicyText; 'bylaw.json' = '{ "suppress": { "BYL3077": "AuditAction is intended" } }' }
        $output = @(Build-Bylaw -Path $project -OutputPath (Join-Path $project 'out') -InformationAction Continue -WarningAction SilentlyContinue -WarningsAsErrors 6>&1)
        $retired = @($output | Where-Object { "$($_.MessageData)" -match 'BYL5053' })
        $retired.Count | Should -Be 1
        "$($retired[0].MessageData)" | Should -BeLike '*names BYL3077, which was retired on 2026-12-02*Remove it from suppress.*'
        $retired[0].Tags | Should -Contain 'Information'
        Test-Path -LiteralPath (Join-Path $project 'out/test-policy.json') | Should -BeTrue
    }

    It 'never suppresses an error, and warns (BYL5052) that it can''t' {
        $policy = @'
Policy 'broken' {
    Properties @{ DisplayName = 'Broken' }
    Resource 'Microsoft.Storage/storageAccounts' {
        # bylaw-suppress BYL2001: hoping it goes away
        Require 'r' { Field notAnAlias | Must -Be 'x' }
    }
    Effect Deny
}
'@
        $project = New-TestProject @{ 'broken.bylaw.ps1' = $policy }
        # The warnings are read here, not in Get-BuildError's block, where -WarningVariable would set them.
        $warnings = $null
        $failure = $null
        try {
            Build-Bylaw -Path $project -OutputPath (Join-Path $project 'out') -WarningVariable warnings -WarningAction SilentlyContinue
        }
        catch {
            $failure = $_
        }
        "$failure" | Should -BeLike 'Build failed with *error*'
        $cant = @($warnings | Where-Object { "$_" -match 'BYL5052' })
        $cant.Count | Should -Be 1
        "$($cant[0])" | Should -BeLike "*BYL2001 is an error, which can't be suppressed*"
    }

    It 'suppresses a code for the whole project from bylaw.json, with its reason' {
        $build = Invoke-SuppressionBuild @{
            'accepted.bylaw.ps1' = $Accepted
            'bylaw.json'         = '{ "suppress": { "BYL3029": "Parameters are kept for assignments that set them." } }'
        }
        @($build.Warnings | Where-Object { $_ -match 'BYL3029' }) | Should -BeNullOrEmpty
        @($build.Results[0].Suppressed) -join "`n" | Should -BeLike "*Parameter 'Other'*(suppressed: Parameters are kept for assignments that set them. (bylaw.json))*"
    }

    Context '-WarningsAsErrors' {
        It 'fails the build when a warning remains, and writes nothing' {
            $project = New-TestProject @{ 'accepted.bylaw.ps1' = $Accepted }
            $out = Join-Path $project 'out'
            $failure = Get-BuildError { Build-Bylaw -Path $project -OutputPath $out -WarningsAsErrors -WarningAction SilentlyContinue }
            "$failure" | Should -BeLike 'Build failed with 1 error*'
            Test-Path (Join-Path $out 'accepted.json') | Should -BeFalse
        }

        It 'builds when every warning is suppressed, and Information doesn''t count' {
            $policy = ($Accepted -split "`r?`n" | Where-Object { $_ -notmatch 'Parameter Other' }) -join "`n"
            $policy = $policy.Replace("DisplayName = 'Accepted';", "DisplayName = 'Accepted'; Description = 'accepted';")
            $build = Invoke-SuppressionBuild @{ 'accepted.bylaw.ps1' = $policy } -Build @{ WarningsAsErrors = $true }
            $build.Results.Count | Should -Be 1
            $build.Results[0].Json | Should -Not -BeNullOrEmpty
            @($build.Results[0].Information) -join "`n" | Should -BeLike '*BYL3150*'
        }

        It 'is set for every build by warningsAsErrors in bylaw.json' {
            $project = New-TestProject @{ 'accepted.bylaw.ps1' = $Accepted; 'bylaw.json' = '{ "warningsAsErrors": true }' }
            $failure = Get-BuildError { Build-Bylaw -Path $project -OutputPath (Join-Path $project 'out') -WarningAction SilentlyContinue }
            "$failure" | Should -BeLike 'Build failed with 1 error*'
        }
    }
}

Describe 'Build-Bylaw with "fileSuffix": true' {
    BeforeAll {
        $script:SuffixInitiative = @"
Initiative 'storage-baseline' {
    Properties @{ DisplayName = 'Storage baseline'; Category = 'Storage'; Version = '1.0.0' }
    PolicyDefinition 'test-policy'
}
"@
        $script:SuffixSource = (Get-TestPolicyText) + "`n" + $SuffixInitiative
    }

    It 'names policies .policy.json and initiatives .initiative.json, in <Format>' -ForEach @(
        @{ Format = 'PlainJson'; Settings = '{ "fileSuffix": true, "definitionScope": "/providers/Microsoft.Management/managementGroups/contoso" }' }
        @{ Format = 'Epac'; Settings = '{ "fileSuffix": true }' }
    ) {
        $project = New-TestProject @{ 'src/storage/a.bylaw.ps1' = $SuffixSource; 'bylaw.json' = $Settings }
        $out = Join-Path $project 'out'
        $results = @(Build-Bylaw -Path (Join-Path $project 'src') -OutputPath $out -Format $Format -PassThru)
        ($results | Where-Object Kind -EQ 'Policy').OutputFile | Should -Be (Join-Path $out 'storage/test-policy.policy.json')
        ($results | Where-Object Kind -EQ 'Initiative').OutputFile | Should -Be (Join-Path $out 'storage/storage-baseline.initiative.json')
        @(Get-ChildItem -LiteralPath $out -Recurse -File | ForEach-Object Name | Sort-Object) | Should -Be @('storage-baseline.initiative.json', 'test-policy.policy.json')
    }

    It 'writes plain .json names without it' {
        $project = New-TestProject @{ 'src/a.bylaw.ps1' = Get-TestPolicyText; 'bylaw.json' = '{ "fileSuffix": false }' }
        $out = Join-Path $project 'out'
        $null = Build-Bylaw -Path (Join-Path $project 'src') -OutputPath $out
        @(Get-ChildItem -LiteralPath $out -File | ForEach-Object Name) | Should -Be @('test-policy.json')
    }

    It 'reports as stale output only files named as Bylaw names them' {
        $project = New-TestProject @{
            'src/a.bylaw.ps1'        = Get-TestPolicyText
            'bylaw.json'             = '{ "fileSuffix": true }'
            'out/old.policy.json'    = '{}'
            'out/old.initiative.json' = '{}'
            'out/settings.json'      = '{}'
        }
        $null = Build-Bylaw -Path (Join-Path $project 'src') -OutputPath (Join-Path $project 'out') -WarningVariable warnings -WarningAction SilentlyContinue
        $text = $warnings -join "`n"
        $text | Should -BeLike '*old.policy.json BYL5030*'
        $text | Should -BeLike '*old.initiative.json BYL5030*'
        $text | Should -Not -BeLike '*settings.json BYL5030*'
    }

    It 'reports a fileSuffix that isn''t true or false, with BYL5008' {
        $project = New-TestProject @{ 'a.bylaw.ps1' = Get-TestPolicyText; 'bylaw.json' = '{ "fileSuffix": "policy" }' }
        { Build-Bylaw -Path $project -PassThru } | Should -Throw '*BYL5008*fileSuffix must be true or false*'
    }
}