# Test-Bylaw (ADR-0061): Build-Bylaw's checks, returned as objects, without writing or throwing.

BeforeAll {
    $script:RepositoryRoot = (Resolve-Path (Join-Path $PSScriptRoot '../../..')).Path
    $script:Module = Import-Module -Name (Join-Path $RepositoryRoot 'src/Bylaw.psd1') -Force -PassThru
    $PSDefaultParameterValues['Build-Bylaw:InformationAction'] = 'Ignore'

    function script:Get-TestPolicyText {
        # A valid policy. Body replaces the Require block; Before goes before it, After inside it.
        param(
            [string] $Name = 'test-policy',
            [string] $Body = "Require 'r' { Field publicNetworkAccess | Must -Be 'Disabled' }",
            [string] $Inside = ''
        )
        @"
Policy '$Name' {
    Properties @{ DisplayName = 'Test policy'; Category = 'Storage'; Version = '1.0.0' }
    $Inside
    Resource 'Microsoft.Storage/storageAccounts' {
        $Body
    }
    Effect Deny
}
"@
    }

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

    function script:Get-BuildOutcome([string] $Path, [switch] $WarningsAsErrors) {
        # What Build-Bylaw reports for Path: whether it succeeded, its errors' codes, and, when it
        # succeeded, its warnings' codes.
        try {
            $results = @(Build-Bylaw -Path $Path -PassThru -WarningsAsErrors:$WarningsAsErrors -WarningAction SilentlyContinue)
            [pscustomobject]@{ Succeeded = $true; Errors = @(); Warnings = @($results | ForEach-Object { $_.Warnings } | ForEach-Object Code | Sort-Object) }
        }
        catch {
            [pscustomobject]@{ Succeeded = $false; Errors = @($_.Exception.Diagnostics | ForEach-Object Code | Sort-Object); Warnings = @() }
        }
    }

    $script:Clean = New-TestProject @{ 'a.bylaw.ps1' = Get-TestPolicyText -Name 'clean' }
    $script:Warned = New-TestProject @{ 'a.bylaw.ps1' = Get-TestPolicyText -Name 'warned' -Inside "Parameter Spare -Default 'x'" }
    $script:Broken = New-TestProject @{
        'a.bylaw.ps1' = Get-TestPolicyText -Name 'a' -Body "Require 'r' { Field publicNetworkAccez | Must -Be 'Disabled' }"
        'b.bylaw.ps1' = "Policy 'b' {`n    Resource 'Microsoft.Storage/storageAccounts' {`n        Require 'r' {`n            Field publicNetworkAccess | Must -Be 'Disabled`n        }`n    }`n}`n"
    }
}

AfterAll {
    Remove-Module -Name Bylaw -Force -ErrorAction SilentlyContinue
}

Describe 'Test-Bylaw' {
    It 'returns nothing for files with no problems' {
        Test-Bylaw -Path $Clean | Should -BeNullOrEmpty
    }

    It 'returns errors from every file as objects, without throwing or writing files' {
        $found = @(Test-Bylaw -Path $Broken)
        @($found.Code) | Should -Contain 'BYL2001'
        @($found.Code) | Should -Contain 'BYL5010'
        @($found | Where-Object Severity -NE 'Error') | Should -BeNullOrEmpty
        @(Get-ChildItem -LiteralPath $Broken -Recurse -File -Filter '*.json') | Should -BeNullOrEmpty
    }

    It 'gives each diagnostic its place, link and type' {
        $field = @(Test-Bylaw -Path $Broken) | Where-Object Code -EQ 'BYL2001'
        $field.PSObject.TypeNames | Should -Contain 'Bylaw.Diagnostic'
        $field.Severity | Should -BeExactly 'Error'
        $field.File | Should -BeLike '*a.bylaw.ps1'
        $field.Line | Should -Be 5
        $field.Column | Should -BeGreaterThan 1
        $field.Keyword | Should -BeExactly 'Field'
        $field.HelpUri | Should -BeLike '*/reference/Diagnostics-BYL2xxx/#byl2001'
        $field.Suppressed | Should -BeFalse
        $field.SuppressionReason | Should -BeExactly ''
        $field.ToString() | Should -BeLike '*a.bylaw.ps1:5 `[Field`] BYL2001: Field ''publicNetworkAccez''*'
    }

    It 'gives a syntax error the line and column the parser found it at' {
        $syntax = @(Test-Bylaw -Path $Broken) | Where-Object Code -EQ 'BYL5010'
        $syntax.File | Should -BeLike '*b.bylaw.ps1'
        $syntax.Line | Should -Be 4
        $syntax.Column | Should -Be 50 -Because 'the unterminated string starts there'
    }

    It 'orders them by file, line, column and code' {
        $found = @(Test-Bylaw -Path $Broken)
        $sorted = @($found | Sort-Object -Property @{ Expression = { "$($_.File)" } }, Line, Column, Code)
        @($found | ForEach-Object { "$($_.File):$($_.Line):$($_.Column):$($_.Code)" }) | Should -Be @($sorted | ForEach-Object { "$($_.File):$($_.Line):$($_.Column):$($_.Code)" })
    }

    It 'converts to flat JSON' {
        $json = @(Test-Bylaw -Path $Broken)[0] | ConvertTo-Json -Compress
        $parsed = $json | ConvertFrom-Json -AsHashtable
        @($parsed.Keys | Sort-Object) | Should -Be @('Code', 'Column', 'File', 'HelpUri', 'Keyword', 'Line', 'Message', 'Severity', 'Suppressed', 'SuppressionReason')
    }

    It 'returns warnings, keeping their severity with -WarningsAsErrors' {
        $found = @(Test-Bylaw -Path $Warned -WarningsAsErrors)
        @($found.Code) | Should -Be @('BYL3029')
        $found[0].Severity | Should -BeExactly 'Warning'
    }

    It 'returns a problem with -DefinitionScope, with no file, rather than throwing' {
        $found = @(Test-Bylaw -Path $Clean -DefinitionScope 'not a scope')
        @($found.Code) | Should -Be @('BYL5006')
        $found[0].File | Should -BeExactly ''
    }

    It 'warns, and returns nothing, for a folder with no files to check' {
        $empty = New-TestProject @{ 'readme.txt' = 'nothing here' }
        Test-Bylaw -Path $empty -WarningVariable warned -WarningAction SilentlyContinue | Should -BeNullOrEmpty
        "$warned" | Should -BeLike 'No `*.bylaw.ps1 files found*'
        Test-Bylaw -Path $empty -Quiet -WarningAction SilentlyContinue | Should -BeTrue
    }
}

