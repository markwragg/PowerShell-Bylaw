# The Agent Skill in skills/bylaw (Milestone 11) and the plugin manifests that install it. What it
# teaches must be true of this version of Bylaw: every pattern compiles cleanly in restricted mode,
# every keyword is in the cheat sheet, and every command and parameter it names exists.

BeforeDiscovery {
    $skillRoot = Join-Path $PSScriptRoot '../../skills/bylaw'
    $patternText = [System.IO.File]::ReadAllText((Join-Path $skillRoot 'references/patterns.md'))
    $script:Patterns = @([regex]::Matches($patternText, '(?ms)^```powershell\r?\n(?<code>.*?)^```') | ForEach-Object {
            $code = $_.Groups['code'].Value
            @{ Name = ([regex]::Match($code, "(?m)^(Policy|Initiative) '(?<name>[^']+)'")).Groups['name'].Value; Code = $code }
        })
}

BeforeAll {
    $script:RepositoryRoot = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
    $script:SkillRoot = Join-Path $RepositoryRoot 'skills/bylaw'
    $script:Module = Import-Module -Name (Join-Path $RepositoryRoot 'src/Bylaw.psd1') -Force -PassThru
    $script:Skill = [System.IO.File]::ReadAllText((Join-Path $SkillRoot 'SKILL.md'))
    $script:SkillFiles = @(Get-ChildItem -Path $SkillRoot -Filter '*.md' -File -Recurse)
    $script:AllText = ($SkillFiles | ForEach-Object { [System.IO.File]::ReadAllText($_.FullName) }) -join "`n"

    function script:Get-Frontmatter([string] $Text) {
        $block = [regex]::Match($Text, '(?s)\A---\r?\n(?<yaml>.*?)\r?\n---\r?\n').Groups['yaml'].Value
        $values = @{}
        foreach ($line in $block -split '\r?\n') {
            if ($line -match '^(?<key>[a-z-]+):\s*(?<value>.*)$') {
                $values[$Matches['key']] = $Matches['value']
            }
        }
        $values
    }
}

AfterAll {
    Remove-Module -Name Bylaw -Force -ErrorAction SilentlyContinue
}

Describe 'SKILL.md' {
    It 'has the frontmatter the Agent Skills format asks for' {
        $frontmatter = Get-Frontmatter $Skill
        $frontmatter['name'] | Should -BeExactly 'bylaw' -Because 'the name matches the folder'
        $frontmatter['name'] | Should -Match '^[a-z0-9]+(-[a-z0-9]+)*$'
        $frontmatter['description'].Length | Should -BeGreaterThan 50
        $frontmatter['description'].Length | Should -BeLessOrEqual 1024
        $frontmatter['license'] | Should -Be 'MIT'
        $frontmatter['compatibility'].Length | Should -BeLessOrEqual 500
    }

    It 'stays short, with the detail in its references' {
        @($Skill -split '\n').Count | Should -BeLessThan 120
    }

    It 'links only files the skill has' {
        foreach ($link in @([regex]::Matches($Skill, '\]\((?<path>[^)#:]+)\)') | ForEach-Object { $_.Groups['path'].Value })) {
            Join-Path $SkillRoot $link | Should -Exist -Because "SKILL.md links $link"
        }
    }

    It 'gives a build command that uses Build-Bylaw''s real parameters, in restricted mode' {
        $command = [regex]::Match($Skill, 'pwsh -NoProfile -Command "(?<script>Build-Bylaw [^"]+)"').Groups['script'].Value
        $command | Should -Not -BeNullOrEmpty
        $ast = [System.Management.Automation.Language.Parser]::ParseInput($command, [ref] $null, [ref] $null)
        $build = $ast.Find({ param($node) $node -is [System.Management.Automation.Language.CommandAst] -and $node.GetCommandName() -eq 'Build-Bylaw' }, $true)
        $names = @($build.CommandElements | Where-Object { $_ -is [System.Management.Automation.Language.CommandParameterAst] } | ForEach-Object ParameterName)
        $names | Should -Contain 'Restricted'
        $names | Should -Contain 'WarningsAsErrors'
        $parameters = (Get-Command -Name Build-Bylaw).Parameters.Keys
        foreach ($name in $names) {
            $parameters | Should -Contain $name
        }
    }
}

