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
#             A path may be a policy or initiative definition's JSON file (Bylaw 1.4.0 or later).
#
#   request:  {"id":2,"command":"compile","path":"C:/p/a.bylaw.ps1","project":"C:/p","restricted":false}
#   answer:   BYLAW:{"id":2,"results":[{"kind":"Policy","name":"a","json":"{...}","text":"{...}"}]}   or {"id":2,"error":"..."}
#             "format":"Bicep" in the request builds Bicep, whatever bylaw.json says; each result's
#             json is still JSON, and text is the Bicep (Bylaw 1.2.0 or later).
#
#   request:  {"id":3,"command":"scaffoldTest","path":"C:/p/a.bylaw.ps1","restricted":false}
#   answer:   BYLAW:{"id":3,"text":"BeforeAll {..."}   or {"id":3,"error":"..."}
#
#   request:  {"id":4,"command":"convert","path":"C:/p/a.json"}
#   answer:   BYLAW:{"id":4,"conversions":[{"name":"a","status":"Converted","outputFile":"C:/p/a.bylaw.ps1",...}]}

param(
    # A module to import, such as a repository's src/Bylaw.psd1. Bylaw, as installed, by default.
    [string] $ModulePath
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
# The extension writes and reads UTF-8. On Windows the console's code page, such as 850, is the
# default for both, which garbled a path or message with a character outside ASCII, such as an
# accented letter in a user's folder name, so the file wasn't found.
[Console]::InputEncoding = [Console]::OutputEncoding = [System.Text.UTF8Encoding]::new($false)
$InformationPreference = 'Ignore'
$WarningPreference = 'SilentlyContinue'

function Write-Answer([hashtable] $Answer) {
    [Console]::Out.WriteLine('BYLAW:' + ($Answer | ConvertTo-Json -Depth 6 -Compress))
    [Console]::Out.Flush()
}

function Get-CompiledJson([string] $Path, [string] $Project, [bool] $Restricted, [string] $Format) {
    # The file's policies and initiatives, as Build-Bylaw writes them, compiled in memory. A file
    # compiles alone, with the settings of the bylaw.json above it, except an initiative whose
    # members are defined in other files (BYL3120): then its project is built, and this file's
    # results are kept. A build that fails throws its errors, one a line. Build-Bylaw's blocks and
    # summary, written to the host, are dropped: the check shows the same diagnostics. Format, if
    # given, is the format to build in, such as Bicep, in place of bylaw.json's.
    $formatted = @{}
    if ($Format) {
        $formats = @((Get-Command -Name Build-Bylaw -Module $module.Name).Parameters['Format'].Attributes | Where-Object { $_ -is [System.Management.Automation.ValidateSetAttribute] } | ForEach-Object ValidValues)
        if ($formats -notcontains $Format) {
            throw "Bylaw $($module.Version) doesn't write $Format. Update it to 1.2.0 or later with Update-PSResource Bylaw."
        }
        $formatted.Format = $Format
    }
    try {
        $results = Build-Bylaw -Path $Path -PassThru -Restricted:$Restricted @formatted 6>$null 3>$null
    }
    catch {
        $codes = @($_.Exception.Diagnostics | ForEach-Object Code | Select-Object -Unique)
        if (-not $Project -or $codes.Count -eq 0 -or @($codes | Where-Object { $_ -ne 'BYL3120' }).Count -gt 0) {
            throw
        }
        $full = [System.IO.Path]::GetFullPath($Path)
        $comparison = if ($IsWindows) { [System.StringComparison]::OrdinalIgnoreCase } else { [System.StringComparison]::Ordinal }
        $results = Build-Bylaw -Path $Project -PassThru -Restricted:$Restricted @formatted 6>$null 3>$null |
            Where-Object { [string]::Equals([System.IO.Path]::GetFullPath($_.SourceFile), $full, $comparison) }
    }
    foreach ($result in @($results)) {
        # Text, what the file holds, is from Bylaw 1.2.0; before, it was the JSON.
        $text = if ($result.PSObject.Properties['Text']) { $result.Text } else { $result.Json }
        [ordered]@{ kind = $result.Kind; name = $result.Name; line = $result.SourceLine; json = $result.Json; text = $text }
    }
}

function Get-TestScaffold([string] $Path, [bool] $Restricted) {
    # Bylaw: Create Behaviour Test's file for a .bylaw.ps1 file, from New-BylawTest, which builds
    # the file's project when it has to. With bylaw.modulePath set, the tests import that module,
    # by its path from the test, as a repository's examples do.
    if (-not (Get-Command -Name New-BylawTest -Module $module.Name -ErrorAction SilentlyContinue)) {
        throw "Bylaw $($module.Version) doesn't have New-BylawTest, which writes behaviour tests. Update it to 1.1.0 or later with Update-PSResource Bylaw."
    }
    $arguments = @{ Path = $Path; PassThru = $true; Restricted = $Restricted; ErrorAction = 'Stop' }
    if ($ModulePath -and (Test-Path -LiteralPath $ModulePath)) {
        $arguments.ModulePath = $ModulePath
    }
    (New-BylawTest @arguments).Text
}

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

function Get-Conversion([string] $Path) {
    # Bylaw: Convert to Bylaw for a JSON file: ConvertTo-Bylaw, writing each definition beside it as
    # <name>.bylaw.ps1, with a DeployIfNotExists template in templates. A file that exists isn't
    # replaced: then outputFile is empty, and target is the file there. A policy rule on its own
    # isn't written: its script is returned. Errors are in each result's diagnostics, and the blocks
    # ConvertTo-Bylaw writes to the host are dropped.
    $folder = [System.IO.Path]::GetDirectoryName([System.IO.Path]::GetFullPath($Path))
    $results = @(ConvertTo-Bylaw -Path $Path -OutputPath $folder -PassThru -ErrorAction SilentlyContinue 6>$null 3>$null)
    foreach ($result in $results) {
        [ordered]@{
            name        = $result.Name
            status      = "$($result.Status)"
            partial     = [bool] $result.Partial
            script      = if ($result.Partial) { $result.Script } else { $null }
            outputFile  = $result.OutputFile
            target      = Join-Path $folder "$($result.Name).bylaw.ps1"
            diagnostics = @($result.Diagnostics | ForEach-Object { [ordered]@{ severity = "$($_.Severity)"; code = $_.Code; message = $_.Message } })
        }
    }
}

while ($null -ne ($line = [Console]::In.ReadLine())) {
    if (-not $line.Trim()) {
        continue
    }
    $id = $null
    try {
        $request = $line | ConvertFrom-Json -AsHashtable
        $id = $request['id']
        if ($request['command'] -eq 'scaffoldTest') {
            Write-Answer @{ id = $id; text = (Get-TestScaffold -Path $request['path'] -Restricted ([bool] $request['restricted'])) }
            continue
        }
        if ($request['command'] -eq 'convert') {
            Write-Answer @{ id = $id; conversions = @(Get-Conversion -Path $request['path']) }
            continue
        }
        if ($request['command'] -eq 'compile') {
            Write-Answer @{ id = $id; results = @(Get-CompiledJson -Path $request['path'] -Project $request['project'] -Restricted ([bool] $request['restricted']) -Format $request['format']) }
            continue
        }
        $paths = [string[]] $request['paths']
        if (@($paths | Where-Object { $_ -match '\.jsonc?$' }).Count -gt 0 -and -not (Get-Command -Name Test-Bylaw -Module $module.Name).Parameters.ContainsKey('IncludeJson')) {
            throw "Bylaw $($module.Version) doesn't check policy JSON. Update it to 1.4.0 or later with Update-PSResource Bylaw."
        }
        $found = @(Test-Bylaw -Path $paths -Partial:([bool] $request['partial']) -Restricted:([bool] $request['restricted']))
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
