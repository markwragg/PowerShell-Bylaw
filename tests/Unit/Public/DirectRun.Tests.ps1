# Running a .bylaw.ps1 file builds it and returns its JSON (ADR-0062).

BeforeAll {
    $script:RepositoryRoot = (Resolve-Path (Join-Path $PSScriptRoot '../../..')).Path
    $script:Module = Import-Module -Name (Join-Path $RepositoryRoot 'src/Bylaw.psd1') -Force -PassThru
    $PSDefaultParameterValues['Build-Bylaw:InformationAction'] = 'Ignore'

    function script:Get-TestPolicyText {
        # A valid policy. Inside goes before its Resource block.
        param([string] $Name = 'test-policy', [string] $Inside = '', [string] $Field = 'publicNetworkAccess')
        @"
Policy '$Name' {
    Properties @{ DisplayName = 'Test policy $Name'; Category = 'Storage'; Version = '1.0.0' }
    $Inside
    Resource 'Microsoft.Storage/storageAccounts' {
        Require 'Public network access is disabled' { Field $Field | Must -Be 'Disabled' }
    }
    Effect Deny
}
"@
    }

    # Each time the file runs, in the author's session or a build's runspace, it adds a line to
    # runs.txt beside it, so a test can count the builds: a direct run is one run of its own, and
    # one for each build.
    $script:Scope = '{ "definitionScope": "/providers/Microsoft.Management/managementGroups/contoso" }'
    $script:Counter = "Add-Content -LiteralPath (Join-Path `$PSScriptRoot 'runs.txt') -Value 'run'`n"

    function script:New-TestProject {
        # A project folder in TestDrive with a .git folder, so no settings file above it is found,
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

    function script:Get-RunCount([string] $Root) {
        $log = Join-Path $Root 'runs.txt'
        if (Test-Path -LiteralPath $log) { @(Get-Content -LiteralPath $log).Count } else { 0 }
    }
}

AfterAll {
    Remove-Module -Name Bylaw -Force -ErrorAction SilentlyContinue
}

Describe 'Running a .bylaw.ps1 file' {
    BeforeEach {
        # As at a prompt: not compiling, as Invoke-BylawTestScript's tests leave the module.
        InModuleScope Bylaw { Reset-BylawFrontEnd }
    }

    It 'returns exactly the JSON Build-Bylaw writes for an example, in plain JSON' {
        $file = Join-Path $RepositoryRoot 'examples/general/general-allowed-locations.bylaw.ps1'
        $direct = @(& $file)
        $direct.Count | Should -Be 1
        $direct[0] | Should -BeOfType [string]
        $direct[0] | Should -BeExactly (Build-Bylaw -Path $file -PassThru).Json
    }

    It 'returns exactly the JSON Build-Bylaw writes for an example, in EPAC, when bylaw.json says so' {
        $source = Get-Content -Raw -LiteralPath (Join-Path $RepositoryRoot 'examples/general/general-allowed-locations.bylaw.ps1')
        $root = New-TestProject @{ 'bylaw.json' = '{ "format": "Epac" }'; 'p.bylaw.ps1' = $source }
        $file = Join-Path $root 'p.bylaw.ps1'
        $direct = @(& $file)
        $direct.Count | Should -Be 1
        $direct[0] | Should -BeExactly (Build-Bylaw -Path $file -PassThru).Json
        ($direct[0] | ConvertFrom-Json).'$schema' | Should -Match 'policy-definition-schema'
    }

    It 'builds every policy and initiative in the file once, in the order a build writes them' {
        $text = $Counter + (Get-TestPolicyText -Name 'one') + "`n" + (Get-TestPolicyText -Name 'two') + @"

Initiative 'both' {
    Properties @{ DisplayName = 'Both'; Category = 'Storage'; Version = '1.0.0' }
    PolicyDefinition 'one'
    PolicyDefinition 'two'
}
"@
        $root = New-TestProject @{ 'bylaw.json' = $Scope; 'p.bylaw.ps1' = $text }
        $direct = @(& (Join-Path $root 'p.bylaw.ps1'))
        $direct.Count | Should -Be 3
        @($direct | ForEach-Object { ($_ | ConvertFrom-Json).name }) | Should -Be @('one', 'two', 'both')
        # The author's run, and one build.
        Get-RunCount $root | Should -Be 2
    }

    It 'builds the file again for each run, even on one line' {
        $root = New-TestProject @{ 'p.bylaw.ps1' = $Counter + (Get-TestPolicyText) }
        $file = Join-Path $root 'p.bylaw.ps1'
        $direct = @(& $file; & $file)
        $direct.Count | Should -Be 2
        Get-RunCount $root | Should -Be 4
    }

    It 'builds when the file is dot-sourced, as an editor runs it' {
        $root = New-TestProject @{ 'p.bylaw.ps1' = Get-TestPolicyText }
        $file = Join-Path $root 'p.bylaw.ps1'
        $direct = @(. $file)
        $direct.Count | Should -Be 1
        $direct[0] | Should -BeExactly (Build-Bylaw -Path $file -PassThru).Json
    }

    It 'throws the build''s error and returns no JSON for a file that doesn''t build, and stops the file' {
        $text = (Get-TestPolicyText -Field 'publicNetworkAccez') + "`n'after the policy'`n"
        $root = New-TestProject @{ 'p.bylaw.ps1' = $text }
        $output = $null
        $thrown = $null
        try {
            $output = & (Join-Path $root 'p.bylaw.ps1') 6>$null
        }
        catch {
            $thrown = $_
        }
        $output | Should -BeNullOrEmpty
        $thrown | Should -Not -BeNullOrEmpty
        $thrown.FullyQualifiedErrorId | Should -Be 'BylawBuildFailed'
        @($thrown.Exception.Diagnostics | ForEach-Object Code) | Should -Contain 'BYL2001'
    }

    It 'returns the JSON and writes the warning for a file with a warning' {
        $root = New-TestProject @{ 'p.bylaw.ps1' = Get-TestPolicyText -Inside "Parameter Spare -Default 'x'" }
        # Redirected: a script without [CmdletBinding()] takes -WarningAction as an argument.
        $output = @(& (Join-Path $root 'p.bylaw.ps1') 3>&1)
        @($output | Where-Object { $_ -is [string] }).Count | Should -Be 1
        (@($output | Where-Object { $_ -is [System.Management.Automation.WarningRecord] }) -join "`n") | Should -Match 'BYL3029'
    }

    It 'fails on a warning with "warningsAsErrors": true in bylaw.json' {
        $root = New-TestProject @{ 'bylaw.json' = '{ "warningsAsErrors": true }'; 'p.bylaw.ps1' = Get-TestPolicyText -Inside "Parameter Spare -Default 'x'" }
        { & (Join-Path $root 'p.bylaw.ps1') 6>$null } | Should -Throw -ErrorId 'BylawBuildFailed'
    }

    It 'rejects a file that uses a loop with BYL1068 under "restricted": true' {
        $text = "foreach (`$n in 1) { }`n" + (Get-TestPolicyText)
        $root = New-TestProject @{ 'bylaw.json' = '{ "restricted": true }'; 'p.bylaw.ps1' = $text }
        $thrown = $null
        try {
            $null = & (Join-Path $root 'p.bylaw.ps1') 6>$null
        }
        catch {
            $thrown = $_
        }
        @($thrown.Exception.Diagnostics | ForEach-Object Code) | Should -Contain 'BYL1068'
    }

    It 'writes no files, and ignores initiativeOutputPath in bylaw.json' {
        $root = New-TestProject @{ 'bylaw.json' = '{ "initiativeOutputPath": "out" }'; 'p.bylaw.ps1' = Get-TestPolicyText }
        $before = @(Get-ChildItem -LiteralPath $root -Recurse -Force | ForEach-Object FullName)
        $null = & (Join-Path $root 'p.bylaw.ps1')
        @(Get-ChildItem -LiteralPath $root -Recurse -Force | ForEach-Object FullName) | Should -Be $before
    }

    It 'leaves out the checks that need the rest of the project, as Test-Bylaw -Partial does' {
        $text = @"
Initiative 'set' {
    Properties @{ DisplayName = 'Set'; Category = 'Storage'; Version = '1.0.0' }
    PolicyDefinition 'not-in-this-file'
}
"@
        $root = New-TestProject @{ 'bylaw.json' = $Scope; 'p.bylaw.ps1' = $text }
        $direct = @(& (Join-Path $root 'p.bylaw.ps1'))
        $direct.Count | Should -Be 1
        @(Test-Bylaw -Path $root | ForEach-Object Code) | Should -Contain 'BYL3120'
    }

    Context 'a param block' {
        BeforeAll {
            $policy = (Get-TestPolicyText -Name 'p') -replace "Category = 'Storage'", 'Category = $Category'
            $script:WithParam = "param([string] `$Category = 'Storage')`n" + $Counter + $policy
        }

        It 'builds with the parameter''s default, as Build-Bylaw does' {
            $root = New-TestProject @{ 'p.bylaw.ps1' = $WithParam }
            $file = Join-Path $root 'p.bylaw.ps1'
            $direct = @(& $file)
            $direct.Count | Should -Be 1
            $direct[0] | Should -BeExactly (Build-Bylaw -Path $file -PassThru).Json
        }

        It 'throws BYL5014 for a run given arguments, without building' {
            $root = New-TestProject @{ 'p.bylaw.ps1' = $WithParam }
            $thrown = $null
            $output = $null
            try {
                $output = & (Join-Path $root 'p.bylaw.ps1') -Category 'Network' 6>$null
            }
            catch {
                $thrown = $_
            }
            $output | Should -BeNullOrEmpty
            @($thrown.Exception.Diagnostics | ForEach-Object Code) | Should -Be @('BYL5014')
            # Only the author's own run: no build.
            Get-RunCount $root | Should -Be 1
        }

        It 'throws BYL5014 for arguments to a file with no param block' {
            $root = New-TestProject @{ 'p.bylaw.ps1' = Get-TestPolicyText }
            { & (Join-Path $root 'p.bylaw.ps1') 'extra' 6>$null } | Should -Throw -ErrorId 'BylawBuildFailed'
        }
    }
}

Describe 'What isn''t a direct run' {
    BeforeEach {
        InModuleScope Bylaw { Reset-BylawFrontEnd }
    }

    It 'Build-Bylaw and Test-Bylaw run each file once, in their own runspace' {
        $root = New-TestProject @{ 'p.bylaw.ps1' = $Counter + (Get-TestPolicyText) }
        @(Build-Bylaw -Path $root -PassThru).Count | Should -Be 1
        Get-RunCount $root | Should -Be 1
        Test-Bylaw -Path $root | Should -BeNullOrEmpty
        Get-RunCount $root | Should -Be 2
    }

    It 'ConvertTo-Bylaw proves its conversions without a direct run' {
        $results = @(ConvertTo-Bylaw -Path (Join-Path $RepositoryRoot 'examples/key-vault/key-vault-deploy-diagnostics.json') -WarningAction SilentlyContinue)
        $results.Count | Should -BeGreaterThan 0
        InModuleScope Bylaw { $script:BylawDirectRun } | Should -BeNullOrEmpty
    }

    It 'a Policy called from a test collects, as it does at the prompt' {
        $output = @(Policy 'in-test' {
                Resource 'Microsoft.Storage/storageAccounts' { Require 'r' { Field publicNetworkAccess | Must -Be 'Disabled' } }
                Effect Deny
            })
        $output | Should -BeNullOrEmpty
        InModuleScope Bylaw { @(Get-BylawCollectedPolicy).Name } | Should -Be @('in-test')
    }
}
