# The VS Code extension's snippets (ADR-0060), in editors/vscode/snippets/bylaw.json. What they
# insert must be true of this version of Bylaw: each one, with its placeholders at their defaults,
# compiles in restricted mode with no errors or warnings, as the Agent Skill's patterns do.
#
# A snippet that is a whole Policy or Initiative is compiled as it is. One that goes inside a block
# is compiled in its host below, a small file with {{SNIPPET}} where it goes. A new snippet needs a
# host, or a test fails.
#
# The behaviour test snippets, bylaw-test and those starting bylaw-test-, are Pester, not policies:
# each is run with Pester in its host, against a policy another snippet inserts, and must pass.

BeforeDiscovery {
    function script:Get-Snippet {
        $file = Get-Content -LiteralPath (Join-Path $PSScriptRoot '../../editors/vscode/snippets/bylaw.json') -Raw | ConvertFrom-Json -AsHashtable
        foreach ($name in $file.Keys) {
            @{ Name = $name; Prefix = $file[$name]['prefix']; Body = @($file[$name]['body']) -join "`n"; Description = $file[$name]['description'] }
        }
    }
    $script:Snippets = @(Get-Snippet)
    $script:PolicySnippets = @($Snippets | Where-Object { $_.Prefix -notmatch '^bylaw-test(-|$)' })
    $script:TestSnippets = @($Snippets | Where-Object { $_.Prefix -match '^bylaw-test(-|$)' })
}