Describe 'The skill''s references' {
    It 'names every keyword in the cheat sheet' {
        $cheatSheet = [System.IO.File]::ReadAllText((Join-Path $SkillRoot 'references/keywords.md'))
        $keywords = @('Policy', 'Initiative') + @(& $Module { $script:BylawKeywordNames })
        foreach ($keyword in $keywords) {
            $cheatSheet | Should -Match ('`' + [regex]::Escape($keyword) + '[ `]') -Because "$keyword should be in the cheat sheet"
        }
    }

    It 'names only commands the module exports' {
        $named = @([regex]::Matches($AllText, '\b[A-Z][a-z]+-Bylaw[A-Za-z]*\b') | ForEach-Object Value | Sort-Object -Unique)
        $named.Count | Should -BeGreaterThan 2
        foreach ($command in $named) {
            $Module.ExportedFunctions.Keys | Should -Contain $command
        }
    }

    It 'compiles <Name> in restricted mode, with no errors or warnings' -ForEach $Patterns {
        $Name | Should -Not -BeNullOrEmpty -Because 'each pattern is a whole Policy or Initiative'
        $folder = Join-Path $TestDrive $Name
        $null = New-Item -ItemType Directory -Path $folder -Force
        $path = Join-Path $folder "$Name.bylaw.ps1"
        Set-Content -LiteralPath $path -Value $Code -Encoding utf8NoBOM
        $data = Join-Path $RepositoryRoot 'src/Data'
        $result = @(Build-Bylaw -Path $path -Restricted -WarningsAsErrors -PassThru -AliasCachePath (Join-Path $data 'aliases.json') -RoleCachePath (Join-Path $data 'roles.json') -InformationAction Ignore -ErrorAction Stop -WarningAction SilentlyContinue)
        $result.Count | Should -BeGreaterThan 0
        $result[0].Name | Should -BeExactly $Name
        @($result | ForEach-Object { $_.Warnings }) | Should -BeNullOrEmpty
    }
}

Describe 'The plugin manifests' {
    BeforeAll {
        $script:Marketplace = Get-Content -LiteralPath (Join-Path $RepositoryRoot '.claude-plugin/marketplace.json') -Raw | ConvertFrom-Json -AsHashtable
        $script:Plugin = Get-Content -LiteralPath (Join-Path $RepositoryRoot '.claude-plugin/plugin.json') -Raw | ConvertFrom-Json -AsHashtable
    }

    It 'lists the repository root as the bylaw plugin, whose skills folder has the skill' {
        $Marketplace['name'] | Should -BeExactly 'bylaw'
        @($Marketplace['plugins']).Count | Should -Be 1
        $entry = $Marketplace['plugins'][0]
        $entry['name'] | Should -BeExactly 'bylaw'
        $entry['source'] | Should -BeExactly './'
        $Plugin['name'] | Should -BeExactly 'bylaw'
        Join-Path $RepositoryRoot 'skills/bylaw/SKILL.md' | Should -Exist
    }

    It 'describes the plugin the same way in both, with an icon that exists' {
        $Marketplace['plugins'][0]['description'] | Should -BeExactly $Plugin['description']
        Join-Path $RepositoryRoot $Plugin['icon'] | Should -Exist
    }

    It 'has no version, so a fix to the skill reaches users without waiting for a release' {
        $Plugin.ContainsKey('version') | Should -BeFalse
        $Marketplace['plugins'][0].ContainsKey('version') | Should -BeFalse
    }
}
