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

    It 'prints a table for each file, under its path from the current folder' {
        Push-Location -LiteralPath $Broken
        try {
            $text = Test-Bylaw | Out-String -Width 200
        }
        finally {
            Pop-Location
        }
        $text | Should -Match '(?m)^\s+File: a\.bylaw\.ps1\s*$'
        $text | Should -Match '(?m)^\s+File: b\.bylaw\.ps1\s*$'
        $text | Should -Match '(?m)^Error\s+BYL2001\s+5 Field ''publicNetworkAccez'''
        $text.IndexOf('File: a.bylaw.ps1') | Should -BeLessThan $text.IndexOf('File: b.bylaw.ps1')
    }

    It 'prints the full path of a file outside the current folder, and (none) for the command''s input' {
        Push-Location -LiteralPath $Clean
        try {
            $outside = Test-Bylaw -Path $Broken | Out-String -Width 400
            $commandInput = Test-Bylaw -DefinitionScope 'nonsense' | Out-String -Width 200
        }
        finally {
            Pop-Location
        }
        $outside | Should -Match ('(?m)^\s+File: ' + [regex]::Escape((Join-Path $Broken 'a.bylaw.ps1')) + '\s*$')
        $commandInput | Should -Match '(?m)^\s+File: \(none\)\s*$'
        $commandInput | Should -Match '(?m)^Error\s+BYL5006\s+-DefinitionScope'
    }

    It 'leaves Line blank when it is not known' {
        $project = New-TestProject @{ 'c.json' = '{ "hello": 1 }' }
        $text = Test-Bylaw -Path (Join-Path $project 'c.json') | Out-String -Width 200
        $text | Should -Match '(?m)^Error\s+BYL6002 {2,}It has no policyRule'
    }

    It 'lists every property with Format-List' {
        $text = @(Test-Bylaw -Path $Broken)[0] | Format-List | Out-String
        foreach ($name in 'File', 'Column', 'Keyword', 'HelpUri') {
            $text | Should -Match "(?m)^$name\s+:"
        }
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
        $expected = @($build | Where-Object { $_ -notin 'OutputPath', 'InitiativeOutputPath', 'PassThru', 'TargetScope' }) + @('Quiet', 'Partial', 'IncludeSuppressed', 'IncludeJson')
        @($test | Sort-Object) | Should -Be @($expected | Sort-Object)
    }
}

