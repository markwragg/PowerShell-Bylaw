# Wiki pages for build/build.ps1 (ADR-0037): a page per exported command (PlatyPS), a page per
# keyword (from its comment-based help, read inside the module), and the sidebar. Diagnostics pages
# are added from the catalogue in docs/diagnostics. tests/Build/Docs.Tests.ps1 generates every page.
# The same pages are the reference of the documentation site (ADR-0048), at the end of this file.

# The name of the file in the wiki repository that lists the pages the build generated last time,
# so it only ever replaces or removes its own pages.
$script:GeneratedPagesFile = '.bylaw-generated-pages'

# Policy and Initiative are exported, but they're the outer blocks of a .bylaw.ps1 file, not commands
# you run, so they get keyword pages and are listed first under Keywords.
$script:TopLevelKeywords = @('Policy', 'Initiative')

# Where keywords are used that don't say so in a Test-BylawParent call: the top-level blocks, values,
# and the Modify operations that check their parent through a helper.
$script:KeywordUsageFallback = @{
    Policy           = 'The top level of a .bylaw.ps1 file'
    Initiative       = 'The top level of a .bylaw.ps1 file'
    AddOrReplace     = 'Modify'
    Remove           = 'Modify'
    Param            = 'Anywhere in a Policy or Initiative, as a value'
    Arm              = 'Anywhere in a Policy or Initiative, as a value'
    ResourceGroupTag = 'Anywhere in a Policy, as a value or piped to Must; and in PolicyDefinition -Parameters'
    Current          = 'Count -Where, as a value'
    KeyVaultSecret   = 'Deployment -Parameters, as a value'
}

function Get-KeywordUsage {
    # Keyword name -> where it can be used, from the -Allowed lists of Test-BylawParent calls with
    # a literal -Keyword, and the fallback table for the rest (unless -SourceOnly).
    param([Parameter(Mandatory)] [string] $SourceRoot, [switch] $SourceOnly)

    $usage = @{}
    foreach ($file in Get-ChildItem -Path $SourceRoot -Recurse -Filter '*.ps1' -File) {
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($file.FullName, [ref] $null, [ref] $null)
        $calls = $ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.CommandAst] -and $node.GetCommandName() -eq 'Test-BylawParent' }, $true)
        foreach ($call in $calls) {
            $elements = $call.CommandElements
            $keyword = $null
            $allowed = @()
            for ($i = 1; $i -lt $elements.Count; $i++) {
                if ($elements[$i] -isnot [System.Management.Automation.Language.CommandParameterAst] -or $i + 1 -ge $elements.Count) {
                    continue
                }
                $value = $elements[$i + 1]
                switch ($elements[$i].ParameterName) {
                    'Keyword' {
                        if ($value -is [System.Management.Automation.Language.StringConstantExpressionAst]) {
                            $keyword = $value.Value
                        }
                    }
                    'Allowed' {
                        $allowed = @($value.FindAll({ param($node) $node -is [System.Management.Automation.Language.StringConstantExpressionAst] }, $true) | ForEach-Object Value)
                    }
                }
            }
            if ($keyword -and $allowed.Count -gt 0) {
                $usage[$keyword] = ($allowed | ForEach-Object { if ($_ -eq 'Where') { 'Count -Where' } else { $_ } }) -join ', '
            }
        }
    }
    if ($SourceOnly) {
        return $usage
    }
    foreach ($name in $script:KeywordUsageFallback.Keys) {
        if (-not $usage.ContainsKey($name)) {
            $usage[$name] = $script:KeywordUsageFallback[$name]
        }
    }
    $usage
}

function Get-HelpText {
    # The text of a help field, which Get-Help gives as an object, an array of them, or a string.
    param([AllowNull()] [object] $Value)

    if ($null -eq $Value) {
        return ''
    }
    $parts = foreach ($item in @($Value)) {
        if ($item -is [string]) {
            $item
        }
        elseif ($item.PSObject.Properties['Text']) {
            $item.Text
        }
        else {
            "$item"
        }
    }
    (($parts | Where-Object { $_ }) -join "`n`n").Trim()
}

function ConvertTo-KeywordPage {
    # A keyword's wiki page from its Get-Help object, laid out like PlatyPS's command pages.
    param(
        [Parameter(Mandatory)] [string] $Name,
        [Parameter(Mandatory)] [object] $Help,
        [Parameter(Mandatory)] [string] $UsedIn
    )

    $lines = [System.Collections.Generic.List[string]]::new()
    $lines.Add("# $Name")
    $lines.Add('')
    $lines.Add('## SYNOPSIS')
    $lines.Add((Get-HelpText $Help.Synopsis))
    $lines.Add('')
    $lines.Add('## SYNTAX')
    $lines.Add('')
    $lines.Add('```')
    $syntax = (($Help.syntax | Out-String -Width 200) -split "`r?`n" | Where-Object { $_.Trim() }) -join "`n"
    $lines.Add($syntax.Trim())
    $lines.Add('```')
    $lines.Add('')
    $description = if ($Help.PSObject.Properties['description']) { Get-HelpText $Help.description } else { '' }
    if ($description) {
        $lines.Add('## DESCRIPTION')
        $lines.Add($description)
        $lines.Add('')
    }
    $lines.Add('## USED IN')
    $lines.Add($UsedIn)
    $lines.Add('')
    $lines.Add('## EXAMPLES')
    $lines.Add('')
    $number = 0
    foreach ($example in @($Help.examples.example)) {
        $number++
        $lines.Add("### Example $number")
        $lines.Add('```powershell')
        $lines.Add(((Get-HelpText $example.code) -replace "`r", '').TrimEnd())
        $lines.Add('```')
        $remarks = Get-HelpText $example.remarks
        if ($remarks) {
            $lines.Add('')
            $lines.Add($remarks)
        }
        $lines.Add('')
    }
    $parameters = @(if ($Help.parameters -and $Help.parameters.PSObject.Properties['parameter']) { $Help.parameters.parameter })
    if ($parameters.Count -gt 0) {
        $lines.Add('## PARAMETERS')
        $lines.Add('')
        foreach ($parameter in $parameters) {
            $lines.Add("### -$($parameter.name)")
            $lines.Add((Get-HelpText $parameter.description))
            $lines.Add('')
            $lines.Add('```yaml')
            $lines.Add("Type: $($parameter.type.name)")
            $lines.Add("Required: $($parameter.required)")
            $lines.Add("Position: $($parameter.position)")
            $lines.Add("Accept pipeline input: $($parameter.pipelineInput)")
            $lines.Add('```')
            $lines.Add('')
        }
    }
    (($lines -join "`n").TrimEnd() + "`n")
}

function Test-RetiredCodeList {
    # Whether a string is in one of the module's lists that name codes rather than emit them:
    # $script:BylawRetiredDiagnostics, so a suppression of one can say it's retired, and
    # $script:BylawBuildWideDiagnostics, which says which codes Test-Bylaw -Partial leaves out.
    param([Parameter(Mandatory)] [System.Management.Automation.Language.Ast] $Node)

    for ($parent = $Node.Parent; $parent; $parent = $parent.Parent) {
        if ($parent -is [System.Management.Automation.Language.AssignmentStatementAst]) {
            return $parent.Left.Extent.Text -in '$script:BylawRetiredDiagnostics', '$script:BylawBuildWideDiagnostics'
        }
    }
    $false
}

