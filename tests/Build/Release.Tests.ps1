# The release helpers in build/Release.ps1 (ADR-0036): the changelog's Deploy line, the version to
# release, and the text changes to the manifest, changelog and README badge. And the order in which
# Invoke-Publish, in build/build.ps1, uses them.

BeforeAll {
    # build.ps1 runs in strict mode, so the helpers are tested in it too.
    Set-StrictMode -Version Latest
    . (Join-Path $PSScriptRoot '../../build/Release.ps1')

    function ConvertTo-TestVersion([string] $Text) {
        [System.Management.Automation.SemanticVersion]::new($Text)
    }
}

Describe 'Get-DeployRequest' {
    It 'returns nothing without a Deploy line' {
        Get-DeployRequest -ChangeLog @('# Change Log', '', '## [0.1.0] - 2026-01-01') | Should -BeNullOrEmpty
    }

    It 'returns nothing for an empty changelog' {
        Get-DeployRequest -ChangeLog @() | Should -BeNullOrEmpty
    }

    It 'finds <Line>' -ForEach @(
        @{ Line = '## !Deploy'; Version = '' }
        @{ Line = '## !Deploy 0.2.0'; Version = '0.2.0' }
        @{ Line = '## !Deploy 0.2.0-alpha  '; Version = '0.2.0-alpha' }
    ) {
        $request = Get-DeployRequest -ChangeLog @('# Change Log', '', $Line, '', '* A change')
        $request.Index | Should -Be 2
        $request.Version | Should -BeExactly $Version
    }

    It 'ignores a Deploy line that is not a heading of its own' {
        Get-DeployRequest -ChangeLog @('Write ## !Deploy to release.', '### !Deploy') | Should -BeNullOrEmpty
    }

    It 'refuses two Deploy lines' {
        { Get-DeployRequest -ChangeLog @('## !Deploy', '## !Deploy 0.2.0') } | Should -Throw "*has 2 '## !Deploy' lines*"
    }
}

Describe 'Get-ReleaseVersion' {
    It 'uses a pinned version newer than the published one' {
        "$(Get-ReleaseVersion -Requested '0.2.0' -Published (ConvertTo-TestVersion '0.1.0') -ManifestVersion '0.1.0' -ManifestPrerelease 'alpha')" | Should -BeExactly '0.2.0'
    }

    It 'treats a stable version as newer than its prerelease' {
        "$(Get-ReleaseVersion -Requested '0.1.0' -Published (ConvertTo-TestVersion '0.1.0-alpha') -ManifestVersion '0.1.0' -ManifestPrerelease 'alpha')" | Should -BeExactly '0.1.0'
    }

    It 'uses a pinned version for the first release' {
        "$(Get-ReleaseVersion -Requested '0.1.0-alpha' -Published $null -ManifestVersion '0.1.0' -ManifestPrerelease '')" | Should -BeExactly '0.1.0-alpha'
    }

    It 'refuses a pinned version that is <Case>' -ForEach @(
        @{ Case = 'already published'; Requested = '0.1.0-alpha'; Published = '0.1.0-alpha' }
        @{ Case = 'older'; Requested = '0.1.0'; Published = '0.2.0' }
        @{ Case = 'a prerelease of the published version'; Requested = '0.1.0-beta'; Published = '0.1.0' }
    ) {
        { Get-ReleaseVersion -Requested $Requested -Published (ConvertTo-TestVersion $Published) -ManifestVersion '0.1.0' -ManifestPrerelease '' } | Should -Throw '*is already on the PowerShell Gallery*'
    }

    It 'refuses <Requested>' -ForEach @(
        @{ Requested = '0.2' }, @{ Requested = '0.2.0.1' }, @{ Requested = 'v0.2.0' }, @{ Requested = '0.2.0-alpha.1' }
    ) {
        { Get-ReleaseVersion -Requested $Requested -Published $null -ManifestVersion '0.1.0' -ManifestPrerelease '' } | Should -Throw '*is not a release version*'
    }

    It 'uses the manifest version for a first release without a pin' {
        "$(Get-ReleaseVersion -Requested '' -Published $null -ManifestVersion '0.1.0' -ManifestPrerelease 'alpha')" | Should -BeExactly '0.1.0-alpha'
    }

    It 'takes the next patch, with the manifest label, without a pin' {
        "$(Get-ReleaseVersion -Requested '' -Published (ConvertTo-TestVersion '0.1.0-alpha') -ManifestVersion '0.1.0' -ManifestPrerelease 'alpha')" | Should -BeExactly '0.1.1-alpha'
        "$(Get-ReleaseVersion -Requested '' -Published (ConvertTo-TestVersion '1.2.3') -ManifestVersion '1.2.3' -ManifestPrerelease '')" | Should -BeExactly '1.2.4'
    }
}