BeforeAll {
    Set-StrictMode -Version Latest
    . (Join-Path $PSScriptRoot '../Helpers/BylawTestHelpers.ps1')
    $script:Snippets = @(Get-Snippet)
    $script:RepositoryRoot = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
    $script:Module = Import-Module -Name (Join-Path $RepositoryRoot 'src/Bylaw.psd1') -Force -PassThru
    $script:Data = Join-Path $RepositoryRoot 'src/Data'

    # Where each snippet that isn't a whole file goes.
    $script:Hosts = @{
        'Properties'       = "Policy 'snippet-test' {`n{{SNIPPET}}`nResource 'Microsoft.Storage/storageAccounts' {`nRequire 'Public network access is disabled' {`nField publicNetworkAccess | Must -Be 'Disabled'`n}`n}`nEffect Audit`n}"
        'Parameter'        = "Policy 'snippet-test' {`nProperties @{ DisplayName = 'Snippet test'; Mode = 'Indexed' }`n{{SNIPPET}}`nResource * {`nRequire 'The location is allowed' {`nField location | Must -BeIn (Param AllowedLocations)`n}`n}`nEffect Audit`n}"
        'Effect parameter' = "Policy 'snippet-test' {`nProperties @{ DisplayName = 'Snippet test'; Mode = 'Indexed' }`n{{SNIPPET}}`nResource 'Microsoft.Storage/storageAccounts' {`nRequire 'Public network access is disabled' {`nField publicNetworkAccess | Must -Be 'Disabled'`n}`n}`nEffect (Param Effect)`n}"
        'Resource'         = "Policy 'snippet-test' {`nProperties @{ DisplayName = 'Snippet test'; Mode = 'Indexed' }`n{{SNIPPET}}`nEffect Audit`n}"
        'When'             = "Policy 'snippet-test' {`nProperties @{ DisplayName = 'Snippet test'; Mode = 'Indexed' }`nResource 'Microsoft.Storage/storageAccounts' {`n{{SNIPPET}}`nRequire 'TLS 1.2 or later' {`nField minimumTlsVersion | Must -Be 'TLS1_2'`n}`n}`nEffect Audit`n}"
        'Require'          = "Policy 'snippet-test' {`nProperties @{ DisplayName = 'Snippet test'; Mode = 'Indexed' }`nResource 'Microsoft.Storage/storageAccounts' {`n{{SNIPPET}}`n}`nEffect Audit`n}"
        'Field'            = "Policy 'snippet-test' {`nProperties @{ DisplayName = 'Snippet test'; Mode = 'Indexed' }`nResource 'Microsoft.Storage/storageAccounts' {`nRequire 'The field is right' {`n{{SNIPPET}}`n}`n}`nEffect Audit`n}"
        'Tag'              = "Policy 'snippet-test' {`nProperties @{ DisplayName = 'Snippet test'; Mode = 'Indexed' }`nResource * {`nRequire 'The tag is present' {`n{{SNIPPET}}`n}`n}`nEffect Audit`n}"
        'AnyOf'            = "Policy 'snippet-test' {`nProperties @{ DisplayName = 'Snippet test'; Mode = 'Indexed' }`nResource 'Microsoft.Storage/storageAccounts' {`nRequire 'Not open to every network' {`n{{SNIPPET}}`n}`n}`nEffect Audit`n}"
        'AllOf'            = "Policy 'snippet-test' {`nProperties @{ DisplayName = 'Snippet test'; Mode = 'Indexed' }`nResource 'Microsoft.Storage/storageAccounts' {`nRequire 'Not open to every network' {`nAnyOf {`nField publicNetworkAccess | Must -Be 'Disabled'`n{{SNIPPET}}`n}`n}`n}`nEffect Audit`n}"
        'Each'             = "Policy 'snippet-test' {`nProperties @{ DisplayName = 'Snippet test'; Mode = 'All' }`nResource 'Microsoft.Network/networkSecurityGroups' {`nRequire 'No inbound rule from the internet' {`n{{SNIPPET}}`n}`n}`nEffect Audit`n}`nPolicy 'snippet-test-rules' {`nProperties @{ DisplayName = 'Snippet test rules'; Mode = 'All' }`nResource 'Microsoft.Network/networkSecurityGroups/securityRules' {`nWhen {`nField direction | Must -Be 'Inbound'`n}`nRequire 'Not from the internet' {`nField sourceAddressPrefix | Must -Not -BeIn '*', 'Internet' -IfPresent`n}`n}`nEffect Audit`n}"
        'Count'            = "Policy 'snippet-test' {`nProperties @{ DisplayName = 'Snippet test'; Mode = 'Indexed' }`nResource 'Microsoft.Storage/storageAccounts' {`nRequire 'Few IP address ranges are allowed' {`n{{SNIPPET}}`n}`n}`nEffect Audit`n}"
        'Caller'           = "Policy 'snippet-test' {`nProperties @{ DisplayName = 'Snippet test'; Mode = 'Indexed' }`nParameter AllowedClientApps -Type Array -DisplayName 'Allowed client apps'`nResource 'Microsoft.Storage/storageAccounts' {`nRequire 'An allowed app makes the request' {`n{{SNIPPET}}`n}`n}`nEffect Deny`n}"
        'Effect'           = "Policy 'snippet-test' {`nProperties @{ DisplayName = 'Snippet test'; Mode = 'Indexed' }`nResource 'Microsoft.Storage/storageAccounts' {`nRequire 'Public network access is disabled' {`nField publicNetworkAccess | Must -Be 'Disabled'`n}`n}`n{{SNIPPET}}`n}"
        'Modify'           = "Policy 'snippet-test' {`nProperties @{ DisplayName = 'Snippet test'; Mode = 'Indexed' }`nResource * {`nRequire 'The environment tag is Production' {`nTag Environment | Must -Be 'Production'`n}`n}`n{{SNIPPET}}`n}"
        'AuditIfNotExists' = "Policy 'snippet-test' {`nProperties @{ DisplayName = 'Snippet test'; Mode = 'Indexed' }`nResource 'Microsoft.Compute/virtualMachines'`n{{SNIPPET}}`n}"
        'PolicyDefinition' = "Initiative 'snippet-test' {`nProperties @{ DisplayName = 'Snippet test' }`n{{SNIPPET}}`n}"
        'DefinitionGroup'  = "Initiative 'snippet-test' {`nProperties @{ DisplayName = 'Snippet test' }`n{{SNIPPET}}`nPolicyDefinition -Id '/providers/Microsoft.Authorization/policyDefinitions/404c3081-a854-4457-ae30-26a93ef643f9' -ReferenceId 'secure-transfer' -Group 'control-1'`n}"
    }

    # The template the DeployIfNotExists snippet's default -TemplateFile names.
    $script:Template = '{ "$schema": "https://schema.management.azure.com/schemas/2019-04-01/deploymentTemplate.json#", "contentVersion": "1.0.0.0", "parameters": { "resourceName": { "type": "string" } }, "resources": [] }'

    function script:Expand-Snippet([string] $Body) {
        # What the snippet inserts when every placeholder keeps its default: ${1:text} is the text,
        # ${1|a,b|} the first choice, a variable such as ${TM_FILENAME_BASE} the test's name, and a
        # mirrored $1 or ${1} its placeholder's default. \$ is a literal $.
        $text = $Body.Replace('\$', [string][char] 0xE000).Replace('\}', [string][char] 0xE001)
        $text = [regex]::Replace($text, '\$\{[A-Z_]+(/[^/]*/[^/]*/[a-z]*)?\}', 'snippet-test')
        $defaults = @{}
        do {
            $before = $text
            $text = [regex]::Replace($text, '\$\{(\d+):([^${}]*)\}', { param($m) $defaults[$m.Groups[1].Value] = $m.Groups[2].Value; $m.Groups[2].Value })
            $text = [regex]::Replace($text, '\$\{(\d+)\|([^,|]*)[^|]*\|\}', { param($m) $defaults[$m.Groups[1].Value] = $m.Groups[2].Value; $m.Groups[2].Value })
        } while ($text -ne $before)
        $text = [regex]::Replace($text, '\$\{(\d+)\}|\$(\d+)', { param($m) $n = $m.Groups[1].Value + $m.Groups[2].Value; if ($defaults.ContainsKey($n)) { $defaults[$n] } else { '' } })
        $text.Replace([string][char] 0xE000, '$').Replace([string][char] 0xE001, '}')
    }
}

