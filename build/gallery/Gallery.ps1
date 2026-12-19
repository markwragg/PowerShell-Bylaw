# The conversion gallery (ADR-0050), for ./build/build.ps1 -Task Gallery: Azure's built-in policies,
# Community Policy, the ALZ library and AzPolicyFactory, each definition shown beside the bylaw
# ConvertTo-Bylaw writes for it, with an index, category pages, a coverage page and the sources'
# licence notices.
#
# Everything read from a definition is third-party text: it is HTML-encoded where it is written,
# and the pages load only their own script and style (a content security policy). Build/Docs.ps1
# is dot-sourced first, for the landing page's highlighters.

$script:GalleryEffectNames = @('Audit', 'AuditIfNotExists', 'Append', 'Deny', 'DenyAction', 'DeployIfNotExists', 'Disabled', 'Manual', 'Modify')
$script:GalleryStatusText = @{
    Converted   = 'Converted'
    EscapeHatch = 'Uses Condition'
    Failed      = "Doesn't convert yet"
}

function ConvertTo-GalleryHtml {
    # Text as HTML: encoded, so nothing in it is markup.
    param([AllowNull()] [AllowEmptyString()] [string] $Text)

    [System.Net.WebUtility]::HtmlEncode($Text)
}

function ConvertTo-GallerySlug {
    # A name as a path segment: lower case letters, digits and dashes.
    param([Parameter(Mandatory)] [AllowEmptyString()] [string] $Text)

    $slug = ($Text.ToLowerInvariant() -replace '[^a-z0-9]+', '-').Trim('-')
    if ($slug) { $slug } else { 'other' }
}

function Get-GallerySourceList {
    param([Parameter(Mandatory)] [string] $Path)

    @((Import-PowerShellDataFile -Path $Path).Sources)
}

function Get-GalleryLicence {
    # The licence of a repository at a commit, through the GitHub API. Stops unless it is MIT.
    param([Parameter(Mandatory)] [hashtable] $Source)

    $headers = @{ 'User-Agent' = 'bylaw-gallery'; Accept = 'application/vnd.github+json' }
    if ($env:GITHUB_TOKEN) {
        $headers['Authorization'] = "Bearer $env:GITHUB_TOKEN"
    }
    $licence = Invoke-RestMethod -Headers $headers -Uri "https://api.github.com/repos/$($Source.Repository)/license?ref=$($Source.Commit)"
    if ($licence.license.spdx_id -ne 'MIT') {
        throw "$($Source.Repository)'s licence at $($Source.Commit) is $($licence.license.spdx_id), not MIT, so the gallery can't show it (ADR-0050)."
    }
    [System.Text.Encoding]::UTF8.GetString([System.Convert]::FromBase64String($licence.content)).Replace("`r`n", "`n").TrimEnd()
}

function Get-GallerySourceRoot {
    # The folder a source's files are read from: its folder in this repository, or its pinned
    # commit, downloaded as one archive into its own folder under CachePath and kept for later
    # builds. Writes the licence beside a download, as LICENCE.gallery.
    param(
        [Parameter(Mandatory)] [hashtable] $Source,
        [Parameter(Mandatory)] [string] $RepositoryRoot,
        [Parameter(Mandatory)] [string] $CachePath
    )

    if ($Source['Path']) {
        if ([System.IO.Path]::IsPathRooted($Source['Path'])) {
            return $Source['Path']
        }
        return (Join-Path $RepositoryRoot $Source['Path'])
    }
    $target = Join-Path $CachePath "$($Source.Name)-$($Source.Commit.Substring(0, 12))"
    $complete = Join-Path $target '.complete'
    if (Test-Path -LiteralPath $complete) {
        return $target
    }
    $licence = Get-GalleryLicence -Source $Source
    if (Test-Path -LiteralPath $target) {
        Remove-Item -LiteralPath $target -Recurse -Force
    }
    $null = New-Item -ItemType Directory -Path $target -Force
    $archive = Join-Path $CachePath "$($Source.Name)-$($Source.Commit.Substring(0, 12)).tar.gz"
    Invoke-WebRequest -Headers @{ 'User-Agent' = 'bylaw-gallery' } -Uri "https://codeload.github.com/$($Source.Repository)/tar.gz/$($Source.Commit)" -OutFile $archive
    # The archive's one top folder is <repo>-<commit>; only the source's folders are extracted.
    $top = (& tar -tzf $archive | Select-Object -First 1).TrimEnd('/').Split('/')[0]
    $members = @($Source.Folders | ForEach-Object { "$top/$_" })
    & tar -xzf $archive -C $target --strip-components=1 @members 2>&1 | Out-Null
    foreach ($folder in $Source.Folders) {
        if (-not (Test-Path -LiteralPath (Join-Path $target $folder))) {
            throw "$($Source.Repository) at $($Source.Commit) has no folder '$folder'. Has its layout changed?"
        }
    }
    Remove-Item -LiteralPath $archive -Force
    [System.IO.File]::WriteAllText((Join-Path $target 'LICENCE.gallery'), $licence + "`n", [System.Text.UTF8Encoding]::new($false))
    [System.IO.File]::WriteAllText($complete, '', [System.Text.UTF8Encoding]::new($false))
    $target
}

function Test-GalleryPlaceholder {
    # A rule that can never match: Microsoft Managed Control placeholders end their conditions in
    # { "value": "false", "equals": "true" }.
    param([AllowNull()] [object] $Node)

    if ($Node -is [System.Collections.IDictionary]) {
        if ($Node.Count -eq 2 -and "$($Node['value'])" -eq 'false' -and "$($Node['equals'])" -eq 'true') {
            return $true
        }
        foreach ($value in $Node.Values) {
            if (Test-GalleryPlaceholder -Node $value) { return $true }
        }
    }
    elseif ($Node -is [System.Collections.IEnumerable] -and $Node -isnot [string]) {
        foreach ($value in $Node) {
            if (Test-GalleryPlaceholder -Node $value) { return $true }
        }
    }
    $false
}

function Get-GalleryEffect {
    # The effects a policy can have: a literal effect, or the values its effect parameter allows.
    param([System.Collections.IDictionary] $Properties)

    $effect = "$($Properties['policyRule']['then']['effect'])"
    $values = @($effect)
    if ($effect -match "^\[parameters\('([^']+)'\)\]$") {
        $name = $Matches[1]
        $parameter = $null
        foreach ($key in @($Properties['parameters'].Keys)) {
            if ($key -ieq $name) { $parameter = $Properties['parameters'][$key] }
        }
        $values = if ($parameter -and $parameter['allowedValues']) { @($parameter['allowedValues']) } elseif ($parameter) { @($parameter['defaultValue']) } else { @() }
    }
    @($values | ForEach-Object { $value = "$_"; $script:GalleryEffectNames | Where-Object { $_ -ieq $value } } | Sort-Object -Unique)
}