Describe 'Get-VersionedManifest' {
    BeforeAll {
        $script:Manifest = "@{`n    ModuleVersion        = '0.1.0'`n    PrivateData          = @{`n        PSData = @{`n            Prerelease = 'alpha'`n        }`n    }`n}`n"
    }

    It 'sets the version and label of a prerelease' {
        $text = Get-VersionedManifest -Manifest $Manifest -Version (ConvertTo-TestVersion '0.2.0-beta')
        $text | Should -Match "(?m)^    ModuleVersion        = '0\.2\.0'$"
        $text | Should -Match "(?m)^            Prerelease = 'beta'$"
    }

    It 'comments out the label for a stable version, and restores it for the next prerelease' {
        $stable = Get-VersionedManifest -Manifest $Manifest -Version (ConvertTo-TestVersion '1.0.0')
        $stable | Should -Match "(?m)^    ModuleVersion        = '1\.0\.0'$"
        $stable | Should -Match "(?m)^            # Prerelease = ''$"
        $next = Get-VersionedManifest -Manifest $stable -Version (ConvertTo-TestVersion '1.1.0-alpha')
        $next | Should -Match "(?m)^            Prerelease = 'alpha'$"
    }

    It 'gives a manifest that PowerShell can read' {
        $data = [scriptblock]::Create((Get-VersionedManifest -Manifest $Manifest -Version (ConvertTo-TestVersion '1.0.0'))).InvokeReturnAsIs()
        $data.ModuleVersion | Should -BeExactly '1.0.0'
        $data.PrivateData.PSData.ContainsKey('Prerelease') | Should -BeFalse
    }

    It 'refuses a manifest without <Missing>' -ForEach @(
        @{ Missing = 'ModuleVersion'; Text = "@{ Prerelease = 'a' }" }
        @{ Missing = 'Prerelease'; Text = "@{ ModuleVersion = '0.1.0' }" }
    ) {
        { Get-VersionedManifest -Manifest $Text -Version (ConvertTo-TestVersion '0.2.0') } | Should -Throw "*no $Missing line*"
    }

    It 'works on the real manifest' {
        $real = [System.IO.File]::ReadAllText((Join-Path $PSScriptRoot '../../src/Bylaw.psd1'))
        { Get-VersionedManifest -Manifest $real -Version (ConvertTo-TestVersion '9.9.9-test') } | Should -Not -Throw
    }
}

Describe 'Get-ReleasedChangeLog and Get-ChangeLogSection' {
    BeforeAll {
        $script:ChangeLog = @('# Change Log', '', '## !Deploy 0.2.0', '', '* Added a thing.', '* Fixed a thing.', '', '## [0.1.0] - 2026-01-01', '', '* First release.')
        $script:Released = Get-ReleasedChangeLog -ChangeLog $ChangeLog -Index 2 -Version (ConvertTo-TestVersion '0.2.0') -Date ([datetime]::new(2026, 11, 27))
    }

    It 'dates the Deploy line, leaving the rest' {
        $Released[2] | Should -BeExactly '## [0.2.0] - 2026-11-27'
        $Released.Count | Should -Be $ChangeLog.Count
        $ChangeLog[2] | Should -BeExactly '## !Deploy 0.2.0' -Because 'the input is not changed'
    }

    It 'returns the notes of a release, up to the next one' {
        Get-ChangeLogSection -ChangeLog $Released -Version (ConvertTo-TestVersion '0.2.0') | Should -BeExactly "* Added a thing.`n* Fixed a thing."
    }

    It 'returns the notes of the last release' {
        Get-ChangeLogSection -ChangeLog $Released -Version (ConvertTo-TestVersion '0.1.0') | Should -BeExactly '* First release.'
    }

    It 'refuses a version with no section' {
        { Get-ChangeLogSection -ChangeLog $Released -Version (ConvertTo-TestVersion '0.3.0') } | Should -Throw '*no section for 0.3.0*'
    }

    It 'keeps a sub-heading in the notes' {
        $lines = @('## [0.2.0] - 2026-11-27', '', '### Fixed', '', '* A thing.', '', '## [0.1.0] - 2026-01-01')
        Get-ChangeLogSection -ChangeLog $lines -Version (ConvertTo-TestVersion '0.2.0') | Should -BeExactly "### Fixed`n`n* A thing."
    }

    # The notes are asked for before anything is published (see Invoke-Publish below), so a release
    # with none stops there. Without the check, the first gave the older release's heading and the
    # Deploy heading as its notes, and the third failed with an index out of range.
    It 'refuses a Deploy heading with nothing under it, <Case>' -ForEach @(
        @{ Case = 'above an older release'; Lines = @('# Change Log', '', '## !Deploy 0.2.0', '## [0.1.0] - 2026-01-01', '', '* First release.') }
        @{ Case = 'above an Unreleased heading'; Lines = @('# Change Log', '', '## !Deploy 0.2.0', '', '## Unreleased', '', '* Added a thing.') }
        @{ Case = 'at the end of the changelog'; Lines = @('# Change Log', '', '## !Deploy 0.2.0') }
        @{ Case = 'with only blank lines, above an older release'; Lines = @('# Change Log', '', '## !Deploy 0.2.0', '', '', '## [0.1.0] - 2026-01-01', '', '* First release.') }
        @{ Case = 'with only blank lines, at the end of the changelog'; Lines = @('# Change Log', '', '## !Deploy 0.2.0', '', '') }
    ) {
        $request = Get-DeployRequest -ChangeLog $Lines
        $version = ConvertTo-TestVersion '0.2.0'
        $released = Get-ReleasedChangeLog -ChangeLog $Lines -Index $request.Index -Version $version -Date ([datetime]::new(2026, 11, 27))
        { Get-ChangeLogSection -ChangeLog $released -Version $version } | Should -Throw "*asks to release 0.2.0, but has nothing under its '## !Deploy' heading*"
    }
}