Describe 'Test-Bylaw on JSON' {
    BeforeAll {
        function script:Get-TestJsonPolicy {
            # A plain JSON policy definition. Field is its storage account alias; Parameters is extra
            # JSON for its parameters.
            param([string] $Name = 'json-policy', [string] $Field = 'publicNetworkAccess', [string] $Parameters = '')
            @"
{
  "name": "$Name",
  "properties": {
    "displayName": "JSON policy",
    "mode": "Indexed",
    "parameters": { $Parameters },
    "policyRule": {
      "if": { "allOf": [
        { "field": "type", "equals": "Microsoft.Storage/storageAccounts" },
        { "field": "Microsoft.Storage/storageAccounts/$Field", "notEquals": "Disabled" }
      ] },
      "then": { "effect": "deny" }
    }
  }
}
"@
        }

        $script:JsonClean = New-TestProject @{ 'defs/clean.json' = Get-TestJsonPolicy -Name 'clean' }
        $script:JsonProject = New-TestProject @{
            'defs/warned.json'      = Get-TestJsonPolicy -Name 'warned' -Parameters '"spare": { "type": "String", "defaultValue": "x" }'
            'defs/sub/broken.jsonc' = "// A misspelt alias`n$(Get-TestJsonPolicy -Name 'broken' -Field 'publicNetworkAccez')"
            'defs/not-a-policy.json' = '{ "x": 1 }'
            'defs/rules/azurepolicy.rules.json' = '{ "if": { "field": "type", "equals": "Microsoft.Storage/storageAccounts" }, "then": { "effect": "deny" } }'
            'defs/bylaw.json'       = '{ "languageVersion": "1.0" }'
            'policies/a.bylaw.ps1'  = Get-TestPolicyText -Name 'from-bylaw'
        }
    }

    It 'checks a JSON file named in -Path, at the JSON, without writing beside it' {
        $file = Join-Path $JsonProject 'defs/warned.json'
        $found = @(Test-Bylaw -Path $file)
        @($found.Code) | Should -Be @('BYL3029')
        $found[0].File | Should -BeExactly $file
        $found[0].Line | Should -Be 0 -Because 'the line was the converted file''s'
        $found[0].Column | Should -Be 0
        $found[0].Keyword | Should -BeExactly 'Parameter'
        @(Get-ChildItem -LiteralPath (Join-Path $JsonProject 'defs') -Recurse -File -Filter '*.bylaw.ps1') | Should -BeNullOrEmpty
    }

    It 'returns nothing for a JSON definition with no problems' {
        Test-Bylaw -Path (Join-Path $JsonClean 'defs/clean.json') | Should -BeNullOrEmpty
        Test-Bylaw -Path (Join-Path $JsonClean 'defs/clean.json') -Quiet | Should -BeTrue
    }

    It 'reports an alias the snapshot doesn''t have as an error, unless -AllowUnknownAlias' {
        $file = Join-Path $JsonProject 'defs/sub/broken.jsonc'
        $found = @(Test-Bylaw -Path $file)
        @($found.Code) | Should -Be @('BYL2001')
        $found[0].File | Should -BeExactly $file
        $found[0].Message | Should -BeLike '*publicNetworkAccez*'
        Test-Bylaw -Path $file -Quiet | Should -BeFalse
        @((Test-Bylaw -Path $file -AllowUnknownAlias).Severity) | Should -Not -Contain 'Error'
    }

    It 'reports JSON that isn''t a definition with its BYL6xxx code' {
        $found = @(Test-Bylaw -Path (Join-Path $JsonProject 'defs/not-a-policy.json'))
        $found.Count | Should -Be 1
        $found[0].Code | Should -BeLike 'BYL6*'
        $found[0].Severity | Should -BeExactly 'Error'
    }

    It 'searches a folder for JSON only with -IncludeJson, skipping bylaw.json and parts of definitions' {
        $defs = Join-Path $JsonProject 'defs'
        Test-Bylaw -Path $defs -WarningAction SilentlyContinue | Should -BeNullOrEmpty
        $found = @(Test-Bylaw -Path $defs -IncludeJson)
        @($found | ForEach-Object { "$([System.IO.Path]::GetFileName($_.File)):$($_.Code)" }) | Should -Be @('not-a-policy.json:BYL6002', 'broken.jsonc:BYL2001', 'warned.json:BYL3029') -Because 'they are ordered by file'
    }

    It 'checks JSON and .bylaw.ps1 files together' {
        $found = @(Test-Bylaw -Path (Join-Path $JsonProject 'defs/warned.json'), (Join-Path $JsonProject 'policies'))
        @($found.Code) | Should -Be @('BYL3029')
        $clash = New-TestProject @{ 'same.json' = Get-TestJsonPolicy -Name 'same'; 'same.bylaw.ps1' = Get-TestPolicyText -Name 'same' }
        $names = @(Test-Bylaw -Path $clash -IncludeJson | Where-Object Code -EQ 'BYL5020')
        $names.Count | Should -Be 1
        $names[0].Message | Should -Not -BeLike '*bylaw-check-*' -Because 'the message names the JSON, not the converted file'
    }

    It 'checks an initiative''s members against JSON policies in the build' {
        $settings = '{ "languageVersion": "1.0", "definitionScope": "/providers/Microsoft.Management/managementGroups/contoso" }'
        $initiative = "Initiative 'set' {`n    Properties @{ DisplayName = 'Set' }`n    PolicyDefinition 'member'`n}`n"
        $project = New-TestProject @{ 'member.json' = Get-TestJsonPolicy -Name 'member'; 'set.bylaw.ps1' = $initiative; 'bylaw.json' = $settings }
        Test-Bylaw -Path $project -IncludeJson | Should -BeNullOrEmpty
        @(Test-Bylaw -Path $project).Code | Should -Contain 'BYL3120' -Because 'without the JSON, the member isn''t in the build'
    }

    It 'builds JSON members scoped by a token with it, but still needs a scope for a .bylaw.ps1 initiative (BYL4012)' {
        $set = { param($Name, $Token) "{ ""name"": ""$Name"", ""properties"": { ""displayName"": ""$Name"", ""policyType"": ""Custom"", ""policyDefinitions"": [ { ""policyDefinitionReferenceId"": ""m"", ""policyDefinitionId"": ""$Token/providers/Microsoft.Authorization/policyDefinitions/member"" } ] } }" }
        $own = "Initiative 'own' {`n    Properties @{ DisplayName = 'Own' }`n    PolicyDefinition 'member'`n}`n"
        $jsonOnly = New-TestProject @{ 'member.json' = Get-TestJsonPolicy -Name 'member'; 'set.json' = (& $set 'set' '{policyLocationResourceId}') }
        Test-Bylaw -Path $jsonOnly -IncludeJson -WarningAction SilentlyContinue | Where-Object Severity -EQ 'Error' | Should -BeNullOrEmpty
        $mixed = New-TestProject @{ 'member.json' = Get-TestJsonPolicy -Name 'member'; 'set.json' = (& $set 'set' '{policyLocationResourceId}'); 'own.bylaw.ps1' = $own }
        $scopes = @(Test-Bylaw -Path $mixed -IncludeJson -WarningAction SilentlyContinue | Where-Object Code -EQ 'BYL4012')
        @($scopes | ForEach-Object { [System.IO.Path]::GetFileName($_.File) }) | Should -Be @('own.bylaw.ps1') -Because 'the JSON initiative has its token, and the .bylaw.ps1 one has no scope'
        # Two tokens: either does for the check, so neither JSON initiative needs a scope.
        $two = New-TestProject @{ 'member.json' = Get-TestJsonPolicy -Name 'member'; 'a.json' = (& $set 'a' '{policyLocationResourceId}'); 'b.json' = (& $set 'b' '{policyScope}') }
        Test-Bylaw -Path $two -IncludeJson -WarningAction SilentlyContinue | Where-Object Code -EQ 'BYL4012' | Should -BeNullOrEmpty
    }

    It 'checks the other files'' initiatives when a JSON file in the folder isn''t a definition' {
        $initiative = "Initiative 'set' {`n    Properties @{ DisplayName = 'Set' }`n    PolicyDefinition 'missing'`n}`n"
        $project = New-TestProject @{
            'stray.json'    = '{ "x": 1 }'
            'set.bylaw.ps1' = $initiative
            'bylaw.json'    = '{ "languageVersion": "1.0", "definitionScope": "/providers/Microsoft.Management/managementGroups/contoso" }'
        }
        $codes = @(Test-Bylaw -Path $project -IncludeJson | ForEach-Object Code)
        $codes | Should -Contain 'BYL6002'
        $codes | Should -Contain 'BYL3120' -Because 'the stray JSON doesn''t stop the checks across the build'
    }

    It 'names a JSON definition''s own template, not the file the conversion wrote it to' {
        $diagnostic = InModuleScope Bylaw {
            $file = Join-Path ([System.IO.Path]::GetTempPath()) 'bylaw-check-x/0/dine.bylaw.ps1'
            $map = @{ $file = [pscustomobject]@{ Source = 'C:/defs/dine.json'; Partial = $false; Definition = @{ properties = @{} } } }
            $found = [BylawDiagnostic]::new([BylawSeverity]::Error, 'BYL3093', "Deployment passes 'x', which is not a parameter of the template file 'dine.json'.", [BylawSourceLocation]::new($file, 3, 5, 'DeployIfNotExists'))
            Restore-BylawCheckSource -Diagnostic $found -Map $map
        }
        $diagnostic.Message | Should -BeExactly "Deployment passes 'x', which is not a parameter of its template."
        $diagnostic.Location.File | Should -BeExactly 'C:/defs/dine.json'
    }

    It 'checks EPAC JSON as EPAC, unless -Format says otherwise' {
        # An EPAC definition Bylaw built, which passes EPAC's checks (BYL4xxx).
        $epac = [System.IO.File]::ReadAllText((Join-Path $RepositoryRoot 'tests/Golden/effects/golden-denyaction-parameter.json'))
        $project = New-TestProject @{ 'epac.json' = $epac; 'plain.json' = Get-TestJsonPolicy -Name 'plain' }
        Test-Bylaw -Path (Join-Path $project 'epac.json') | Should -BeNullOrEmpty
        Test-Bylaw -Path (Join-Path $project 'plain.json') | Should -BeNullOrEmpty
        @(Test-Bylaw -Path (Join-Path $project 'plain.json') -Format Epac).Code | Should -Contain 'BYL4001'
    }

    It 'suppresses a JSON definition''s diagnostics with bylaw.json''s suppress' {
        $project = New-TestProject @{
            'warned.json' = Get-TestJsonPolicy -Name 'warned' -Parameters '"spare": { "type": "String", "defaultValue": "x" }'
            'bylaw.json'  = '{ "languageVersion": "1.0", "suppress": { "BYL3029": "kept for assignments" } }'
        }
        Test-Bylaw -Path (Join-Path $project 'warned.json') | Should -BeNullOrEmpty
        $hidden = @(Test-Bylaw -Path (Join-Path $project 'warned.json') -IncludeSuppressed)
        @($hidden.Code) | Should -Be @('BYL3029')
        $hidden[0].File | Should -BeExactly (Join-Path $project 'warned.json')
        $hidden[0].Suppressed | Should -BeTrue
    }

    It 'checks a policy rule on its own, without the warnings its stand-ins would get' {
        $project = New-TestProject @{ 'rule.json' = '{ "if": { "field": "Microsoft.Storage/storageAccounts/publicNetworkAccez", "notEquals": "Disabled" }, "then": { "effect": "deny" } }' }
        $found = @(Test-Bylaw -Path (Join-Path $project 'rule.json'))
        @($found.Code) | Should -Contain 'BYL2001'
        @($found.Code) | Should -Not -Contain 'BYL3040'
    }

    It 'leaves no converted files behind' {
        $before = @(Get-ChildItem -LiteralPath ([System.IO.Path]::GetTempPath()) -Directory -Filter 'bylaw-check-*' -ErrorAction SilentlyContinue).Count
        $null = Test-Bylaw -Path (Join-Path $JsonProject 'defs') -IncludeJson
        @(Get-ChildItem -LiteralPath ([System.IO.Path]::GetTempPath()) -Directory -Filter 'bylaw-check-*' -ErrorAction SilentlyContinue).Count | Should -Be $before
    }
}
