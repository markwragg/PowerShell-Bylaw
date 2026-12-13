# The wiki pages from build/Docs.ps1 (ADR-0037): every command and keyword gets a complete page, and
# syncing to a wiki clone never touches a page the build didn't generate.

BeforeDiscovery {
    $manifest = Join-Path $PSScriptRoot '../../src/Bylaw.psd1'
    $module = Import-Module -Name $manifest -Force -PassThru
    . (Join-Path $PSScriptRoot '../../build/Docs.ps1')
    # Policy and Initiative are exported, but documented as keywords.
    $script:Commands = @($module.ExportedFunctions.Keys | Where-Object { $_ -notin $TopLevelKeywords } | Sort-Object | ForEach-Object { @{ Name = $_ } })
    $script:Keywords = @(@($TopLevelKeywords) + @(& $module { $script:BylawKeywordNames } | Sort-Object) | ForEach-Object { @{ Name = $_ } })
    Remove-Module -Name Bylaw -Force
}

BeforeAll {
    Set-StrictMode -Version Latest
    $requirements = Import-PowerShellDataFile -Path (Join-Path $PSScriptRoot '../../build/requirements.psd1')
    Import-Module -Name platyPS -RequiredVersion $requirements['platyPS'] -Force
    . (Join-Path $PSScriptRoot '../../build/Docs.ps1')
    $script:SourceRoot = (Resolve-Path (Join-Path $PSScriptRoot '../../src')).Path
    $script:Out = Join-Path $TestDrive 'wiki'
    $script:Pages = @(New-WikiPageSet -SourceRoot $SourceRoot -OutputPath $Out)

    function Get-Page([string] $Name) {
        [System.IO.File]::ReadAllText((Join-Path $Out "$Name.md"))
    }

    function Get-Section([string] $Text, [string] $Heading) {
        # The text under a level-2 heading, up to the next one.
        $match = [regex]::Match($Text, "(?ms)^## $([regex]::Escape($Heading))\s*\n(?<body>.*?)(?=^## |\z)")
        if ($match.Success) { $match.Groups['body'].Value.Trim() } else { $null }
    }
}

AfterAll {
    Remove-Module -Name Bylaw -Force -ErrorAction SilentlyContinue
}

Describe 'Command pages' {
    It '<Name> has a synopsis, a syntax, an example and no placeholders' -ForEach $Commands {
        $page = Get-Page $Name
        Get-Section $page 'SYNOPSIS' | Should -Not -BeNullOrEmpty
        Get-Section $page 'SYNTAX' | Should -Match "$([regex]::Escape($Name)) "
        Get-Section $page 'EXAMPLES' | Should -Match '### EXAMPLE 1'
        $page | Should -Not -Match '\{\{'
        $page | Should -Not -Match 'ProgressAction' -Because 'PlatyPS 0.12 lists the common parameter as the command''s own'
        $page | Should -Not -Match "`r"
    }
}

Describe 'Keyword pages' {
    It '<Name> has a synopsis, where it is used, an example and every parameter described' -ForEach $Keywords {
        $page = Get-Page $Name
        $page | Should -Match "^# $([regex]::Escape($Name))\n"
        Get-Section $page 'SYNOPSIS' | Should -Not -BeNullOrEmpty
        Get-Section $page 'SYNTAX' | Should -Match "$([regex]::Escape($Name))"
        Get-Section $page 'USED IN' | Should -Not -BeNullOrEmpty
        Get-Section $page 'EXAMPLES' | Should -Match '(?s)### Example 1\n```powershell\n\S'
        foreach ($parameter in [regex]::Matches($page, '(?m)^### -(?<name>\S+)\n(?<description>[^\n]*)')) {
            $parameter.Groups['description'].Value.Trim() | Should -Not -BeNullOrEmpty -Because "-$($parameter.Groups['name'].Value) needs a description in $Name's help"
        }
        $page | Should -Not -Match "`r"
    }

    It 'lists only keywords in the usage fallback, and none the source already gives' {
        $fromSource = Get-KeywordUsage -SourceRoot $SourceRoot -SourceOnly
        foreach ($name in $KeywordUsageFallback.Keys) {
            $name | Should -BeIn $Keywords.Name
            $fromSource.ContainsKey($name) | Should -BeFalse -Because "Test-BylawParent already says where '$name' is used"
        }
    }
}