Describe 'Invoke-Publish' {
    # Publishing can't be taken back, so what matters is the order: the manifest is changed and the
    # module published only once the changelog is known to give the release its notes. The function
    # is the real one, read from build/build.ps1's syntax tree, since that script runs its tasks as
    # it is read. The Gallery, the package and the Gallery's version lookup are stand-ins that note
    # the call.
    BeforeAll {
        $tree = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $PSScriptRoot '../../build/build.ps1'), [ref] $null, [ref] $null)
        foreach ($name in 'Write-GitHubOutput', 'Invoke-Publish') {
            $function = $tree.Find({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq $name }, $true)
            $function | Should -Not -BeNullOrEmpty -Because "build.ps1 should define $name"
            . ([scriptblock]::Create($function.Extent.Text))
        }

        function Find-PSResource { $script:Calls.Add('Find') }
        function Invoke-Package { $script:Calls.Add('Package') }
        function Publish-PSResource { $script:Calls.Add('Publish') }

        $script:Root = Join-Path ([System.IO.Path]::GetTempPath()) "bylaw-publish-$([guid]::NewGuid().ToString('N'))"
        $script:repoRoot = $Root
        $script:sourceRoot = Join-Path $Root 'src'
        $script:outRoot = Join-Path $Root 'out'
        $script:Manifest = "@{`n    ModuleVersion        = '0.1.0'`n    PrivateData          = @{`n        PSData = @{`n            Prerelease = 'alpha'`n        }`n    }`n}`n"
        $script:SavedKey = $env:NUGET_API_KEY
        $script:SavedOutput = $env:GITHUB_OUTPUT
        $env:NUGET_API_KEY = 'a-key'
    }

    BeforeEach {
        $script:Calls = [System.Collections.Generic.List[string]]::new()
        Remove-Item -LiteralPath $Root -Recurse -Force -ErrorAction SilentlyContinue
        $null = New-Item -ItemType Directory -Path $sourceRoot, $outRoot
        [System.IO.File]::WriteAllText((Join-Path $sourceRoot 'Bylaw.psd1'), $Manifest)
        $env:GITHUB_OUTPUT = Join-Path $Root 'github-output.txt'
    }

    AfterAll {
        $env:NUGET_API_KEY = $SavedKey
        $env:GITHUB_OUTPUT = $SavedOutput
        Remove-Item -LiteralPath $Root -Recurse -Force -ErrorAction SilentlyContinue
    }

    It 'publishes a release, then dates the changelog and writes its notes' {
        [System.IO.File]::WriteAllText((Join-Path $Root 'CHANGELOG.md'), "# Change Log`n`n## !Deploy 0.2.0`n`n* Added a thing.`n`n## [0.1.0] - 2026-01-01`n`n* First release.`n")

        Invoke-Publish 6>$null

        $Calls | Should -Be @('Find', 'Package', 'Publish')
        [System.IO.File]::ReadAllText((Join-Path $sourceRoot 'Bylaw.psd1')) | Should -Match "ModuleVersion\s+= '0\.2\.0'"
        $changeLog = [System.IO.File]::ReadAllText((Join-Path $Root 'CHANGELOG.md'))
        $changeLog | Should -Not -Match '!Deploy'
        $changeLog | Should -Match "(?m)^## \[0\.2\.0\] - \d{4}-\d{2}-\d{2}$"
        [System.IO.File]::ReadAllText((Join-Path $outRoot 'release-notes.md')) | Should -BeExactly "* Added a thing.`n"
        [System.IO.File]::ReadAllLines($env:GITHUB_OUTPUT) | Should -Be @('published=true', 'version=0.2.0')
    }

    It 'stops before changing or publishing anything when nothing is under the heading, <Case>' -ForEach @(
        @{ Case = 'above an older release'; Text = "# Change Log`n`n## !Deploy 0.2.0`n## [0.1.0] - 2026-01-01`n`n* First release.`n" }
        @{ Case = 'above an Unreleased heading'; Text = "# Change Log`n`n## !Deploy 0.2.0`n`n## Unreleased`n`n* Added a thing.`n" }
        @{ Case = 'at the end of the changelog'; Text = "# Change Log`n`n## !Deploy 0.2.0`n" }
    ) {
        [System.IO.File]::WriteAllText((Join-Path $Root 'CHANGELOG.md'), $Text)

        { Invoke-Publish 6>$null } | Should -Throw "*has nothing under its '## !Deploy' heading*"

        $Calls | Should -Not -Contain 'Package'
        $Calls | Should -Not -Contain 'Publish'
        [System.IO.File]::ReadAllText((Join-Path $sourceRoot 'Bylaw.psd1')) | Should -BeExactly $Manifest -Because 'the manifest keeps its version'
        [System.IO.File]::ReadAllText((Join-Path $Root 'CHANGELOG.md')) | Should -BeExactly $Text -Because 'the changelog keeps its Deploy heading'
        Join-Path $outRoot 'release-notes.md' | Should -Not -Exist
        $env:GITHUB_OUTPUT | Should -Not -Exist
    }
}