AfterAll {
    Remove-Module -Name Bylaw -Force -ErrorAction SilentlyContinue
}

Describe 'The VS Code extension''s snippets' {
    It 'has snippets' {
        $Snippets.Count | Should -BeGreaterThan 10
    }

    It '<Name> has a bylaw- prefix and a description' -ForEach $Snippets {
        # The snippets are offered in every PowerShell file, so the prefix keeps them out of the way.
        $Prefix | Should -Match '^bylaw-[a-z-]+$'
        $Description | Should -Not -BeNullOrEmpty
    }

    It 'gives each snippet its own prefix' {
        @($Snippets.Prefix | Sort-Object -Unique).Count | Should -Be $Snippets.Count
    }

    It '<Name> leaves no snippet syntax behind when expanded' -ForEach $Snippets {
        Expand-Snippet $Body | Should -Not -Match '\$\{|\$\d'
    }

    It '<Name> uses only Bylaw''s keywords' -ForEach $PolicySnippets {
        $keywords = @('Policy', 'Initiative') + @(& $Module { $script:BylawKeywordNames })
        $ast = [System.Management.Automation.Language.Parser]::ParseInput((Expand-Snippet $Body), [ref] $null, [ref] $null)
        $commands = @($ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.CommandAst] }, $true) | ForEach-Object { $_.GetCommandName() })
        foreach ($command in $commands) {
            $keywords | Should -Contain $command -Because "$Name uses $command"
        }
    }

    It '<Name> compiles in restricted mode, with no errors or warnings' -ForEach $PolicySnippets {
        $code = Expand-Snippet $Body
        if ($code -notmatch '^(Policy|Initiative) ') {
            $Hosts.ContainsKey($Name) | Should -BeTrue -Because "$Name goes inside a block, so it needs a host in this test"
            $code = $Hosts[$Name].Replace('{{SNIPPET}}', $code)
        }
        $folder = Join-Path $TestDrive ($Name -replace '\W', '-')
        $null = New-Item -ItemType Directory -Path (Join-Path $folder 'templates') -Force
        Set-Content -LiteralPath (Join-Path $folder 'templates/deploy.json') -Value $Template -Encoding utf8NoBOM
        $path = Join-Path $folder 'snippet-test.bylaw.ps1'
        Set-Content -LiteralPath $path -Value $code -Encoding utf8NoBOM
        $result = @(Build-Bylaw -Path $path -Restricted -WarningsAsErrors -PassThru -AliasCachePath (Join-Path $Data 'aliases.json') -RoleCachePath (Join-Path $Data 'roles.json') -InformationAction Ignore -ErrorAction Stop -WarningAction SilentlyContinue)
        $result.Count | Should -BeGreaterThan 0
        @($result | ForEach-Object { $_.Warnings }) | Should -BeNullOrEmpty
    }
}