Describe 'Examples' {
    It '<Name> has examples whose code is whole' -ForEach @($Commands + $Keywords) {
        # Help ends an example's code at its first blank line, and shows the rest as prose, so a
        # blank line inside the code cuts it off.
        $examples = Get-Section (Get-Page $Name) 'EXAMPLES'
        foreach ($block in [regex]::Matches($examples, '(?s)```powershell\n(?<code>.*?)\n```')) {
            $errors = $null
            $null = [System.Management.Automation.Language.Parser]::ParseInput($block.Groups['code'].Value, [ref] $null, [ref] $errors)
            @($errors).Count | Should -Be 0 -Because "the example in $Name's help must parse as written, without a blank line in it: $(@($errors | ForEach-Object Message) -join '; ')"
        }
    }
}

Describe 'Diagnostics pages' {
    It 'has an index that links every range page' {
        $ranges = @($Pages | Where-Object { $_ -like 'Diagnostics-BYL*' })
        $ranges | Should -Not -BeNullOrEmpty
        $index = Get-Page 'Diagnostics'
        foreach ($range in $ranges) {
            $index | Should -Match "\]\($([regex]::Escape($range))\) \|"
        }
    }

    It 'is where each diagnostic''s link points, on the documentation site for this version' {
        # Build-Bylaw and ConvertTo-Bylaw write each code's HelpUri beside it (ADR-0037). The site's
        # reference is these pages (ADR-0048), at reference/<page>/ in each version.
        $module = Get-Module -Name Bylaw
        $site = & $module { [BylawDiagnostic]::SiteUrl }
        $siteUrl = ([regex]::Match([System.IO.File]::ReadAllText((Join-Path $SourceRoot '../docs/site/mkdocs.yml')), '(?m)^site_url:\s*(?<url>\S+)')).Groups['url'].Value
        "$site/" | Should -Be $siteUrl -Because 'diagnostics link the site that docs/site/mkdocs.yml publishes'
        $version = & $module { [BylawDiagnostic]::SiteVersion }
        $version | Should -Be "$($module.Version.Major).$($module.Version.Minor)"
        foreach ($range in @($Pages | Where-Object { $_ -like 'Diagnostics-BYL*' })) {
            $page = Get-Page $range
            foreach ($code in [regex]::Matches($page, '(?m)^## (BYL\d{4})$') | ForEach-Object { $_.Groups[1].Value }) {
                $uri = & $module { param($Code) [BylawDiagnostic]::GetHelpUri($Code) } $code
                $uri | Should -Be "$site/$version/reference/$range/#$($code.ToLowerInvariant())" -Because "$code is in $range.md"
            }
        }
    }

    It 'has a section for every code in <_>, linked from its table' -ForEach @('BYL1xxx', 'BYL2xxx', 'BYL3xxx', 'BYL4xxx', 'BYL5xxx') {
        $page = Get-Page "Diagnostics-$_"
        $codes = [regex]::Matches($page, '(?m)^## (BYL\d{4})$') | ForEach-Object { $_.Groups[1].Value }
        $codes | Should -Not -BeNullOrEmpty
        foreach ($code in $codes) {
            $page | Should -Match "\| \[$code\]\(#$($code.ToLowerInvariant())\) \|"
        }
    }
}

Describe 'The sidebar' {
    It 'lists Policy and Initiative first under Keywords, not under Commands' {
        $sidebar = Get-Page '_Sidebar'
        $commands = [regex]::Match($sidebar, '(?s)\*\*Commands\*\*(.*?)\*\*Keywords\*\*').Groups[1].Value
        $commands | Should -Not -Match '\[\[(Policy|Initiative)\]\]'
        $keywords = [regex]::Match($sidebar, '(?s)\*\*Keywords\*\*\n(.*?)\n\n').Groups[1].Value -split "`n"
        $keywords[0..1] | Should -Be @('* [[Policy]]', '* [[Initiative]]')
    }

    It 'points to the documentation site, for the docs of each version' {
        Get-Page '_Sidebar' | Should -Match '\[documentation site\]\(https://bylaw\.cloud/\)'
    }

    It 'links Home and every generated page' {
        $sidebar = Get-Page '_Sidebar'
        $sidebar | Should -Match '\[\[Home\]\]'
        foreach ($page in $Pages | Where-Object { $_ -ne '_Sidebar' }) {
            $sidebar | Should -Match "\[\[([^\]|]*\|)?$([regex]::Escape($page))\]\]"
        }
    }

    It 'returns a page name for every file written' {
        @(Get-ChildItem -Path $Out -Filter '*.md' | ForEach-Object BaseName | Sort-Object) | Should -Be @($Pages | Sort-Object)
    }
}

