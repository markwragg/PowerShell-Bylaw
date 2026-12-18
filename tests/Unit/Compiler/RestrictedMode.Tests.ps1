# Restricted mode (ADR-0047): the allowlist check before a file runs, file reads under the project
# root, the nesting limit, and the compile runspace's private commands.

BeforeAll {
    Import-Module -Name (Join-Path $PSScriptRoot '../../../src/Bylaw.psd1') -Force
    $PSDefaultParameterValues['Build-Bylaw:InformationAction'] = 'Ignore'

    $script:Data = InModuleScope Bylaw {
        @{
            Snapshot = Read-BylawAliasSnapshotData -Path (Resolve-BylawAliasSnapshotPath -AliasCachePath $null -SettingsAliasCache $null)
            Roles    = Read-BylawRoleMapData -Path (Resolve-BylawRoleMapPath -RoleCachePath $null -SettingsRoleCache $null)
        }
    }

    function script:New-TestFolder {
        # A folder in TestDrive with the given files: @{ 'relative/path' = 'content' }.
        param([hashtable] $Files = @{})
        $root = Join-Path $TestDrive ([guid]::NewGuid().ToString('n').Substring(0, 8))
        $null = New-Item -ItemType Directory -Force -Path (Join-Path $root '.git')
        foreach ($relative in $Files.Keys) {
            $path = Join-Path $root $relative
            $null = New-Item -ItemType Directory -Force -Path (Split-Path $path)
            [System.IO.File]::WriteAllText($path, $Files[$relative])
        }
        $root
    }

    function script:Invoke-RestrictedCompile {
        # Compiles one file as Build-Bylaw does, in its own runspace: restricted, with -Root as its
        # project root, unless -Unrestricted. Returns the file's result: Diagnostics and Policies.
        param([Parameter(Mandatory)] [string] $File, [string] $Root, [switch] $Unrestricted)
        $restriction = @{}
        if (-not $Unrestricted) {
            $restriction.ProjectRoot = [string[]] @($(if ($Root) { $Root } else { Split-Path $File }))
        }
        InModuleScope Bylaw -Parameters @{ File = $File; Data = $Data; Restriction = $restriction } {
            param($File, $Data, $Restriction)
            Invoke-BylawFileInRunspace -File $File -SnapshotData $Data.Snapshot -RoleData $Data.Roles -Format PlainJson @Restriction
        }
    }

    function script:Get-AllDiagnostic {
        # Every diagnostic in a file's result, the file's and its policies', safe under strict mode.
        param([Parameter(Mandatory)] $Result)
        @($Result.Diagnostics)
        foreach ($policy in @($Result.Policies)) { @($policy.Diagnostics) }
    }

    function script:Format-TestPolicy {
        # A valid policy, with Body as its Resource block's contents.
        param([string] $Name = 'test-policy', [string] $Body = "Require 'r' { Field publicNetworkAccess | Must -Be 'Disabled' }")
        @"
Policy '$Name' {
    Properties @{ DisplayName = 'Test policy'; Category = 'Storage'; Version = '1.0.0' }
    Resource 'Microsoft.Storage/storageAccounts' {
        $Body
    }
    Effect Deny
}
"@
    }
}

AfterAll {
    Remove-Module -Name Bylaw -Force -ErrorAction SilentlyContinue
}

