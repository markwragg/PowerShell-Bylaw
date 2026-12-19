function New-BylawTest {
    <#
    .SYNOPSIS
        Writes behaviour tests for the policies in *.bylaw.ps1 files, or a policy definition's JSON
        file: a Pester file beside each one.

    .DESCRIPTION
        Writes a first file of behaviour tests for each .bylaw.ps1 file's policies (ADR-0063),
        beside it, named as it is with .Tests.ps1, such as storage-tls.Tests.ps1 for
        storage-tls.bylaw.ps1. It's a start: rename the tests for what they mean, change the values
        to ones that matter to you, and add the cases that matter.

        It also writes tests for a policy definition written as JSON, given by its file's path, such
        as one from the portal or the Azure Landing Zones Library: storage-tls.json gets
        storage-tls.Tests.ps1, whose tests read the JSON file. A folder gives only its .bylaw.ps1
        files, as the JSON beside them is usually what they build.

        For each policy, it reads which fields the compiled rule reads, with values its conditions
        suggest, and evaluates example resources with Test-BylawCompliance to find:

        - a resource that complies;
        - for each field, a change that makes it violate the policy, or puts it out of the
          policy's reach;
        - for AuditIfNotExists and DeployIfNotExists, a related resource that satisfies the
          existence condition, and the changes to it that make the resource violate the policy.

        For a Modify or Append policy, a violation the operations fix is tested with
        Should -BeRemediatedBy (ADR-0069). One they leave non-compliant is marked TODO. One Azure
        would deny, or whose operations Test-BylawCompliance can't apply, is tested with
        Should -ViolatePolicy, with a comment that says why.

        Every test it writes has been checked to give the result it expects, so the file passes as
        it is. Where it can't find a case, such as a violation that needs more items in an array, it
        writes a test marked TODO, which fails until it is filled in. For a policy
        Test-BylawCompliance can't decide, such as one with a Manual effect, a comment says why. A parameter with no default is given a value to change, in $Parameters.

        A test file that exists is left as it is, and a warning says so: -Force replaces it. A file
        with only initiatives has no tests: an initiative's behaviour is its policies'. Building a
        file runs it, as Build-Bylaw does: to write tests for files you don't control, use
        -Restricted. The tests need Pester 5 or later to run.

    .PARAMETER Path
        Source files or folders, as for Build-Bylaw, or a policy definition's JSON file. Defaults to
        the current folder.

    .PARAMETER ModulePath
        The Bylaw module the tests import, such as a clone's src/Bylaw.psd1, by its path from the
        test file. Without it, they import Bylaw by name.

    .PARAMETER Force
        Replaces a test file that exists.

    .PARAMETER PassThru
        Writes no files, and returns each file's tests instead: SourceFile, Path, where it would be
        written, and Text.

    .PARAMETER Restricted
        Builds the files in restricted mode, which runs only Bylaw's keywords (ADR-0047), as
        Build-Bylaw -Restricted does.

    .EXAMPLE
        New-BylawTest ./policies/storage-tls.bylaw.ps1

        Writes ./policies/storage-tls.Tests.ps1, and Invoke-Pester ./policies runs it.

    .EXAMPLE
        New-BylawTest ./policies

        Writes tests for every .bylaw.ps1 file in ./policies without them.

    .EXAMPLE
        New-BylawTest ./definitions/deny-public-ip.json

        Writes ./definitions/deny-public-ip.Tests.ps1, for the policy definition in the JSON file.

    .EXAMPLE
        (New-BylawTest ./policies/storage-tls.bylaw.ps1 -PassThru).Text

        Shows the tests without writing them.

    .LINK
        Test-BylawCompliance

    .LINK
        https://bylaw.cloud/latest/guide/testing/
    #>
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType('Bylaw.TestFile')]
    param(
        [Parameter(Position = 0, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [Alias('FullName')]
        [string[]] $Path = '.',

        [string] $ModulePath,

        [switch] $Force,

        [switch] $PassThru,

        [switch] $Restricted
    )

    begin {
        $paths = [System.Collections.Generic.List[string]]::new()
        $stopwatch = [System.Diagnostics.Stopwatch]::StartNew()
    }

    process {
        foreach ($item in $Path) {
            $paths.Add($item)
        }
    }

    end {
        $written = 0
        $skipped = 0
        $tests = 0
        $todo = 0
        foreach ($item in $paths) {
            $full = [System.IO.Path]::GetFullPath($PSCmdlet.GetUnresolvedProviderPathFromPSPath($item))
            if (-not (Test-Path -LiteralPath $full)) {
                $PSCmdlet.WriteError((New-BylawErrorRecord -Message "No file or folder at $full." -Id 'BylawTestPathNotFound' -Category ObjectNotFound))
                continue
            }
            $isFile = Test-Path -LiteralPath $full -PathType Leaf
            $isJson = $isFile -and $full.EndsWith('.json', [System.StringComparison]::OrdinalIgnoreCase)
            $built = $null
            try {
                if ($isJson) {
                    $results = @(Get-BylawScaffoldJsonResult -Path $full)
                }
                else {
                    $built = Get-BylawScaffoldBuildResult -Path $full -IsFile $isFile -Restricted $Restricted.IsPresent
                    $results = @($built.Results)
                }
            }
            catch {
                $PSCmdlet.WriteError($_)
                continue
            }

            $sources = @($results | Group-Object -Property SourceFile)
            if ($isFile -and -not @($results | Where-Object Kind -EQ 'Policy')) {
                $why = if (@($results | Where-Object Kind -EQ 'Initiative')) { ": an initiative's behaviour is its policies'" } else { '' }
                $PSCmdlet.WriteError((New-BylawErrorRecord -Message "$([System.IO.Path]::GetFileName($full)) has no policies to test$why." -Id 'BylawTestNoPolicies' -Category InvalidArgument))
                continue
            }
            foreach ($source in $sources) {
                $file = $source.Name
                if (-not @($source.Group | Where-Object Kind -EQ 'Policy')) {
                    Write-Verbose "$file has no policies, so no tests."
                    continue
                }
                $testFile = [regex]::Replace($file, '(\.bylaw\.ps1|\.json)$', '.Tests.ps1', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
                if ($testFile -eq $file) { $testFile = "$file.Tests.ps1" }
                if (-not $PassThru -and -not $Force -and (Test-Path -LiteralPath $testFile)) {
                    Write-Warning "$testFile exists, so it's left as it is. -Force replaces it."
                    $skipped++
                    continue
                }
                # How the tests build a file with an initiative: alone, or in its project, and with a
                # scope for its members. A file from a folder is built alone to find out.
                $scope = $null
                $project = $null
                if ($built -and @($source.Group | Where-Object Kind -EQ 'Initiative')) {
                    $how = $built
                    if (-not $isFile) {
                        try {
                            $how = Get-BylawScaffoldBuildResult -Path $file -IsFile $true -Restricted $Restricted.IsPresent
                        }
                        catch {
                            $PSCmdlet.WriteError($_)
                            continue
                        }
                    }
                    $scope = $how.DefinitionScope
                    $project = $how.ProjectPath
                }
                $import = Get-BylawScaffoldImportLine -ModulePath $ModulePath -TestFolder ([System.IO.Path]::GetDirectoryName($testFile)) -Cmdlet $PSCmdlet
                $text = Get-BylawScaffoldText -Results @($source.Group) -SourceFile $file -ImportLine $import -Json:$isJson -DefinitionScope $scope -ProjectPath $project
                if ($PassThru) {
                    [pscustomobject]@{ PSTypeName = 'Bylaw.TestFile'; SourceFile = $file; Path = $testFile; Text = $text }
                    continue
                }
                $tests += [regex]::Matches($text, "(?m)^\s*It '").Count
                $todo += [regex]::Matches($text, "(?m)^\s*It '.*( when TODO|, TODO: it is still non-compliant once remediated)'").Count
                $written++
                if ($PSCmdlet.ShouldProcess($testFile, 'Write behaviour tests')) {
                    [System.IO.File]::WriteAllText($testFile, $text, [System.Text.UTF8Encoding]::new($false))
                }
            }
        }
        if (-not $PassThru) {
            $verb = if ($WhatIfPreference) { 'Would write' } else { 'Wrote' }
            $parts = @("$verb $(Format-BylawCount -Count $written -One 'test file' -Many 'test files')")
            if ($written) {
                $parts[0] += ", with $(Format-BylawCount -Count $tests -One 'test' -Many 'tests')"
                if ($todo) { $parts[0] += " ($todo marked TODO)" }
            }
            if ($skipped) { $parts += "left $skipped that exist$(if ($skipped -eq 1) { 's' })" }
            Write-BylawSummary -Text ("$($parts -join ', '), in {0:N1}s." -f $stopwatch.Elapsed.TotalSeconds)
        }
    }
}