Describe 'Sync-WikiPageSet' {
    BeforeEach {
        $script:Generated = Join-Path $TestDrive ([guid]::NewGuid().ToString('n'))
        $script:Wiki = Join-Path $TestDrive ([guid]::NewGuid().ToString('n'))
        $null = New-Item -ItemType Directory -Path $Generated, $Wiki
        Set-Content -Path (Join-Path $Generated 'Field.md') -Value 'field'
        Set-Content -Path (Join-Path $Generated '_Sidebar.md') -Value 'sidebar'
        Set-Content -Path (Join-Path $Wiki 'Home.md') -Value 'written by hand'
    }

    It 'writes the pages and the list of generated pages, leaving other pages alone' {
        Sync-WikiPageSet -GeneratedPath $Generated -WikiPath $Wiki | Should -Be @('_Sidebar', 'Field')
        Get-Content (Join-Path $Wiki 'Field.md') | Should -Be 'field'
        Get-Content (Join-Path $Wiki 'Home.md') | Should -Be 'written by hand'
        @(Get-Content (Join-Path $Wiki '.bylaw-generated-pages')) | Should -Be @('_Sidebar', 'Field')
    }

    It 'replaces its own pages and removes the ones it no longer generates' {
        Set-Content -Path (Join-Path $Wiki 'Field.md') -Value 'old'
        Set-Content -Path (Join-Path $Wiki 'Gone.md') -Value 'old'
        Set-Content -Path (Join-Path $Wiki '.bylaw-generated-pages') -Value 'Field', 'Gone', '_Sidebar'
        $null = Sync-WikiPageSet -GeneratedPath $Generated -WikiPath $Wiki
        Get-Content (Join-Path $Wiki 'Field.md') | Should -Be 'field'
        Test-Path (Join-Path $Wiki 'Gone.md') | Should -BeFalse
        Test-Path (Join-Path $Wiki 'Home.md') | Should -BeTrue
    }

    It 'refuses to replace a page it did not generate' {
        Set-Content -Path (Join-Path $Wiki 'Field.md') -Value 'written by hand'
        { Sync-WikiPageSet -GeneratedPath $Generated -WikiPath $Wiki } | Should -Throw "*didn't generate: Field*"
        Get-Content (Join-Path $Wiki 'Field.md') | Should -Be 'written by hand'
    }
}

