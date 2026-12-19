#Requires -Version 7.2

<#
.SYNOPSIS
    Build entry point for Bylaw.

.DESCRIPTION
    Tasks (run in the order given):
      Bootstrap  Install the pinned dev dependencies from build/requirements.psd1 (CurrentUser).
      Analyze    Run PSScriptAnalyzer over src, tests and build with the repository settings.
      Test       Run the Pester suite. With -CI, writes NUnit results and fails the process on failure.
      Package    Produce out/Bylaw: the manifest, data files and a single merged Bylaw.psm1.
      Docs       Generate the wiki pages into out/wiki: commands, keywords and the sidebar (ADR-0037).
      UpdateWiki Generate the pages and push them to the GitHub wiki with $env:GH_PAT.
      Site       Assemble the documentation site in out/site-src and build it into out/site-src/site
                 with Zensical, failing on any broken link (ADR-0048), and the landing page into
                 out/site-src/landing. Needs the packages in build/requirements-site.txt.
      DeploySite Assemble the site and deploy it to the gh-pages branch as -SiteVersion, with
                 -SiteAlias, through mike. With the alias latest, also publishes the landing page
                 at the root. Pushes to origin.
      Gallery    Convert the gallery's sources (build/gallery/sources.psd1) and write the conversion
                 gallery into out/gallery (ADR-0050). Downloads the pinned remote sources into
                 out/gallery-sources once. -GallerySource limits it to some sources, such as alz.
      DeployGallery  Publish out/gallery, built from every source, at gallery/ in the root of the
                 gh-pages branch, replacing what was there, and push it.
      Lint       Run azure-policy-linter over the examples and the Azure Landing Zones round trip,
                 into out/lint (#76). Installs the pinned linter into out/tools with dotnet if it
                 isn't on the PATH. Fails only on a structural rule Bylaw is responsible for, or an
                 Error not in build/lint/baseline.json; -UpdateLintBaseline accepts the current
                 Errors instead.
      UpdateCoverageBadge  Set README.md's coverage badge from out/coverage.xml, written by
                 Test -Coverage.
      Publish    If CHANGELOG.md has a '## !Deploy' line: set the version, package, publish to the
                 PowerShell Gallery with $env:NUGET_API_KEY, and date the changelog (ADR-0036).
                 A line with nothing under it fails before anything is changed.
      UpdateGolden  Regenerate the expected JSON in the golden folders listed in
                 tests/Golden/GoldenRoots.psd1 after an intentional output change. Review the
                 diff before committing.

    Default: Analyze, Test.

.EXAMPLE
    ./build/build.ps1 -Task Bootstrap, Analyze, Test

.EXAMPLE
    ./build/build.ps1 -Task Test -ExcludeTag Alz

    Everything but the Azure Landing Zones Library test, which converts and proves about 200
    definitions; run it on its own with -Tag Alz.
#>
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter', '', Justification = 'Parameters are used inside nested functions via script scope; PSSA does not track that.')]
[CmdletBinding()]
param(
    [ValidateSet('Bootstrap', 'Analyze', 'Test', 'Package', 'UpdateGolden', 'UpdateCoverageBadge', 'Publish', 'Docs', 'UpdateWiki', 'Site', 'DeploySite', 'Gallery', 'DeployGallery', 'Lint')]
    [string[]] $Task = @('Analyze', 'Test'),

    # Pester paths to run. Defaults to the whole tests folder.
    [string[]] $TestPath,

    # Run only the tests with these Pester tags, such as Alz.
    [string[]] $Tag,

    # Skip the tests with these Pester tags. CI skips Alz on every OS and runs it once on its own.
    [string[]] $ExcludeTag,

    # CI mode: NUnit test results in out/, non-zero exit code on failure.
    [switch] $CI,

    # Test with code coverage of src, written to out/coverage.xml (JaCoCo). Takes about twice as long.
    [switch] $Coverage,

    # DeploySite: the site version to deploy, such as 0.7 or dev, its aliases, such as latest, and
    # its title in the version selector. An alias named latest also becomes the site's default.
    [string] $SiteVersion,
    [string[]] $SiteAlias,
    [string] $SiteTitle,

    # Gallery: the sources to convert, by name (build/gallery/sources.psd1). All of them by default.
    [string[]] $GallerySource,

    # Lint: accept the current Error findings into build/lint/baseline.json, rather than failing.
    [switch] $UpdateLintBaseline
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent $PSScriptRoot
$sourceRoot = Join-Path $repoRoot 'src'
$outRoot = Join-Path $repoRoot 'out'
$requirements = Import-PowerShellDataFile -Path (Join-Path $PSScriptRoot 'requirements.psd1')
# PowerShell 7.2, the oldest Bylaw supports, can't load Pester 6, so its tests run on the last
# Pester 5. CI tests on 7.2 so the version the manifest promises is one the tests run on.
if ($PSVersionTable.PSVersion -lt [version] '7.3') {
    $requirements['Pester'] = '5.9.1'
}
$coveragePath = Join-Path $outRoot 'coverage.xml'
. (Join-Path $PSScriptRoot 'Release.ps1')
. (Join-Path $PSScriptRoot 'Docs.ps1')
. (Join-Path $PSScriptRoot 'gallery/Gallery.ps1')
. (Join-Path $PSScriptRoot 'lint/PolicyLint.ps1')
$wikiPagesPath = Join-Path $outRoot 'wiki'
$siteSourcePath = Join-Path $outRoot 'site-src'

function Import-PinnedModule {
    param([Parameter(Mandatory)] [string] $Name)

    $version = $requirements[$Name]
    Import-Module -Name $Name -RequiredVersion $version -Force -ErrorAction Stop
}

function Invoke-Bootstrap {
    foreach ($name in $requirements.Keys) {
        $version = $requirements[$name]
        $installed = Get-Module -ListAvailable -Name $name |
            Where-Object { $_.Version -eq [version] $version }
        if ($installed) {
            Write-Information "$name $version already installed." -InformationAction Continue
            continue
        }
        $install = @{
            Name            = $name
            RequiredVersion = $version
            Scope           = 'CurrentUser'
            Force           = $true
            SkipPublisherCheck = $true
            AllowClobber    = $true
        }
        Install-Module @install
        Write-Information "Installed $name $version." -InformationAction Continue
    }
}

function Invoke-Analyze {
    # In a process of its own. PSScriptAnalyzer looks up the commands the scripts call, which can
    # load the assemblies of another installed version of a module, such as platyPS 0.14's
    # Markdown.MAML for New-MarkdownHelp in build/Docs.ps1. A later task in this process, such as
    # Test or Docs, then can't import the pinned version: "A different copy of assembly
    # 'Markdown.MAML' is already loaded".
    $analyze = {
        param([string] $RepoRoot, [string] $Version)
        $ErrorActionPreference = 'Stop'
        Import-Module -Name PSScriptAnalyzer -RequiredVersion $Version -Force
        $settings = Join-Path $RepoRoot 'PSScriptAnalyzerSettings.psd1'
        foreach ($folder in 'src', 'tests', 'build') {
            $path = Join-Path $RepoRoot $folder
            if (Test-Path $path) {
                Invoke-ScriptAnalyzer -Path $path -Recurse -Settings $settings
            }
        }
        # The examples' behaviour tests, but not the .bylaw.ps1 files, which are written in Bylaw's keywords.
        foreach ($file in Get-ChildItem -Path (Join-Path $RepoRoot 'examples') -Recurse -Filter '*.Tests.ps1') {
            Invoke-ScriptAnalyzer -Path $file.FullName -Settings $settings
        }
    }
    $pwsh = (Get-Process -Id $PID).Path
    $findings = @(& $pwsh -NoProfile -NonInteractive -Command $analyze -args $repoRoot, $requirements['PSScriptAnalyzer'])
    if ($LASTEXITCODE -ne 0) {
        throw "PSScriptAnalyzer didn't run (exit code $LASTEXITCODE); see the error above."
    }
    if ($findings.Count -gt 0) {
        $findings |
            Format-Table -Property Severity, RuleName, ScriptName, Line, Message -AutoSize -Wrap |
            Out-String -Width 200 |
            Write-Information -InformationAction Continue
        throw "PSScriptAnalyzer reported $($findings.Count) finding(s)."
    }
    Write-Information 'PSScriptAnalyzer: no findings.' -InformationAction Continue
}

function Invoke-Test {
    Import-PinnedModule -Name 'Pester'
    $configuration = New-PesterConfiguration
    # The tests, and the examples' behaviour tests beside their policies (ADR-0038).
    $configuration.Run.Path = if ($TestPath) { $TestPath } else { @((Join-Path $repoRoot 'tests'), (Join-Path $repoRoot 'examples')) }
    if ($Tag) {
        $configuration.Filter.Tag = $Tag
    }
    if ($ExcludeTag) {
        $configuration.Filter.ExcludeTag = $ExcludeTag
    }
    $configuration.Output.Verbosity = 'Detailed'
    if ($CI) {
        $null = New-Item -ItemType Directory -Path $outRoot -Force
        $configuration.Run.Exit = $true
        $configuration.TestResult.Enabled = $true
        $configuration.TestResult.OutputFormat = 'NUnitXml'
        $configuration.TestResult.OutputPath = Join-Path $outRoot 'testResults.xml'
    }
    else {
        $configuration.Run.Throw = $true
    }
    if ($Coverage) {
        $null = New-Item -ItemType Directory -Path $outRoot -Force
        $configuration.CodeCoverage.Enabled = $true
        $configuration.CodeCoverage.Path = $sourceRoot
        $configuration.CodeCoverage.OutputFormat = 'JaCoCo'
        $configuration.CodeCoverage.OutputPath = $coveragePath
        $configuration.CodeCoverage.UseBreakpoints = $false
    }
    Invoke-Pester -Configuration $configuration
}

function Invoke-UpdateGolden {
    # Golden files are the expected output beside each source file, so building a golden folder
    # into itself regenerates them. Review the diff before committing.
    Import-Module -Name (Join-Path $sourceRoot 'Bylaw.psd1') -Force -ErrorAction Stop
    $goldenRoots = Import-PowerShellDataFile -Path (Join-Path $repoRoot 'tests/Golden/GoldenRoots.psd1')
    foreach ($golden in $goldenRoots.Roots) {
        $root = Join-Path $repoRoot $golden.Path
        $build = @{ Path = $root; OutputPath = $root; Format = $golden.Format; PassThru = $true }
        if ($golden.ContainsKey('DefinitionScope')) {
            $build.DefinitionScope = $golden.DefinitionScope
        }
        $results = @(Build-Bylaw @build)
        Write-Information "$($golden.Path) ($($golden.Format)): $($results.Count) golden file(s)." -InformationAction Continue
    }
}

function Invoke-Package {
    $manifest = Import-PowerShellDataFile -Path (Join-Path $sourceRoot 'Bylaw.psd1')
    $packageRoot = Join-Path $outRoot 'Bylaw'
    if (Test-Path $packageRoot) {
        Remove-Item -Path $packageRoot -Recurse -Force
    }
    $null = New-Item -ItemType Directory -Path $packageRoot -Force

    Copy-Item -Path (Join-Path $sourceRoot 'Bylaw.psd1') -Destination $packageRoot
    Copy-Item -Path (Join-Path $sourceRoot 'Bylaw.Format.ps1xml') -Destination $packageRoot
    $dataPath = Join-Path $sourceRoot 'Data'
    if (Test-Path $dataPath) {
        Copy-Item -Path $dataPath -Destination $packageRoot -Recurse
    }

    # Same load order as src/Bylaw.psm1.
    $loadOrder = @('Private/IR', 'Private/Compiler', 'Private/Decompiler', 'Private/Emitters', 'Private/Evaluator', 'Private/Keywords', 'Private', 'Public')
    $builder = [System.Text.StringBuilder]::new()
    $null = $builder.Append("# Bylaw $($manifest.ModuleVersion). Generated by build/build.ps1; do not edit.`n")
    $null = $builder.Append("# Loaded by Bylaw.psm1, which parses it afresh on every import (ADR-0006).`n`n")
    $null = $builder.Append("Set-StrictMode -Version Latest`n")
    foreach ($folder in $loadOrder) {
        $folderPath = Join-Path $sourceRoot $folder
        if (-not (Test-Path $folderPath)) {
            continue
        }
        $files = Get-ChildItem -Path $folderPath -Filter '*.ps1' -File |
            Sort-Object -Property Name -Culture ([cultureinfo]::InvariantCulture)
        foreach ($file in $files) {
            $relative = [System.IO.Path]::GetRelativePath($sourceRoot, $file.FullName).Replace('\', '/')
            $content = [System.IO.File]::ReadAllText($file.FullName).Replace("`r`n", "`n")
            $null = $builder.Append("`n#region $relative`n").Append($content.TrimEnd("`n")).Append("`n#endregion`n")
        }
    }

    $utf8NoBom = [System.Text.UTF8Encoding]::new($false)
    [System.IO.File]::WriteAllText((Join-Path $packageRoot 'Bylaw.Module.ps1'), $builder.ToString(), $utf8NoBom)
    $loader = @(
        '#Requires -Version 7.2'
        "# Bylaw $($manifest.ModuleVersion). Generated by build/build.ps1; do not edit."
        '#'
        '# Bylaw.Module.ps1 is parsed afresh on every import, never dot-sourced, so each runspace'
        "# defines its own copy of Bylaw's classes (ADR-0006)."
        ''
        '$tokens = $null'
        '$parseErrors = $null'
        '$path = Join-Path -Path $PSScriptRoot -ChildPath ''Bylaw.Module.ps1'''
        '$ast = [System.Management.Automation.Language.Parser]::ParseFile($path, [ref] $tokens, [ref] $parseErrors)'
        'if ($parseErrors) {'
        '    throw "${path}: $($parseErrors[0])"'
        '}'
        '. $ast.GetScriptBlock()'
        ''
    ) -join "`n"
    [System.IO.File]::WriteAllText((Join-Path $packageRoot 'Bylaw.psm1'), $loader, $utf8NoBom)

    $null = Test-ModuleManifest -Path (Join-Path $packageRoot 'Bylaw.psd1') -ErrorAction Stop

    # Smoke test the package in a new process: building the examples must reproduce the goldens.
    $smoke = @'
param($Manifest, $Examples)
$ErrorActionPreference = 'Stop'
Import-Module -Name $Manifest
$failed = @(Build-Bylaw -Path $Examples -PassThru | Where-Object {
    $golden = Join-Path ([System.IO.Path]::GetDirectoryName($_.SourceFile)) ($_.Name + '.json')
    -not [System.IO.File]::Exists($golden) -or [System.IO.File]::ReadAllText($golden) -cne $_.Json
})
if ($failed) { throw "The packaged module does not reproduce: $($failed.Name -join ', ')" }
'@
    $pwsh = [System.Diagnostics.Process]::GetCurrentProcess().MainModule.FileName
    & $pwsh -NoProfile -NonInteractive -Command ([scriptblock]::Create($smoke)) -args (Join-Path $packageRoot 'Bylaw.psd1'), (Join-Path $repoRoot 'examples')
    if ($LASTEXITCODE -ne 0) {
        throw 'The packaged module failed its smoke test.'
    }
    Write-Information "Packaged Bylaw $($manifest.ModuleVersion) to $packageRoot." -InformationAction Continue
}

function Invoke-UpdateCoverageBadge {
    if (-not (Test-Path $coveragePath)) {
        throw "$coveragePath not found. Run the Test task with -Coverage first."
    }
    $percent = Get-CoveragePercent -Report ([xml] [System.IO.File]::ReadAllText($coveragePath))
    $readmePath = Join-Path $repoRoot 'README.md'
    $readme = [System.IO.File]::ReadAllText($readmePath)
    $updated = Get-ReadmeWithCoverage -Readme $readme -Percent $percent
    [System.IO.File]::WriteAllText($readmePath, $updated, [System.Text.UTF8Encoding]::new($false))
    Write-Information ('Coverage {0:N2}%: the README badge {1}.' -f $percent, $(if ($updated -ceq $readme) { 'is unchanged' } else { 'is updated' })) -InformationAction Continue
}

function Write-GitHubOutput {
    # A step output for later steps in the same GitHub Actions job; ignored outside Actions.
    param([Parameter(Mandatory)] [string] $Name, [Parameter(Mandatory)] [string] $Value)

    if ($env:GITHUB_OUTPUT) {
        Add-Content -Path $env:GITHUB_OUTPUT -Value "$Name=$Value"
    }
}

function Invoke-Publish {
    # Changelog-driven release (ADR-0036): nothing happens without a "## !Deploy" line.
    $changeLogPath = Join-Path $repoRoot 'CHANGELOG.md'
    $changeLog = if (Test-Path $changeLogPath) { [string[]] (Get-Content -Path $changeLogPath) } else { [string[]] @() }
    $request = Get-DeployRequest -ChangeLog $changeLog
    if ($null -eq $request) {
        Write-Information "CHANGELOG.md has no '## !Deploy' line, so nothing is published." -InformationAction Continue
        Write-GitHubOutput -Name 'published' -Value 'false'
        return
    }
    if (-not $env:NUGET_API_KEY) {
        throw "CHANGELOG.md asks for a release, but NUGET_API_KEY is not set. Add it as a repository secret."
    }

    $manifestPath = Join-Path $sourceRoot 'Bylaw.psd1'
    $manifest = Import-PowerShellDataFile -Path $manifestPath
    $published = @(Find-PSResource -Name 'Bylaw' -Repository 'PSGallery' -Prerelease -ErrorAction SilentlyContinue | ForEach-Object {
            $text = "$($_.Version.Major).$($_.Version.Minor).$($_.Version.Build)"
            if ($_.Prerelease) {
                $text += "-$($_.Prerelease)"
            }
            [System.Management.Automation.SemanticVersion]::new($text)
        } | Sort-Object -Descending | Select-Object -First 1)
    $latest = if ($published.Count -gt 0) { $published[0] } else { $null }
    $version = Get-ReleaseVersion -Requested $request.Version -Published $latest -ManifestVersion $manifest.ModuleVersion -ManifestPrerelease ([string] $manifest.PrivateData.PSData['Prerelease'])
    Write-Information "Releasing Bylaw $version (newest on the Gallery: $(if ($latest) { $latest } else { 'none' }))." -InformationAction Continue

    # What the changelog has to give is worked out before anything is changed or published, since
    # a release can't be taken back from the Gallery: nothing under the heading stops it here.
    $released = Get-ReleasedChangeLog -ChangeLog $changeLog -Index $request.Index -Version $version -Date ([datetime]::UtcNow)
    $notes = Get-ChangeLogSection -ChangeLog $released -Version $version

    $utf8NoBom = [System.Text.UTF8Encoding]::new($false)
    $manifestText = Get-VersionedManifest -Manifest ([System.IO.File]::ReadAllText($manifestPath)) -Version $version
    [System.IO.File]::WriteAllText($manifestPath, $manifestText, $utf8NoBom)
    Invoke-Package
    Publish-PSResource -Path (Join-Path $outRoot 'Bylaw') -Repository 'PSGallery' -ApiKey $env:NUGET_API_KEY -ErrorAction Stop

    [System.IO.File]::WriteAllText($changeLogPath, (($released -join "`n") + "`n"), $utf8NoBom)
    [System.IO.File]::WriteAllText((Join-Path $outRoot 'release-notes.md'), $notes + "`n", $utf8NoBom)
    Write-GitHubOutput -Name 'published' -Value 'true'
    Write-GitHubOutput -Name 'version' -Value "$version"
    Write-Information "Published Bylaw $version to the PowerShell Gallery." -InformationAction Continue
}

function Invoke-Documentation {
    # Generates every wiki page into out/wiki, replacing what was there (ADR-0037).
    Import-PinnedModule -Name 'platyPS'
    if (Test-Path $wikiPagesPath) {
        Remove-Item -Path $wikiPagesPath -Recurse -Force
    }
    $pages = New-WikiPageSet -SourceRoot $sourceRoot -OutputPath $wikiPagesPath
    Write-Information "Generated $(@($pages).Count) wiki pages in $wikiPagesPath." -InformationAction Continue
    $pages
}

function Invoke-UpdateWiki {
    # Pushes the generated pages to the GitHub wiki, which is the separate <repo>.wiki.git
    # repository. Only pages the build generated are replaced or removed.
    if (-not $env:GH_PAT) {
        throw 'GH_PAT is not set. The wiki is updated with a personal access token that can push to the repository.'
    }
    $repository = $env:GITHUB_REPOSITORY
    if (-not $repository) {
        $origin = git -C $repoRoot config --get remote.origin.url
        if ($origin -notmatch 'github\.com[:/](?<repo>[^/]+/[^/]+?)(\.git)?$') {
            throw "Can't tell the GitHub repository from the origin remote '$origin'."
        }
        $repository = $Matches['repo']
    }
    $null = Invoke-Documentation

    # A new clone each run: an earlier one can't be deleted while an editor has a file in it open.
    foreach ($old in @(Get-ChildItem -Path $outRoot -Directory -Filter 'wiki-repo*' -ErrorAction SilentlyContinue)) {
        Remove-Item -Path $old.FullName -Recurse -Force -ErrorAction SilentlyContinue
    }
    $wikiRepoPath = Join-Path $outRoot "wiki-repo-$([datetime]::UtcNow.ToString('yyyyMMddHHmmss'))"
    $wikiUrl = "https://github.com/$repository.wiki.git"
    git clone --quiet "https://x-access-token:$($env:GH_PAT)@github.com/$repository.wiki.git" $wikiRepoPath
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path (Join-Path $wikiRepoPath '.git'))) {
        throw "Couldn't clone $wikiUrl. Check the wiki is enabled, and create its first page in GitHub to initialise it."
    }
    # Never commit into the main repository by mistake.
    $top = (git -C $wikiRepoPath rev-parse --show-toplevel).Replace('\', '/').TrimEnd('/')
    if ($top -ne (Resolve-Path $wikiRepoPath).Path.Replace('\', '/').TrimEnd('/') -or (git -C $wikiRepoPath config --get remote.origin.url) -notmatch '\.wiki\.git$') {
        throw "$wikiRepoPath is not a clone of the wiki. Nothing was published."
    }

    $pages = Sync-WikiPageSet -GeneratedPath $wikiPagesPath -WikiPath $wikiRepoPath
    git -C $wikiRepoPath add --all
    if (-not (git -C $wikiRepoPath status --porcelain)) {
        Write-Information 'The wiki is up to date.' -InformationAction Continue
        return
    }
    git -C $wikiRepoPath -c user.name='github-actions[bot]' -c user.email='41898282+github-actions[bot]@users.noreply.github.com' commit --quiet -m "Update $($pages.Count) reference pages from $(git -C $repoRoot rev-parse --short HEAD)"
    git -C $wikiRepoPath push --quiet origin HEAD
    if ($LASTEXITCODE -ne 0) {
        throw "Couldn't push to $wikiUrl."
    }
    Write-Information "Published $($pages.Count) pages to $wikiUrl." -InformationAction Continue
}

function Get-SiteTool {
    # The path of a site tool from build/requirements-site.txt, or a clear error.
    param([Parameter(Mandatory)] [string] $Name)

    $command = Get-Command -Name $Name -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $command) {
        throw "$Name isn't installed. Install the site's tools with: pip install -r build/requirements-site.txt"
    }
    $command.Source
}

function Invoke-Site {
    # Assembles the site and builds it, failing on a link to a missing page or anchor (ADR-0048).
    $zensical = Get-SiteTool -Name 'zensical'
    Import-PinnedModule -Name 'platyPS'
    $config = New-SiteSource -SourceRoot $sourceRoot -OutputPath $siteSourcePath
    $env:NO_COLOR = '1'
    & $zensical build --clean --strict --config-file $config
    if ($LASTEXITCODE -ne 0) {
        throw 'The documentation site has broken links or pages, listed above.'
    }
    $landing = New-LandingPage -SourceRoot $sourceRoot -OutputPath (Join-Path $siteSourcePath 'landing')
    Write-Information "Built the documentation site in $(Join-Path $siteSourcePath 'site'), and its landing page in $(Split-Path -Parent $landing)." -InformationAction Continue
}

function Publish-LandingPage {
    # Commits the landing page to the root of the gh-pages branch, above the versions, and pushes
    # it. mike's deploy has just updated the local gh-pages branch.
    $landing = Split-Path -Parent (New-LandingPage -SourceRoot $sourceRoot -OutputPath (Join-Path $siteSourcePath 'landing'))
    $worktree = Join-Path $outRoot "gh-pages-$([datetime]::UtcNow.ToString('yyyyMMddHHmmss'))"
    git -C $repoRoot worktree add --quiet $worktree gh-pages
    if ($LASTEXITCODE -ne 0) {
        throw "Couldn't check out the gh-pages branch to publish the landing page."
    }
    try {
        foreach ($file in @(Get-ChildItem -Path $landing -File)) {
            Copy-Item -Path $file.FullName -Destination $worktree -Force
            git -C $worktree add -- $file.Name
        }
        if (-not (git -C $worktree status --porcelain)) {
            Write-Information 'The landing page is up to date.' -InformationAction Continue
            return
        }
        git -C $worktree commit --quiet -m "Update the landing page from $(git -C $repoRoot rev-parse --short HEAD)"
        git -C $worktree push --quiet origin gh-pages
        if ($LASTEXITCODE -ne 0) {
            throw "Couldn't push the landing page to gh-pages."
        }
        Write-Information 'Published the landing page.' -InformationAction Continue
    }
    finally {
        git -C $repoRoot worktree remove --force $worktree
    }
}

function Invoke-DeploySite {
    # Deploys the site as a version on the gh-pages branch, and pushes it (ADR-0048). mike builds
    # it with Zensical, and commits as the current git user.
    if (-not $SiteVersion) {
        throw 'DeploySite needs -SiteVersion, such as 0.7 or dev.'
    }
    $mike = Get-SiteTool -Name 'mike'
    $null = Get-SiteTool -Name 'zensical'
    Import-PinnedModule -Name 'platyPS'
    $config = New-SiteSource -SourceRoot $sourceRoot -OutputPath $siteSourcePath
    $env:NO_COLOR = '1'
    $title = if ($SiteTitle) { @('--title', $SiteTitle) } else { @() }
    & $mike deploy --push --update-aliases --alias-type copy --config-file $config @title $SiteVersion @($SiteAlias | Where-Object { $_ })
    if ($LASTEXITCODE -ne 0) {
        throw "mike couldn't deploy version $SiteVersion."
    }
    # The site's root is the landing page, which links to latest, rather than mike's redirect to
    # it. It describes the newest release, so it changes only when latest does.
    if ($SiteAlias -contains 'latest') {
        Publish-LandingPage
    }
    Write-Information "Deployed the documentation site as $SiteVersion$(if ($SiteAlias) { " ($($SiteAlias -join ', '))" })." -InformationAction Continue
}

function Invoke-Gallery {
    # Converts the gallery's sources and writes the gallery into out/gallery (ADR-0050).
    $summary = New-GallerySite -RepositoryRoot $repoRoot -OutputPath (Join-Path $outRoot 'gallery') -CachePath (Join-Path $outRoot 'gallery-sources') -SourceName $GallerySource
    foreach ($source in $summary) {
        Write-Information ("Gallery: {0}: {1} converted, {2} use Condition, {3} don't convert yet." -f $source.Source.Title, $source.Converted, $source.EscapeHatch, $source.Failed) -InformationAction Continue
    }
}

function Invoke-Lint {
    # azure-policy-linter over Bylaw's output, as an advisory check (#76).
    $failures = @(Invoke-BylawPolicyLint -RepositoryRoot $repoRoot -OutputPath (Join-Path $outRoot 'lint') -UpdateBaseline:$UpdateLintBaseline)
    if ($failures.Count -gt 0) {
        throw "azure-policy-linter: $($failures.Count) failure(s). See out/lint/lint-report.md."
    }
}

function Invoke-DeployGallery {
    # Publishes the gallery at gallery/ in the root of gh-pages, beside the landing page and the
    # versions, and pushes it (ADR-0050). The folder is replaced as a whole, so a definition that
    # has gone doesn't linger. Only a gallery built from every source is published.
    $gallery = Join-Path $outRoot 'gallery'
    $indexPath = Join-Path $gallery 'index.json'
    if (-not (Test-Path -LiteralPath $indexPath)) {
        throw 'There is no gallery to publish. Build it first, with -Task Gallery.'
    }
    $built = @((Get-Content -Raw -LiteralPath $indexPath | ConvertFrom-Json).sources.name)
    $expected = @(Get-GallerySourceList -Path (Join-Path $PSScriptRoot 'gallery/sources.psd1') | ForEach-Object { $_.Name })
    $missing = @($expected | Where-Object { $_ -notin $built })
    if ($missing.Count -gt 0) {
        throw "The gallery in out/gallery wasn't built from every source; it lacks $($missing -join ', '). Build it with -Task Gallery and no -GallerySource."
    }
    git -C $repoRoot fetch --quiet origin gh-pages
    if ($LASTEXITCODE -ne 0) {
        throw "Couldn't fetch the gh-pages branch."
    }
    $worktree = Join-Path $outRoot "gh-pages-gallery-$([datetime]::UtcNow.ToString('yyyyMMddHHmmss'))"
    # Some entries' paths are long, from Community Policy's folder names; Windows needs longpaths.
    git -C $repoRoot -c core.longpaths=true worktree add --quiet --detach $worktree origin/gh-pages
    if ($LASTEXITCODE -ne 0) {
        throw "Couldn't check out the gh-pages branch to publish the gallery."
    }
    try {
        $target = Join-Path $worktree 'gallery'
        if (Test-Path -LiteralPath $target) {
            Remove-Item -LiteralPath $target -Recurse -Force
        }
        Copy-Item -LiteralPath $gallery -Destination $target -Recurse
        git -C $worktree -c core.longpaths=true add --all -- gallery
        if ($LASTEXITCODE -ne 0) {
            throw "Couldn't stage the gallery in gh-pages. Nothing was published."
        }
        $changed = @(git -C $worktree -c core.longpaths=true diff --cached --name-only -- gallery).Count
        if ($changed -eq 0) {
            Write-Information 'The gallery is up to date.' -InformationAction Continue
            return
        }
        git -C $worktree -c core.longpaths=true commit --quiet -m "Update the conversion gallery from $(git -C $repoRoot rev-parse --short HEAD) ($changed files)"
        if ($LASTEXITCODE -ne 0) {
            throw "Couldn't commit the gallery to gh-pages. Nothing was published."
        }
        git -C $worktree push --quiet origin HEAD:gh-pages
        if ($LASTEXITCODE -ne 0) {
            throw "Couldn't push the gallery to gh-pages."
        }
        Write-Information "Published the conversion gallery: $changed files changed." -InformationAction Continue
    }
    finally {
        git -C $repoRoot -c core.longpaths=true worktree remove --force $worktree
    }
}

foreach ($name in $Task) {
    Write-Information "== $name" -InformationAction Continue
    switch ($name) {
        'Bootstrap' { Invoke-Bootstrap }
        'Analyze' { Invoke-Analyze }
        'Test' { Invoke-Test }
        'Package' { Invoke-Package }
        'UpdateGolden' { Invoke-UpdateGolden }
        'UpdateCoverageBadge' { Invoke-UpdateCoverageBadge }
        'Publish' { Invoke-Publish }
        'Docs' { $null = Invoke-Documentation }
        'UpdateWiki' { Invoke-UpdateWiki }
        'Site' { Invoke-Site }
        'DeploySite' { Invoke-DeploySite }
        'Gallery' { Invoke-Gallery }
        'DeployGallery' { Invoke-DeployGallery }
        'Lint' { Invoke-Lint }
    }
}