Describe 'Test-Bylaw -Quiet' {
    It 'is <Expected> for <Case>, as Build-Bylaw succeeds or fails' -ForEach @(
        @{ Case = 'files with no problems'; Project = 'Clean'; WarningsAsErrors = $false; Expected = $true }
        @{ Case = 'files with errors'; Project = 'Broken'; WarningsAsErrors = $false; Expected = $false }
        @{ Case = 'a warning'; Project = 'Warned'; WarningsAsErrors = $false; Expected = $true }
        @{ Case = 'a warning, with -WarningsAsErrors'; Project = 'Warned'; WarningsAsErrors = $true; Expected = $false }
    ) {
        $path = Get-Variable -Name $Project -Scope Script -ValueOnly
        $quiet = Test-Bylaw -Path $path -Quiet -WarningsAsErrors:$WarningsAsErrors
        $quiet | Should -BeOfType [bool]
        $quiet | Should -Be $Expected
        (Get-BuildOutcome -Path $path -WarningsAsErrors:$WarningsAsErrors).Succeeded | Should -Be $Expected
    }

    It 'counts a warning as a failure with warningsAsErrors in bylaw.json' {
        $project = New-TestProject @{
            'a.bylaw.ps1' = Get-TestPolicyText -Name 'warned' -Inside "Parameter Spare -Default 'x'"
            'bylaw.json'  = '{ "languageVersion": "1.0", "warningsAsErrors": true }'
        }
        Test-Bylaw -Path $project -Quiet | Should -BeFalse
    }
}

Describe 'Test-Bylaw -IncludeSuppressed' {
    BeforeAll {
        $script:Suppressed = New-TestProject @{ 'a.bylaw.ps1' = Get-TestPolicyText -Name 'kept' -Inside "Parameter Spare -Default 'x' # bylaw-suppress BYL3029: kept for assignments that set it" }
    }

    It 'leaves out what a suppression hid' {
        Test-Bylaw -Path $Suppressed | Should -BeNullOrEmpty
    }

    It 'returns it, with the reason, when asked' {
        $found = @(Test-Bylaw -Path $Suppressed -IncludeSuppressed)
        @($found.Code) | Should -Be @('BYL3029')
        $found[0].Suppressed | Should -BeTrue
        $found[0].SuppressionReason | Should -BeLike '*kept for assignments that set it*'
    }
}