Describe 'The VS Code extension''s behaviour test snippets' {
    BeforeAll {
        # Each test snippet's host, with {{SNIPPET}} where it goes, and the snippet whose policy it
        # tests, written beside it as snippet-test.bylaw.ps1.
        $before = "BeforeAll {`n    Import-Module Bylaw -Force`n    `$script:Policy = Build-Bylaw (Join-Path `$PSScriptRoot 'snippet-test.bylaw.ps1') -PassThru`n}`n"
        $script:TestHosts = @{
            'Behaviour test file'              = @{ Policy = 'Policy'; Text = '{{SNIPPET}}' }
            'Behaviour test: complies'         = @{ Policy = 'Policy'; Text = "$before`nDescribe 'snippet' {`n{{SNIPPET}}`n}" }
            'Behaviour test: violates'         = @{ Policy = 'Policy'; Text = "$before`nDescribe 'snippet' {`n{{SNIPPET}}`n}" }
            'Behaviour test: doesn''t apply'   = @{ Policy = 'Policy'; Text = "$before`nDescribe 'snippet' {`n{{SNIPPET}}`n}" }
            'Behaviour test: related resource' = @{ Policy = 'Policy with AuditIfNotExists'; Text = "$before`nDescribe 'snippet' {`n{{SNIPPET}}`n}" }
            'Behaviour test: remediated'       = @{ Policy = 'Policy with Modify'; Text = "$before`nDescribe 'snippet' {`n{{SNIPPET}}`n}" }
            'Test-BylawCompliance'             = @{ Policy = 'Policy'; Text = "$before`nDescribe 'snippet' {`nIt 'gives the result' {`n{{SNIPPET}}`n}`n}" }
        }

        # Every test snippet in its host, each in a folder with its policy, run at once.
        $script:TestFolders = @{}
        $import = "Import-Module '$((Join-Path $RepositoryRoot 'src/Bylaw.psd1').Replace("'", "''"))' -Force"
        $root = Join-Path $TestDrive 'test-snippets'
        foreach ($snippet in $Snippets | Where-Object { $_.Prefix -match '^bylaw-test(-|$)' -and $TestHosts.ContainsKey($_.Name) }) {
            $testHost = $TestHosts[$snippet.Name]
            $folder = Join-Path $root ($snippet.Name -replace '\W', '-')
            $null = New-Item -ItemType Directory -Path $folder -Force
            $TestFolders[$snippet.Name] = $folder
            $policy = $Snippets | Where-Object Name -EQ $testHost.Policy
            Set-Content -LiteralPath (Join-Path $folder 'snippet-test.bylaw.ps1') -Value (Expand-Snippet $policy.Body) -Encoding utf8NoBOM
            # The tests import this commit's module, where a user's import Bylaw.
            $text = $testHost.Text.Replace('{{SNIPPET}}', (Expand-Snippet $snippet.Body)).Replace('Import-Module Bylaw -Force', $import)
            Set-Content -LiteralPath (Join-Path $folder 'snippet-test.Tests.ps1') -Value $text -Encoding utf8NoBOM
        }
        $script:TestRun = @(Invoke-BylawTestPester -Path $root)
    }

    It 'has behaviour test snippets' {
        $TestSnippets.Count | Should -BeGreaterOrEqual 5
    }

    It '<Name> uses only Pester''s commands, Bylaw''s and its own' -ForEach $TestSnippets {
        $allowed = 'BeforeAll', 'Describe', 'It', 'Should', 'Import-Module', 'Join-Path', 'Build-Bylaw', 'Test-BylawCompliance'
        $errors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseInput((Expand-Snippet $Body), [ref] $null, [ref] $errors)
        $errors | Should -BeNullOrEmpty
        $own = @($ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true) | ForEach-Object { $_.Name -replace '^script:', '' })
        $commands = @($ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.CommandAst] }, $true) | ForEach-Object { $_.GetCommandName() })
        foreach ($command in $commands) {
            @($allowed) + $own | Should -Contain $command -Because "$Name uses $command"
        }
    }

    It '<Name> passes, with Pester, against the policy its host tests' -ForEach $TestSnippets {
        $TestHosts.ContainsKey($Name) | Should -BeTrue -Because "$Name needs a host in this test"
        $file = Join-Path $TestFolders[$Name] 'snippet-test.Tests.ps1'
        $run = @($TestRun | Where-Object { $_.File -eq $file })
        $run.Count | Should -BeGreaterThan 0 -Because "$Name's tests should run"
        foreach ($test in $run) {
            $test.Result | Should -Be 'Passed' -Because "$($test.Name) failed: $($test.Message)"
        }
    }
}