function Get-SourceDiagnostic {
    # Every diagnostic code src emits, once per place: the code, and its severity where the call says
    # it ('' where it can't be read, as in a helper such as & $add 'BYL3111' ...).
    param([Parameter(Mandatory)] [string] $SourceRoot)

    foreach ($file in Get-ChildItem -Path $SourceRoot -Recurse -Filter '*.ps1' -File) {
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($file.FullName, [ref] $null, [ref] $null)
        $codes = $ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.StringConstantExpressionAst] -and $node.Value -cmatch '^BYL\d{4}$' }, $true)
        $codes = @($codes | Where-Object { -not (Test-RetiredCodeList -Node $_) })
        foreach ($code in $codes) {
            $command = $code.Parent
            while ($command -and $command -isnot [System.Management.Automation.Language.CommandAst] -and $command -isnot [System.Management.Automation.Language.InvokeMemberExpressionAst] -and $command -isnot [System.Management.Automation.Language.HashtableAst]) {
                $command = $command.Parent
            }
            $severity = ''
            if ($command -is [System.Management.Automation.Language.HashtableAst]) {
                # A problem record, @{ Code = 'BYL3128'; Warning = $true; Message = ... }: a warning
                # when it says so, otherwise an error. Or one with Severity = [BylawSeverity]::...,
                # which says which.
                $keys = @($command.KeyValuePairs | ForEach-Object { $_.Item1.Extent.Text })
                $severity = if ('Warning' -in $keys) { 'Warning' } else { 'Error' }
                foreach ($pair in $command.KeyValuePairs) {
                    if ($pair.Item1.Extent.Text -eq 'Severity' -and $pair.Item2.Extent.Text -match '^\[BylawSeverity\]::(?<severity>\w+)$') {
                        $severity = $Matches['severity']
                    }
                }
                $command = $null
            }
            if ($command -is [System.Management.Automation.Language.InvokeMemberExpressionAst]) {
                # [BylawDiagnostic]::new([BylawSeverity]::Error, 'BYL3051', ...)
                $first = @($command.Arguments)[0]
                if ($first -and $first.Extent.Text -match '^\[BylawSeverity\]::(?<severity>\w+)$') {
                    $severity = $Matches['severity']
                }
                $command = $null
            }
            if ($command -and $command.InvocationOperator -eq 'Ampersand' -and $command.CommandElements[0].Extent.Text -in '$add', '$Add', '$new') {
                # & $add 'BYL3001' message location [severity], and the & $new helpers: they report an
                # error unless a [BylawSeverity] argument, wherever it is, says otherwise.
                $severity = 'Error'
                foreach ($element in $command.CommandElements | Select-Object -Skip 2) {
                    if ($element.Extent.Text -match '^\(?\[BylawSeverity\]::(?<severity>\w+)\)?$') {
                        $severity = $Matches['severity']
                    }
                }
                $command = $null
            }
            if ($command) {
                $elements = $command.CommandElements
                for ($i = 0; $i -lt $elements.Count - 1; $i++) {
                    if ($elements[$i] -is [System.Management.Automation.Language.CommandParameterAst] -and $elements[$i].ParameterName -eq 'Severity') {
                        $severity = $elements[$i + 1].Extent.Text -replace '^\[BylawSeverity\]::', ''
                    }
                }
                # Add-BylawResolutionDiagnostic reports an error unless it says otherwise.
                if (-not $severity -and $command.GetCommandName() -eq 'Add-BylawResolutionDiagnostic') {
                    $severity = 'Error'
                }
            }
            [pscustomobject]@{ Code = $code.Value; Severity = $severity; File = $file.Name; Line = $code.Extent.StartLineNumber }
        }

        # Codes at the start of a message that is thrown or written as a warning, as in
        # throw "BYL2010: Alias snapshot ... was not found." A code mentioned inside a message, as in
        # "(BYL1059)", has no colon after it and isn't counted.
        $messages = $ast.FindAll({ param($node) ($node -is [System.Management.Automation.Language.StringConstantExpressionAst] -or $node -is [System.Management.Automation.Language.ExpandableStringExpressionAst]) -and $node.Value -cmatch '(?:^|\s)BYL\d{4}: ' }, $true)
        foreach ($message in $messages) {
            $severity = ''
            for ($node = $message.Parent; $node; $node = $node.Parent) {
                if ($node -is [System.Management.Automation.Language.ThrowStatementAst]) {
                    $severity = 'Error'
                    break
                }
                if ($node -is [System.Management.Automation.Language.CommandAst]) {
                    $name = $node.GetCommandName()
                    if ($name -eq 'Write-Warning') {
                        $severity = 'Warning'
                        break
                    }
                    if ($name -eq 'New-BylawErrorRecord') {
                        $severity = 'Error'
                        break
                    }
                }
            }
            foreach ($match in [regex]::Matches($message.Value, '(?:^|\s)(BYL\d{4}): ')) {
                [pscustomobject]@{ Code = $match.Groups[1].Value; Severity = $severity; File = $file.Name; Line = $message.Extent.StartLineNumber }
            }
        }
    }
}

function Get-DiagnosticCatalogue {
    # The catalogue ranges in docs/diagnostics, in order: one data file per range (ADR-0037).
    param([Parameter(Mandatory)] [string] $Path)

    if (-not (Test-Path $Path)) {
        return
    }
    foreach ($file in Get-ChildItem -Path $Path -Filter 'BYL*xxx.psd1' -File | Sort-Object Name) {
        $data = Import-PowerShellDataFile -Path $file.FullName
        $data['File'] = $file.Name
        $data
    }
}

function Get-AdrLink {
    # A markdown link to an ADR by its number, or '' when there is no such ADR.
    param([Parameter(Mandatory)] [string] $Number, [Parameter(Mandatory)] [string] $AdrPath, [Parameter(Mandatory)] [string] $RepositoryUrl)

    $file = Get-ChildItem -Path $AdrPath -Filter "$Number-*.md" -File | Select-Object -First 1
    if (-not $file) {
        return ''
    }
    "[ADR-$Number]($RepositoryUrl/blob/main/docs/adr/$($file.Name))"
}

