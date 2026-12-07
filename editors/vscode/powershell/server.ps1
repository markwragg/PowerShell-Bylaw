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

try {
    $name = if ($ModulePath) { $ModulePath } else { 'Bylaw' }
    $module = Import-Module -Name $name -PassThru -Force
    if (-not (Get-Command -Name Test-Bylaw -Module $module.Name -ErrorAction SilentlyContinue)) {
        throw "Bylaw $($module.Version) doesn't have Test-Bylaw, which this extension needs. Update it with Update-PSResource Bylaw -Prerelease, or Update-Module Bylaw -AllowPrerelease."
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