Describe 'The VS Code extension''s manifest and readme' {
    BeforeAll {
        $script:Extension = Join-Path $RepositoryRoot 'editors/vscode'
        $script:Manifest = Get-Content -LiteralPath (Join-Path $Extension 'package.json') -Raw | ConvertFrom-Json -AsHashtable
    }

    It 'contributes the snippets file, for PowerShell' {
        $contributed = @($Manifest['contributes']['snippets'])
        $contributed.Count | Should -Be 1
        $contributed[0]['language'] | Should -BeExactly 'powershell'
        Join-Path $Extension $contributed[0]['path'] | Should -Exist
    }

    It 'has the files the Marketplace shows' {
        Join-Path $Extension $Manifest['icon'] | Should -Exist
        foreach ($file in 'README.md', 'CHANGELOG.md', 'LICENSE') {
            Join-Path $Extension $file | Should -Exist
        }
    }

    It 'has the changelog''s version, as a vscode-v tag will' {
        $Manifest['version'] | Should -Match '^\d+\.\d+\.\d+$'
        [System.IO.File]::ReadAllText((Join-Path $Extension 'CHANGELOG.md')) | Should -Match ('## (Unreleased: )?' + [regex]::Escape($Manifest['version']) + '\b')
    }

    It 'lists every snippet in the readme' {
        $readme = [System.IO.File]::ReadAllText((Join-Path $Extension 'README.md'))
        foreach ($snippet in $Snippets) {
            $readme | Should -Match ('`' + [regex]::Escape($snippet.Prefix) + '`') -Because "README.md should list $($snippet.Prefix)"
        }
    }
}