Describe 'Get-CoveragePercent and Get-ReadmeWithCoverage' {
    # Pester's JaCoCo report starts with a DOCTYPE named 'report', so $xml.report isn't the element.
    # The build runs in strict mode, as here.
    It 'reads the command coverage from a JaCoCo report with its DOCTYPE, in strict mode' {
        $report = [xml] ('<?xml version="1.0" encoding="utf-8" standalone="no"?>' + "`n" + '<!DOCTYPE report PUBLIC "-//JACOCO//DTD Report 1.1//EN" "report.dtd"[]>' + "`n" +
            '<report name="Pester"><package name="src"><counter type="INSTRUCTION" missed="1" covered="1" /></package><counter type="INSTRUCTION" missed="25" covered="75" /><counter type="LINE" missed="1" covered="1" /></report>')
        Set-StrictMode -Version Latest
        Get-CoveragePercent -Report $report | Should -Be 75
    }

    It 'refuses a report without an INSTRUCTION counter' {
        { Get-CoveragePercent -Report ([xml] '<report><counter type="LINE" missed="1" covered="1" /></report>') } | Should -Throw '*no INSTRUCTION counter*'
    }

    It 'sets the badge to <Percent>% as <Expected>' -ForEach @(
        @{ Percent = 93.28; Expected = 'coverage-93%25-brightgreen' }
        @{ Percent = 89.99; Expected = 'coverage-89%25-green' }
        @{ Percent = 60; Expected = 'coverage-60%25-yellow' }
        @{ Percent = 12.5; Expected = 'coverage-12%25-red' }
    ) {
        $readme = "# Bylaw`n![coverage](https://img.shields.io/badge/coverage-92%25-brightgreen.svg)`n"
        Get-ReadmeWithCoverage -Readme $readme -Percent $Percent | Should -BeExactly "# Bylaw`n![coverage](https://img.shields.io/badge/$Expected.svg)`n"
    }

    It 'refuses a README without the badge' {
        { Get-ReadmeWithCoverage -Readme '# Bylaw' -Percent 90 } | Should -Throw '*no coverage badge*'
    }

    It 'finds the badge in the real README' {
        $real = [System.IO.File]::ReadAllText((Join-Path $PSScriptRoot '../../README.md'))
        { Get-ReadmeWithCoverage -Readme $real -Percent 90 } | Should -Not -Throw
    }
}

Describe 'The repository changelog' {
    It 'has at most one Deploy heading, with a valid version if it pins one' {
        $changeLog = [string[]] (Get-Content -Path (Join-Path $PSScriptRoot '../../CHANGELOG.md'))
        $request = Get-DeployRequest -ChangeLog $changeLog
        if ($request -and $request.Version) {
            { ConvertTo-ReleaseVersion -Version $request.Version } | Should -Not -Throw
        }
    }
}