function ConvertTo-DiagnosticRangePage {
    # The wiki page for one range: a table of its codes, then a section per code, so a code can be
    # linked as Diagnostics-BYL3xxx#byl3029. Retired codes come last, each with a section of its own,
    # so a link to one from an older release still finds it.
    param(
        [Parameter(Mandatory)] [System.Collections.IDictionary] $Range,
        [Parameter(Mandatory)] [string] $AdrPath,
        [Parameter(Mandatory)] [string] $RepositoryUrl
    )

    $live = @($Range.Diagnostics | Where-Object { -not $_.ContainsKey('Retired') })
    $retired = @($Range.Diagnostics | Where-Object { $_.ContainsKey('Retired') })
    $lines = [System.Collections.Generic.List[string]]::new()
    $lines.Add("# $($Range.Range): $($Range.Title)")
    $lines.Add('')
    $lines.Add($Range.Description)
    $lines.Add('')
    $lines.Add('| Code | Severity | Meaning |')
    $lines.Add('|---|---|---|')
    foreach ($entry in $live) {
        $lines.Add("| [$($entry.Code)](#$($entry.Code.ToLowerInvariant())) | $($entry.Severity) | $($entry.Title) |")
    }
    foreach ($entry in $live) {
        $lines.Add('')
        $lines.Add("## $($entry.Code)")
        $lines.Add('')
        $lines.Add("**$($entry.Title)** ($($entry.Severity.ToLowerInvariant()))")
        $lines.Add('')
        $lines.Add($entry.Explanation)
        $lines.Add('')
        $lines.Add("**To fix it:** $($entry.Fix)")
        if ($entry.ContainsKey('Example')) {
            $lines.Add('')
            $lines.Add('For example:')
            $lines.Add('')
            $lines.Add('```powershell')
            $lines.Add(($entry.Example -replace "`r", '').TrimEnd())
            $lines.Add('```')
        }
        if ($entry.ContainsKey('Adr')) {
            $link = Get-AdrLink -Number $entry.Adr -AdrPath $AdrPath -RepositoryUrl $RepositoryUrl
            if ($link) {
                $lines.Add('')
                $lines.Add("See $link.")
            }
        }
    }
    if ($retired.Count -gt 0) {
        $lines.Add('')
        $lines.Add('## Retired codes')
        $lines.Add('')
        $lines.Add('These codes are no longer reported. Each keeps its number, which is never given to another check.')
        foreach ($entry in $retired) {
            $lines.Add('')
            $lines.Add("### $($entry.Code)")
            $lines.Add('')
            $lines.Add("**$($entry.Title)** (retired on $($entry.Retired))")
            $lines.Add('')
            $lines.Add($entry.Reason)
            if ($entry.ContainsKey('Adr')) {
                $link = Get-AdrLink -Number $entry.Adr -AdrPath $AdrPath -RepositoryUrl $RepositoryUrl
                if ($link) {
                    $lines.Add('')
                    $lines.Add("See $link.")
                }
            }
        }
    }
    (($lines -join "`n") + "`n")
}

function ConvertTo-DiagnosticIndexPage {
    # The Diagnostics page: what a diagnostic is, and the ranges.
    param([Parameter(Mandatory)] [object[]] $Ranges)

    $lines = [System.Collections.Generic.List[string]]::new()
    $lines.Add('# Diagnostics')
    $lines.Add('')
    $lines.Add('Build-Bylaw reports problems as diagnostics, written as `file:line [Keyword] BYLnnnn: message`. An error stops the build, and no files are written; a warning is reported and the build carries on. Each code below explains what the problem is and how to fix it.')
    $lines.Add('')
    $lines.Add('| Codes | Reported | Count |')
    $lines.Add('|---|---|---|')
    foreach ($range in $Ranges) {
        # A markdown link: the | in a [[label|page]] link would split the table cell.
        $lines.Add("| [$($range.Range)](Diagnostics-$($range.Range)) | $($range.Title) | $(@($range.Diagnostics | Where-Object { -not $_.ContainsKey('Retired') }).Count) |")
    }
    (($lines -join "`n") + "`n")
}

function New-WikiPageSet {
    # Writes every generated page to OutputPath: commands, keywords, diagnostics and the sidebar.
    # Returns the page names written, without .md.
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory)] [string] $SourceRoot,
        [Parameter(Mandatory)] [string] $OutputPath,

        # The diagnostics catalogue and the ADRs it links to. Default: docs/ beside SourceRoot.
        [string] $DiagnosticsPath = (Join-Path (Split-Path -Parent $SourceRoot) 'docs/diagnostics'),
        [string] $AdrPath = (Join-Path (Split-Path -Parent $SourceRoot) 'docs/adr'),
        [string] $RepositoryUrl = 'https://github.com/markwragg/PowerShell-Bylaw'
    )

    if (-not $PSCmdlet.ShouldProcess($OutputPath, 'Generate wiki pages')) {
        return
    }
    $null = New-Item -ItemType Directory -Path $OutputPath -Force
    $utf8NoBom = [System.Text.UTF8Encoding]::new($false)
    $module = Import-Module -Name (Join-Path $SourceRoot 'Bylaw.psd1') -Force -PassThru -ErrorAction Stop
    $topLevel = @($script:TopLevelKeywords | Where-Object { $module.ExportedFunctions.ContainsKey($_) })
    $commands = @($module.ExportedFunctions.Keys | Where-Object { $_ -notin $topLevel } | Sort-Object)
    # The top-level blocks first, then the other keywords in order.
    $keywords = @($topLevel) + @(& $module { $script:BylawKeywordNames } | Sort-Object)

    # Commands: PlatyPS, as in the maintainer's other modules.
    $null = New-MarkdownHelp -Command $commands -OutputFolder $OutputPath -NoMetadata -Force -ErrorAction Stop
    foreach ($command in $commands) {
        $path = Join-Path $OutputPath "$command.md"
        $text = [System.IO.File]::ReadAllText($path) -replace "`r`n", "`n"
        # PlatyPS 0.12 lists PowerShell 7.4's ProgressAction common parameter as the command's own.
        $text = $text -replace ' ?\[-ProgressAction <ActionPreference>\]', ''
        $text = $text -replace '(?s)### -ProgressAction\n.*?(?=\n### )', ''
        [System.IO.File]::WriteAllText($path, $text, $utf8NoBom)
    }

    # Keywords: private functions, so their help is read inside the module.
    $usage = Get-KeywordUsage -SourceRoot $SourceRoot
    foreach ($keyword in $keywords) {
        $help = & $module { param($Name) Get-Help -Name $Name -Full } $keyword
        $usedIn = if ($usage.ContainsKey($keyword)) { $usage[$keyword] } else { throw "No usage known for keyword '$keyword'. Add it to `$KeywordUsageFallback in build/Docs.ps1." }
        [System.IO.File]::WriteAllText((Join-Path $OutputPath "$keyword.md"), (ConvertTo-KeywordPage -Name $keyword -Help $help -UsedIn $usedIn), $utf8NoBom)
    }

    # Diagnostics: a page per range in the catalogue, and an index.
    $ranges = @(Get-DiagnosticCatalogue -Path $DiagnosticsPath)
    $diagnosticPages = @()
    if ($ranges.Count -gt 0) {
        foreach ($range in $ranges) {
            $page = "Diagnostics-$($range.Range)"
            [System.IO.File]::WriteAllText((Join-Path $OutputPath "$page.md"), (ConvertTo-DiagnosticRangePage -Range $range -AdrPath $AdrPath -RepositoryUrl $RepositoryUrl), $utf8NoBom)
            $diagnosticPages += $page
        }
        [System.IO.File]::WriteAllText((Join-Path $OutputPath 'Diagnostics.md'), (ConvertTo-DiagnosticIndexPage -Ranges $ranges), $utf8NoBom)
        $diagnosticPages = @('Diagnostics') + $diagnosticPages
    }

    $sidebar = [System.Collections.Generic.List[string]]::new()
    $sidebar.Add('**[[Home]]**')
    $sidebar.Add('')
    # The wiki describes main; the documentation site has the pages for each version (ADR-0048).
    $sidebar.Add("These pages describe ``main``. For the version you have installed, see the [documentation site]($(& $module { [BylawDiagnostic]::SiteUrl })/).")
    $sidebar.Add('')
    $sidebar.Add('**Commands**')
    foreach ($command in $commands) { $sidebar.Add("* [[$command]]") }
    $sidebar.Add('')
    $sidebar.Add('**Keywords**')
    foreach ($keyword in $keywords) { $sidebar.Add("* [[$keyword]]") }
    if ($ranges.Count -gt 0) {
        $sidebar.Add('')
        $sidebar.Add('**[[Diagnostics]]**')
        foreach ($range in $ranges) { $sidebar.Add("* [[$($range.Range): $($range.Title)|Diagnostics-$($range.Range)]]") }
    }
    [System.IO.File]::WriteAllText((Join-Path $OutputPath '_Sidebar.md'), (($sidebar -join "`n") + "`n"), $utf8NoBom)

    [string[]] (@($commands) + @($keywords) + $diagnosticPages + '_Sidebar')
}