Describe 'The VS Code extension''s keyword grammar' {
    # A grammar injected into PowerShell's, so Bylaw's keywords are coloured without the PowerShell
    # extension's session. Its pattern is an Oniguruma expression that .NET runs the same way.
    BeforeAll {
        $grammar = Get-Content -LiteralPath (Join-Path $RepositoryRoot 'editors/vscode/syntaxes/bylaw.injection.json') -Raw | ConvertFrom-Json -AsHashtable
        $script:Pattern = $grammar['repository']['keyword']['match']
        $script:KeywordRegex = [regex]::new($Pattern, [System.Text.RegularExpressions.RegexOptions]::Multiline)
        $script:AllKeywords = @('Policy', 'Initiative') + @(& $Module { $script:BylawKeywordNames })

        function script:Get-ColouredKeyword([string] $Line) {
            @($KeywordRegex.Matches($Line) | ForEach-Object { $_.Groups[1].Value })
        }
    }

    It 'is injected into PowerShell, outside strings and comments' {
        $grammar = Get-Content -LiteralPath (Join-Path $RepositoryRoot 'editors/vscode/syntaxes/bylaw.injection.json') -Raw | ConvertFrom-Json -AsHashtable
        $grammar['injectionSelector'] | Should -BeExactly 'L:source.powershell -string -comment'
        $Manifest = Get-Content -LiteralPath (Join-Path $RepositoryRoot 'editors/vscode/package.json') -Raw | ConvertFrom-Json -AsHashtable
        $contributed = @($Manifest['contributes']['grammars'])
        $contributed.Count | Should -Be 1
        $contributed[0]['scopeName'] | Should -BeExactly $grammar['scopeName']
        $contributed[0]['injectTo'] | Should -Be @('source.powershell')
        Join-Path $RepositoryRoot "editors/vscode/$($contributed[0]['path'])" | Should -Exist
    }

    It 'colours exactly Bylaw''s keywords' {
        $list = [regex]::Match($Pattern, '\\s\*\((?<list>.*)\)\(\?!\[').Groups['list'].Value
        $listed = @($list -replace '\(\?=[^)]*\)', '' -split '\|')
        @($listed | Sort-Object) | Should -Be @($AllKeywords | Sort-Object)
    }

    It 'colours <_> at the start of a line' -ForEach @('Policy', 'Initiative', 'Properties', 'Parameter', 'Resource', 'When', 'Require', 'Each', 'AnyOf', 'AllOf', 'Field', 'Element', 'Tag', 'ResourceGroupTag', 'Must', 'Effect', 'Param', 'Arm', 'Modify', 'AddOrReplace', 'Add', 'Remove', 'DenyAction', 'Manual', 'Append', 'AuditIfNotExists', 'DeployIfNotExists', 'Deployment', 'KeyVaultSecret', 'Count', 'Current', 'PolicyDefinition', 'DefinitionGroup', 'Condition', 'Kubernetes', 'AddToNetworkGroup', 'Caller') {
        Get-ColouredKeyword "    $_ Name" | Should -Be @($_)
    }

    It 'colours a keyword after <Case>' -ForEach @(
        @{ Case = 'a pipe'; Line = "Field location | Must -BeIn (Param AllowedLocations)"; Expected = @('Field', 'Must', 'Param') }
        @{ Case = 'a brace'; Line = "AnyOf { Field kind | Must -Be 'StorageV2' }"; Expected = @('AnyOf', 'Field', 'Must') }
        @{ Case = 'an equals sign'; Line = "vaultName = Arm `"[field('name')]`""; Expected = @('Arm') }
        @{ Case = 'a parenthesis, nested'; Line = "Tag (Param TagName) | Add (ResourceGroupTag (Param TagName))"; Expected = @('Tag', 'Param', 'Add', 'ResourceGroupTag', 'Param') }
    ) {
        Get-ColouredKeyword $Line | Should -Be $Expected
    }

    It 'leaves ordinary PowerShell alone: <Line>' -ForEach @(
        @{ Line = 'Add-Type -AssemblyName System.Drawing' }
        @{ Line = 'Remove-Item -Path ./out -Recurse' }
        @{ Line = 'param(' }
        @{ Line = 'Param (' }
        @{ Line = '    [Parameter(Mandatory)] [string] $Path' }
        @{ Line = '    Effect = 1' }
        @{ Line = '$Field | Select-Object Name' }
        @{ Line = 'Get-Thing -Tag x' }
        @{ Line = 'Write-Output Policy' }
        @{ Line = 'policy x' }
    ) {
        Get-ColouredKeyword $Line | Should -BeNullOrEmpty
    }

    It 'colours every keyword in <Name>' -ForEach $PolicySnippets {
        $code = Expand-Snippet $Body
        $lines = $code -split "`n"
        $ast = [System.Management.Automation.Language.Parser]::ParseInput($code, [ref] $null, [ref] $null)
        $commands = @($ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.CommandAst] }, $true) | Where-Object { $_.GetCommandName() -in $AllKeywords })
        $commands.Count | Should -BeGreaterThan 0
        foreach ($command in $commands) {
            $name = $command.CommandElements[0].Extent
            $line = $lines[$name.StartLineNumber - 1]
            $found = @($KeywordRegex.Matches($line) | Where-Object { $_.Groups[1].Index -eq ($name.StartColumnNumber - 1) })
            $found.Count | Should -Be 1 -Because "$($name.Text) on line $($name.StartLineNumber) of $Name should be coloured: $line"
        }
    }
}

Describe 'Expand-Snippet' {
    It 'takes each placeholder''s default, the first choice, and mirrors a tab stop' {
        Expand-Snippet 'Parameter ${1:TagName} -Type ${2|String,Array|}; Tag (Param ${1}) | Must -Be \$true$0' | Should -BeExactly 'Parameter TagName -Type String; Tag (Param TagName) | Must -Be $true'
    }

    It 'gives a variable, and a placeholder around one, the test''s name' {
        Expand-Snippet "Policy '`${1:`${TM_FILENAME_BASE/\.bylaw$//}}' { }" | Should -BeExactly "Policy 'snippet-test' { }"
    }
}
