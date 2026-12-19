# Test-Bylaw on Azure Policy JSON (ADR-0067): each definition is converted as ConvertTo-Bylaw
# converts it, proved, and its file checked with the build's .bylaw.ps1 files, by the same checks.
# The converted files are written to a temporary folder for the check, and every diagnostic about
# one is given back to the JSON it came from.

# The conversion's warnings that aren't about the JSON: the check reports what they stand for itself.
$script:BylawJsonCheckDroppedCodes = @(
    'BYL6005'  # conditions written with Condition, which is how the conversion writes them, not a problem
    'BYL6007'  # an unknown alias or type, which the check reports as BYL2xxx, without the conversion's -AllowUnknownAlias
    'BYL6009'  # a warning the converted file compiles with, which the check reports under its own code
)

function Split-BylawCheckPath {
    # Test-Bylaw's -Path, split into the paths Find-BylawSourceFile searches for .bylaw.ps1 files and
    # the JSON definitions to convert: a .json or .jsonc file named, or, with IncludeJson, each one in
    # a folder named, apart from bylaw.json. A path that isn't found is left for Find-BylawSourceFile,
    # which reports it. Returns BylawPaths and JsonEntries, each as ConvertTo-BylawConversion takes it.
    param([Parameter(Mandatory)] [string[]] $Path, [bool] $IncludeJson)

    $bylawPaths = [System.Collections.Generic.List[string]]::new()
    $entries = [System.Collections.Generic.List[object]]::new()
    $seen = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    $isJson = { param([string] $File) [System.IO.Path]::GetExtension($File) -in '.json', '.jsonc' }
    foreach ($item in $Path) {
        $matched = if (Test-Path -LiteralPath $item) { Resolve-Path -LiteralPath $item } else { Resolve-Path -Path $item -ErrorAction SilentlyContinue }
        $resolved = @($matched | Where-Object { $_.Provider.Name -eq 'FileSystem' } | ForEach-Object { $_.ProviderPath })
        $jsonFiles = @($resolved | Where-Object { [System.IO.File]::Exists($_) -and (& $isJson $_) })
        if ($jsonFiles.Count -eq 0) {
            # As given, so Find-BylawSourceFile reads it as it always has.
            $bylawPaths.Add($item)
        }
        else {
            foreach ($other in @($resolved | Where-Object { $_ -notin $jsonFiles })) {
                $bylawPaths.Add($other)
            }
            foreach ($file in $jsonFiles) {
                if ($seen.Add($file)) {
                    $entries.Add([pscustomobject]@{ Source = $file; Relative = ''; Data = $null; Searched = $false })
                }
            }
        }
        if (-not $IncludeJson) {
            continue
        }
        foreach ($folder in @($resolved | Where-Object { [System.IO.Directory]::Exists($_) })) {
            $found = @([System.IO.Directory]::EnumerateFiles($folder, '*', [System.IO.SearchOption]::AllDirectories) |
                    Where-Object { (& $isJson $_) -and [System.IO.Path]::GetFileName($_) -ne 'bylaw.json' } |
                    Sort-Object { [System.IO.Path]::GetRelativePath($folder, $_).Replace('\', '/') } -Culture ([cultureinfo]::InvariantCulture))
            foreach ($file in $found) {
                if ($seen.Add($file)) {
                    $entries.Add([pscustomobject]@{ Source = $file; Relative = [System.IO.Path]::GetDirectoryName([System.IO.Path]::GetRelativePath($folder, $file)); Data = $null; Searched = $true })
                }
            }
        }
    }
    [pscustomobject]@{ BylawPaths = $bylawPaths.ToArray(); JsonEntries = $entries.ToArray() }
}

function ConvertTo-BylawCheckSource {
    # Converts and proves each JSON entry, as ConvertTo-Bylaw does, and writes each one that converted
    # to a folder of its own under a new temporary folder, with its templates. Returns Sources, as
    # Find-BylawSourceFile gives them, with each file's folder as its project root; Diagnostics, the
    # conversion's own, at the JSON; Map, each converted file's full path to its JSON and whether it
    # is a rule on its own; Formats, the formats of the definitions converted; DefinitionScopes, the
    # tokens their initiatives' members are scoped by; and Folder, to remove when the check is done.
    param([Parameter(Mandatory)] [object[]] $Entries, [string] $SnapshotPath)

    $snapshot = Get-BylawAliasSnapshot -Path $SnapshotPath
    $results = @(foreach ($entry in $Entries) { ConvertTo-BylawConversion -Entry $entry -Snapshot $snapshot })
    # An error in the proof itself fails every result it didn't decide, as in ConvertTo-Bylaw.
    $proofError = $null
    try {
        & {
            $ErrorActionPreference = 'Stop'
            Confirm-BylawConversion -Result $results -SnapshotPath $SnapshotPath
        }
    }
    catch {
        $proofError = $_
    }
    foreach ($result in @($results | Where-Object Status -EQ 'Pending')) {
        $reason = if ($proofError) { $proofError.Exception.Message } else { 'the proof returned no result for it' }
        $result.Status = 'Failed'
        $result.Diagnostics.Add([BylawDiagnostic]::new([BylawSeverity]::Error, 'BYL6003', "The converted file couldn't be proved, which is a ConvertTo-Bylaw bug, so it wasn't checked: $reason", [BylawSourceLocation]::new($result.Source, 0, 0, 'ConvertTo-Bylaw')))
    }

    $diagnostics = [System.Collections.Generic.List[object]]::new()
    $sources = [System.Collections.Generic.List[object]]::new()
    $map = [System.Collections.Generic.Dictionary[string, object]]::new([System.StringComparer]::Ordinal)
    $folder = $null
    $index = 0
    # The folder is removed if writing to it fails, as the caller never gets it to remove.
    try {
        foreach ($result in $results) {
            foreach ($diagnostic in $result.Diagnostics) {
                if ($diagnostic.Code -notin $script:BylawJsonCheckDroppedCodes) {
                    $diagnostics.Add($diagnostic)
                }
            }
            if ($result.Status -eq 'Failed') {
                continue
            }
            if (-not $folder) {
                $folder = Join-Path ([System.IO.Path]::GetTempPath()) "bylaw-check-$([guid]::NewGuid().ToString('n'))"
                $null = New-Item -ItemType Directory -Path $folder -Force -WhatIf:$false
            }
            # A folder each, so each file finds its own templates beside it, as in the proof.
            $scriptFolder = Join-Path $folder ($index++)
            $null = New-Item -ItemType Directory -Path $scriptFolder -Force -WhatIf:$false
            $file = Join-Path $scriptFolder "$($result.Name).bylaw.ps1"
            # ConvertTo-Bylaw marks each alias the snapshot doesn't have with -AllowUnknownAlias, so the
            # file builds; the check reports them as it does in any file, as errors unless -AllowUnknownAlias.
            $script = if ($result.UnknownType) { [regex]::Replace($result.Script, "(?m)(\bField\s+(?:'(?:[^']|'')*'|[^\s'|]+))\s+-AllowUnknownAlias\b", '$1') } else { $result.Script }
            [System.IO.File]::WriteAllText($file, $script, [System.Text.UTF8Encoding]::new($false))
            Write-BylawConversionTemplate -Result $result -Folder $scriptFolder
            $relative = if ($result.Relative) { Join-Path $result.Relative ([System.IO.Path]::GetFileName($result.Source)) } else { [System.IO.Path]::GetFileName($result.Source) }
            $sources.Add([pscustomobject]@{
                    File        = $file
                    Root        = $scriptFolder
                    Relative    = $relative
                    SortKey     = $relative.Replace('\', '/')
                    ProjectRoot = $scriptFolder
                })
            $map[$file] = [pscustomobject]@{ Source = $result.Source; Partial = $result.Partial; Definition = $result.Definition; DefinitionScope = $result.DefinitionScope }
        }
    }
    catch {
        if ($folder) {
            Remove-Item -LiteralPath $folder -Recurse -Force -ErrorAction SilentlyContinue -WhatIf:$false
        }
        throw
    }
    [pscustomobject]@{
        Sources          = $sources.ToArray()
        Diagnostics      = $diagnostics.ToArray()
        Map              = $map
        Formats          = @($results | Where-Object Status -NE 'Failed' | ForEach-Object { $_.Format } | Sort-Object -Unique)
        DefinitionScopes = @($results | Where-Object { $_.Status -ne 'Failed' -and $_.DefinitionScope } | ForEach-Object { $_.DefinitionScope } | Sort-Object -Unique)
        Folder           = $folder
    }
}

function Restore-BylawCheckSource {
    # A diagnostic about a converted file, given back to the JSON it came from (ADR-0067): its file is
    # the JSON, with no line or column, since they were the converted file's, and its message names
    # the JSON wherever it named the converted file. Any other diagnostic is returned as it is. A
    # warning that a rule on its own gets only from its stand-ins (ADR-0039) returns nothing.
    param([Parameter(Mandatory)] [object] $Diagnostic, [Parameter(Mandatory)] [object] $Map)

    $location = $Diagnostic.Location
    $from = if ($location -and $location.File -and $Map.ContainsKey($location.File)) { $Map[$location.File] } else { $null }
    # In the JSON's terms, as ConvertTo-Bylaw words it: the deployment's template is the one in the
    # JSON, not the file the conversion wrote it to, and each parameter is named as the JSON spells it.
    $message = if ($from) { [string] (Restore-BylawSourceMessage -Definition $from.Definition -Diagnostic $Diagnostic) } else { [string] $Diagnostic.Message }
    foreach ($file in $Map.Keys) {
        if ($message.Contains($file)) {
            $message = [regex]::Replace($message, [regex]::Escape($file) + '(:\d+)?', $Map[$file].Source.Replace('$', '$$'))
        }
    }
    if ($from -and $from.Partial -and $Diagnostic.Code -in $script:BylawStandInWarnings) {
        return
    }
    if (-not $from -and $message -ceq $Diagnostic.Message) {
        return $Diagnostic
    }
    $at = if ($from) { [BylawSourceLocation]::new($from.Source, 0, 0, $location.Keyword) } else { $location }
    [BylawDiagnostic]::new($Diagnostic.Severity, $Diagnostic.Code, $message, $at)
}