Describe 'Test-Bylaw -Partial' {
    BeforeAll {
        $initiative = "Initiative 'set' {`n    Properties @{ DisplayName = 'Set' }`n    PolicyDefinition 'defined-elsewhere'`n}`n"
        # Plain JSON gives a member by name a full ID, so it needs the scope (BYL4012, ADR-0035).
        $settings = '{ "languageVersion": "1.0", "definitionScope": "/providers/Microsoft.Management/managementGroups/contoso" }'
        $script:Part = New-TestProject @{ 'set.bylaw.ps1' = $initiative; 'bylaw.json' = $settings }
        # A policy on security groups whose partner, on security rules, would be in another file
        # (BYL3145, a warning), with and without a comment that suppresses it.
        $nsg = @'
Policy 'nsg' {
    Properties @{ DisplayName = 'NSG'; Mode = 'All' }
    Resource 'Microsoft.Network/networkSecurityGroups' {
        Require 'r' { Each 'securityRules[*]' { Field sourceAddressPrefix | Must -Not -Be 'Internet' } }
    }
    Effect Deny
}
'@
        $script:Partner = New-TestProject @{ 'nsg.bylaw.ps1' = $nsg }
        $script:SuppressedPartner = New-TestProject @{ 'nsg.bylaw.ps1' = "# bylaw-suppress BYL3145: the rules policy is in another file`n$nsg" }
    }

    It 'reports a member by name that isn''t in the build, without -Partial' {
        @(Test-Bylaw -Path $Part).Code | Should -Contain 'BYL3120'
    }

    It 'leaves it out with -Partial, since the rest of the project isn''t checked' {
        Test-Bylaw -Path $Part -Partial | Should -BeNullOrEmpty
        Test-Bylaw -Path $Part -Partial -Quiet | Should -BeTrue
    }

    It 'leaves out a partner policy that would be in another file, with -Partial' {
        @(Test-Bylaw -Path $Partner).Code | Should -Contain 'BYL3145'
        @(Test-Bylaw -Path $Partner -Partial) | Where-Object Code -EQ 'BYL3145' | Should -BeNullOrEmpty
    }

    It 'doesn''t report a comment that suppresses one as unused, with -Partial' {
        Test-Bylaw -Path $SuppressedPartner -Partial | Should -BeNullOrEmpty
        Test-Bylaw -Path $SuppressedPartner -Partial -IncludeSuppressed | Should -BeNullOrEmpty -Because '-Partial leaves out what it can''t know, suppressed or not'
    }

    It 'lists every code the checks across the build can report, saying whether -Partial leaves it out' {
        # The checks that need the whole build: initiative members, resource checks across the
        # build, and unique names. A new code among them must say whether -Partial leaves it out.
        $member = [System.IO.File]::ReadAllText((Join-Path $RepositoryRoot 'src/Private/Compiler/MemberChecks.ps1'))
        $resource = [System.IO.File]::ReadAllText((Join-Path $RepositoryRoot 'src/Private/Compiler/ResourceChecks.ps1'))
        $resourceSet = [regex]::Match($resource, '(?s)function Test-BylawResourceCheckSet \{.*').Value
        $build = [System.IO.File]::ReadAllText((Join-Path $RepositoryRoot 'src/Private/Compiler/BuildSteps.ps1'))
        $nameSet = [regex]::Match($build, '(?s)function Test-BylawBuildNameSet \{.*?\n\}').Value
        $codes = @([regex]::Matches("$member`n$resourceSet`n$nameSet", "'(BYL\d{4})'") | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique)
        $codes.Count | Should -BeGreaterThan 10
        $listed = & $Module { $script:BylawBuildWideDiagnostics }
        foreach ($code in $codes) {
            $listed.ContainsKey($code) | Should -BeTrue -Because "$code is reported by a check across the build, so BylawBuildWideDiagnostics must say whether -Partial leaves it out"
        }
        @($listed.Keys | Where-Object { $listed[$_] } | Sort-Object) | Should -Be @('BYL3120', 'BYL3145', 'BYL3146')
    }
}

Describe 'Test-Bylaw and Build-Bylaw agree' {
    It 'on <Case>' -ForEach @(
        @{ Case = 'files with no problems'; Project = 'Clean' }
        @{ Case = 'files with errors'; Project = 'Broken' }
        @{ Case = 'a warning'; Project = 'Warned' }
    ) {
        $path = Get-Variable -Name $Project -Scope Script -ValueOnly
        $build = Get-BuildOutcome -Path $path
        $found = @(Test-Bylaw -Path $path)
        @($found | Where-Object Severity -EQ 'Error' | ForEach-Object Code | Sort-Object) | Should -Be $build.Errors
        if ($build.Succeeded) {
            @($found | Where-Object Severity -EQ 'Warning' | ForEach-Object Code | Sort-Object) | Should -Be $build.Warnings
        }
    }

    It 'on the examples' {
        $examples = Join-Path $RepositoryRoot 'examples'
        $build = Get-BuildOutcome -Path $examples
        $build.Succeeded | Should -BeTrue
        $found = @(Test-Bylaw -Path $examples)
        @($found | Where-Object Severity -EQ 'Error') | Should -BeNullOrEmpty
        @($found | Where-Object Severity -EQ 'Warning' | ForEach-Object Code | Sort-Object) | Should -Be $build.Warnings
    }

    It 'takes Build-Bylaw''s parameters, less the ones about output, and adds its own' {
        $common = [System.Management.Automation.PSCmdlet]::CommonParameters + [System.Management.Automation.PSCmdlet]::OptionalCommonParameters
        $build = @((Get-Command Build-Bylaw).Parameters.Keys | Where-Object { $_ -notin $common })
        $test = @((Get-Command Test-Bylaw).Parameters.Keys | Where-Object { $_ -notin $common })
        $expected = @($build | Where-Object { $_ -notin 'OutputPath', 'InitiativeOutputPath', 'PassThru', 'TargetScope' }) + @('Quiet', 'Partial', 'IncludeSuppressed')
        @($test | Sort-Object) | Should -Be @($expected | Sort-Object)
    }
}
