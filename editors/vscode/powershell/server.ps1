# The extension's PowerShell session (ADR-0060, ADR-0061). It imports Bylaw once, then answers
# requests on standard input, one JSON object a line, with Test-Bylaw's diagnostics, so each check
# doesn't pay for the import.
#
# Every line the extension reads starts with BYLAW: and is one JSON object, so anything else a
# command writes to the console can't be mistaken for an answer:
#
#   BYLAW:{"ready":true,"version":"0.12.0"}          or {"ready":false,"error":"..."}, then it exits
#   request:  {"id":1,"paths":["C:/p/a.bylaw.ps1"],"partial":true,"restricted":false}
#   answer:   BYLAW:{"id":1,"diagnostics":[...]}     or {"id":1,"error":"..."}
#
#   request:  {"id":2,"command":"compile","path":"C:/p/a.bylaw.ps1","project":"C:/p","restricted":false}
#   answer:   BYLAW:{"id":2,"results":[{"kind":"Policy","name":"a","json":"{...}"}]}   or {"id":2,"error":"..."}
#
#   request:  {"id":3,"command":"scaffoldTest","path":"C:/p/a.bylaw.ps1","project":"C:/p","restricted":false}
#   answer:   BYLAW:{"id":3,"text":"BeforeAll {..."}   or {"id":3,"error":"..."}

param(
    # A module to import, such as a repository's src/Bylaw.psd1. Bylaw, as installed, by default.
    [string] $ModulePath
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$InformationPreference = 'Ignore'
$WarningPreference = 'SilentlyContinue'

function Write-Answer([hashtable] $Answer) {
    [Console]::Out.WriteLine('BYLAW:' + ($Answer | ConvertTo-Json -Depth 6 -Compress))
    [Console]::Out.Flush()
}

function Get-BuildResult([string] $Path, [string] $Project, [bool] $Restricted) {
    # The file's policies and initiatives, compiled in memory with Build-Bylaw -PassThru. A file
    # compiles alone, with the settings of the bylaw.json above it, except an initiative whose
    # members are defined in other files (BYL3120): then its project is built, and this file's
    # results are kept. A build that fails throws its errors, one a line. Build-Bylaw's blocks and
    # summary, written to the host, are dropped: the check shows the same diagnostics.
    try {
        Build-Bylaw -Path $Path -PassThru -Restricted:$Restricted 6>$null 3>$null
    }
    catch {
        $codes = @($_.Exception.Diagnostics | ForEach-Object Code | Select-Object -Unique)
        if (-not $Project -or $codes.Count -eq 0 -or @($codes | Where-Object { $_ -ne 'BYL3120' }).Count -gt 0) {
            throw
        }
        $full = [System.IO.Path]::GetFullPath($Path)
        $comparison = if ($IsWindows) { [System.StringComparison]::OrdinalIgnoreCase } else { [System.StringComparison]::Ordinal }
        Build-Bylaw -Path $Project -PassThru -Restricted:$Restricted 6>$null 3>$null |
            Where-Object { [string]::Equals([System.IO.Path]::GetFullPath($_.SourceFile), $full, $comparison) }
    }
}

function Get-CompiledJson([string] $Path, [string] $Project, [bool] $Restricted) {
    foreach ($result in @(Get-BuildResult -Path $Path -Project $Project -Restricted $Restricted)) {
        [ordered]@{ kind = $result.Kind; name = $result.Name; line = $result.SourceLine; json = $result.Json }
    }
}

function Get-TestScaffold([string] $Path, [string] $Project, [bool] $Restricted) {
    # Bylaw: Create Behaviour Test's file for a .bylaw.ps1 file, from TestScaffold.ps1.
    if (-not (Get-Command -Name Test-BylawCompliance -Module $module.Name -ErrorAction SilentlyContinue)) {
        throw "Bylaw $($module.Version) doesn't have Test-BylawCompliance, which behaviour tests need. Update it to 1.0.0 or later with Update-PSResource Bylaw."
    }
    $results = @(Get-BuildResult -Path $Path -Project $Project -Restricted $Restricted)
    New-BylawTestScaffold -Results $results -SourceFile $Path -ImportLine (Get-ImportLine -TestFolder ([System.IO.Path]::GetDirectoryName([System.IO.Path]::GetFullPath($Path))))
}

function Get-ImportLine([string] $TestFolder) {
    # How a test imports Bylaw: by name, or, with bylaw.modulePath set, as a repository's examples
    # do, by its path from the test's folder.
    if (-not $ModulePath -or -not (Test-Path -LiteralPath $ModulePath)) {
        return 'Import-Module Bylaw -Force'
    }
    $full = [System.IO.Path]::GetFullPath($ModulePath)
    $relative = [System.IO.Path]::GetRelativePath($TestFolder, $full)
    if ([System.IO.Path]::IsPathRooted($relative)) {
        return "Import-Module '$($full.Replace("'", "''"))' -Force"
    }
    "Import-Module (Join-Path `$PSScriptRoot '$($relative.Replace([string][char]92, '/').Replace("'", "''"))') -Force"
}

. (Join-Path $PSScriptRoot 'TestScaffold.ps1')

try {
    $name = if ($ModulePath) { $ModulePath } else { 'Bylaw' }
    $module = Import-Module -Name $name -PassThru -Force
    if (-not (Get-Command -Name Test-Bylaw -Module $module.Name -ErrorAction SilentlyContinue)) {
        throw "Bylaw $($module.Version) doesn't have Test-Bylaw, which this extension needs. Update it with Update-PSResource Bylaw, or Update-Module Bylaw."
    }
}
catch {
    Write-Answer @{ ready = $false; error = $_.Exception.Message }
    exit 1
}
$prerelease = $module.PrivateData.PSData.Prerelease
Write-Answer @{ ready = $true; version = "$($module.Version)$(if ($prerelease) { "-$prerelease" })"; path = $module.Path }

while ($null -ne ($line = [Console]::In.ReadLine())) {
    if (-not $line.Trim()) {
        continue
    }
    $id = $null
    try {
        $request = $line | ConvertFrom-Json -AsHashtable
        $id = $request['id']
        if ($request['command'] -eq 'scaffoldTest') {
            Write-Answer @{ id = $id; text = (Get-TestScaffold -Path $request['path'] -Project $request['project'] -Restricted ([bool] $request['restricted'])) }
            continue
        }
        if ($request['command'] -eq 'compile') {
            Write-Answer @{ id = $id; results = @(Get-CompiledJson -Path $request['path'] -Project $request['project'] -Restricted ([bool] $request['restricted'])) }
            continue
        }
        $found = @(Test-Bylaw -Path ([string[]] $request['paths']) -Partial:([bool] $request['partial']) -Restricted:([bool] $request['restricted']))
        $diagnostics = @($found | ForEach-Object {
                [ordered]@{
                    severity = $_.Severity
                    code     = $_.Code
                    message  = $_.Message
                    file     = $_.File
                    line     = $_.Line
                    column   = $_.Column
                    keyword  = $_.Keyword
                    helpUri  = $_.HelpUri
                }
            })
        Write-Answer @{ id = $id; diagnostics = $diagnostics }
    }
    catch {
        Write-Answer @{ id = $id; error = $_.Exception.Message }
    }
}