Describe 'Restricted mode: what a file may contain' {
    It 'refuses <Case> with BYL1068 at its line, and runs nothing in the file' -ForEach @(
        @{ Case = 'a function definition'; Code = 'function Get-Value { ''x'' }'; Message = '*a function definition*' }
        @{ Case = 'a class'; Code = 'class Thing { }'; Message = '*a class or enum definition*' }
        @{ Case = 'a using statement'; Code = 'using namespace System.IO'; Message = '*a using statement*' }
        @{ Case = 'a param block'; Code = 'param($Value)'; Message = '*a param block*' }
        @{ Case = '#requires'; Code = '#requires -Modules Bylaw'; Message = '*#requires*' }
        @{ Case = 'if'; Code = 'if ($true) { }'; Message = '*an if statement*' }
        @{ Case = 'foreach'; Code = 'foreach ($item in 1, 2) { }'; Message = '*a foreach loop*' }
        @{ Case = 'while'; Code = 'while ($false) { }'; Message = '*a while loop*' }
        @{ Case = 'switch'; Code = 'switch (1) { 1 { } }'; Message = '*a switch statement*' }
        @{ Case = 'try'; Code = 'try { } catch { }'; Message = '*a try statement*' }
        @{ Case = 'trap'; Code = 'trap { continue }'; Message = '*a trap statement*' }
        @{ Case = 'a command that isn''t a keyword'; Code = 'Get-ChildItem'; Message = '*the command Get-ChildItem, which isn''t a Bylaw keyword*' }
        @{ Case = 'a module-qualified keyword'; Code = 'Bylaw\Policy ''x'' { }'; Message = '*the command Bylaw\Policy*' }
        @{ Case = 'a call with &'; Code = '& ''Policy'' ''x'' { }'; Message = '*a call with &*' }
        @{ Case = 'dot-sourcing'; Code = '. ./helpers.ps1'; Message = '*dot-sourcing*' }
        @{ Case = 'a method call'; Code = '$exists = [System.IO.File]::Exists(''x'')'; Message = '*a method call*' }
        @{ Case = 'member access'; Code = '$length = ''abc''.Length'; Message = '*member access*' }
        @{ Case = 'a cast'; Code = '$number = [int] ''1'''; Message = '*a cast to `[int`]*' }
        @{ Case = 'a type literal'; Code = '$type = [System.IO.File]'; Message = '*a type literal*' }
        @{ Case = 'an operator'; Code = '$sum = 1 + 1'; Message = '*the operator +*' }
        @{ Case = 'a string that expands'; Code = '$text = "$(1)"'; Message = '*a string that expands*' }
        @{ Case = 'a subexpression'; Code = '$value = $(1)'; Message = '*a subexpression*' }
        @{ Case = 'indexing'; Code = '$first = @(1, 2)[0]'; Message = '*indexing*' }
        @{ Case = 'an unassigned variable'; Code = '$copy = $HOME'; Message = '*the variable $HOME, which isn''t assigned earlier*' }
        @{ Case = 'an environment variable'; Code = '$copy = $env:PATH'; Message = '*the variable $env:PATH, which has a scope or drive*' }
        @{ Case = 'a scoped assignment'; Code = '$global:Leak = 1'; Message = '*an assignment to anything but a plain variable*' }
        @{ Case = 'a preference variable'; Code = '$ErrorActionPreference = ''Continue'''; Message = '*$ErrorActionPreference, which PowerShell uses itself*' }
        @{ Case = 'default parameter values'; Code = '$PSDefaultParameterValues = @{}'; Message = '*$PSDefaultParameterValues, which PowerShell uses itself*' }
        @{ Case = 'a value on its own'; Code = '''text'''; Message = '*a value on its own*' }
        @{ Case = 'a value piped to a keyword'; Code = '''x'' | Policy'; Message = '*a value piped to a keyword*' }
        @{ Case = '&&'; Code = 'Policy ''a'' { } && Policy ''b'' { }'; Message = '*&& or ||*' }
        @{ Case = 'a hashtable key that is computed'; Code = '$table = @{ (Get-Date) = 1 }'; Message = '*a hashtable key*' }
    ) {
        $marker = Join-Path $TestDrive "$([guid]::NewGuid().ToString('n')).txt"
        # The policy comes first, so it would be collected if any of the file ran.
        $text = "# A restricted file`n$Code`n$(Format-TestPolicy)`nPolicy 'marker' { [System.IO.File]::WriteAllText('$marker', 'ran') }"
        $root = New-TestFolder @{ 'test.bylaw.ps1' = $text }
        $result = Invoke-RestrictedCompile -File (Join-Path $root 'test.bylaw.ps1')

        $refusal = @($result.Diagnostics | Where-Object Code -EQ 'BYL1068')
        $refusal.Count | Should -BeGreaterThan 1 -Because ($result.Diagnostics -join '; ')
        $refusal[0].Location.Line | Should -Be 2
        $refusal[0].Message | Should -BeLike $Message
        @($result.Policies).Count | Should -Be 0
        Test-Path -LiteralPath $marker | Should -BeFalse
    }

    It 'refuses <Case> inside a script block, at its line' -ForEach @(
        @{ Case = 'a command'; Body = 'Get-Date'; Message = '*the command Get-Date*' }
        @{ Case = 'redirection'; Body = "Require 'r' { Field a | Must -Be 'b' > out.txt }"; Message = '*redirection*' }
        @{ Case = 'splatting'; Body = "Require 'r' { Field @options }"; Message = '*splatting*' }
    ) {
        $root = New-TestFolder @{ 'test.bylaw.ps1' = "`$options = @{}`n" + (Format-TestPolicy -Body $Body) }
        $result = Invoke-RestrictedCompile -File (Join-Path $root 'test.bylaw.ps1')

        $refusal = @($result.Diagnostics | Where-Object Code -EQ 'BYL1068')
        $refusal.Count | Should -Be 1 -Because ($result.Diagnostics -join '; ')
        $refusal[0].Location.Line | Should -Be 5
        $refusal[0].Message | Should -BeLike $Message
    }

    It 'compiles keywords, literals, hashtables, arrays and variables assigned those as without restricted mode' {
        $text = @(
            '# Every form restricted mode allows.'
            '$kinds = ''StorageV2'', "BlobStorage"'
            '$single = , ''Standard_LRS'''
            '$properties = [ordered]@{ DisplayName = ''Allowed forms''; Category = ''Storage''; Version = ''1.0.0'' }'
            '$sizes = @(-1, 10, @'''
            'text'
            '''@)'
            'Policy ''allowed-forms'' {'
            '    Properties $properties'
            '    Parameter Effect -AllowedValues @(''Audit'', ''Deny'') -Default Audit'
            '    Parameter Sizes -Type Array -Default $sizes'
            '    Resource ''Microsoft.Storage/storageAccounts'' {'
            '        When { Field kind | Must -BeIn $kinds }'
            '        Require ''Secure transfer'' {'
            '            Field supportsHttpsTrafficOnly | Must -Be:$true'
            '            Field sku.name | Must -Not -BeIn $single'
            '        }'
            '    }'
            '    Effect (Param Effect)'
            '}'
        ) -join "`n"
        $root = New-TestFolder @{ 'test.bylaw.ps1' = $text }
        $file = Join-Path $root 'test.bylaw.ps1'
        $restricted = Invoke-RestrictedCompile -File $file
        $full = Invoke-RestrictedCompile -File $file -Unrestricted

        @($restricted.Diagnostics | Where-Object { $_.Severity -eq 'Error' }) | Should -BeNullOrEmpty
        @(Get-AllDiagnostic $restricted | Where-Object { $_.Severity -eq 'Error' }) | Should -BeNullOrEmpty -Because (@(Get-AllDiagnostic $restricted) -join '; ')
        $restricted.Policies[0].Text | Should -Not -BeNullOrEmpty
        $restricted.Policies[0].Text | Should -BeExactly $full.Policies[0].Text
    }

    It 'reports a parse error as without restricted mode, and runs nothing' {
        $root = New-TestFolder @{ 'test.bylaw.ps1' = "Policy 'x' {`n    Properties @{ DisplayName = 'x' }" }
        $result = Invoke-RestrictedCompile -File (Join-Path $root 'test.bylaw.ps1')

        @(Get-AllDiagnostic $result | ForEach-Object { $_.Code }) | Should -Contain 'BYL5010'
        @(Get-AllDiagnostic $result | ForEach-Object { $_.Code }) | Should -Not -Contain 'BYL1068'
    }

    It 'keeps the file and line of an error raised while the checked file runs' {
        $root = New-TestFolder @{ 'test.bylaw.ps1' = Format-TestPolicy -Body "Require 'r' { Field a -Bogus | Must -Be 'b' }" }
        $file = Join-Path $root 'test.bylaw.ps1'
        $result = Invoke-RestrictedCompile -File $file

        $located = @(Get-AllDiagnostic $result | Where-Object { $_.Location.Line -eq 4 })
        $located.Count | Should -BeGreaterThan 0 -Because (@(Get-AllDiagnostic $result) -join '; ')
        $located[0].Location.File | Should -Be $file
    }

    It 'refuses nesting deeper than the limit with BYL1069, once' {
        $depth = 70
        $value = ('@{ a = ' * $depth) + '1' + (' }' * $depth)
        $root = New-TestFolder @{ 'test.bylaw.ps1' = "`$deep = $value`n$(Format-TestPolicy)" }
        $result = Invoke-RestrictedCompile -File (Join-Path $root 'test.bylaw.ps1')

        @($result.Diagnostics | Where-Object Code -EQ 'BYL1069').Count | Should -Be 1
        @($result.Policies).Count | Should -Be 0
    }
}

Describe 'Restricted mode: files keywords read' {
    BeforeAll {
        $script:Template = '{ "$schema": "https://schema.management.azure.com/schemas/2019-04-01/deploymentTemplate.json#", "contentVersion": "1.0.0.0", "resources": [] }'
        $script:Constraint = "apiVersion: templates.gatekeeper.sh/v1`nkind: ConstraintTemplate`nmetadata:`n  name: k8sazureblockhostnamespace`n"

        function script:Format-DeployPolicy([string] $TemplateFile) {
            @"
Policy 'deploy' {
    Properties @{ DisplayName = 'Deploy'; Category = 'Monitoring'; Version = '1.0.0' }
    Resource 'Microsoft.KeyVault/vaults'
    DeployIfNotExists 'Microsoft.Insights/diagnosticSettings' -Role 'Contributor' {
        Deployment -TemplateFile '$TemplateFile'
    }
}
"@
        }

        function script:Format-KubernetesPolicy([string] $TemplateFile) {
            @"
Policy 'k8s' {
    Properties @{ DisplayName = 'k8s'; Category = 'Kubernetes'; Version = '1.0.0'; Mode = 'Microsoft.Kubernetes.Data' }
    Resource 'Microsoft.ContainerService/managedClusters'
    Kubernetes -Effect Deny -TemplateFile '$TemplateFile'
}
"@
        }
    }

    It 'reads <Keyword> -TemplateFile under the project root' -ForEach @(
        @{ Keyword = 'Deployment'; Code = 'BYL1045' }
        @{ Keyword = 'Kubernetes'; Code = 'BYL1067' }
    ) {
        $policy = if ($Keyword -eq 'Deployment') { Format-DeployPolicy './templates/template.json' } else { Format-KubernetesPolicy './templates/template.yaml' }
        $root = New-TestFolder @{ 'policies/test.bylaw.ps1' = $policy; 'policies/templates/template.json' = $Template; 'policies/templates/template.yaml' = $Constraint }
        $result = Invoke-RestrictedCompile -File (Join-Path $root 'policies/test.bylaw.ps1') -Root $root

        @(Get-AllDiagnostic $result | ForEach-Object { $_.Code }) | Should -Not -Contain $Code
        $result.Policies[0].Text | Should -Not -BeNullOrEmpty
    }

    It 'refuses <Keyword> -TemplateFile through <Case>, with <Code>' -ForEach @(
        @{ Keyword = 'Deployment'; Code = 'BYL1045'; Case = '..' }
        @{ Keyword = 'Deployment'; Code = 'BYL1045'; Case = 'an absolute path' }
        @{ Keyword = 'Deployment'; Code = 'BYL1045'; Case = 'a link' }
        @{ Keyword = 'Kubernetes'; Code = 'BYL1067'; Case = '..' }
        @{ Keyword = 'Kubernetes'; Code = 'BYL1067'; Case = 'an absolute path' }
        @{ Keyword = 'Kubernetes'; Code = 'BYL1067'; Case = 'a link' }
    ) {
        $extension = if ($Keyword -eq 'Deployment') { 'json' } else { 'yaml' }
        $outside = New-TestFolder @{ 'template.json' = $Template; 'template.yaml' = $Constraint }
        $root = New-TestFolder
        $path = switch ($Case) {
            '..' { "../$(Split-Path $outside -Leaf)/template.$extension" }
            'an absolute path' { Join-Path $outside "template.$extension" }
            'a link' {
                # A folder link inside the project to the folder outside it. A junction on Windows
                # needs no administrator rights.
                $type = if ($IsWindows) { 'Junction' } else { 'SymbolicLink' }
                $null = New-Item -ItemType $type -Path (Join-Path $root 'linked') -Target $outside
                "./linked/template.$extension"
            }
        }
        $policy = if ($Keyword -eq 'Deployment') { Format-DeployPolicy $path } else { Format-KubernetesPolicy $path }
        [System.IO.File]::WriteAllText((Join-Path $root 'test.bylaw.ps1'), $policy)
        $file = Join-Path $root 'test.bylaw.ps1'

        $result = Invoke-RestrictedCompile -File $file -Root $root
        $refusal = @($result.Diagnostics | Where-Object Code -EQ $Code)
        $refusal.Count | Should -Be 1 -Because ($result.Diagnostics -join '; ')
        $refusal[0].Message | Should -BeLike '*Restricted mode reads only files under the project root*'

        # Without restricted mode, the same file reads it.
        $full = Invoke-RestrictedCompile -File $file -Unrestricted
        @(Get-AllDiagnostic $full | ForEach-Object { $_.Code }) | Should -Not -Contain $Code
    }
}

Describe 'Restricted mode: the compile runspace' {
    It 'allows exactly Policy, Initiative and the keywords inside them' {
        InModuleScope Bylaw {
            $expected = @('Policy', 'Initiative') + $script:BylawKeywordNames
            @(Get-BylawRestrictedKeyword) | Should -Be $expected
            foreach ($name in $script:BylawKeywordNames) {
                Get-Item -LiteralPath "function:$name" -ErrorAction SilentlyContinue | Should -Not -BeNullOrEmpty -Because "$name is a keyword"
            }
        }
        (Get-Module Bylaw).ExportedFunctions.Keys | Should -Contain 'Policy'
        (Get-Module Bylaw).ExportedFunctions.Keys | Should -Contain 'Initiative'
    }

    It 'has no command, such as an alias, with a keyword''s name' {
        $names = InModuleScope Bylaw { @(Get-BylawRestrictedKeyword) }
        $state = InModuleScope Bylaw { New-BylawCompileSessionState -Restricted }
        $runspace = [runspacefactory]::CreateRunspace($state)
        try {
            $runspace.Open()
            $shell = [powershell]::Create()
            $shell.Runspace = $runspace
            # A script sees private commands, as the runner does.
            $found = $shell.AddScript('& { param($Names) Get-Command -Name $Names -ErrorAction Ignore | ForEach-Object Name }').AddArgument($names).Invoke()
            @($found) | Should -BeNullOrEmpty
        }
        finally {
            $runspace.Dispose()
        }
    }

    It 'can''t be given a command other than a keyword' {
        $state = InModuleScope Bylaw { New-BylawCompileSessionState -Restricted }
        $runspace = [runspacefactory]::CreateRunspace($state)
        try {
            $runspace.Open()
            $shell = [powershell]::Create()
            $shell.Runspace = $runspace
            $failure = $null
            try {
                $shell.AddCommand('Get-ChildItem').Invoke()
            }
            catch {
                $failure = $_.Exception.InnerException ?? $_.Exception
            }
            $failure | Should -BeOfType ([System.Management.Automation.CommandNotFoundException])
            $runspace.SessionStateProxy.GetVariable('PSModuleAutoLoadingPreference') | Should -Be 'None'
        }
        finally {
            $runspace.Dispose()
        }
    }

    It 'has no keyword that evaluates a string as code' {
        $keywords = Join-Path $PSScriptRoot '../../../src/Private/Keywords'
        $found = Get-ChildItem -LiteralPath $keywords -Filter '*.ps1' |
            Select-String -Pattern 'Invoke-Expression', '\biex\b', 'scriptblock\]::Create', 'ExpandString', 'NewScriptBlock', 'InvokeScript', 'AddScript'
        @($found | ForEach-Object { "$($_.Filename):$($_.LineNumber)" }) | Should -BeNullOrEmpty
    }
}

Describe 'Build-Bylaw -Restricted' {
    BeforeAll {
        $script:Loop = "foreach (`$name in 'a') { }`n$(Format-TestPolicy)"
    }

    It 'fails the build on a file restricted mode refuses' {
        $root = New-TestFolder @{ 'test.bylaw.ps1' = $Loop }
        $failure = $null
        try {
            Build-Bylaw -Path $root -PassThru -Restricted
        }
        catch {
            $failure = $_
        }
        $failure | Should -Not -BeNullOrEmpty
        $failure.Exception.Message | Should -BeLike '*BYL1068*'
    }

    It 'builds the same file without -Restricted' {
        $root = New-TestFolder @{ 'test.bylaw.ps1' = $Loop }
        @(Build-Bylaw -Path $root -PassThru).Count | Should -Be 1
    }

    It 'turns it on with "restricted": true in bylaw.json' {
        $root = New-TestFolder @{ 'test.bylaw.ps1' = $Loop; 'bylaw.json' = '{ "restricted": true }' }
        { Build-Bylaw -Path $root -PassThru } | Should -Throw '*BYL1068*'
    }

    It 'stays on with -Restricted when bylaw.json says "restricted": false' {
        $root = New-TestFolder @{ 'test.bylaw.ps1' = $Loop; 'bylaw.json' = '{ "restricted": false }' }
        { Build-Bylaw -Path $root -PassThru -Restricted } | Should -Throw '*BYL1068*'
    }

    It 'reports a restricted setting that isn''t true or false, with BYL5008' {
        $root = New-TestFolder @{ 'test.bylaw.ps1' = Format-TestPolicy; 'bylaw.json' = '{ "restricted": "yes" }' }
        { Build-Bylaw -Path $root -PassThru } | Should -Throw '*BYL5008*restricted must be true or false*'
    }

    It 'reads templates under the folder holding bylaw.json' {
        $template = '{ "$schema": "https://schema.management.azure.com/schemas/2019-04-01/deploymentTemplate.json#", "contentVersion": "1.0.0.0", "resources": [] }'
        $policy = @"
Policy 'deploy' {
    Properties @{ DisplayName = 'Deploy'; Category = 'Monitoring'; Version = '1.0.0' }
    Resource 'Microsoft.KeyVault/vaults'
    DeployIfNotExists 'Microsoft.Insights/diagnosticSettings' -Role 'Contributor' {
        Deployment -TemplateFile '../shared/template.json'
    }
}
"@
        $root = New-TestFolder @{ 'policies/test.bylaw.ps1' = $policy; 'shared/template.json' = $template; 'bylaw.json' = '{ }' }
        @(Build-Bylaw -Path (Join-Path $root 'policies') -PassThru -Restricted -WarningAction SilentlyContinue).Count | Should -Be 1

        # Without bylaw.json, the project root is the folder being built.
        Remove-Item -LiteralPath (Join-Path $root 'bylaw.json')
        { Build-Bylaw -Path (Join-Path $root 'policies') -PassThru -Restricted -WarningAction SilentlyContinue } | Should -Throw '*BYL1045*'
    }
}

Describe 'Build-Bylaw -Restricted: where it writes' {
    BeforeAll {
        # A policy and an initiative that holds it, so the build writes to both output folders.
        $script:Source = @"
Policy 'tls' {
    Properties @{ DisplayName = 'TLS'; Category = 'Storage'; Version = '1.0.0'; Mode = 'Indexed' }
    Resource 'Microsoft.Storage/storageAccounts' {
        Require 'TLS 1.2' { Field minimumTlsVersion | Must -Be 'TLS1_2' }
    }
    Effect Audit
}

Initiative 'baseline' {
    Properties @{ DisplayName = 'Baseline'; Category = 'Storage'; Version = '1.0.0' }
    PolicyDefinition 'tls'
}
"@

        function script:Write-ProjectSetting {
            # The project's bylaw.json: initiativeOutputPath, and "restricted" when asked.
            param([Parameter(Mandatory)] [object] $Project, [string] $InitiativeOutputPath, [switch] $Restricted)
            $settings = [ordered]@{ definitionScope = '/providers/Microsoft.Management/managementGroups/probe' }
            if ($InitiativeOutputPath) { $settings.initiativeOutputPath = $InitiativeOutputPath }
            if ($Restricted) { $settings.restricted = $true }
            [System.IO.File]::WriteAllText((Join-Path $Project.Root 'bylaw.json'), ($settings | ConvertTo-Json))
        }

        function script:New-Project {
            # A project, its bylaw.json, the folder for its policies, and a folder beside it, outside
            # the project, for what must not be written there.
            param([string] $InitiativeOutputPath, [switch] $RestrictedSetting)
            $root = New-TestFolder @{ 'test.bylaw.ps1' = $Source }
            $project = [pscustomobject]@{
                Root    = $root
                Out     = Join-Path $root 'out'
                Outside = Join-Path (Split-Path $root) "outside-$([guid]::NewGuid().ToString('n').Substring(0, 8))"
            }
            Write-ProjectSetting -Project $project -InitiativeOutputPath $InitiativeOutputPath -Restricted:$RestrictedSetting
            $project
        }
    }

    It 'refuses initiativeOutputPath <Case>, with restricted mode from <Restriction>, as BYL5041, and writes nothing' -ForEach @(
        @{ Case = 'through ..'; Restriction = 'the parameter' }
        @{ Case = 'through ..'; Restriction = 'bylaw.json' }
        @{ Case = 'as an absolute path'; Restriction = 'the parameter' }
        @{ Case = 'through a link in the project'; Restriction = 'the parameter' }
    ) {
        $project = New-Project
        $value = switch -Wildcard ($Case) {
            '*..' { "../$(Split-Path $project.Outside -Leaf)" }
            '*absolute*' { $project.Outside }
            '*link*' {
                $null = New-Item -ItemType Directory -Path $project.Outside
                $type = if ($IsWindows) { 'Junction' } else { 'SymbolicLink' }
                $null = New-Item -ItemType $type -Path (Join-Path $project.Root 'linked') -Target $project.Outside
                'linked/initiatives'
            }
        }
        Write-ProjectSetting -Project $project -InitiativeOutputPath $value -Restricted:($Restriction -eq 'bylaw.json')
        $restrict = if ($Restriction -eq 'bylaw.json') { @{} } else { @{ Restricted = $true } }

        { Build-Bylaw -Path $project.Root -OutputPath $project.Out @restrict } | Should -Throw "*BYL5041*initiativeOutputPath*Restricted mode writes only under the project root*"
        Test-Path -LiteralPath (Join-Path $project.Outside '*') | Should -BeFalse
        Test-Path -LiteralPath $project.Out | Should -BeFalse -Because 'nothing is written when the build fails'
    }

    It 'writes initiatives to initiativeOutputPath <Value>, under the project' -ForEach @(
        @{ Value = 'initiatives'; Expected = 'initiatives/baseline.json' }
        @{ Value = '.'; Expected = 'baseline.json' }
        @{ Value = './a/../initiatives'; Expected = 'initiatives/baseline.json' }
    ) {
        $project = New-Project -InitiativeOutputPath $Value
        Build-Bylaw -Path $project.Root -OutputPath $project.Out -Restricted -WarningAction SilentlyContinue
        Test-Path -LiteralPath (Join-Path $project.Root $Expected) | Should -BeTrue
        Test-Path -LiteralPath (Join-Path $project.Out 'tls.json') | Should -BeTrue
    }

    It 'leaves what the pipeline chose alone: -OutputPath and -InitiativeOutputPath outside the project' {
        $project = New-Project -InitiativeOutputPath '../not-used'
        $initiatives = Join-Path $project.Outside 'initiatives'
        Build-Bylaw -Path $project.Root -OutputPath (Join-Path $project.Outside 'out') -InitiativeOutputPath $initiatives -Restricted -WarningAction SilentlyContinue
        Test-Path -LiteralPath (Join-Path $initiatives 'baseline.json') | Should -BeTrue
        Test-Path -LiteralPath (Join-Path $project.Outside 'out/tls.json') | Should -BeTrue
        Test-Path -LiteralPath (Join-Path (Split-Path $project.Root) 'not-used') | Should -BeFalse -Because '-InitiativeOutputPath wins over the setting'
    }

    It 'still writes to initiativeOutputPath outside the project without restricted mode' {
        $project = New-Project -InitiativeOutputPath '../unrestricted-out'
        Build-Bylaw -Path $project.Root -OutputPath $project.Out -WarningAction SilentlyContinue
        Test-Path -LiteralPath (Join-Path (Split-Path $project.Root) 'unrestricted-out/baseline.json') | Should -BeTrue
    }
}

Describe 'Restricted mode: Test-BylawProjectPath for a folder the build writes' {
    It 'tells <Case>' -ForEach @(
        @{ Case = 'a folder under the root is fine'; Path = 'proj/initiatives'; Write = $true; Refused = $false }
        @{ Case = 'the root itself is fine to write to'; Path = 'proj'; Write = $true; Refused = $false }
        @{ Case = 'the root itself is not a file to read'; Path = 'proj'; Write = $false; Refused = $true }
        @{ Case = 'a sibling that starts with the root''s name is outside'; Path = 'proj-other/x'; Write = $true; Refused = $true }
        @{ Case = 'the root''s parent is outside'; Path = '.'; Write = $true; Refused = $true }
        @{ Case = '.. out of the root is outside'; Path = 'proj/../escaped'; Write = $true; Refused = $true }
    ) {
        $base = Join-Path $TestDrive 'check'
        $null = New-Item -ItemType Directory -Force -Path (Join-Path $base 'proj')
        $answer = InModuleScope Bylaw -Parameters @{ Base = $base; Path = $Path; Write = $Write } {
            param($Base, $Path, $Write)
            Test-BylawProjectPath -FullPath ([System.IO.Path]::GetFullPath((Join-Path $Base $Path))) -ProjectRoot (Join-Path $Base 'proj') -Write:$Write
        }
        if ($Refused) { $answer | Should -BeLike 'Restricted mode *only*under the project root*' } else { $answer | Should -BeNullOrEmpty }
    }
}