Describe 'The documentation site (ADR-0048)' {
    BeforeAll {
        $script:SiteOut = Join-Path $TestDrive 'site-src'
        $script:Config = New-SiteSource -SourceRoot $SourceRoot -OutputPath $SiteOut
        $script:SiteDocs = Join-Path $SiteOut 'docs'
        $script:ConfigText = [System.IO.File]::ReadAllText($Config)
        $script:SitePages = @(Get-ChildItem -Path $SiteDocs -Filter '*.md' -File -Recurse | ForEach-Object { [System.IO.Path]::GetRelativePath($SiteDocs, $_.FullName).Replace('\', '/') })
    }

    It 'offers the Agent Skill as a download, a bylaw folder with SKILL.md and its references' {
        $zip = Join-Path $SiteDocs 'bylaw-skill.zip'
        $zip | Should -Exist
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        $archive = [System.IO.Compression.ZipFile]::OpenRead($zip)
        try {
            $entries = @($archive.Entries | ForEach-Object { $_.FullName.Replace('\', '/') })
        }
        finally {
            $archive.Dispose()
        }
        $entries | Should -Contain 'bylaw/SKILL.md'
        $entries | Should -Contain 'bylaw/references/keywords.md'
    }

    It 'has every wiki page in the reference, and no sidebar' {
        foreach ($page in @($Pages | Where-Object { $_ -ne '_Sidebar' })) {
            $SitePages | Should -Contain "reference/$page.md"
        }
        $SitePages | Should -Not -Contain 'reference/_Sidebar.md'
    }

    It 'has the hand-written pages, every ADR, and the ADR index as the decisions'' index' {
        $SitePages | Should -Contain 'index.md'
        $SitePages | Should -Contain 'decisions/index.md'
        $SitePages | Should -Not -Contain 'decisions/README.md'
        foreach ($adr in @(Get-ChildItem -Path (Join-Path $SourceRoot '../docs/adr') -Filter '0*.md' -File)) {
            $SitePages | Should -Contain "decisions/$($adr.Name)"
        }
    }

    It 'lists every page in the nav, except the ADR template and the ADRs'' appendices' {
        foreach ($page in @($SitePages | Where-Object { $_ -ne 'decisions/adr-template.md' -and $_ -notlike 'decisions/assets/*' })) {
            $ConfigText | Should -Match ": $([regex]::Escape($page))\r?\n" -Because "$page should be in the nav"
        }
    }

    It 'has the guide in the nav, before the reference and decisions it adds' {
        $ConfigText | Should -Match '(?ms)^nav:
  - Getting started: index\.md
  - Guide:
.*?guide/writing-policies\.md.*?^  - Reference:.*^  - Decisions:'
    }

    It 'refuses a base configuration that doesn''t end with its nav' {
        $sitePath = Join-Path $TestDrive 'bad-site'
        $null = New-Item -ItemType Directory -Path $sitePath -Force
        Set-Content -Path (Join-Path $sitePath 'mkdocs.yml') -Value "nav:`n  - Home: index.md`nextra: {}"
        { New-SiteSource -SourceRoot $SourceRoot -OutputPath (Join-Path $TestDrive 'bad-out') -SitePath $sitePath } | Should -Throw '*must end with its nav*'
    }

    It 'has the logo in the header, linking with the site name to the landing page' {
        Test-Path (Join-Path $SiteDocs 'assets/bylaw-logo.png') | Should -BeTrue
        Test-Path (Join-Path $SiteDocs 'assets/home-link.js') | Should -BeTrue
        $ConfigText | Should -Match '(?m)^  logo: assets/bylaw-logo\.png$'
        $ConfigText | Should -Match '(?m)^  homepage: https://'
        $ConfigText | Should -Match '(?m)^  - assets/home-link\.js$'
    }

    It 'lists the ADRs in a group of their own under Decisions, after its overview' {
        $ConfigText | Should -Match '(?m)^  - Decisions:\n      - Overview: decisions/index\.md\n      - All decisions:\n          - ''0001: '
    }

    It 'keeps the base configuration, with the version selector' {
        $ConfigText | Should -Match '(?m)^site_url: https://'
        $ConfigText | Should -Match '(?m)^extra:\n(  [^\n]*\n)*?  version:\n    provider: mike'
    }

    It 'links the reference pages and ADRs to each other on the site, not by wiki name or on GitHub' {
        $index = [System.IO.File]::ReadAllText((Join-Path $SiteDocs 'reference/Diagnostics.md'))
        $index | Should -Match '\]\(Diagnostics-BYL1xxx\.md\)'
        $range = [System.IO.File]::ReadAllText((Join-Path $SiteDocs 'reference/Diagnostics-BYL3xxx.md'))
        $range | Should -Match '\]\(\.\./decisions/0\d{3}-[^)]+\.md\)'
        $range | Should -Not -Match 'blob/main/docs/adr/'
    }

    It 'links what is outside docs/adr from an ADR to GitHub' {
        $adr = [System.IO.File]::ReadAllText((Join-Path $SiteDocs 'decisions/0004-strict-missing-field-behaviour.md'))
        $adr | Should -Match '\]\(https://github\.com/markwragg/PowerShell-Bylaw/blob/main/build/verify-missing-field/README\.md\)'
        $adr | Should -Not -Match '\]\(\.\./\.\./'
    }
}

Describe 'ConvertTo-SiteLink' {
    It 'rewrites <Case>' -ForEach @(
        @{ Case = 'a relative link'; Text = 'See [a](Field).'; Expected = 'See [a](Field.md).' }
        @{ Case = 'a link with an anchor'; Text = '[a](Field#x)'; Expected = '[a](Field.md#x)' }
    ) {
        ConvertTo-SiteLink -Text $Text -Resolve { param($Target) $name, $anchor = $Target -split '#', 2; "$name.md$(if ($anchor) { "#$anchor" })" } | Should -BeExactly $Expected
    }

    It 'leaves <Case> alone' -ForEach @(
        @{ Case = 'a web address'; Text = '[a](https://example.com/Field)' }
        @{ Case = 'an anchor on the same page'; Text = '[a](#byl2005)' }
        @{ Case = 'a link in a code span'; Text = 'Write `[a](Field)` like this.' }
        @{ Case = 'a link in a code block'; Text = "Text`n``````powershell`n[a](Field)`n```````nmore" }
        @{ Case = 'a link the resolver keeps'; Text = '[a](Keep)' }
    ) {
        ConvertTo-SiteLink -Text $Text -Resolve { param($Target) if ($Target -ne 'Keep') { 'changed' } } | Should -BeExactly $Text
    }
}

Describe 'The landing page (ADR-0048)' {
    BeforeAll {
        $script:LandingOut = Join-Path $TestDrive 'landing'
        $script:LandingPath = New-LandingPage -SourceRoot $SourceRoot -OutputPath $LandingOut
        $script:Landing = [System.IO.File]::ReadAllText($LandingPath)
        $script:Example = @(Get-ChildItem -Path (Join-Path $SourceRoot '../docs/landing') -Filter '*.bylaw.ps1' -File)[0]
        $script:Compiled = @(Build-Bylaw -Path $Example.FullName -Format PlainJson -PassThru -InformationAction Ignore -WarningAction SilentlyContinue)[0]
        function script:Get-CodeBlock([int] $Index) {
            $block = @([regex]::Matches($Landing, '(?s)<pre><code>(?<code>.*?)</code></pre>'))[$Index].Groups['code'].Value
            [System.Net.WebUtility]::HtmlDecode(($block -replace '<[^>]+>', ''))
        }
    }

    It 'shows the example as it is in docs/landing' {
        Get-CodeBlock 0 | Should -BeExactly ([System.IO.File]::ReadAllText($Example.FullName) -replace "`r`n", "`n").TrimEnd()
    }

    It 'shows the plain JSON the example compiles to' {
        Get-CodeBlock 1 | Should -BeExactly ($Compiled.Json -replace "`r`n", "`n").TrimEnd()
    }

    It 'colours the keywords and the JSON keys' {
        $Landing | Should -Match '<span class="k">Must</span>'
        $Landing | Should -Match '<span class="y">&quot;policyRule&quot;</span>'
    }

    It 'fills every placeholder, and sets the canonical address from the site''s configuration' {
        $Landing | Should -Not -Match '\{\{[A-Z_]+\}\}'
        $Landing | Should -Match '<link rel="canonical" href="https://[^"]+/">'
    }

    It 'has the logo beside it' {
        Test-Path (Join-Path $LandingOut 'bylaw-logo.png') | Should -BeTrue
    }

    It 'writes the custom domain from site_url to CNAME, for GitHub Pages' {
        $siteUrl = ([regex]::Match([System.IO.File]::ReadAllText((Join-Path $SourceRoot '../docs/site/mkdocs.yml')), '(?m)^site_url:\s*(?<url>\S+)')).Groups['url'].Value
        ([System.IO.File]::ReadAllText((Join-Path $LandingOut 'CNAME'))).Trim() | Should -Be ([uri] $siteUrl).Host
    }

    It 'writes no CNAME for a site under a path, such as a repository''s Pages address' {
        $sitePath = Join-Path $TestDrive 'path-site'
        $null = New-Item -ItemType Directory -Path $sitePath -Force
        Set-Content -Path (Join-Path $sitePath 'mkdocs.yml') -Value 'site_url: https://example.github.io/Repo/'
        $out = Join-Path $TestDrive 'path-landing'
        $null = New-LandingPage -SourceRoot $SourceRoot -OutputPath $out -SiteConfigPath (Join-Path $sitePath 'mkdocs.yml')
        Test-Path (Join-Path $out 'CNAME') | Should -BeFalse
    }

    It 'links only to pages the site has, under latest' {
        $siteDocs = Join-Path $TestDrive 'landing-site/docs'
        $null = New-SiteSource -SourceRoot $SourceRoot -OutputPath (Split-Path -Parent $siteDocs)
        $links = @([regex]::Matches($Landing, 'href="latest/(?<path>[^"#]*)"') | ForEach-Object { $_.Groups['path'].Value } | Sort-Object -Unique)
        $links.Count | Should -BeGreaterThan 3
        foreach ($link in $links) {
            $page = if ($link -eq '') { 'index.md' } elseif (Test-Path (Join-Path $siteDocs "$($link.TrimEnd('/')).md")) { "$($link.TrimEnd('/')).md" } else { "$($link.TrimEnd('/'))/index.md" }
            Test-Path (Join-Path $siteDocs $page) | Should -BeTrue -Because "latest/$link should be a page on the site"
        }
    }
}

Describe 'The full reference and llms.txt' {
    BeforeAll {
        $script:LlmsOut = Join-Path $TestDrive 'llms-site'
        $script:LlmsConfig = [System.IO.File]::ReadAllText((New-SiteSource -SourceRoot $SourceRoot -OutputPath $LlmsOut))
        $script:LlmsDocs = Join-Path $LlmsOut 'docs'
        $script:Dsl = [System.IO.File]::ReadAllText((Join-Path $LlmsDocs 'reference/dsl.md'))
        $script:Full = [System.IO.File]::ReadAllText((Join-Path $LlmsDocs 'llms-full.txt'))
        $script:Llms = [System.IO.File]::ReadAllText((Join-Path $LlmsDocs 'llms.txt'))
        $script:RootLlms = [System.IO.File]::ReadAllText((Join-Path (Split-Path -Parent (New-LandingPage -SourceRoot $SourceRoot -OutputPath (Join-Path $TestDrive 'llms-landing'))) 'llms.txt'))

        function script:Test-SiteAddress([string] $Address) {
            # Whether an address relative to a version's root is a file the site serves.
            $path = $Address.Split('#')[0]
            if ($path -in '', './') { return Test-Path (Join-Path $LlmsDocs 'index.md') }
            if (-not $path.EndsWith('/')) { return Test-Path (Join-Path $LlmsDocs $path) }
            $page = $path.TrimEnd('/')
            (Test-Path (Join-Path $LlmsDocs "$page.md")) -or (Test-Path (Join-Path $LlmsDocs "$page/index.md"))
        }
    }

    It 'lists every keyword and command once, in the reading order, under its group' {
        $headings = @([regex]::Matches($Dsl, '(?m)^### (?<name>\S+)$') | ForEach-Object { $_.Groups['name'].Value })
        $commands = @($Commands | ForEach-Object Name)
        $headings | Should -Be (@($DslReferenceGroups.Keys | ForEach-Object { $DslReferenceGroups[$_] }) + $commands)
        foreach ($group in $DslReferenceGroups.Keys) {
            $Dsl | Should -Match "(?m)^## $([regex]::Escape($group))$"
        }
    }

    It 'gives each keyword its syntax and every parameter' {
        $Dsl | Should -Match '(?m)^Must \[-InputObject <Object>\] \[-Be <Object>\]'
        $Dsl | Should -Match '\| `-BeIn` \| Compliant when the value is one of these'
        $Dsl | Should -Not -Match 'CommonParameters'
    }

    It 'is in the nav, first in the reference' {
        $LlmsConfig | Should -Match '(?m)^  - Reference:\n      - Full reference: reference/dsl\.md$'
    }

    It 'is the same text as llms-full.txt, which links the site''s addresses rather than Markdown files' {
        ($Full -replace '\]\([^)]*\)', ']()') | Should -BeExactly ($Dsl -replace '\]\([^)]*\)', ']()')
        $Full | Should -Not -Match '\]\([^)]*\.md[)#]'
        foreach ($link in @([regex]::Matches($Full, '\]\((?<address>[^)]*)\)') | ForEach-Object { $_.Groups['address'].Value } | Sort-Object -Unique)) {
            Test-SiteAddress $link | Should -BeTrue -Because "llms-full.txt links $link"
        }
    }

    It 'has an llms.txt with a title, a summary, and links to files the site serves' {
        $Llms | Should -Match '\A# Bylaw\n\n> '
        $Llms | Should -Not -Match '\{\{'
        $links = @([regex]::Matches($Llms, '\]\((?<address>[^)]*)\)') | ForEach-Object { $_.Groups['address'].Value })
        $links | Should -Contain 'reference/dsl/'
        $links | Should -Contain 'reference/Must/'
        $links | Should -Contain 'guide/building/'
        foreach ($link in $links) {
            Test-SiteAddress $link | Should -BeTrue -Because "llms.txt links $link"
        }
    }

    It 'has an llms.txt at the site''s root, linking the newest version' {
        $links = @([regex]::Matches($RootLlms, '\]\((?<address>[^)]*)\)') | ForEach-Object { $_.Groups['address'].Value })
        $links | Should -Contain 'latest/reference/dsl/'
        $links | Where-Object { -not $_.StartsWith('latest/') } | Should -BeNullOrEmpty
    }

    It 'refuses a keyword missing from the reading order, or a name that isn''t a keyword' {
        $module = Get-Module -Name Bylaw | Select-Object -First 1
        $saved = $script:DslReferenceGroups
        try {
            $script:DslReferenceGroups = [ordered]@{ Only = @('Policy', 'Nonsense') }
            { Get-DslReferenceKeyword -Module $module } | Should -Throw '*Add Initiative*'
            $all = @(@($TopLevelKeywords) + @(& $module { $script:BylawKeywordNames }))
            $script:DslReferenceGroups = [ordered]@{ Only = $all + 'Nonsense' }
            { Get-DslReferenceKeyword -Module $module } | Should -Throw '*Nonsense*'
        }
        finally {
            $script:DslReferenceGroups = $saved
        }
    }
}

Describe 'Highlighting' {
    It 'only adds markup to <Kind>' -ForEach @(
        @{ Kind = 'PowerShell'; Function = 'ConvertTo-HighlightedPowerShell'; Text = "Policy 'a' {`n    Field x | Must -Be 'b<c>&d' # note`n    Count -Value @(1, 2)`n}" }
        @{ Kind = 'JSON'; Function = 'ConvertTo-HighlightedJson'; Text = "{`n  `"a`": `"b \`"q\`" <x>`",`n  `"n`": -1.5,`n  `"t`": [true, false, null]`n}" }
    ) {
        $html = & $Function -Text $Text
        [System.Net.WebUtility]::HtmlDecode(($html -replace '<[^>]+>', '')) | Should -BeExactly $Text
        $html | Should -Not -Match '<(?!/?span\b)'
    }

    It 'only adds markup to Bicep' {
        $text = @'
// a <comment> & more
#disable-diagnostics no-hardcoded-env-urls
targetScope = 'managementGroup'

resource policy 'Microsoft.Authorization/policyDefinitions@2025-11-01' = {
  name: 'a\'b // not a comment'
  properties: {
    'Microsoft.Storage/x': [true, null, 5, json('0.5')]
    if: { field: '[[x]' }
  }
}

output id string = policy.id
'@
        $html = ConvertTo-HighlightedBicep -Text $text
        [System.Net.WebUtility]::HtmlDecode(($html -replace '<[^>]+>', '')) | Should -BeExactly $text
        $html | Should -Not -Match '<(?!/?span\b)'
    }

    It 'colours Bicep''s comments, directives, keys, strings, keywords and literals' {
        $html = ConvertTo-HighlightedBicep -Text "// note`n#disable-diagnostics x`ntargetScope = 'a // b'`nresource policy 't' = {`n  if: true`n  'k-1': 5`n}"
        $html | Should -Match '<span class="c">// note</span>'
        $html | Should -Match '<span class="c">#disable-diagnostics x</span>'
        $html | Should -Match '<span class="k">targetScope</span>'
        $html | Should -Match '<span class="s">&#39;a // b&#39;</span>' -Because 'a // in a string is part of the string'
        $html | Should -Match '<span class="k">resource</span> policy'
        $html | Should -Match '<span class="y">if</span>: <span class="l">true</span>' -Because 'a keyword as a property name is a key'
        $html | Should -Match '<span class="y">&#39;k-1&#39;</span>: <span class="l">5</span>'
    }
}

Describe 'ConvertTo-SiteTableText' {
    It 'drops the escape from a | in code in a table row' {
        ConvertTo-SiteTableText -Text '| `a \| b` | c \| d |' | Should -BeExactly '| `a | b` | c \| d |'
    }

    It 'leaves <Case> alone' -ForEach @(
        @{ Case = 'a line that is not a table row'; Text = 'Text with `a \| b` in it.' }
        @{ Case = 'a table row in a code block'; Text = "``````text`n| ``a \| b`` |`n``````" }
    ) {
        ConvertTo-SiteTableText -Text $Text | Should -BeExactly $Text
    }
}