function Get-GalleryDefinition {
    # The definitions a source holds, with what the gallery shows of each. Excluded ones are
    # returned too, with the reason, so the coverage page can count them.
    param(
        [Parameter(Mandatory)] [hashtable] $Source,
        [Parameter(Mandatory)] [string] $Root
    )

    # Modes Azure allows only in built-in definitions (ADR-0051): no release of Bylaw can build
    # them, so they are left out rather than shown as not converting yet.
    $builtInOnlyModes = & (Get-Module -Name Bylaw) { $script:BylawBuiltInOnlyModes }
    $files = foreach ($folder in $Source.Folders) {
        $path = Join-Path $Root $folder
        if ($Source.Layout -eq 'Folders') {
            Get-ChildItem -LiteralPath $path -Recurse -File | Where-Object { $_.Name -in 'azurepolicy.json', 'azurepolicyset.json' }
        }
        else {
            Get-ChildItem -LiteralPath $path -Recurse -File -Filter '*.json'
        }
    }
    foreach ($file in @($files | Sort-Object FullName)) {
        $relative = [System.IO.Path]::GetRelativePath($Root, $file.FullName).Replace('\', '/')
        $excluded = @($Source.Exclude | Where-Object { "/$relative" -match $_ }).Count -gt 0
        $definition = $null
        try {
            $definition = [System.IO.File]::ReadAllText($file.FullName) | ConvertFrom-Json -AsHashtable -Depth 100
        }
        catch {
            $definition = $null
        }
        $properties = if ($definition -and $definition['properties']) { $definition['properties'] } elseif ($definition) { $definition } else { @{} }
        $metadata = if ($properties['metadata'] -is [System.Collections.IDictionary]) { $properties['metadata'] } else { @{} }
        $isSet = $null -ne $properties['policyDefinitions']
        $members = if ($isSet) { @($properties['policyDefinitions'] | ForEach-Object { "$($_['policyDefinitionId'])" }) } else { @() }
        $placeholder = -not $isSet -and $properties['policyRule'] -and (Test-GalleryPlaceholder -Node $properties['policyRule'])
        $builtInOnly = -not $isSet -and "$($properties['mode'])" -in $builtInOnlyModes
        $effects = if (-not $isSet -and $properties['policyRule'] -is [System.Collections.IDictionary] -and $properties['policyRule']['then']) { Get-GalleryEffect -Properties $properties } else { @() }
        [pscustomobject]@{
            Source      = $Source.Name
            Path        = $file.FullName
            Relative    = $relative
            Folder      = $file.Directory.Name
            Kind        = if ($isSet) { 'Initiative' } else { 'Policy' }
            Name        = if ($definition -and $definition['name']) { "$($definition['name'])" } else { $file.BaseName }
            DisplayName = if ($properties['displayName']) { "$($properties['displayName'])" } else { $file.BaseName }
            Description = "$($properties['description'])"
            Category    = if ($metadata['category']) { "$($metadata['category'])" } else { 'Uncategorised' }
            Version     = "$($metadata['version'])"
            Preview     = $metadata['preview'] -eq $true
            Deprecated  = $metadata['deprecated'] -eq $true
            Mode        = "$($properties['mode'])"
            Effects     = @($effects)
            Members     = @($members)
            Excluded    = if ($excluded) { 'path' } elseif ($placeholder) { 'placeholder' } elseif ($builtInOnly) { 'builtInOnly' } else { '' }
        }
    }
}

function Get-GalleryGoalList {
    # The protection goals and use-case presets (build/gallery/goals.psd1), with each goal's
    # patterns compiled once.
    param([Parameter(Mandatory)] [string] $Path)

    $data = Import-PowerShellDataFile -Path $Path
    $options = [System.Text.RegularExpressions.RegexOptions]::IgnoreCase -bor [System.Text.RegularExpressions.RegexOptions]::CultureInvariant
    $goals = foreach ($goal in $data.Goals) {
        [pscustomobject]@{
            Id       = $goal.Id
            Label    = $goal.Label
            Match    = @($goal.Match | ForEach-Object { [regex]::new($_, $options) })
            NotMatch = @($goal.NotMatch | ForEach-Object { [regex]::new($_, $options) })
            Description = $goal.Description -eq $true
        }
    }
    $ids = @($goals.Id)
    foreach ($preset in $data.Presets) {
        if ($preset.Goal -notin $ids) {
            throw "Preset '$($preset.Id)' names goal '$($preset.Goal)', which $Path doesn't have."
        }
        foreach ($effect in $preset.Effects) {
            if ($effect -cnotin $script:GalleryEffectNames) {
                throw "Preset '$($preset.Id)' names effect '$effect', which isn't one of Azure's: $($script:GalleryEffectNames -join ', ')."
            }
        }
    }
    [pscustomobject]@{ Goals = @($goals); Presets = @($data.Presets) }
}

function Get-GalleryGoal {
    # The ids of a definition's goals, in the goals' order: those its display name matches, or, when
    # it matches none, those its description matches, of the goals that read descriptions.
    param(
        [Parameter(Mandatory)] [AllowEmptyCollection()] [object[]] $Goal,
        [AllowEmptyString()] [string] $DisplayName,
        [AllowEmptyString()] [string] $Description
    )

    $matching = {
        param([string] $Text, [object[]] $Candidates)
        foreach ($g in $Candidates) {
            $hit = @($g.Match | Where-Object { $_.IsMatch($Text) }).Count -gt 0
            if ($hit -and @($g.NotMatch | Where-Object { $_.IsMatch($Text) }).Count -eq 0) {
                $g.Id
            }
        }
    }
    $byName = @(& $matching $DisplayName $Goal)
    if ($byName.Count -gt 0) {
        return $byName
    }
    # A description says more than the policy does, such as the private endpoints a policy that
    # closes public access recommends, so it is read only when the name says nothing. Links are
    # left out: an aka.ms or learn.microsoft.com address names topics the policy isn't about.
    $text = $Description -replace 'https?://\S+', ' '
    @(& $matching $text @($Goal | Where-Object Description))
}

function Invoke-GalleryConversion {
    # Converts a source's definitions in memory, in one batch, and returns each one's result keyed
    # by its file's full path.
    param([Parameter(Mandatory)] [AllowEmptyCollection()] [object[]] $Definition)

    $results = @{}
    if ($Definition.Count -eq 0) {
        return $results
    }
    $converted = @(ConvertTo-Bylaw -Path @($Definition.Path) -PassThru -InformationAction Ignore -ErrorAction SilentlyContinue -WarningAction SilentlyContinue)
    foreach ($result in $converted) {
        $results[[System.IO.Path]::GetFullPath($result.Source)] = $result
    }
    $results
}

function Invoke-GalleryBicep {
    # Builds each converted definition as Bicep (ADR-0064), and returns its text keyed by its JSON
    # file's full path. Results maps each full path to its conversion result.
    #
    # A source's bylaws are written to one folder, as a project would have them, so an initiative's
    # members from the source are modules by their file names. They compile as ConvertTo-Bylaw's
    # proof does, in runspaces it reuses, since Bylaw wrote them: a fresh runspace a file, as
    # Build-Bylaw has, took 1.4s a definition on 12 processors. A definition whose name another has
    # already taken, or that doesn't compile, has none. Where the Bicep CLI is installed, every file
    # is compiled with it, and one that doesn't compile is a warning, and has none.
    param(
        [Parameter(Mandatory)] [AllowEmptyCollection()] [object[]] $Definition,
        [Parameter(Mandatory)] [hashtable] $Results,
        [Parameter(Mandatory)] [string] $WorkPath
    )

    $bicep = @{}
    if (Test-Path -LiteralPath $WorkPath) {
        Remove-Item -LiteralPath $WorkPath -Recurse -Force
    }
    $source = Join-Path $WorkPath 'src'
    $null = New-Item -ItemType Directory -Path $source -Force
    $names = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    $byFile = @{}
    foreach ($item in $Definition) {
        $key = [System.IO.Path]::GetFullPath($item.Path)
        $result = $Results[$key]
        if (-not $result -or $result.Status -eq 'Failed' -or -not $result.Script -or -not $names.Add($result.Name)) {
            continue
        }
        $file = Join-Path $source "$($result.Name).bylaw.ps1"
        [System.IO.File]::WriteAllText($file, $result.Script, [System.Text.UTF8Encoding]::new($false))
        foreach ($relative in $result.Templates.PSBase.Keys) {
            $path = Join-Path $source $relative
            $null = New-Item -ItemType Directory -Path ([System.IO.Path]::GetDirectoryName($path)) -Force
            [System.IO.File]::WriteAllText($path, $result.Templates[$relative], [System.Text.UTF8Encoding]::new($false))
        }
        $byFile[[System.IO.Path]::GetFullPath($file)] = $key
    }
    if ($byFile.Count -eq 0) {
        return $bicep
    }

    $files = [string[]] @($byFile.Keys | Sort-Object)
    $texts = & (Get-Module -Name Bylaw) {
        param([string[]] $Files, [string] $Root)
        $snapshotData = Read-BylawAliasSnapshotData -Path (Resolve-BylawAliasSnapshotPath -AliasCachePath $null -SettingsAliasCache $null)
        $roleData = Read-BylawRoleMapData -Path (Resolve-BylawRoleMapPath -RoleCachePath $null -SettingsRoleCache $null)
        # As ConvertTo-Bylaw's proof runs: 2 at once, which was quickest there.
        $throttle = [Math]::Min((Get-BylawDefaultThrottleLimit), 2)
        $roots = [string[]] @($Files | ForEach-Object { $Root })
        $results = @(Invoke-BylawFileInRunspace -File $Files -SnapshotData $snapshotData -RoleData $roleData -AllowUnknownAlias $true -Format 'Bicep' -ThrottleLimit $throttle -Activity 'Gallery: building Bicep' -Noun 'definitions' -ReuseRunspace -ProjectRoot $roots)
        $compiled = [System.Collections.Generic.List[object]]::new()
        for ($index = 0; $index -lt $Files.Count; $index++) {
            $result = $results[$index]
            $failed = @(@($result.Diagnostics) + @($result.Policies | ForEach-Object { $_.Diagnostics }) + @($result.Initiatives | ForEach-Object { $_.Diagnostics }) | Where-Object { $_ -and $_.Severity -eq [BylawSeverity]::Error }).Count -gt 0
            if ($failed) {
                continue
            }
            $sourceInfo = [pscustomobject]@{ File = $Files[$index]; Relative = [System.IO.Path]::GetFileName($Files[$index]) }
            foreach ($policy in @($result.Policies)) { $compiled.Add([pscustomobject]@{ Kind = 'Policy'; Source = $sourceInfo; Policy = $policy; OutputFile = $null }) }
            foreach ($initiative in @($result.Initiatives)) { $compiled.Add([pscustomobject]@{ Kind = 'Initiative'; Source = $sourceInfo; Policy = $initiative; OutputFile = $null }) }
        }
        $null = Complete-BylawBicepOutput -Compiled @($compiled) -TargetScope 'managementGroup' -Extension '.bicep'
        foreach ($entry in $compiled) {
            [pscustomobject]@{ File = $entry.Source.File; Name = $entry.Policy.Name; Text = $entry.OutputText }
        }
    } $files $source

    $output = Join-Path $WorkPath 'out'
    $null = New-Item -ItemType Directory -Path $output -Force
    foreach ($text in @($texts)) {
        [System.IO.File]::WriteAllText((Join-Path $output "$($text.Name).bicep"), $text.Text, [System.Text.UTF8Encoding]::new($false))
        $bicep[$byFile[[System.IO.Path]::GetFullPath($text.File)]] = $text.Text
    }
    if (Get-Command -Name bicep -CommandType Application -ErrorAction SilentlyContinue) {
        $failures = @{}
        foreach ($line in @(& bicep build --pattern "$($output.Replace('\', '/'))/*.bicep" 2>&1 | ForEach-Object { "$_" })) {
            if ($line -match '^(?<file>.+?\.bicep)\(\d+,\d+\) : Error ') {
                $failures[[System.IO.Path]::GetFileNameWithoutExtension($Matches.file)] = $line
            }
        }
        foreach ($text in @($texts)) {
            if ($failures.ContainsKey($text.Name)) {
                Write-Warning "Gallery: $($text.Name).bicep doesn't compile, so its page has no Bicep: $($failures[$text.Name])"
                $bicep.Remove($byFile[[System.IO.Path]::GetFullPath($text.File)])
            }
        }
    }
    $bicep
}

function Get-GalleryTestCase {
    # The tests in a file New-BylawTest wrote, in order: each one's name, the result it expects
    # (Compliant, NonCompliant, NotApplicable, or for a Modify or Append policy Remediated or
    # NotRemediated, from its Should assertion), and whether it is a
    # TODO, a case New-BylawTest couldn't find.
    param([Parameter(Mandatory)] [AllowEmptyString()] [string] $Text)

    $expects = @{ BeCompliantWith = 'Compliant'; ViolatePolicy = 'NonCompliant'; NotApplyTo = 'NotApplicable'; BeRemediatedBy = 'Remediated' }
    $lines = @($Text -split "`r?`n")
    # The functions that make a resource New-BylawTest couldn't find, which say TODO in their
    # comment: a test that uses one is a case to fill in too.
    $todoFunctions = [System.Collections.Generic.List[string]]::new()
    for ($i = 0; $i -lt $lines.Count - 1; $i++) {
        if ($lines[$i] -match '^\s*function script:([\w-]+) \{') {
            $name = $Matches[1]
            if ($lines[$i + 1] -match '^\s*#\s*TODO\b') { $todoFunctions.Add($name) }
        }
    }
    $current = $null
    foreach ($line in $lines) {
        if ($line -match "^\s*It '((?:[^'`u{2018}`u{2019}`u{201A}`u{201B}]|['`u{2018}`u{2019}`u{201A}`u{201B}]{2})*)' \{") {
            if ($current) { [pscustomobject]$current }
            # As Pester shows the name: every kind of single quote undoubled, and < and > without the
            # backtick that escapes them.
            $current = [ordered]@{ Name = ($Matches[1] -replace "(['`u{2018}`u{2019}`u{201A}`u{201B}])\1", '$1').Replace('`<', '<').Replace('`>', '>'); Expects = ''; Todo = $false }
            $current.Todo = $current.Name -match '\bTODO\b'
        }
        elseif ($current) {
            if ($line -match '\bTODO\b') { $current.Todo = $true }
            foreach ($name in $todoFunctions) {
                if ($line -match "(^|[\s(])$([regex]::Escape($name))\b") { $current.Todo = $true }
            }
            if (-not $current.Expects -and $line -match 'Should -(BeCompliantWith|ViolatePolicy|NotApplyTo|BeRemediatedBy)\b') {
                $current.Expects = $expects[$Matches[1]]
            }
            elseif (-not $current.Expects -and $line -match 'Should -Not -BeRemediatedBy\b') {
                $current.Expects = 'NotRemediated'
            }
        }
    }
    if ($current) { [pscustomobject]$current }
}

function Get-GalleryPesterVersion {
    # The newest Pester 5 or later installed, which the gallery's behaviour tests run with.
    $pester = Get-Module -Name Pester -ListAvailable | Where-Object { $_.Version.Major -ge 5 } | Sort-Object -Property Version -Descending | Select-Object -First 1
    if (-not $pester) {
        throw "The gallery runs each definition's behaviour tests with Pester 5 or later, which isn't installed. Run ./build/build.ps1 -Task Bootstrap first."
    }
    "$($pester.Version)"
}

function Invoke-GalleryPester {
    # Runs the Pester files under the folders in another PowerShell process, as a user would, and
    # returns each test's File, Name, Result and Message. A file that fails before its tests run has
    # one result named '(file)'. PesterVersion is from Get-GalleryPesterVersion, found once by the
    # caller: Get-Module -ListAvailable in parallel runspaces can throw ArgumentNullException.
    param(
        [Parameter(Mandatory)] [string[]] $Path,
        [Parameter(Mandatory)] [string] $PesterVersion
    )

    # Beside the first folder, not in it, so Pester doesn't run it as a test file, with the folders
    # in a file of their own, one a line.
    $first = $Path[0]
    $runner = Join-Path (Split-Path -Parent $first) "$(Split-Path -Leaf $first)-run-pester.ps1"
    $list = "$runner.paths"
    [System.IO.File]::WriteAllLines($list, [string[]] $Path, [System.Text.UTF8Encoding]::new($false))
    [System.IO.File]::WriteAllText($runner, @'
param([string] $List, [string] $PesterVersion)
$ProgressPreference = 'SilentlyContinue'
Import-Module -Name Pester -RequiredVersion $PesterVersion -Force
$run = Invoke-Pester -Path ([System.IO.File]::ReadAllLines($List)) -PassThru -Output None
$tests = foreach ($test in $run.Tests) {
    $message = if ($test.ErrorRecord) { "$($test.ErrorRecord[0].Exception.Message)" } else { '' }
    [ordered]@{ File = $test.ScriptBlock.File; Name = $test.ExpandedName; Result = "$($test.Result)"; Message = $message }
}
$containers = foreach ($container in $run.Containers) {
    if ($container.Result -eq 'Failed' -and $container.ErrorRecord) {
        [ordered]@{ File = "$($container.Item)"; Name = '(file)'; Result = 'Failed'; Message = "$($container.ErrorRecord[0].Exception.Message)" }
    }
}
'BYLAW-TESTS:' + (ConvertTo-Json -InputObject @(@($tests) + @($containers)) -Depth 4 -Compress)
'@, [System.Text.UTF8Encoding]::new($false))
    $output = & (Get-Process -Id $PID).Path -NoProfile -NonInteractive -File $runner -List $list -PesterVersion $PesterVersion 2>&1
    Remove-Item -LiteralPath $runner, $list -Force
    $line = @($output | ForEach-Object { "$_" } | Where-Object { $_.StartsWith('BYLAW-TESTS:') }) | Select-Object -Last 1
    if (-not $line) {
        throw "The gallery's behaviour tests in $first and the folders after it wrote no results:`n$($output -join "`n")"
    }
    @($line.Substring('BYLAW-TESTS:'.Length) | ConvertFrom-Json -AsHashtable | ForEach-Object { $_ })
}

function Invoke-GalleryTest {
    # Writes behaviour tests for each policy with New-BylawTest, from its JSON, runs them with
    # Pester, and returns what each policy's page shows, keyed by its file's full path: Status
    # (Passed, Failed or None), Text (the file New-BylawTest wrote), FileName, Cases (each test's
    # Name, Expects, Todo and Result), Passed, Todo, Failed and Reason (why there are none).
    param(
        [Parameter(Mandatory)] [AllowEmptyCollection()] [object[]] $Definition,
        [Parameter(Mandatory)] [string] $WorkPath,
        # The Bylaw the tests import when they run here. The text shown imports Bylaw by name.
        [Parameter(Mandatory)] [string] $ModulePath,
        # How many policies are written, and Pester processes run, at once.
        [ValidateRange(1, 64)] [int] $ThrottleLimit = [System.Environment]::ProcessorCount
    )

    $tests = @{}
    $policies = @($Definition | Where-Object Kind -EQ 'Policy')
    if ($policies.Count -eq 0) {
        return $tests
    }
    if (Test-Path -LiteralPath $WorkPath) {
        Remove-Item -LiteralPath $WorkPath -Recurse -Force
    }
    $null = New-Item -ItemType Directory -Path $WorkPath -Force
    $import = "Import-Module '$($ModulePath.Replace("'", "''"))'"
    $written = @{}
    # Each policy in a folder of its own, by its place in the list, as New-BylawTest names its tests
    # after its file. Written in groups, a PowerShell process each: threads of one process slow each
    # other down, and processes don't. More groups than processes, so a slow policy holds up few.
    $jobs = @(for ($n = 0; $n -lt $policies.Count; $n++) {
            [ordered]@{ Index = $n; Path = $policies[$n].Path; Folder = Join-Path $WorkPath $n }
        })
    $groups = [System.Math]::Min($ThrottleLimit * 4, $policies.Count)
    $chunks = @(for ($g = 0; $g -lt $groups; $g++) { , @(for ($i = $g; $i -lt $jobs.Count; $i += $groups) { $jobs[$i] }) })
    $writer = Join-Path (Split-Path -Parent $WorkPath) "$(Split-Path -Leaf $WorkPath)-write-tests.ps1"
    [System.IO.File]::WriteAllText($writer, @'
param([string] $List, [string] $ModulePath)
$ProgressPreference = 'SilentlyContinue'
Import-Module -Name $ModulePath -ErrorAction Stop
$results = foreach ($job in ([System.IO.File]::ReadAllText($List) | ConvertFrom-Json)) {
    $null = New-Item -ItemType Directory -Path $job.Folder -Force
    $copy = Join-Path $job.Folder (Split-Path -Leaf $job.Path)
    Copy-Item -LiteralPath $job.Path -Destination $copy
    try {
        $result = New-BylawTest -Path $copy -PassThru -WarningAction SilentlyContinue -InformationAction Ignore -ErrorAction Stop | Select-Object -First 1
        [ordered]@{ Index = $job.Index; Text = $result.Text; FileName = Split-Path -Leaf $result.Path; Error = '' }
    }
    catch {
        [ordered]@{ Index = $job.Index; Text = ''; FileName = ''; Error = $_.Exception.Message }
    }
}
[System.IO.File]::WriteAllText("$List.out", (ConvertTo-Json -InputObject @($results) -Depth 3 -Compress), [System.Text.UTF8Encoding]::new($false))
'@, [System.Text.UTF8Encoding]::new($false))
    $pwsh = (Get-Process -Id $PID).Path
    $lists = for ($g = 0; $g -lt $chunks.Count; $g++) {
        $list = "$writer.$g.json"
        [System.IO.File]::WriteAllText($list, (ConvertTo-Json -InputObject @($chunks[$g]) -Depth 3 -Compress), [System.Text.UTF8Encoding]::new($false))
        $list
    }
    $failures = @($lists | ForEach-Object -ThrottleLimit $ThrottleLimit -Parallel {
            $output = & $using:pwsh -NoProfile -NonInteractive -File $using:writer -List $_ -ModulePath $using:ModulePath 2>&1
            if (-not (Test-Path -LiteralPath "$_.out")) { "$_`n$($output -join "`n")" }
        })
    if ($failures.Count -gt 0) {
        throw "The gallery's behaviour tests weren't written for every group of policies:`n$($failures -join "`n")"
    }
    $results = @(foreach ($list in $lists) {
            [System.IO.File]::ReadAllText("$list.out") | ConvertFrom-Json | ForEach-Object { $_ }
            Remove-Item -LiteralPath $list, "$list.out" -Force
        })
    Remove-Item -LiteralPath $writer -Force
    foreach ($result in $results | Sort-Object Index) {
        $policy = $policies[$result.Index]
        $key = [System.IO.Path]::GetFullPath($policy.Path)
        $folder = Join-Path $WorkPath $result.Index
        if ($result.Error) {
            $tests[$key] = [pscustomobject]@{ Status = 'None'; Reason = "New-BylawTest can't write tests for it: $($result.Error)"; Text = ''; FileName = ''; Cases = @(); Passed = 0; Todo = 0; Failed = 0 }
            continue
        }
        $text = ($result.Text -replace "`r`n", "`n").TrimEnd()
        $cases = @(Get-GalleryTestCase -Text $text)
        $fileName = $result.FileName
        if ($cases.Count -eq 0) {
            # The comment New-BylawTest writes in place of tests, such as for a Manual effect.
            $reason = (@($text -split "`n" | Where-Object { $_ -match "^\s*# Test-BylawCompliance can't" } | ForEach-Object { $_.Trim().TrimStart('#').Trim() }) | Select-Object -First 1)
            $tests[$key] = [pscustomobject]@{ Status = 'None'; Reason = $(if ($reason) { $reason } else { "New-BylawTest found no tests to write." }); Text = $text; FileName = $fileName; Cases = @(); Passed = 0; Todo = 0; Failed = 0 }
            continue
        }
        # Pester runs the file with this Bylaw, imported once: the assertions it adds stay for the run.
        $run = $text -replace '(?m)^([ \t]*)Import-Module Bylaw -Force[ \t]*$', "`$1$import"
        $target = Join-Path $folder $fileName
        [System.IO.File]::WriteAllText($target, $run, [System.Text.UTF8Encoding]::new($false))
        $written[[System.IO.Path]::GetFullPath($target)] = [pscustomobject]@{ Key = $key; Text = $text; FileName = $fileName; Cases = $cases }
    }
    if ($written.Count -eq 0) {
        return $tests
    }

    # The folders with tests, run in groups, a Pester process each.
    $folders = @($written.Keys | ForEach-Object { Split-Path -Parent $_ } | Sort-Object { [int] (Split-Path -Leaf $_) })
    $groups = [System.Math]::Min($ThrottleLimit, $folders.Count)
    $chunks = @(for ($g = 0; $g -lt $groups; $g++) { , @(for ($i = $g; $i -lt $folders.Count; $i += $groups) { $folders[$i] }) })
    $pesterVersion = Get-GalleryPesterVersion
    $pesterFunction = ${function:Invoke-GalleryPester}.ToString()
    $results = @($chunks | ForEach-Object -ThrottleLimit $ThrottleLimit -Parallel {
            ${function:Invoke-GalleryPester} = $using:pesterFunction
            Invoke-GalleryPester -Path $_ -PesterVersion $using:pesterVersion
        })
    # Each file's results, by its full path.
    $byFile = @{}
    foreach ($result in $results) {
        $path = [System.IO.Path]::GetFullPath("$($result.File)")
        if (-not $byFile.ContainsKey($path)) { $byFile[$path] = [System.Collections.Generic.List[object]]::new() }
        $byFile[$path].Add($result)
    }
    foreach ($file in $written.Keys) {
        $entry = $written[$file]
        $mine = @(if ($byFile.ContainsKey($file)) { $byFile[$file] })
        $broken = @($mine | Where-Object Name -EQ '(file)') | Select-Object -First 1
        $cases = foreach ($case in $entry.Cases) {
            $ran = @($mine | Where-Object Name -EQ $case.Name) | Select-Object -First 1
            $outcome = if ($broken) { 'Failed' } elseif ($ran) { "$($ran.Result)" } else { 'NotRun' }
            $message = if ($broken) { $broken.Message } elseif ($ran) { $ran.Message } else { '' }
            [pscustomobject]@{ Name = $case.Name; Expects = $case.Expects; Todo = $case.Todo; Result = $outcome; Message = $message }
        }
        $cases = @($cases)
        # A TODO test fails until someone fills it in; it's counted on its own, not as a failure.
        $passed = @($cases | Where-Object { -not $_.Todo -and $_.Result -eq 'Passed' }).Count
        $todo = @($cases | Where-Object Todo).Count
        $failed = @($cases | Where-Object { -not $_.Todo -and $_.Result -ne 'Passed' }).Count
        $tests[$entry.Key] = [pscustomobject]@{
            Status   = if ($failed -gt 0) { 'Failed' } elseif ($passed -gt 0) { 'Passed' } else { 'None' }
            Reason   = if ($failed -eq 0 -and $passed -eq 0) { 'New-BylawTest found only cases it couldn''t fill in.' } else { '' }
            Text     = $entry.Text
            FileName = $entry.FileName
            Cases    = $cases
            Passed   = $passed
            Todo     = $todo
            Failed   = $failed
        }
    }
    $tests
}

function Get-GalleryTestBadge {
    # The badge for a policy's behaviour tests, on its page and in the index.
    param([Parameter(Mandatory)] [object] $Tests)

    switch ($Tests.Status) {
        'Passed' {
            $text = if ($Tests.Passed -eq 1) { '1 behaviour test passes' } else { "$($Tests.Passed) behaviour tests pass" }
            "<span class=`"badge status-converted`">&#10003; $text</span>"
        }
        'Failed' { "<span class=`"badge status-failed`">$($Tests.Failed) of $($Tests.Passed + $Tests.Failed) behaviour tests fail</span>" }
        default { '<span class="badge">No behaviour tests</span>' }
    }
}

function Get-GalleryTestSection {
    # What a policy's behaviour tests show on its page: each test with the result it expects and how
    # it ran, then the file New-BylawTest wrote.
    param(
        [Parameter(Mandatory)] [object] $Tests,
        [Parameter(Mandatory)] [string] $SourceName
    )

    $expectsText = @{ Compliant = 'Compliant'; NonCompliant = 'Non-compliant'; NotApplicable = 'Not applicable'; Remediated = 'Non-compliant, fixed by remediation'; NotRemediated = 'Non-compliant, not fixed by remediation' }
    $html = [System.Text.StringBuilder]::new()
    $null = $html.AppendLine('<section class="tests">')
    $null = $html.AppendLine('<h2>What it does</h2>')
    if ($Tests.Status -eq 'None' -and $Tests.Cases.Count -eq 0) {
        $null = $html.AppendLine("<p><code>New-BylawTest</code> wrote no behaviour tests for this policy. $(ConvertTo-GalleryHtml $Tests.Reason)</p>")
    }
    else {
        $intro = switch ($Tests.Status) {
            'Passed' { '<code>New-BylawTest</code> wrote these behaviour tests from the JSON, and they pass: each evaluates an example resource with <code>Test-BylawCompliance</code>, offline, and checks the result.' }
            'Failed' { '<code>New-BylawTest</code> wrote these behaviour tests from the JSON, but some of them fail when they run, which is a bug in Bylaw.' }
            default { '<code>New-BylawTest</code> wrote these behaviour tests from the JSON, but couldn''t find an example for any of them.' }
        }
        $null = $html.AppendLine("<p>$intro</p>")
        $null = $html.AppendLine('<table class="cases"><thead><tr><th>Test</th><th>Expects</th><th>Result</th></tr></thead><tbody>')
        foreach ($case in $Tests.Cases) {
            $expects = if ($case.Expects) { $expectsText[$case.Expects] } else { '' }
            $result = if ($case.Todo) { '<span class="todo">To fill in: no example found</span>' }
            elseif ($case.Result -eq 'Passed') { '<span class="pass">&#10003; Passes</span>' }
            else { "<span class=`"fail`" title=`"$(ConvertTo-GalleryHtml $case.Message)`">&#10007; $(ConvertTo-GalleryHtml $case.Result)</span>" }
            $null = $html.AppendLine("<tr><td>$(ConvertTo-GalleryHtml $case.Name)</td><td>$expects</td><td>$result</td></tr>")
        }
        $null = $html.AppendLine('</tbody></table>')
        if ($Tests.Todo -gt 0) {
            $null = $html.AppendLine("<p class=`"muted`">A test to fill in is a case <code>New-BylawTest</code> couldn't find an example for. It fails until someone writes one.</p>")
        }
    }
    if ($Tests.Text) {
        $lines = ($Tests.Text -split "`n").Count
        $null = $html.AppendLine("<details><summary>The Pester file <code>New-BylawTest</code> wrote &middot; $(ConvertTo-GalleryHtml $Tests.FileName) &middot; $lines lines</summary>")
        $null = $html.AppendLine("<div class=`"panel`"><pre><code>$(ConvertTo-HighlightedPowerShell -Text $Tests.Text)</code></pre></div>")
        $null = $html.AppendLine("<p class=`"muted`">To write and run them yourself, beside the JSON: <code>New-BylawTest ./$(ConvertTo-GalleryHtml $SourceName); Invoke-Pester</code>. They need Bylaw 1.1.0 or later and Pester 5 or later.</p>")
        $null = $html.AppendLine('</details>')
    }
    $null = $html.AppendLine('</section>')
    $html.ToString()
}

function Get-GalleryFailureReason {
    # What a failed conversion's first error says, without the parts that differ between
    # definitions, so failures group by reason on the coverage page.
    param([Parameter(Mandatory)] [object] $Diagnostic)

    $text = ($Diagnostic.Message -replace '\s+', ' ').Trim()
    $reason = switch ($Diagnostic.Code) {
        'BYL6004' { ($text -split "so it wasn't kept\. ", 2)[-1] -replace '\.parameters\.[^.:]+', '.parameters.<name>' -replace '\[\d+\]', '[n]' }
        'BYL6003' { ($text -split 'bug: ', 2)[-1] }
        'BYL6013' { ($text -split "can't convert it as it is: ", 2)[-1] }
        default { $text }
    }
    $reason = $reason -replace "'[^']*'", "'...'" -replace '\d+ characters', 'N characters' -replace '\b\d+ field count', 'N field count'
    # Without the place in the JSON a BYL6013 names, which differs between definitions (#129).
    $reason = $reason -replace '^(BYL\d{4}) at \S+: ', '$1: '
    $first = ($reason -split '(?<=\.) ', 2)[0]
    "$($Diagnostic.Code): $first"
}

function Add-GalleryDiagnosticLink {
    # A message's HTML with each code it names linked to that code's page, such as the check a
    # BYL6013 says the definition breaks (#129). The page is found as the message's own is.
    param([Parameter(Mandatory)] [AllowEmptyString()] [string] $Html, [AllowEmptyString()] [string] $HelpUri)

    if ($HelpUri -notmatch '^(.*/Diagnostics-)BYL\dxxx/#byl\d{4}$') {
        return $Html
    }
    $base = $Matches[1]
    [regex]::Replace($Html, '\bBYL\d{4}\b', { param($code) "<a href=`"$(ConvertTo-GalleryHtml "$base$($code.Value.Substring(0, 4))xxx/#$($code.Value.ToLowerInvariant())")`">$($code.Value)</a>" })
}

function Format-GalleryPage {
    # A page from the template: its title, its depth below the gallery's root, its body and the
    # provenance line.
    param(
        [Parameter(Mandatory)] [string] $Template,
        [Parameter(Mandatory)] [string] $Title,
        [Parameter(Mandatory)] [int] $Depth,
        [Parameter(Mandatory)] [string] $Body,
        [Parameter(Mandatory)] [string] $Provenance,
        [string] $Description = 'How Bylaw converts real Azure Policy definitions.'
    )

    $root = if ($Depth -eq 0) { './' } else { '../' * $Depth }
    $summary = ($Description -replace '\s+', ' ').Trim()
    $page = $Template.Replace('{{TITLE}}', (ConvertTo-GalleryHtml $Title))
    $page = $page.Replace('{{DESCRIPTION}}', (ConvertTo-GalleryHtml ($summary.Substring(0, [Math]::Min(300, $summary.Length)))))
    $page = $page.Replace('{{ROOT}}', $root)
    $page = $page.Replace('{{PROVENANCE}}', $Provenance)
    # The body last: it is the one part that could contain the other placeholders' text.
    $page.Replace('{{BODY}}', $Body)
}

function ConvertTo-GalleryParagraph {
    # A description as paragraphs of encoded text, one per blank-line-separated block.
    param([AllowEmptyString()] [string] $Text)

    $blocks = @(($Text -replace "`r", '') -split "`n\s*`n" | Where-Object { $_.Trim() })
    ($blocks | ForEach-Object { "<p>$((ConvertTo-GalleryHtml $_.Trim()) -replace "`n", '<br>')</p>" }) -join "`n"
}

function Get-GalleryEntryBody {
    # The body of a definition's page.
    param(
        [Parameter(Mandatory)] [object] $Entry,
        [Parameter(Mandatory)] [hashtable] $Source,
        [Parameter(Mandatory)] [hashtable] $Links,
        # Each goal's label, by id.
        [hashtable] $GoalLabel = @{}
    )

    $result = $Entry.Result
    $status = $result.Status
    $html = [System.Text.StringBuilder]::new()
    $category = ConvertTo-GallerySlug $Entry.Category
    $null = $html.AppendLine("<p class=`"crumbs`"><a href=`"../../`">Gallery</a> &rsaquo; <a href=`"../../categories/$category/`">$(ConvertTo-GalleryHtml $Entry.Category)</a> &rsaquo; $(ConvertTo-GalleryHtml $Source.Title)</p>")
    $null = $html.AppendLine("<h1>$(ConvertTo-GalleryHtml $Entry.DisplayName)</h1>")
    $badges = [System.Collections.Generic.List[string]]::new()
    # A definition that breaks a Bylaw check (BYL6013) isn't waiting on ConvertTo-Bylaw, so its page
    # says so; the index and coverage still count it with the others that don't convert.
    $breaksCheck = $status -eq 'Failed' -and @($result.Diagnostics | Where-Object Code -EQ 'BYL6013').Count -gt 0
    # Nor is one that Azure itself rejects, such as a parameter with minValue (BYL6014, #103).
    $azureRejects = $status -eq 'Failed' -and @($result.Diagnostics | Where-Object Code -EQ 'BYL6014').Count -gt 0
    $statusText = if ($azureRejects) { 'Azure rejects it' } elseif ($breaksCheck) { 'Breaks a Bylaw check' } else { $script:GalleryStatusText[$status] }
    $badges.Add("<span class=`"badge status-$($status.ToLowerInvariant())`">$statusText</span>")
    $badges.Add("<span class=`"badge`">$($Entry.Kind)</span>")
    foreach ($effect in $Entry.Effects) { $badges.Add("<span class=`"badge`">$(ConvertTo-GalleryHtml $effect)</span>") }
    if ($Entry.Mode) { $badges.Add("<span class=`"badge`">Mode $(ConvertTo-GalleryHtml $Entry.Mode)</span>") }
    if ($Entry.Version) { $badges.Add("<span class=`"badge`">Version $(ConvertTo-GalleryHtml $Entry.Version)</span>") }
    if ($Entry.Preview) { $badges.Add('<span class="badge flag">Preview</span>') }
    if ($Entry.Deprecated) { $badges.Add('<span class="badge flag">Deprecated</span>') }
    $tests = if ($Entry.PSObject.Properties['Tests']) { $Entry.Tests } else { $null }
    if ($tests) { $badges.Add((Get-GalleryTestBadge -Tests $tests)) }
    $null = $html.AppendLine("<p class=`"badges`">$($badges -join ' ')</p>")
    # Its protection goals, each linking to the index filtered by it.
    $goals = @($Entry.Goals | Where-Object { $GoalLabel.ContainsKey($_) } | ForEach-Object { "<a class=`"badge goal`" href=`"../../?goal=$_`">$(ConvertTo-GalleryHtml $GoalLabel[$_])</a>" })
    if ($goals.Count -gt 0) {
        $null = $html.AppendLine("<p class=`"badges goals`"><span class=`"muted`">Protects:</span> $($goals -join ' ')</p>")
    }
    if ($Entry.Description) {
        $null = $html.AppendLine("<div class=`"description`">$(ConvertTo-GalleryParagraph $Entry.Description)</div>")
    }

    $errors = @($result.Diagnostics | Where-Object { "$($_.Severity)" -eq 'Error' })
    $null = $html.AppendLine('<section class="outcome">')
    switch ($status) {
        'Converted' { $null = $html.AppendLine("<p><code>ConvertTo-Bylaw</code> converted this $($Entry.Kind.ToLowerInvariant()), and proved that the file compiles back to the same definition.</p>") }
        'EscapeHatch' { $null = $html.AppendLine("<p><code>ConvertTo-Bylaw</code> converted this $($Entry.Kind.ToLowerInvariant()), and proved it compiles back to the same definition. Conditions the language can't express yet are written as raw JSON with <code>Condition</code>.</p>") }
        'Failed' {
            $intro = if ($azureRejects) {
                "Azure rejects this $($Entry.Kind.ToLowerInvariant()) as it is, so <code>ConvertTo-Bylaw</code> doesn't convert it:"
            }
            elseif ($breaksCheck) {
                "This $($Entry.Kind.ToLowerInvariant()) breaks a Bylaw check, so <code>ConvertTo-Bylaw</code> can't convert it as it is:"
            }
            else {
                "<code>ConvertTo-Bylaw</code> can't convert this $($Entry.Kind.ToLowerInvariant()) yet:"
            }
            $null = $html.AppendLine("<p>$intro</p><ul class=`"reasons`">")
            foreach ($diagnostic in $errors) {
                $code = ConvertTo-GalleryHtml $diagnostic.Code
                $label = if ($diagnostic.HelpUri) { "<a href=`"$(ConvertTo-GalleryHtml $diagnostic.HelpUri)`">$code</a>" } else { $code }
                $null = $html.AppendLine("<li>$label $(Add-GalleryDiagnosticLink -Html (ConvertTo-GalleryHtml $diagnostic.Message) -HelpUri $diagnostic.HelpUri)</li>")
            }
            $null = $html.AppendLine('</ul>')
        }
    }
    $null = $html.AppendLine('</section>')

    $sourceText = ([System.IO.File]::ReadAllText($Entry.Path) -replace "`r`n", "`n").TrimEnd()
    $sourceLines = ($sourceText -split "`n").Count
    $sourceName = Split-Path -Leaf $Entry.Relative
    $null = $html.AppendLine('<div class="panels">')
    $bicep = if ($status -ne 'Failed' -and $Entry.PSObject.Properties['Bicep']) { ($Entry.Bicep -replace "`r`n", "`n").TrimEnd() } else { $null }
    if ($bicep) {
        # Two tabs, JSON first, as radio buttons, so they need no script (ADR-0064).
        $bicepLines = ($bicep -split "`n").Count
        $bicepName = "$(ConvertTo-GalleryHtml $result.Name).bicep"
        $null = $html.AppendLine('<div class="panel tabs">')
        $null = $html.AppendLine('<input type="radio" name="view" id="view-json" checked><input type="radio" name="view" id="view-bicep">')
        $null = $html.AppendLine("<div class=`"label`"><span class=`"tablist`"><label for=`"view-json`">Azure Policy JSON</label><label for=`"view-bicep`">Bicep, built by Bylaw</label></span><span class=`"view-json`">$(ConvertTo-GalleryHtml $sourceName) &middot; $sourceLines lines</span><span class=`"view-bicep`">$bicepName &middot; $bicepLines lines</span></div>")
        $null = $html.AppendLine("<pre class=`"view-json`"><code>$(ConvertTo-HighlightedJson -Text $sourceText)</code></pre>")
        $null = $html.AppendLine("<pre class=`"view-bicep`"><code>$(ConvertTo-HighlightedBicep -Text $bicep)</code></pre>")
        $null = $html.AppendLine('</div>')
    }
    else {
        $null = $html.AppendLine("<div class=`"panel`"><div class=`"label`"><strong>Azure Policy JSON</strong><span>$(ConvertTo-GalleryHtml $sourceName) &middot; $sourceLines lines</span></div><pre><code>$(ConvertTo-HighlightedJson -Text $sourceText)</code></pre></div>")
    }
    if ($status -ne 'Failed' -and $result.Script) {
        $bylaw = ($result.Script -replace "`r`n", "`n").TrimEnd()
        $bylawLines = ($bylaw -split "`n").Count
        $null = $html.AppendLine("<div class=`"panel`"><div class=`"label`"><strong>Bylaw</strong><span>$(ConvertTo-GalleryHtml $result.Name).bylaw.ps1 &middot; $bylawLines lines</span></div><pre><code>$(ConvertTo-HighlightedPowerShell -Text $bylaw)</code></pre></div>")
    }
    $null = $html.AppendLine('</div>')

    if ($tests) {
        $null = $html.Append((Get-GalleryTestSection -Tests $tests -SourceName $sourceName))
    }

    if ($status -ne 'Failed' -and $result.Templates -and $result.Templates.Count -gt 0) {
        $names = @($result.Templates.Keys | Sort-Object | ForEach-Object { "<li><code>$(ConvertTo-GalleryHtml $_)</code></li>" })
        $null = $html.AppendLine("<p>Its deployment templates are written beside it:</p><ul>$($names -join '')</ul>")
    }
    if ($Entry.Kind -eq 'Initiative' -and $Entry.Members.Count -gt 0) {
        $null = $html.AppendLine("<h2>Members ($($Entry.Members.Count))</h2><ul class=`"members`">")
        foreach ($id in $Entry.Members) {
            $last = ($id -split '/')[-1]
            $target = $Links["$($Entry.Source)/$last".ToLowerInvariant()] ?? $Links["builtin/$last".ToLowerInvariant()]
            if ($target) {
                $null = $html.AppendLine("<li><a href=`"../../$($target.Path)`">$(ConvertTo-GalleryHtml $target.Title)</a></li>")
            }
            else {
                $null = $html.AppendLine("<li><code>$(ConvertTo-GalleryHtml $id)</code></li>")
            }
        }
        $null = $html.AppendLine('</ul>')
    }
    $url = $Source.Url.Replace('{path}', ([uri]::EscapeDataString($Entry.Relative) -replace '%2F', '/'))
    $null = $html.AppendLine("<p class=`"source`">Source: <a href=`"$(ConvertTo-GalleryHtml $url)`">$(ConvertTo-GalleryHtml $Entry.Relative)</a> in $(ConvertTo-GalleryHtml $Source.Repository), under the <a href=`"../../notices/`">MIT licence</a>.</p>")
    $html.ToString()
}

function New-GallerySite {
    # Converts the given sources and writes the gallery into OutputPath. Returns a summary per source.
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)] [string] $RepositoryRoot,
        [Parameter(Mandatory)] [string] $OutputPath,
        [Parameter(Mandatory)] [string] $CachePath,
        [string] $SourcesPath = (Join-Path $RepositoryRoot 'build/gallery/sources.psd1'),
        [string] $TemplatePath = (Join-Path $RepositoryRoot 'docs/gallery'),
        [string] $GoalsPath = (Join-Path $RepositoryRoot 'build/gallery/goals.psd1'),
        # Only these sources, by name; all of them by default.
        [string[]] $SourceName
    )

    if (-not $PSCmdlet.ShouldProcess($OutputPath, 'Generate the conversion gallery')) {
        return
    }
    $utf8NoBom = [System.Text.UTF8Encoding]::new($false)
    $module = Import-Module -Name (Join-Path $RepositoryRoot 'src/Bylaw.psd1') -Force -PassThru -ErrorAction Stop
    # A stable release has no Prerelease key: the release comments it out of the manifest.
    $psData = $module.PrivateData.PSData
    $prerelease = if ($psData.ContainsKey('Prerelease')) { $psData['Prerelease'] } else { $null }
    $bylawVersion = "$($module.Version)$(if ($prerelease) { "-$prerelease" })"
    $sources = @(Get-GallerySourceList -Path $SourcesPath | Where-Object { -not $SourceName -or $_.Name -in $SourceName })
    if ($sources.Count -eq 0) {
        throw "No gallery source is named $($SourceName -join ', ')."
    }
    $template = [System.IO.File]::ReadAllText((Join-Path $TemplatePath 'page.html')).Replace("`r`n", "`n")
    $goalList = Get-GalleryGoalList -Path $GoalsPath
    $goalLabel = @{}
    foreach ($goal in $goalList.Goals) { $goalLabel[$goal.Id] = $goal.Label }
    if (Test-Path -LiteralPath $OutputPath) {
        Remove-Item -LiteralPath $OutputPath -Recurse -Force
    }
    $null = New-Item -ItemType Directory -Path $OutputPath -Force
    $null = New-Item -ItemType Directory -Path $CachePath -Force

    # Read and convert every source first, so pages can link across them.
    $entries = [System.Collections.Generic.List[object]]::new()
    $excluded = @{}
    $notices = [System.Collections.Generic.List[object]]::new()
    foreach ($source in $sources) {
        $root = Get-GallerySourceRoot -Source $source -RepositoryRoot $RepositoryRoot -CachePath $CachePath
        $definitions = @(Get-GalleryDefinition -Source $source -Root $root)
        $excluded[$source.Name] = @{
            Path        = @($definitions | Where-Object Excluded -EQ 'path').Count
            Placeholder = @($definitions | Where-Object Excluded -EQ 'placeholder').Count
            BuiltInOnly = @($definitions | Where-Object Excluded -EQ 'builtInOnly').Count
        }
        $shown = @($definitions | Where-Object { -not $_.Excluded })
        Write-Information "Gallery: converting $($shown.Count) definitions from $($source.Title)." -InformationAction Continue
        $results = Invoke-GalleryConversion -Definition $shown
        Write-Information "Gallery: building the definitions from $($source.Title) as Bicep." -InformationAction Continue
        $bicepResults = Invoke-GalleryBicep -Definition $shown -Results $results -WorkPath (Join-Path $CachePath "bicep-$($source.Name)")
        # Behaviour tests, for a source that asks for them: written from each policy's JSON and run.
        $testResults = @{}
        if ($source['Tests']) {
            Write-Information "Gallery: writing and running behaviour tests for the policies from $($source.Title)." -InformationAction Continue
            $testResults = Invoke-GalleryTest -Definition $shown -WorkPath (Join-Path $CachePath "tests-$($source.Name)") -ModulePath (Join-Path $RepositoryRoot 'src/Bylaw.psd1')
        }
        $used = @{}
        foreach ($definition in $shown) {
            $result = $results[[System.IO.Path]::GetFullPath($definition.Path)]
            if (-not $result) {
                continue
            }
            # Community Policy's folders are readable names; the others are named by their name.
            $base = ConvertTo-GallerySlug $(if ($source.Layout -eq 'Folders') { $definition.Folder } else { $definition.Name })
            $slug = $base
            for ($n = 2; $used.ContainsKey($slug); $n++) { $slug = "$base-$n" }
            $used[$slug] = $true
            $definition | Add-Member -NotePropertyName Result -NotePropertyValue $result
            $definition | Add-Member -NotePropertyName Slug -NotePropertyValue $slug
            $definitionBicep = $bicepResults[[System.IO.Path]::GetFullPath($definition.Path)]
            if ($definitionBicep) {
                $definition | Add-Member -NotePropertyName Bicep -NotePropertyValue $definitionBicep
            }
            $test = $testResults[[System.IO.Path]::GetFullPath($definition.Path)]
            if ($test) {
                $definition | Add-Member -NotePropertyName Tests -NotePropertyValue $test
            }
            $definition | Add-Member -NotePropertyName Goals -NotePropertyValue @(Get-GalleryGoal -Goal $goalList.Goals -DisplayName $definition.DisplayName -Description $definition.Description)
            $entries.Add($definition)
        }
        $licence = if ($source['Path']) {
            [System.IO.File]::ReadAllText((Join-Path $root 'THIRD-PARTY-NOTICES.md')) -replace '(?s)^.*?## Licence\s*', ''
        }
        else {
            [System.IO.File]::ReadAllText((Join-Path $root 'LICENCE.gallery'))
        }
        $notices.Add([pscustomobject]@{ Source = $source; Licence = $licence.Trim() })
    }

    $links = @{}
    foreach ($entry in $entries) {
        $value = [pscustomobject]@{ Path = "$($entry.Source)/$($entry.Slug)/"; Title = $entry.DisplayName }
        $links["$($entry.Source)/$($entry.Name)".ToLowerInvariant()] = $value
    }
    $sourceByName = @{}
    foreach ($source in $sources) { $sourceByName[$source.Name] = $source }
    $provenanceFor = {
        param($Source)
        "Converted by Bylaw $bylawVersion from $(ConvertTo-GalleryHtml $Source.Title) at <a href=`"https://github.com/$($Source.Repository)/tree/$($Source.Commit)`">$($Source.Commit.Substring(0, 7))</a>."
    }
    $allProvenance = "Converted by Bylaw $bylawVersion. " + (($sources | ForEach-Object { "$(ConvertTo-GalleryHtml $_.Title) at <a href=`"https://github.com/$($_.Repository)/tree/$($_.Commit)`">$($_.Commit.Substring(0, 7))</a>" }) -join '; ') + '.'

    # Entry pages.
    foreach ($entry in $entries) {
        $source = $sourceByName[$entry.Source]
        $folder = Join-Path $OutputPath "$($entry.Source)/$($entry.Slug)"
        $null = New-Item -ItemType Directory -Path $folder -Force
        $page = Format-GalleryPage -Template $template -Title $entry.DisplayName -Depth 2 -Description $entry.Description -Body (Get-GalleryEntryBody -Entry $entry -Source $source -Links $links -GoalLabel $goalLabel) -Provenance (& $provenanceFor $source)
        [System.IO.File]::WriteAllText((Join-Path $folder 'index.html'), $page, $utf8NoBom)
    }

    # The index's data: one compact record per entry, for the search and filters.
    $records = foreach ($entry in $entries) {
        [ordered]@{
            p = "$($entry.Source)/$($entry.Slug)/"
            t = $entry.DisplayName
            d = $entry.Description.Substring(0, [Math]::Min(240, $entry.Description.Length))
            s = $entry.Source
            k = $entry.Kind
            c = $entry.Category
            e = @($entry.Effects)
            m = $entry.Mode
            r = $entry.Result.Status
            f = @($(if ($entry.Preview) { 'preview' }) + $(if ($entry.Deprecated) { 'deprecated' }) | Where-Object { $_ })
            g = @($entry.Goals)
            x = if ($entry.PSObject.Properties['Tests']) { $entry.Tests.Status } else { '' }
        }
    }
    $index = [ordered]@{
        sources = @($sources | ForEach-Object { [ordered]@{ name = $_.Name; title = $_.Title } })
        goals   = @($goalList.Goals | ForEach-Object { [ordered]@{ id = $_.Id; label = $_.Label } })
        presets = @($goalList.Presets | ForEach-Object { [ordered]@{ id = $_.Id; label = $_.Label; goal = $_.Goal; effects = @($_.Effects) } })
        entries = @($records)
    }
    [System.IO.File]::WriteAllText((Join-Path $OutputPath 'index.json'), ($index | ConvertTo-Json -Depth 6 -Compress), $utf8NoBom)

    # The index page, its script and style, and the logo.
    $indexBody = [System.IO.File]::ReadAllText((Join-Path $TemplatePath 'index-body.html')).Replace("`r`n", "`n")
    [System.IO.File]::WriteAllText((Join-Path $OutputPath 'index.html'), (Format-GalleryPage -Template $template -Title 'Conversion gallery' -Depth 0 -Body $indexBody -Provenance $allProvenance), $utf8NoBom)
    foreach ($asset in 'gallery.css', 'gallery.js') {
        Copy-Item -LiteralPath (Join-Path $TemplatePath $asset) -Destination $OutputPath -Force
    }
    Copy-Item -LiteralPath (Join-Path $RepositoryRoot 'bylaw-logo.png') -Destination $OutputPath -Force

    # Categories: a page listing them, and a page each, so every entry is reachable without script.
    $categories = @($entries | Group-Object Category | Sort-Object Name)
    $list = foreach ($category in $categories) {
        "<li><a href=`"$(ConvertTo-GallerySlug $category.Name)/`">$(ConvertTo-GalleryHtml $category.Name)</a> ($($category.Count))</li>"
    }
    $folder = Join-Path $OutputPath 'categories'
    $null = New-Item -ItemType Directory -Path $folder -Force
    $body = "<p class=`"crumbs`"><a href=`"../`">Gallery</a></p><h1>Categories</h1><ul class=`"columns`">$($list -join "`n")</ul>"
    [System.IO.File]::WriteAllText((Join-Path $folder 'index.html'), (Format-GalleryPage -Template $template -Title 'Categories' -Depth 1 -Body $body -Provenance $allProvenance), $utf8NoBom)
    foreach ($category in $categories) {
        $items = foreach ($entry in $category.Group | Sort-Object DisplayName) {
            "<li><a href=`"../../$($entry.Source)/$($entry.Slug)/`">$(ConvertTo-GalleryHtml $entry.DisplayName)</a> <span class=`"badge status-$($entry.Result.Status.ToLowerInvariant())`">$($script:GalleryStatusText[$entry.Result.Status])</span> <span class=`"muted`">$(ConvertTo-GalleryHtml $sourceByName[$entry.Source].Title)</span></li>"
        }
        $folder = Join-Path $OutputPath "categories/$(ConvertTo-GallerySlug $category.Name)"
        $null = New-Item -ItemType Directory -Path $folder -Force
        $body = "<p class=`"crumbs`"><a href=`"../../`">Gallery</a> &rsaquo; <a href=`"../`">Categories</a></p><h1>$(ConvertTo-GalleryHtml $category.Name)</h1><ul class=`"entries`">$($items -join "`n")</ul>"
        [System.IO.File]::WriteAllText((Join-Path $folder 'index.html'), (Format-GalleryPage -Template $template -Title $category.Name -Depth 2 -Body $body -Provenance $allProvenance), $utf8NoBom)
    }

    # Coverage: totals per source, what was left out, and the failures grouped by reason.
    $summary = foreach ($source in $sources) {
        $mine = @($entries | Where-Object Source -EQ $source.Name)
        [pscustomobject]@{
            Source      = $source
            Policies    = @($mine | Where-Object Kind -EQ 'Policy').Count
            Initiatives = @($mine | Where-Object Kind -EQ 'Initiative').Count
            Converted   = @($mine | Where-Object { $_.Result.Status -eq 'Converted' }).Count
            EscapeHatch = @($mine | Where-Object { $_.Result.Status -eq 'EscapeHatch' }).Count
            Failed      = @($mine | Where-Object { $_.Result.Status -eq 'Failed' }).Count
            LeftOut     = $excluded[$source.Name]
        }
    }
    $rows = foreach ($s in $summary) {
        $total = $s.Converted + $s.EscapeHatch + $s.Failed
        $percent = { param($n) if ($total) { ' ({0:0}%)' -f (100 * $n / $total) } else { '' } }
        "<tr><td>$(ConvertTo-GalleryHtml $s.Source.Title)</td><td>$($s.Policies)</td><td>$($s.Initiatives)</td><td>$($s.Converted)$(& $percent $s.Converted)</td><td>$($s.EscapeHatch)$(& $percent $s.EscapeHatch)</td><td>$($s.Failed)$(& $percent $s.Failed)</td></tr>"
    }
    $leftOut = foreach ($s in $summary) {
        if ($s.LeftOut.Path) { "<li>$(ConvertTo-GalleryHtml $s.Source.Title): $($s.LeftOut.Path) definitions in folders the gallery doesn't show, such as Azure Government copies of public cloud definitions.</li>" }
        if ($s.LeftOut.Placeholder) { "<li>$(ConvertTo-GalleryHtml $s.Source.Title): $($s.LeftOut.Placeholder) placeholders whose rule can never match, such as the Microsoft Managed Control policies that regulatory compliance initiatives list.</li>" }
        if ($s.LeftOut.BuiltInOnly) { "<li>$(ConvertTo-GalleryHtml $s.Source.Title): $($s.LeftOut.BuiltInOnly) policies in a mode Azure allows only in built-in definitions, such as <code>Microsoft.KeyVault.Data</code>. Azure rejects a custom definition in one, and Bylaw builds custom definitions (<a href=`"https://bylaw.cloud/latest/decisions/0051-resource-provider-modes/`">ADR-0051</a>).</li>" }
    }
    $reasons = @($entries | Where-Object { $_.Result.Status -eq 'Failed' } | ForEach-Object {
            $first = @($_.Result.Diagnostics | Where-Object { "$($_.Severity)" -eq 'Error' })[0]
            [pscustomobject]@{ Reason = if ($first) { Get-GalleryFailureReason -Diagnostic $first } else { 'Unknown' }; Entry = $_ }
        } | Group-Object Reason | Sort-Object @{ Expression = 'Count'; Descending = $true }, Name)
    $reasonItems = foreach ($group in $reasons) {
        $examples = @($group.Group | Select-Object -First 5 | ForEach-Object { "<a href=`"../$($_.Entry.Source)/$($_.Entry.Slug)/`">$(ConvertTo-GalleryHtml $_.Entry.DisplayName)</a>" })
        "<li><strong>$($group.Count)</strong> $(ConvertTo-GalleryHtml $group.Name)<br><span class=`"muted`">For example: $($examples -join ', ')</span></li>"
    }
    # Protection goals: each one's entries, so a change to build/gallery/goals.psd1 can be checked.
    $goalRows = foreach ($goal in $goalList.Goals) {
        $count = @($entries | Where-Object { $_.Goals -contains $goal.Id }).Count
        "<tr><td><a href=`"../?goal=$($goal.Id)`">$(ConvertTo-GalleryHtml $goal.Label)</a></td><td>$count</td></tr>"
    }
    $noGoal = @($entries | Where-Object { $_.Goals.Count -eq 0 }).Count
    # Behaviour tests: for each source that has them, how many policies' tests pass, and why the
    # others have none.
    $testItems = foreach ($source in $sources | Where-Object { $_['Tests'] }) {
        $tested = @($entries | Where-Object { $_.Source -eq $source.Name -and $_.PSObject.Properties['Tests'] })
        $passed = @($tested | Where-Object { $_.Tests.Status -eq 'Passed' })
        $withTodo = @($passed | Where-Object { $_.Tests.Todo -gt 0 }).Count
        $failing = @($tested | Where-Object { $_.Tests.Status -eq 'Failed' })
        $none = @($tested | Where-Object { $_.Tests.Status -eq 'None' })
        $title = ConvertTo-GalleryHtml $source.Title
        # The index hides deprecated policies by default, so the link shows them, and the count
        # says how many of those it would show without them.
        $current = @($tested | Where-Object { -not $_.Deprecated })
        $currentText = if ($current.Count -lt $tested.Count) { " ($(@($passed | Where-Object { -not $_.Deprecated }).Count) of the $($current.Count) that aren't deprecated)" } else { '' }
        "<p><code>New-BylawTest</code> writes behaviour tests for <strong>$($passed.Count) of $($tested.Count)</strong> policies from $title, and they pass$currentText. <a href=`"../?source=$($source.Name)&amp;tests=Passed&amp;deprecated=show`">See them</a>.$(if ($withTodo) { " $withTodo of them also have a test to fill in, a case it couldn't find an example for." })</p>"
        if ($failing.Count -gt 0) {
            $links = @($failing | ForEach-Object { "<a href=`"../$($_.Source)/$($_.Slug)/`">$(ConvertTo-GalleryHtml $_.DisplayName)</a>" })
            "<p>$($failing.Count) have tests that fail when they run, which is a bug in Bylaw: $($links -join ', ').</p>"
        }
        if ($none.Count -gt 0) {
            $links = @($none | ForEach-Object { "<li><a href=`"../$($_.Source)/$($_.Slug)/`">$(ConvertTo-GalleryHtml $_.DisplayName)</a>: <span class=`"muted`">$(ConvertTo-GalleryHtml $_.Tests.Reason)</span></li>" })
            "<p>$($none.Count) have none:</p><ul class=`"reasons`">$($links -join "`n")</ul>"
        }
    }
    $body = @"
<p class="crumbs"><a href="../">Gallery</a></p>
<h1>Coverage</h1>
<p>How many of each source's definitions <code>ConvertTo-Bylaw</code> converts. Every conversion is proved: the file it writes compiles back to the same definition.</p>
<p>Each definition is counted in one of the last three columns:</p>
<ul>
<li><strong>Converted:</strong> written entirely with Bylaw's keywords.</li>
<li><strong>Uses Condition:</strong> converted and proved too, but one or more of its conditions are written as raw policy JSON inside <code>Condition</code>, because Bylaw's keywords can't express them yet, such as a <code>not</code> around a <code>greaterOrEquals</code> comparison. The definition deploys the same, but those parts read as JSON rather than Bylaw, and Bylaw checks them less (<a href="https://bylaw.cloud/latest/guide/raw-conditions/">Raw conditions</a>). They move to Converted as the language grows.</li>
<li><strong>Doesn't convert yet:</strong> no file is written. The reasons are below.</li>
</ul>
<table><thead><tr><th>Source</th><th>Policies</th><th>Initiatives</th><th>Converted</th><th>Uses Condition</th><th>Doesn't convert yet</th></tr></thead><tbody>
$($rows -join "`n")
</tbody></table>
$(if ($leftOut) { "<h2>Left out</h2><ul>$($leftOut -join "`n")</ul>" })
$(if ($testItems) { "<h2>Behaviour tests</h2>`n<p>For these sources, each policy's page also shows the behaviour tests <code>New-BylawTest</code> writes from its JSON, and how they ran: an example resource that complies, and the changes that make it violate the policy or put it out of its reach, each evaluated with <code>Test-BylawCompliance</code>, offline (<a href=`"https://bylaw.cloud/latest/guide/testing/`">Testing policies</a>).</p>`n$($testItems -join "`n")" })
<h2>What doesn't convert yet</h2>
<p>Grouped by the first reason <code>ConvertTo-Bylaw</code> gives. Each code links to what it means.</p>
<ul class="reasons">$($reasonItems -join "`n")</ul>
<h2>Protection goals</h2>
<p>What each definition protects, such as public access or TLS, from the words in its display name, or in its description when the name says nothing. A definition can have several goals, or none: $noGoal have none. The index filters by them.</p>
<table><thead><tr><th>Goal</th><th>Definitions</th></tr></thead><tbody>
$($goalRows -join "`n")
</tbody></table>
"@
    $folder = Join-Path $OutputPath 'coverage'
    $null = New-Item -ItemType Directory -Path $folder -Force
    [System.IO.File]::WriteAllText((Join-Path $folder 'index.html'), (Format-GalleryPage -Template $template -Title 'Coverage' -Depth 1 -Body $body -Provenance $allProvenance), $utf8NoBom)

    # Notices: each source's copyright and licence.
    $sections = foreach ($notice in $notices) {
        $s = $notice.Source
        "<h2>$(ConvertTo-GalleryHtml $s.Title)</h2><p>From <a href=`"https://github.com/$($s.Repository)/tree/$($s.Commit)`">$(ConvertTo-GalleryHtml $s.Repository) at $($s.Commit.Substring(0, 7))</a>, shown as it is beside what <code>ConvertTo-Bylaw</code> writes for it.</p><pre class=`"licence`">$(ConvertTo-GalleryHtml $notice.Licence)</pre>"
    }
    $body = "<p class=`"crumbs`"><a href=`"../`">Gallery</a></p><h1>Notices</h1><p>The definitions in the gallery belong to their sources, under the MIT licence.</p>$($sections -join "`n")"
    $folder = Join-Path $OutputPath 'notices'
    $null = New-Item -ItemType Directory -Path $folder -Force
    [System.IO.File]::WriteAllText((Join-Path $folder 'index.html'), (Format-GalleryPage -Template $template -Title 'Notices' -Depth 1 -Body $body -Provenance $allProvenance), $utf8NoBom)

    $summary
}