function Sync-WikiPageSet {
    # Copies the generated pages into a wiki clone. Removes pages the build generated last time but
    # not now, and refuses to replace a page it didn't generate, such as one written by hand.
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory)] [string] $GeneratedPath,
        [Parameter(Mandatory)] [string] $WikiPath
    )

    $listPath = Join-Path $WikiPath $script:GeneratedPagesFile
    $previous = if (Test-Path $listPath) { @(Get-Content -Path $listPath | Where-Object { $_ }) } else { @() }
    $pages = @(Get-ChildItem -Path $GeneratedPath -Filter '*.md' -File | ForEach-Object BaseName | Sort-Object)

    $conflicts = @($pages | Where-Object { $_ -notin $previous -and (Test-Path (Join-Path $WikiPath "$_.md")) })
    if ($conflicts.Count -gt 0) {
        throw "The wiki already has pages the build didn't generate: $($conflicts -join ', '). Rename or remove them in the wiki, so the build doesn't overwrite them."
    }
    foreach ($stale in @($previous | Where-Object { $_ -notin $pages })) {
        $stalePath = Join-Path $WikiPath "$stale.md"
        if ((Test-Path $stalePath) -and $PSCmdlet.ShouldProcess($stalePath, 'Remove page')) {
            Remove-Item -Path $stalePath
        }
    }
    if ($PSCmdlet.ShouldProcess($WikiPath, "Write $($pages.Count) pages")) {
        foreach ($page in $pages) {
            Copy-Item -Path (Join-Path $GeneratedPath "$page.md") -Destination (Join-Path $WikiPath "$page.md") -Force
        }
        [System.IO.File]::WriteAllText($listPath, (($pages -join "`n") + "`n"), [System.Text.UTF8Encoding]::new($false))
    }
    [string[]] $pages
}

# The documentation site (ADR-0048). Its sources are assembled in out/site-src: the hand-written
# pages in docs/site, the wiki's generated pages as the reference, and the ADRs as the decisions.
# Zensical then builds them, or mike deploys them as a version.

function ConvertTo-SiteLink {
    # Rewrites the relative links in one page of Markdown. Each link target goes to $Resolve, which
    # returns the new target, or $null to keep it. Links to web addresses, mail and anchors on the
    # same page are left alone, as are links inside code.
    param([Parameter(Mandatory)] [AllowEmptyString()] [string] $Text, [Parameter(Mandatory)] [scriptblock] $Resolve)

    # The match evaluator below is a script block of its own, so it takes the resolver from here.
    $resolver = $Resolve
    $parts = [regex]::Split($Text, '(?ms)(^```.*?^```|`[^`\n]*`)')
    $result = for ($index = 0; $index -lt $parts.Count; $index++) {
        if ($index % 2 -eq 1) {
            # A code block or code span, kept as it is.
            $parts[$index]
            continue
        }
        [regex]::Replace($parts[$index], '\]\((?<target>[^)\s]+)\)', {
                param($match)
                $target = $match.Groups['target'].Value
                if ($target -match '^([a-z][a-z0-9+.-]*:|#)') {
                    return $match.Value
                }
                $new = & $resolver $target
                if ($null -eq $new) { $match.Value } else { "]($new)" }
            })
    }
    $result -join ''
}

function ConvertFrom-WikiSidebar {
    # The navigation of the reference, from the wiki's generated sidebar, so the site lists the
    # pages in the same order and sections: Commands, Keywords and Diagnostics, each a list of
    # @{ Title; Page }.
    param([Parameter(Mandatory)] [string] $Path)

    $sections = [ordered]@{}
    $current = $null
    foreach ($line in [System.IO.File]::ReadAllLines($Path)) {
        if ($line -match '^\*\*(\[\[)?(?<name>[^\]|]+?)(\]\])?\*\*$') {
            $name = $Matches['name']
            if ($name -eq 'Home') {
                $current = $null
                continue
            }
            $current = [System.Collections.Generic.List[object]]::new()
            $sections[$name] = $current
            if ($line.Contains('[[')) {
                # A section that is a page itself, such as Diagnostics: its overview comes first.
                $current.Add(@{ Title = 'Overview'; Page = $name })
            }
        }
        elseif ($null -ne $current -and $line -match '^\* \[\[(?<label>[^\]|]+)(\|(?<page>[^\]]+))?\]\]$') {
            $page = if ($Matches['page']) { $Matches['page'] } else { $Matches['label'] }
            $current.Add(@{ Title = $Matches['label']; Page = $page })
        }
    }
    $sections
}

function ConvertTo-YamlString {
    # A YAML single-quoted scalar.
    param([Parameter(Mandatory)] [string] $Text)

    "'$($Text.Replace("'", "''"))'"
}

function New-SiteSource {
    # Assembles the site's sources in OutputPath: docs/ with every page, and mkdocs.yml, the base
    # configuration from SitePath with the generated nav added. Returns the configuration's path.
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)] [string] $SourceRoot,
        [Parameter(Mandatory)] [string] $OutputPath,

        # The hand-written pages and base configuration, the ADRs and the diagnostics catalogue.
        # Default: docs/ beside SourceRoot.
        [string] $SitePath = (Join-Path (Split-Path -Parent $SourceRoot) 'docs/site'),
        [string] $AdrPath = (Join-Path (Split-Path -Parent $SourceRoot) 'docs/adr'),
        [string] $DiagnosticsPath = (Join-Path (Split-Path -Parent $SourceRoot) 'docs/diagnostics'),
        [string] $RepositoryUrl = 'https://github.com/markwragg/PowerShell-Bylaw'
    )

    if (-not $PSCmdlet.ShouldProcess($OutputPath, 'Assemble the documentation site')) {
        return
    }
    if (Test-Path $OutputPath) {
        Remove-Item -Path $OutputPath -Recurse -Force
    }
    $docs = Join-Path $OutputPath 'docs'
    $utf8NoBom = [System.Text.UTF8Encoding]::new($false)
    $repositoryRoot = Split-Path -Parent $SourceRoot

    # The hand-written pages, as they are.
    $null = New-Item -ItemType Directory -Path $docs -Force
    foreach ($item in @(Get-ChildItem -Path $SitePath -Exclude 'mkdocs.yml')) {
        Copy-Item -Path $item.FullName -Destination $docs -Recurse
    }
    # The logo, for the header and the favicon.
    $assets = Join-Path $docs 'assets'
    $null = New-Item -ItemType Directory -Path $assets -Force
    Copy-Item -Path (Join-Path $repositoryRoot 'bylaw-logo.png') -Destination $assets

    # The reference: the wiki's pages. A wiki links its pages by name, and the diagnostics pages
    # link the ADRs on GitHub; on the site, both are pages beside them.
    $reference = Join-Path $docs 'reference'
    $pages = @(New-WikiPageSet -SourceRoot $SourceRoot -OutputPath $reference -DiagnosticsPath $DiagnosticsPath -AdrPath $AdrPath -RepositoryUrl $RepositoryUrl)
    $sidebarPath = Join-Path $reference '_Sidebar.md'
    $navigation = ConvertFrom-WikiSidebar -Path $sidebarPath
    Remove-Item -Path $sidebarPath
    $adrPrefix = "$RepositoryUrl/blob/main/docs/adr/"
    foreach ($page in @($pages | Where-Object { $_ -ne '_Sidebar' })) {
        $path = Join-Path $reference "$page.md"
        $text = [System.IO.File]::ReadAllText($path)
        $text = $text.Replace("]($adrPrefix", '](../decisions/')
        $text = ConvertTo-SiteLink -Text $text -Resolve {
            param($Target)
            $name, $anchor = $Target -split '#', 2
            if ($name -in $pages -and -not $name.EndsWith('.md')) {
                "$name.md$(if ($anchor) { "#$anchor" })"
            }
        }
        [System.IO.File]::WriteAllText($path, $text, $utf8NoBom)
    }

    # The full reference, every keyword and command on one page, and the same text for AI agents
    # as llms-full.txt, with llms.txt, a map of the site, at the version's root.
    $module = Get-Module -Name Bylaw | Select-Object -First 1
    $dsl = ConvertTo-DslReferencePage -Module $module -SourceRoot $SourceRoot -SiteLink {
        param($Path)
        if ($Path.StartsWith('reference/')) { $Path.Substring(10) } else { "../$Path" }
    }
    [System.IO.File]::WriteAllText((Join-Path $reference 'dsl.md'), $dsl, $utf8NoBom)
    $full = ConvertTo-DslReferencePage -Module $module -SourceRoot $SourceRoot -SiteLink { param($Path) ConvertTo-SiteAddress -Page $Path }
    [System.IO.File]::WriteAllText((Join-Path $docs 'llms-full.txt'), $full, $utf8NoBom)
    [System.IO.File]::WriteAllText((Join-Path $docs 'llms.txt'), (ConvertTo-LlmsText -Module $module -SourceRoot $SourceRoot), $utf8NoBom)

    # The Agent Skill, as a download for agents other than Claude Code, which installs it from the
    # repository's marketplace: a bylaw folder holding SKILL.md and its references.
    $skillPath = Join-Path $repositoryRoot 'skills/bylaw'
    if (Test-Path -LiteralPath $skillPath) {
        Compress-Archive -Path $skillPath -DestinationPath (Join-Path $docs 'bylaw-skill.zip') -Force
    }

    # The decisions: every ADR and its assets. The index is the folder's README. A link out of
    # docs/adr, such as to a script's README, goes to the file on GitHub.
    $decisions = Join-Path $docs 'decisions'
    $adrRoot = (Resolve-Path $AdrPath).Path
    $adrs = [System.Collections.Generic.List[object]]::new()
    foreach ($file in @(Get-ChildItem -Path $AdrPath -Filter '*.md' -File -Recurse)) {
        $relative = [System.IO.Path]::GetRelativePath($adrRoot, $file.FullName).Replace('\', '/')
        $isIndex = $relative -eq 'README.md'
        $target = Join-Path $decisions $(if ($isIndex) { 'index.md' } else { $relative })
        $null = New-Item -ItemType Directory -Path ([System.IO.Path]::GetDirectoryName($target)) -Force
        $folder = $file.DirectoryName
        $text = ConvertTo-SiteLink -Text ([System.IO.File]::ReadAllText($file.FullName)) -Resolve {
            param($Target)
            $name, $anchor = $Target -split '#', 2
            $full = [System.IO.Path]::GetFullPath((Join-Path $folder $name))
            $suffix = if ($anchor) { "#$anchor" } else { '' }
            $inside = [System.IO.Path]::GetRelativePath($adrRoot, $full)
            if ($inside.StartsWith('..')) {
                $fromRoot = [System.IO.Path]::GetRelativePath($repositoryRoot, $full).Replace('\', '/')
                "$RepositoryUrl/blob/main/$fromRoot$suffix"
            }
            elseif ($inside.Replace('\', '/') -eq 'README.md') {
                $fromHere = [System.IO.Path]::GetRelativePath($folder, (Join-Path $adrRoot 'index.md')).Replace('\', '/')
                "$fromHere$suffix"
            }
        }
        [System.IO.File]::WriteAllText($target, $text, $utf8NoBom)
        if ($relative -match '^(?<number>\d{4})-[^/]+\.md$') {
            $title = ([regex]::Match($text, '(?m)^# (?<title>.+)$')).Groups['title'].Value
            $adrs.Add(@{ Title = "$($Matches['number']): $title"; Page = "decisions/$relative" })
        }
    }

    # Every page, as the site's Markdown reads tables rather than GitHub's.
    foreach ($file in @(Get-ChildItem -Path $docs -Filter '*.md' -File -Recurse)) {
        $text = [System.IO.File]::ReadAllText($file.FullName)
        $site = ConvertTo-SiteTableText -Text $text
        if ($site -cne $text) {
            [System.IO.File]::WriteAllText($file.FullName, $site, $utf8NoBom)
        }
    }

    # The configuration: the base file, whose nav of hand-written pages comes last, then the
    # generated sections of the nav.
    $base = [System.IO.File]::ReadAllText((Join-Path $SitePath 'mkdocs.yml')).Replace("`r`n", "`n").TrimEnd()
    if ($base -notmatch '(?m)^nav:\n(  [^\n]*\n?)+\z') {
        throw "$(Join-Path $SitePath 'mkdocs.yml') must end with its nav, so the build can add the reference and decisions to it."
    }
    $nav = [System.Collections.Generic.List[string]]::new()
    $nav.Add('  - Reference:')
    $nav.Add('      - Full reference: reference/dsl.md')
    foreach ($section in $navigation.Keys) {
        $nav.Add("      - $(ConvertTo-YamlString $section):")
        foreach ($entry in $navigation[$section]) {
            $nav.Add("          - $(ConvertTo-YamlString $entry.Title): reference/$($entry.Page).md")
        }
    }
    $nav.Add('  - Decisions:')
    $nav.Add('      - Overview: decisions/index.md')
    # The ADRs in a group of their own, which the sidebar shows collapsed until one is open: a top-
    # level section is always expanded, and there are nearly 50 of them.
    $nav.Add('      - All decisions:')
    foreach ($adr in $adrs | Sort-Object { $_.Page }) {
        $nav.Add("          - $(ConvertTo-YamlString $adr.Title): $($adr.Page)")
    }
    $configuration = $base + "`n" + ($nav -join "`n") + "`n"
    $configPath = Join-Path $OutputPath 'mkdocs.yml'
    [System.IO.File]::WriteAllText($configPath, $configuration, $utf8NoBom)
    $configPath
}

# The full reference, and llms.txt: generated from the keywords' help, the
# module's commands and the site's nav, so they follow any rename. The reference page is for people
# and agents alike; llms-full.txt is the same text, and llms.txt is a map of the site for agents
# (https://llmstxt.org).

# The order the language reference reads in. Every keyword is in one group, which the build checks,
# so a new keyword can't be left out.
$script:DslReferenceGroups = [ordered]@{
    'Files and blocks'                    = @('Policy', 'Initiative', 'Properties', 'Parameter', 'Resource', 'When', 'Require')
    'Conditions'                          = @('Field', 'Tag', 'ResourceGroupTag', 'Caller', 'Must', 'AnyOf', 'AllOf', 'Each', 'Element', 'Count', 'Current', 'Condition')
    'Values'                              = @('Param', 'Arm')
    'Effects'                             = @('Effect', 'DenyAction', 'Manual', 'Modify', 'AddOrReplace', 'Add', 'Remove', 'Append', 'AuditIfNotExists', 'DeployIfNotExists', 'Deployment', 'KeyVaultSecret', 'Kubernetes', 'AddToNetworkGroup')
    'Initiatives'                         = @('PolicyDefinition', 'DefinitionGroup')
}

function Get-DslReferenceKeyword {
    # Every keyword, in the reference's order, as @{ Group; Name }. Throws when a keyword isn't in a
    # group, or a group names one that doesn't exist.
    param([Parameter(Mandatory)] [psmoduleinfo] $Module)

    $keywords = @($script:TopLevelKeywords) + @(& $Module { $script:BylawKeywordNames })
    $grouped = @(foreach ($group in $script:DslReferenceGroups.Keys) { $script:DslReferenceGroups[$group] })
    $missing = @($keywords | Where-Object { $_ -notin $grouped })
    if ($missing.Count -gt 0) {
        throw "Add $($missing -join ', ') to `$DslReferenceGroups in build/Docs.ps1, so the language reference lists it."
    }
    $unknown = @($grouped | Where-Object { $_ -notin $keywords })
    if ($unknown.Count -gt 0) {
        throw "`$DslReferenceGroups in build/Docs.ps1 lists $($unknown -join ', '), which isn't a keyword."
    }
    foreach ($group in $script:DslReferenceGroups.Keys) {
        foreach ($name in $script:DslReferenceGroups[$group]) {
            @{ Group = $group; Name = $name }
        }
    }
}

function Get-HelpSyntax {
    # A command's syntax lines from its Get-Help object, one per parameter set, without the common
    # parameters every command has.
    param([Parameter(Mandatory)] [object] $Help)

    $text = $Help.syntax | Out-String -Width 4096
    @($text -split "`r?`n" | Where-Object { $_.Trim() } | ForEach-Object { $_.Trim().Replace(' [<CommonParameters>]', '') })
}

function ConvertTo-MarkdownTableCell {
    # Text for one table cell: a single line, with | escaped as GitHub needs, even in code.
    param([AllowEmptyString()] [string] $Text)
    (($Text -replace '\s*\r?\n\s*', ' ').Trim()).Replace('|', '\|')
}

function ConvertTo-DslReferencePage {
    # The whole language on one Markdown page: each keyword's synopsis, where it is used, syntax,
    # parameters and first example, in the reading order of $DslReferenceGroups, then the commands.
    param(
        [Parameter(Mandatory)] [psmoduleinfo] $Module,
        [Parameter(Mandatory)] [string] $SourceRoot,
        # A link to a file of the site from its path under docs, such as reference/Must.md: a
        # relative Markdown link on the site's page, and the page's address in llms-full.txt.
        [Parameter(Mandatory)] [scriptblock] $SiteLink,
        [string] $LandingPath = (Join-Path (Split-Path -Parent $SourceRoot) 'docs/landing')
    )

    $usage = Get-KeywordUsage -SourceRoot $SourceRoot
    $keywords = @(Get-DslReferenceKeyword -Module $Module)
    $lines = [System.Collections.Generic.List[string]]::new()
    $lines.Add('# Full reference')
    $lines.Add('')
    $lines.Add("Every Bylaw keyword and command for Bylaw $($Module.Version), generated from their help. Each keyword's own page has every example; the [guide]($(& $SiteLink 'guide/writing-policies.md')) explains how they fit together. This page is also published as plain text, [llms-full.txt]($(& $SiteLink 'llms-full.txt')), for AI agents.")
    $lines.Add('')
    $lines.Add('A `.bylaw.ps1` file holds `Policy` and `Initiative` blocks. Inside a `Policy`, `Resource` names the resource type, `Require` blocks say what a compliant resource has, and one effect keyword says what Azure does about one that doesn''t. Keywords other than `Policy` and `Initiative` exist only inside those blocks. Check a file with `Build-Bylaw -Restricted`.')
    $lines.Add('')
    $example = @(Get-ChildItem -Path $LandingPath -Filter '*.bylaw.ps1' -File | Select-Object -First 1)
    if ($example.Count -eq 1) {
        $lines.Add("A whole file, ``$($example[0].Name)``:")
        $lines.Add('')
        $lines.Add('```powershell')
        $lines.Add(([System.IO.File]::ReadAllText($example[0].FullName) -replace "`r`n", "`n").TrimEnd())
        $lines.Add('```')
        $lines.Add('')
    }

    $group = $null
    foreach ($keyword in $keywords) {
        if ($keyword.Group -ne $group) {
            $group = $keyword.Group
            $lines.Add("## $group")
            $lines.Add('')
        }
        $name = $keyword.Name
        $help = & $Module { param($Name) Get-Help -Name $Name -Full } $name
        $lines.Add("### $name")
        $lines.Add('')
        $lines.Add("$(Get-HelpText $help.Synopsis) Used in: $($usage[$name]). [More]($(& $SiteLink "reference/$name.md"))")
        $lines.Add('')
        $lines.Add('```')
        foreach ($syntax in Get-HelpSyntax -Help $help) { $lines.Add($syntax) }
        $lines.Add('```')
        $lines.Add('')
        $parameters = @(if ($help.parameters -and $help.parameters.PSObject.Properties['parameter']) { $help.parameters.parameter })
        if ($parameters.Count -gt 0) {
            $lines.Add('| Parameter | Description |')
            $lines.Add('|---|---|')
            foreach ($parameter in $parameters) {
                $lines.Add("| ``-$($parameter.name)`` | $(ConvertTo-MarkdownTableCell (Get-HelpText $parameter.description)) |")
            }
            $lines.Add('')
        }
        $first = @($help.examples.example)[0]
        if ($first) {
            $lines.Add('```powershell')
            $lines.Add(((Get-HelpText $first.code) -replace "`r", '').TrimEnd())
            $lines.Add('```')
            $lines.Add('')
        }
    }

    $lines.Add('## Commands')
    $lines.Add('')
    $commands = @($Module.ExportedFunctions.Keys | Where-Object { $_ -notin $script:TopLevelKeywords } | Sort-Object)
    foreach ($command in $commands) {
        $help = Get-Help -Name $command -Full
        $lines.Add("### $command")
        $lines.Add('')
        $lines.Add("$(Get-HelpText $help.Synopsis) [More]($(& $SiteLink "reference/$command.md"))")
        $lines.Add('')
        $lines.Add('```')
        foreach ($syntax in Get-HelpSyntax -Help $help) { $lines.Add($syntax) }
        $lines.Add('```')
        $lines.Add('')
    }
    $lines.Add('## Diagnostics')
    $lines.Add('')
    $lines.Add("Every problem ``Build-Bylaw`` and ``ConvertTo-Bylaw`` report has a code, such as BYL2002, and a link to its explanation and fix. The [diagnostics]($(& $SiteLink 'reference/Diagnostics.md')) list them all.")
    (($lines -join "`n").TrimEnd() + "`n")
}

function Get-SiteNavEntry {
    # The hand-written pages in the site's base nav, in order, as @{ Section; Title; Page }, with
    # Page as the Markdown path. Links to other sites are left out.
    param([Parameter(Mandatory)] [string] $ConfigPath)

    $section = $null
    $inNav = $false
    foreach ($line in [System.IO.File]::ReadAllLines($ConfigPath)) {
        if ($line -eq 'nav:') {
            $inNav = $true
            continue
        }
        if (-not $inNav) {
            continue
        }
        if ($line -notmatch '^(?<indent>\s+)- (?<title>[^:]+):\s*(?<page>\S*)\s*$') {
            continue
        }
        $topLevel = $Matches['indent'].Length -eq 2
        if ($topLevel) {
            # A section heading, with no page, or a page of its own outside any section.
            $section = if ($Matches['page']) { $null } else { $Matches['title'].Trim() }
        }
        if ($Matches['page'] -like '*.md') {
            @{ Section = $section; Title = $Matches['title'].Trim(); Page = $Matches['page'] }
        }
    }
}

function ConvertTo-SiteAddress {
    # A page's address on the site from its Markdown path, as the site serves it, with directory
    # addresses: guide/building.md is guide/building/, and index.md is the folder. Other files,
    # such as llms-full.txt, are served at their path.
    param([Parameter(Mandatory)] [string] $Page, [string] $Prefix = '')

    if (-not $Page.EndsWith('.md')) {
        return "$Prefix$Page"
    }
    $address = if ($Page -eq 'index.md') { $(if ($Prefix) { '' } else { './' }) } elseif ($Page.EndsWith('/index.md')) { $Page.Substring(0, $Page.Length - 8) } else { $Page.Substring(0, $Page.Length - 3) + '/' }
    "$Prefix$address"
}

function ConvertTo-LlmsText {
    # llms.txt: the hand-written introduction in docs/llms/llms.txt, then links to the guide, the
    # reference and every keyword's and command's page. Prefix is put before every address: empty
    # in a site version, where links are relative to it, and latest/ at the site's root.
    param(
        [Parameter(Mandatory)] [psmoduleinfo] $Module,
        [Parameter(Mandatory)] [string] $SourceRoot,
        [string] $Prefix = '',
        [string] $TemplatePath = (Join-Path (Split-Path -Parent $SourceRoot) 'docs/llms/llms.txt'),
        [string] $SiteConfigPath = (Join-Path (Split-Path -Parent $SourceRoot) 'docs/site/mkdocs.yml')
    )

    $links = [System.Collections.Generic.List[string]]::new()
    $links.Add('## Language reference')
    $links.Add('')
    $links.Add("- [Full reference]($(ConvertTo-SiteAddress -Page 'reference/dsl.md' -Prefix $Prefix)): every keyword and command, with its syntax, parameters and an example")
    $links.Add("- [llms-full.txt]($($Prefix)llms-full.txt): the same page as plain Markdown")
    $links.Add("- [Diagnostics]($(ConvertTo-SiteAddress -Page 'reference/Diagnostics.md' -Prefix $Prefix)): every BYL code, what it means and how to fix it")
    $links.Add('')
    $links.Add('## Guide')
    $links.Add('')
    foreach ($entry in Get-SiteNavEntry -ConfigPath $SiteConfigPath) {
        $links.Add("- [$($entry.Title)]($(ConvertTo-SiteAddress -Page $entry.Page -Prefix $Prefix))")
    }
    $links.Add('')
    $links.Add('## Optional')
    $links.Add('')
    foreach ($keyword in Get-DslReferenceKeyword -Module $Module) {
        $synopsis = Get-HelpText (& $Module { param($Name) (Get-Help -Name $Name).Synopsis } $keyword.Name)
        $links.Add("- [$($keyword.Name)]($(ConvertTo-SiteAddress -Page "reference/$($keyword.Name).md" -Prefix $Prefix)): $synopsis")
    }
    foreach ($command in @($Module.ExportedFunctions.Keys | Where-Object { $_ -notin $script:TopLevelKeywords } | Sort-Object)) {
        $synopsis = Get-HelpText (Get-Help -Name $command).Synopsis
        $links.Add("- [$command]($(ConvertTo-SiteAddress -Page "reference/$command.md" -Prefix $Prefix)): $synopsis")
    }
    $links.Add("- [Decisions]($(ConvertTo-SiteAddress -Page 'decisions/index.md' -Prefix $Prefix)): the architecture decision records behind the language")

    $template = [System.IO.File]::ReadAllText($TemplatePath) -replace "`r`n", "`n"
    if (-not $template.Contains('{{LINKS}}')) {
        throw "$TemplatePath has no {{LINKS}} placeholder for the build to fill."
    }
    ($template.Replace('{{LINKS}}', ($links -join "`n").TrimEnd())).TrimEnd() + "`n"
}

# The site's landing page (ADR-0048), at the root of gh-pages above the versions: an example beside
# the JSON it compiles to, which the build compiles, so the page always shows Bylaw's real output.

function ConvertTo-HighlightedPowerShell {
    # PowerShell as HTML, coloured from PowerShell's own tokens: commands (Bylaw's keywords),
    # parameters, strings and numbers.
    param([Parameter(Mandatory)] [string] $Text)

    $tokens = $null
    $errors = $null
    $null = [System.Management.Automation.Language.Parser]::ParseInput($Text, [ref] $tokens, [ref] $errors)
    $html = [System.Text.StringBuilder]::new()
    $position = 0
    foreach ($token in $tokens) {
        $start = $token.Extent.StartOffset
        $end = $token.Extent.EndOffset
        if ($start -lt $position -or $end -le $start) {
            continue
        }
        $null = $html.Append([System.Net.WebUtility]::HtmlEncode($Text.Substring($position, $start - $position)))
        $class = if ($token.TokenFlags.HasFlag([System.Management.Automation.Language.TokenFlags]::CommandName)) { 'k' }
        elseif ($token.Kind -eq 'Parameter') { 'p' }
        elseif ($token.Kind -in 'StringLiteral', 'StringExpandable', 'HereStringLiteral', 'HereStringExpandable') { 's' }
        elseif ($token.Kind -eq 'Number') { 'l' }
        else { $null }
        $encoded = [System.Net.WebUtility]::HtmlEncode($token.Text)
        $null = $html.Append($(if ($class) { "<span class=`"$class`">$encoded</span>" } else { $encoded }))
        $position = $end
    }
    $null = $html.Append([System.Net.WebUtility]::HtmlEncode($Text.Substring($position)))
    $html.ToString()
}

function ConvertTo-HighlightedJson {
    # JSON as HTML, coloured: keys, strings, and true, false, null and numbers.
    param([Parameter(Mandatory)] [string] $Text)

    $pattern = '(?<key>"(?:[^"\\]|\\.)*")(?=\s*:)|(?<string>"(?:[^"\\]|\\.)*")|(?<literal>\btrue\b|\bfalse\b|\bnull\b|-?\b\d+(?:\.\d+)?\b)|(?<other>[^-"tfn\d]+|.)'
    $html = foreach ($match in [regex]::Matches($Text, $pattern)) {
        $encoded = [System.Net.WebUtility]::HtmlEncode($match.Value)
        if ($match.Groups['key'].Success) { "<span class=`"y`">$encoded</span>" }
        elseif ($match.Groups['string'].Success) { "<span class=`"s`">$encoded</span>" }
        elseif ($match.Groups['literal'].Success) { "<span class=`"l`">$encoded</span>" }
        else { $encoded }
    }
    $html -join ''
}

$script:BicepKeywords = [System.Collections.Generic.HashSet[string]]::new([string[]] @('targetScope', 'resource', 'module', 'output', 'param', 'var', 'existing', 'import', 'metadata', 'func', 'type', 'if', 'for', 'in'))

function ConvertTo-HighlightedBicep {
    # Bicep as HTML, coloured: comments and directives, property names, strings, keywords, and
    # true, false, null and numbers (ADR-0064). Each character is in one match, so removing the
    # markup gives the text back.
    param([Parameter(Mandatory)] [string] $Text)

    $pattern = "(?<comment>//[^\n]*|/\*[\s\S]*?\*/|(?m:^#[^\n]*))|(?<key>(?:'(?:[^'\\\n]|\\.)*'|[A-Za-z_][A-Za-z0-9_]*)(?=[ \t]*:))|(?<string>'(?:[^'\\\n]|\\.)*')|(?<word>[A-Za-z_][A-Za-z0-9_]*)|(?<number>\d+)|(?<other>[^'/#A-Za-z_\d]+|.)"
    $html = foreach ($match in [regex]::Matches($Text, $pattern)) {
        $encoded = [System.Net.WebUtility]::HtmlEncode($match.Value)
        $class = if ($match.Groups['comment'].Success) { 'c' }
        elseif ($match.Groups['key'].Success) { 'y' }
        elseif ($match.Groups['string'].Success) { 's' }
        elseif ($match.Groups['number'].Success) { 'l' }
        elseif ($match.Groups['word'].Success -and $match.Value -cin 'true', 'false', 'null') { 'l' }
        elseif ($match.Groups['word'].Success -and $script:BicepKeywords.Contains($match.Value)) { 'k' }
        else { $null }
        if ($class) { "<span class=`"$class`">$encoded</span>" } else { $encoded }
    }
    $html -join ''
}

function New-LandingPage {
    # Writes the landing page and its logo to OutputPath, from the template and example in
    # LandingPath. The example is compiled with the module in SourceRoot, as plain JSON. Returns
    # the page's path.
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)] [string] $SourceRoot,
        [Parameter(Mandatory)] [string] $OutputPath,
        [string] $LandingPath = (Join-Path (Split-Path -Parent $SourceRoot) 'docs/landing'),
        [string] $SiteConfigPath = (Join-Path (Split-Path -Parent $SourceRoot) 'docs/site/mkdocs.yml')
    )

    if (-not $PSCmdlet.ShouldProcess($OutputPath, 'Generate the landing page')) {
        return
    }
    $example = @(Get-ChildItem -Path $LandingPath -Filter '*.bylaw.ps1' -File)
    if ($example.Count -ne 1) {
        throw "$LandingPath should have one .bylaw.ps1 example, not $($example.Count)."
    }
    $example = $example[0]
    $module = Import-Module -Name (Join-Path $SourceRoot 'Bylaw.psd1') -Force -PassThru -ErrorAction Stop
    $compiled = @(Build-Bylaw -Path $example.FullName -Format PlainJson -PassThru -InformationAction Ignore -WarningAction SilentlyContinue)
    if ($compiled.Count -ne 1 -or -not $compiled[0].Json) {
        throw "The landing page's example, $($example.Name), should compile to one policy."
    }
    $siteUrl = ([regex]::Match([System.IO.File]::ReadAllText($SiteConfigPath), '(?m)^site_url:\s*(?<url>\S+)')).Groups['url'].Value
    if (-not $siteUrl) {
        throw "$SiteConfigPath has no site_url."
    }

    $source = ([System.IO.File]::ReadAllText($example.FullName) -replace "`r`n", "`n").TrimEnd()
    $json = ($compiled[0].Json -replace "`r`n", "`n").TrimEnd()
    $values = [ordered]@{
        '{{SITE_URL}}'   = [System.Net.WebUtility]::HtmlEncode($siteUrl)
        '{{BYLAW_FILE}}' = [System.Net.WebUtility]::HtmlEncode($example.Name)
        '{{JSON_FILE}}'  = [System.Net.WebUtility]::HtmlEncode("$($compiled[0].Name).json")
        '{{BYLAW}}'      = ConvertTo-HighlightedPowerShell -Text $source
        '{{JSON}}'       = ConvertTo-HighlightedJson -Text $json
    }
    # Highlighting only adds markup: without it, each block is its source exactly.
    foreach ($pair in @(@($values['{{BYLAW}}'], $source), @($values['{{JSON}}'], $json))) {
        if ([System.Net.WebUtility]::HtmlDecode(($pair[0] -replace '<[^>]+>', '')) -cne $pair[1]) {
            throw 'Highlighting changed the landing page''s example. Check ConvertTo-HighlightedPowerShell and ConvertTo-HighlightedJson.'
        }
    }
    $page = [System.IO.File]::ReadAllText((Join-Path $LandingPath 'index.html')) -replace "`r`n", "`n"
    foreach ($placeholder in $values.Keys) {
        $page = $page.Replace($placeholder, $values[$placeholder])
    }
    $left = [regex]::Match($page, '\{\{[A-Z_]+\}\}')
    if ($left.Success) {
        throw "The landing page template has a placeholder the build doesn't fill: $($left.Value)."
    }
    $null = New-Item -ItemType Directory -Path $OutputPath -Force
    $path = Join-Path $OutputPath 'index.html'
    [System.IO.File]::WriteAllText($path, $page, [System.Text.UTF8Encoding]::new($false))
    Copy-Item -Path (Join-Path (Split-Path -Parent $SourceRoot) 'bylaw-logo.png') -Destination $OutputPath -Force
    # A site at the root of its own domain is a GitHub Pages custom domain, which Pages reads from a
    # CNAME file at the root of gh-pages. Published with the page, so a deploy can't drop it.
    $address = [uri] $siteUrl
    if ($address.AbsolutePath -eq '/' -and $address.Host -notlike '*.github.io') {
        [System.IO.File]::WriteAllText((Join-Path $OutputPath 'CNAME'), "$($address.Host)`n", [System.Text.UTF8Encoding]::new($false))
    }
    # llms.txt at the site's root, where agents look for it, linking the newest version's pages.
    $llms = ConvertTo-LlmsText -Module $module -SourceRoot $SourceRoot -Prefix 'latest/' -SiteConfigPath $SiteConfigPath
    [System.IO.File]::WriteAllText((Join-Path $OutputPath 'llms.txt'), $llms, [System.Text.UTF8Encoding]::new($false))
    $path
}

function ConvertTo-SiteTableText {
    # GitHub needs a | inside a table cell escaped as \|, even in code. The site's Markdown already
    # ignores a | inside code, and would show the backslash, so the site's copy drops it there.
    param([Parameter(Mandatory)] [AllowEmptyString()] [string] $Text)

    $lines = $Text -split "`n"
    $fence = $false
    for ($index = 0; $index -lt $lines.Count; $index++) {
        $line = $lines[$index]
        if ($line -match '^\s*```') {
            $fence = -not $fence
            continue
        }
        if ($fence -or $line -notmatch '^\s*\|') {
            continue
        }
        $lines[$index] = [regex]::Replace($line, '`[^`]*`', { param($match) $match.Value.Replace('\|', '|') })
    }
    $lines -join "`n"
}
