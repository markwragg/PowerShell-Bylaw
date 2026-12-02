# ConvertTo-Bylaw's steps (ADR-0039): read each input, convert it, and prove the result by
# compiling it and comparing it with the input (ADR-0041).

function ConvertTo-BylawConversion {
    # One input converted: Name, Source, Relative, Format, Status, Script, Diagnostics, and the
    # parsed Definition for the proof.
    param([Parameter(Mandatory)] [object] $Entry, [Parameter(Mandatory)] [BylawAliasSnapshot] $Snapshot)

    $result = [pscustomobject]@{
        Name        = $null
        Source      = $Entry.Source
        Relative    = $Entry.Relative
        Format      = $null
        Status      = 'Failed'
        Script      = $null
        OutputFile  = $null
        Diagnostics = [System.Collections.Generic.List[object]]::new()
        Definition  = $null
        EscapeHatch = 0
        UnknownType = $false
        # Files the script refers to, such as DeployIfNotExists templates: path relative to the
        # script's folder -> text.
        Templates   = [ordered]@{}
    }
    $location = [BylawSourceLocation]::new($Entry.Source, 0, 0, 'ConvertTo-Bylaw')

    try {
        $definition = if ($null -ne $Entry.Data) {
            if ($Entry.Data -is [string]) { ConvertFrom-BylawJson -Json $Entry.Data -AllowComments } else { $Entry.Data }
        }
        else {
            ConvertFrom-BylawJson -Json ([System.IO.File]::ReadAllText($Entry.Source)) -AllowComments
        }
    }
    catch {
        $result.Diagnostics.Add([BylawDiagnostic]::new([BylawSeverity]::Error, 'BYL6001', "The input isn't valid JSON: $($_.Exception.Message)", $location))
        return $result
    }
    # Part of a definition, such as the files Community-Policy keeps beside each azurepolicy.json
    # and azurepolicyset.json, or a deployment template, such as one ConvertTo-Bylaw writes to
    # templates: skipped in a search, since the definition it comes from is converted; reported
    # when given on its own.
    $fragment = Get-BylawDefinitionFragment -Json $definition
    if ($fragment) {
        if ($Entry.Searched) {
            $what = if ($fragment.Template) { $fragment.Description } else { "only $($fragment.Description)" }
            Write-Verbose "Skipped: $($Entry.Source), which is $what, not a definition."
            return
        }
        $message = if ($fragment.Template) {
            "The input isn't a policy definition: it's an ARM deployment template, as a DeployIfNotExists policy deploys. Convert the policy instead; its template is converted with it."
        }
        else {
            "The input isn't a policy definition: it's only $($fragment.Description), as in Community-Policy's $($fragment.Example). Convert the full definition instead, such as the $($fragment.Definition) beside it."
        }
        $result.Diagnostics.Add([BylawDiagnostic]::new([BylawSeverity]::Error, 'BYL6001', $message, $location))
        return $result
    }
    if ($definition -isnot [System.Collections.IDictionary]) {
        $result.Diagnostics.Add([BylawDiagnostic]::new([BylawSeverity]::Error, 'BYL6001', 'The input isn''t a policy definition: it must be a JSON object.', $location))
        return $result
    }
    $result.Definition = $definition
    # A parameter key Azure doesn't have, such as an ARM template's minValue: Azure rejects the
    # definition, so there is nothing faithful to write (#103).
    $unknownKeys = @(Get-BylawUnknownParameterKey -Definition $definition)
    foreach ($problem in $unknownKeys) {
        $result.Diagnostics.Add([BylawDiagnostic]::new([BylawSeverity]::Error, 'BYL6014', "Parameter '$($problem.Name)' has $($problem.Keys), which a policy parameter doesn't have, so Azure rejects the definition. A parameter takes $($script:BylawParameterKeys -join ', '). Remove the others; nothing was written.", $location))
    }
    if ($unknownKeys.Count -gt 0) {
        return $result
    }
    # EPAC files name their schema; the proof compiles in the same format.
    $result.Format = if ($null -ne (Get-BylawDictionaryValue -Dictionary $definition -Key '$schema')) { 'Epac' } else { 'PlainJson' }

    # A definition without a name is named after its file: the part before the first dot, since a
    # name can't contain one (ADR-0010), so x.json and x.alz_policy_definition.json are both x.
    $fromFile = $Entry.Source -ne 'input'
    $fileName = if ($fromFile) { [System.IO.Path]::GetFileName($Entry.Source) } else { 'pipeline input' }
    $fallback = if ($fromFile) { $fileName.Split('.')[0] } else { '' }
    try {
        $converted = ConvertTo-BylawPolicySource -Definition $definition -Snapshot $Snapshot -Format $result.Format -Source $fileName -FallbackName $fallback
    }
    catch {
        # A bug, not a problem with the input: reported, so the other definitions still convert.
        $result.Diagnostics.Add([BylawDiagnostic]::new([BylawSeverity]::Error, 'BYL6003', "ConvertTo-Bylaw failed while converting it, which is a ConvertTo-Bylaw bug: $($_.Exception.Message)", $location))
        return $result
    }
    $result.Name = $converted.Name
    if ($converted.NameFromFile) {
        $result.Diagnostics.Add([BylawDiagnostic]::new([BylawSeverity]::Warning, 'BYL6008', "The definition has no name, so it is named '$($converted.Name)' after its file. Check the name: it is the definition's identity in Azure (ADR-0010).", $location))
    }
    if ($converted.Problem) {
        $result.Diagnostics.Add([BylawDiagnostic]::new([BylawSeverity]::Error, 'BYL6002', "$($converted.Problem)", $location))
        return $result
    }
    if ($converted.ModeMissing) {
        $result.Diagnostics.Add([BylawDiagnostic]::new([BylawSeverity]::Warning, 'BYL6012', "The definition has no mode, so it is converted as Mode = 'Indexed': Azure treats a policy without a mode as Indexed. If it was deployed with New-AzPolicyDefinition, which uses All when the mode is missing, set Mode = 'All' to match.", $location))
    }
    if ($converted.ReferenceIds.Count -gt 0) {
        # Members without a policyDefinitionReferenceId, named by the decompiler: the proof
        # compares a copy of the input with those names filled in, leaving the input as it is.
        $copy = ConvertFrom-BylawJson -Json (ConvertTo-BylawJson -InputObject $definition)
        $properties = Get-BylawDictionaryValue -Dictionary $copy -Key 'properties'
        if ($properties -isnot [System.Collections.IDictionary]) {
            $properties = $copy
        }
        $members = @((Get-BylawDictionaryValue -Dictionary $properties -Key 'policyDefinitions') | Where-Object { $null -ne $_ })
        foreach ($index in $converted.ReferenceIds.Keys) {
            $members[[int] $index]['policyDefinitionReferenceId'] = $converted.ReferenceIds[$index]
        }
        $result.Definition = $copy
        $names = @($converted.ReferenceIds.Values | ForEach-Object { "'$_'" }) -join ', '
        $result.Diagnostics.Add([BylawDiagnostic]::new([BylawSeverity]::Warning, 'BYL6010', "$($converted.ReferenceIds.Count) member(s) have no policyDefinitionReferenceId, so they are named after their policies: $names. Azure generates one for a member without it, so if the initiative is already deployed, set -ReferenceId to the ID Azure gave each member: assignments, exemptions and non-compliance messages refer to members by it.", $location))
    }
    $result.Script = $converted.Script
    $result.EscapeHatch = $converted.EscapeHatch
    $result.UnknownType = $converted.UnknownType
    $result.Templates = $converted.Templates
    $result.Status = 'Pending'
    $result
}

# The keys of a policy or initiative parameter. Azure rejects any other, in every API version up
# to 2026-07-01, with InvalidRequestContent: "Could not find member 'minValue' on object of type
# 'PolicyParameterDefinition'" (measured 2026-12-02, #103).
$script:BylawParameterKeys = @('type', 'metadata', 'defaultValue', 'allowedValues', 'schema')

function Get-BylawUnknownParameterKey {
    # Each parameter with keys Azure doesn't have: Name, and Keys as text ('minValue and maxValue').
    param([Parameter(Mandatory)] [System.Collections.IDictionary] $Definition)

    $properties = Get-BylawDictionaryValue -Dictionary $Definition -Key 'properties'
    if ($properties -isnot [System.Collections.IDictionary]) {
        $properties = $Definition
    }
    $parameters = Get-BylawDictionaryValue -Dictionary $properties -Key 'parameters'
    if ($parameters -isnot [System.Collections.IDictionary]) {
        return
    }
    foreach ($name in @($parameters.Keys)) {
        $parameter = $parameters[$name]
        if ($parameter -isnot [System.Collections.IDictionary]) {
            continue
        }
        $unknown = @($parameter.Keys | Where-Object { [string] $_ -notin $script:BylawParameterKeys } | ForEach-Object { [string] $_ })
        if ($unknown.Count -gt 0) {
            $keys = if ($unknown.Count -eq 1) { $unknown[0] } else { "$($unknown[0..($unknown.Count - 2)] -join ', ') and $($unknown[-1])" }
            [pscustomobject]@{ Name = [string] $name; Keys = $keys }
        }
    }
}

function Get-BylawDefinitionFragment {
    # What part of a definition the JSON is, with Description, Example (the Community-Policy file
    # that holds it) and Definition (the file beside it that holds the whole): a bare policy rule
    # ({ if, then }), a bare parameters map (every value an object with a type), or an
    # initiative's members or groups as a list. An ARM deployment template or parameters file is
    # one too, with Template set. $null for anything else, such as a definition.
    param([AllowNull()] [object] $Json)

    $parts = @{
        Rule       = [pscustomobject]@{ Description = 'a policy''s rule'; Example = 'azurepolicy.rules.json'; Definition = 'azurepolicy.json'; Template = $false }
        Parameters = [pscustomobject]@{ Description = 'a definition''s parameters'; Example = 'azurepolicy.parameters.json and azurepolicyset.parameters.json'; Definition = 'azurepolicy.json or azurepolicyset.json'; Template = $false }
        Members    = [pscustomobject]@{ Description = 'an initiative''s members (policyDefinitions)'; Example = 'azurepolicyset.definitions.json'; Definition = 'azurepolicyset.json'; Template = $false }
        Groups     = [pscustomobject]@{ Description = 'an initiative''s groups (policyDefinitionGroups)'; Example = 'azurepolicyset.groups.json'; Definition = 'azurepolicyset.json'; Template = $false }
        Template   = [pscustomobject]@{ Description = 'an ARM deployment template'; Example = ''; Definition = ''; Template = $true }
    }
    # A member or group on its own: only its keys, and the one that identifies it.
    $memberKeys = 'policyDefinitionReferenceId', 'policyDefinitionName', 'policyDefinitionId', 'definitionVersion', 'parameters', 'groupNames', 'effectiveDefinitionVersion', 'latestDefinitionVersion'
    $groupKeys = 'name', 'displayName', 'category', 'description', 'additionalMetadataId'
    $shape = {
        param([object] $Item)
        if ($Item -isnot [System.Collections.IDictionary] -or $Item.Count -eq 0) {
            return $null
        }
        $keys = @($Item.Keys | ForEach-Object { [string] $_ })
        if (@($keys | Where-Object { $_ -notin $memberKeys }).Count -eq 0 -and ($keys -contains 'policyDefinitionId' -or $keys -contains 'policyDefinitionName')) {
            return 'Members'
        }
        if (@($keys | Where-Object { $_ -notin $groupKeys }).Count -eq 0 -and $keys -contains 'name' -and $keys.Count -gt 1) {
            return 'Groups'
        }
        $null
    }

    # A list of members or groups; a member or group alone, as from the pipeline, is one too.
    if ($Json -is [System.Collections.IList] -and $Json -isnot [System.Collections.IDictionary]) {
        $shapes = @($Json | ForEach-Object { & $shape $_ } | Sort-Object -Unique)
        if ($Json.Count -gt 0 -and $shapes.Count -eq 1 -and @($Json | Where-Object { $null -eq (& $shape $_) }).Count -eq 0) {
            return $parts[$shapes[0]]
        }
        return $null
    }
    if ($Json -isnot [System.Collections.IDictionary] -or $Json.Count -eq 0) {
        return $null
    }
    $schema = Get-BylawDictionaryValue -Dictionary $Json -Key '$schema'
    # By its schema, or by the contentVersion and resources every template has, as a template
    # whose $schema key is misspelt still has them.
    $bySchema = $schema -is [string] -and $schema -match 'deployment(Template|Parameters)\.json'
    $byShape = $null -ne (Get-BylawDictionaryValue -Dictionary $Json -Key 'contentVersion') -and $null -ne (Get-BylawDictionaryValue -Dictionary $Json -Key 'resources')
    if ($bySchema -or $byShape) {
        return $parts.Template
    }
    $single = & $shape $Json
    if ($single) {
        return $parts[$single]
    }
    foreach ($key in 'name', 'properties', 'policyRule', 'policyDefinitions', '$schema') {
        if ($null -ne (Get-BylawDictionaryValue -Dictionary $Json -Key $key)) {
            return $null
        }
    }
    if ($null -ne (Get-BylawDictionaryValue -Dictionary $Json -Key 'if') -and $null -ne (Get-BylawDictionaryValue -Dictionary $Json -Key 'then')) {
        return $parts.Rule
    }
    foreach ($value in $Json.Values) {
        if ($value -isnot [System.Collections.IDictionary] -or $null -eq (Get-BylawDictionaryValue -Dictionary $value -Key 'type')) {
            return $null
        }
    }
    $parts.Parameters
}

function Confirm-BylawConversion {
    # Compiles every pending result in its input's format and compares the output with the input.
    # A result that proves equivalent becomes Converted or EscapeHatch; any other is Failed.
    param([Parameter(Mandatory)] [AllowEmptyCollection()] [object[]] $Result, [Parameter(Mandatory)] [string] $SnapshotPath)

    $pending = @($Result | Where-Object Status -EQ 'Pending')
    if ($pending.Count -eq 0) {
        return
    }
    $folder = Join-Path ([System.IO.Path]::GetTempPath()) "bylaw-convert-$([guid]::NewGuid().ToString('n'))"
    # The proof's own files, so not subject to -WhatIf.
    $null = New-Item -ItemType Directory -Path $folder -Force -WhatIf:$false
    try {
        $snapshotData = Read-BylawAliasSnapshotData -Path $SnapshotPath
        $roleData = Read-BylawRoleMapData -Path (Resolve-BylawRoleMapPath -RoleCachePath $null -SettingsRoleCache $null)
        # Each runspace imports Bylaw once and proves one file after another, since these files
        # are Bylaw's own (ADR-0014). More than 2 at once were no faster: converting the Azure
        # Landing Zones Library took 25.5s with 2, 28.6s with 4 and 41.7s with 12, on 12 processors.
        $throttle = [Math]::Min((Get-BylawDefaultThrottleLimit), 2)
        # One compile per format and alias setting, so each batch runs in parallel.
        $groups = $pending | Group-Object -Property Format, UnknownType
        # One progress count across the batches.
        $proved = 0
        foreach ($group in $groups) {
            $files = for ($index = 0; $index -lt $group.Group.Count; $index++) {
                $item = $group.Group[$index]
                # A folder each, so each script finds its own templates beside it.
                $scriptFolder = Join-Path $folder "$($group.Name.Replace(', ', '-'))-$index"
                $null = New-Item -ItemType Directory -Path $scriptFolder -Force -WhatIf:$false
                $file = Join-Path $scriptFolder "$($item.Name).bylaw.ps1"
                [System.IO.File]::WriteAllText($file, $item.Script, [System.Text.UTF8Encoding]::new($false))
                Write-BylawConversionTemplate -Result $item -Folder $scriptFolder
                $file
            }
            $first = $group.Group[0]
            $compiled = @(Invoke-BylawFileInRunspace -File @($files) -SnapshotData $snapshotData -RoleData $roleData -AllowUnknownAlias $first.UnknownType -Format $first.Format -ThrottleLimit $throttle -Activity 'Proving conversions' -Offset $proved -Total $pending.Count -Noun 'definitions' -ReuseRunspace)
            $proved += $group.Group.Count
            for ($index = 0; $index -lt $group.Group.Count; $index++) {
                Complete-BylawConversionProof -Result $group.Group[$index] -Compiled $compiled[$index]
            }
        }
    }
    finally {
        Remove-Item -LiteralPath $folder -Recurse -Force -ErrorAction SilentlyContinue -WhatIf:$false
    }
}

function Write-BylawConversionTemplate {
    # Writes a result's templates into the folder its script is in.
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'The caller decides whether to write; the proof writes to its own temporary folder.')]
    param([Parameter(Mandatory)] [object] $Result, [Parameter(Mandatory)] [string] $Folder)

    foreach ($relative in $Result.Templates.Keys) {
        $path = Join-Path $Folder $relative
        $null = New-Item -ItemType Directory -Path ([System.IO.Path]::GetDirectoryName($path)) -Force -WhatIf:$false
        [System.IO.File]::WriteAllText($path, $Result.Templates[$relative], [System.Text.UTF8Encoding]::new($false))
    }
}

# The checks that look only at values ConvertTo-Bylaw copies from the source as they are, so an
# error from one means the source breaks it (#119). A pattern limits a code to the messages that
# do: BYL1015 also reports declarations the conversion writes itself.
$script:BylawSourceChecks = @{
    BYL1015 = '^Parameter ''[^'']*'' has unknown type '  # a type Azure doesn't have, such as 'int'
    BYL3002 = $null  # a display name over 128 characters
    BYL3003 = $null  # a description over 512 characters
    BYL3007 = $null  # a metadata key or value over Azure's limits
    BYL3024 = $null  # in or notIn with a parameter that isn't a list
    BYL3027 = $null  # a default not of its parameter's type
    BYL3062 = $null  # an effect parameter that allows an effect the policy can't have
    BYL3064 = $null  # Modify on a field Azure doesn't mark as modifiable
    BYL3072 = $null  # an effect parameter that allows an effect the policy can't have
    BYL3093 = $null  # a deployment passing a parameter its template doesn't have
}

function Test-BylawSourceCheck {
    # Whether a compile error is from a check on a value copied from the source.
    param([Parameter(Mandatory)] [object] $Diagnostic)

    if (-not $script:BylawSourceChecks.ContainsKey($Diagnostic.Code)) {
        return $false
    }
    $pattern = $script:BylawSourceChecks[$Diagnostic.Code]
    $null -eq $pattern -or $Diagnostic.Message -match $pattern
}

function Restore-BylawSourceParameterName {
    # A compile message with each parameter named as the source spells it: ConvertTo-Bylaw writes
    # softDeleteValue as Parameter SoftDeleteValue, so the message names that, which a search of the
    # JSON that matches case doesn't find.
    param([AllowNull()] [object] $Definition, [Parameter(Mandatory)] [AllowEmptyString()] [string] $Text)

    if ($Definition -isnot [System.Collections.IDictionary]) {
        return $Text
    }
    $properties = Get-BylawDictionaryValue -Dictionary $Definition -Key 'properties'
    if ($properties -isnot [System.Collections.IDictionary]) {
        $properties = $Definition
    }
    $parameters = Get-BylawDictionaryValue -Dictionary $properties -Key 'parameters'
    if ($parameters -isnot [System.Collections.IDictionary]) {
        return $Text
    }
    foreach ($name in @($parameters.Keys)) {
        # Only where a message names a parameter: "Parameter 'x'", "parameter 'x'".
        $Text = [regex]::Replace($Text, "(?i)(?<=\bparameter ')$([regex]::Escape($name))(?=')", $name.Replace('$', '$$'))
    }
    $Text
}

function Complete-BylawConversionProof {
    # The status of one result from its compiled output.
    param([Parameter(Mandatory)] [object] $Result, [Parameter(Mandatory)] [object] $Compiled)

    $location = [BylawSourceLocation]::new($Result.Source, 0, 0, 'ConvertTo-Bylaw')
    $diagnostics = @(@($Compiled.Diagnostics) + @(@($Compiled.Policies) + @($Compiled.Initiatives) | Where-Object { $null -ne $_ } | ForEach-Object { $_.Diagnostics }) | Where-Object { $null -ne $_ })
    $errors = @($diagnostics | Where-Object { $_.Severity -eq [BylawSeverity]::Error })
    $policy = @(@($Compiled.Policies) + @($Compiled.Initiatives) | Where-Object { $null -ne $_ }) | Select-Object -First 1
    if ($errors.Count -gt 0 -or $null -eq $policy -or -not $policy.Text) {
        $first = @($errors | Select-Object -First 3 | ForEach-Object { "$($_.Code): $($_.Message)" }) -join ' '
        $Result.Status = 'Failed'
        # When every error is a check on a value copied from the source as it is, the definition
        # breaks the check, not the conversion (#119). Any other error is still a bug.
        $fromSource = $errors.Count -gt 0 -and @($errors | Where-Object { -not (Test-BylawSourceCheck -Diagnostic $_) }).Count -eq 0
        if ($fromSource) {
            $first = Restore-BylawSourceParameterName -Definition $Result.Definition -Text $first
            $Result.Diagnostics.Add([BylawDiagnostic]::new([BylawSeverity]::Error, 'BYL6013', "The definition breaks a Bylaw check, so the converted file doesn't compile: $first", $location))
        }
        else {
            $Result.Diagnostics.Add([BylawDiagnostic]::new([BylawSeverity]::Error, 'BYL6003', "The converted file doesn't compile, which is a ConvertTo-Bylaw bug: $first", $location))
        }
        return
    }
    $comparison = Compare-BylawDefinition -Reference $Result.Definition -Difference $policy.Text
    if ($comparison.Result -ne 'Equivalent') {
        $first = @($comparison.Differences | Select-Object -First 3 | ForEach-Object { "$($_.Path): $($_.Message)" }) -join ' '
        $Result.Status = 'Failed'
        $Result.Diagnostics.Add([BylawDiagnostic]::new([BylawSeverity]::Error, 'BYL6004', "The converted file doesn't compile to the same definition ($($comparison.Result)), so it wasn't kept. $first", $location))
        return
    }
    if ($Result.EscapeHatch -gt 0) {
        $Result.Status = 'EscapeHatch'
        $Result.Diagnostics.Add([BylawDiagnostic]::new([BylawSeverity]::Warning, 'BYL6005', "$($Result.EscapeHatch) condition(s) are written as raw JSON with Condition, because the language can't express them. Check them, and replace them as the language grows (ADR-0040).", $location))
    }
    else {
        $Result.Status = 'Converted'
    }
    if ($Result.UnknownType) {
        $Result.Diagnostics.Add([BylawDiagnostic]::new([BylawSeverity]::Warning, 'BYL6007', 'It uses a resource type or alias that isn''t in the alias snapshot, so the converted file builds only with -AllowUnknownAlias, or after Update-BylawAliasCache.', $location))
    }
    # What Build-Bylaw will warn about when the converted file is built, so it isn't a surprise:
    # each under its own code, with the line in the converted file. Unknown aliases (BYL2xxx) are
    # already covered by BYL6007.
    $warnings = @($diagnostics | Where-Object { $_.Severity -eq [BylawSeverity]::Warning -and -not ($Result.UnknownType -and $_.Code -like 'BYL2*') })
    foreach ($warning in $warnings | Sort-Object { if ($_.Location) { $_.Location.Line } else { 0 } }, Code) {
        $line = if ($warning.Location -and $warning.Location.Line -gt 0) { " at line $($warning.Location.Line)" } else { '' }
        $Result.Diagnostics.Add([BylawDiagnostic]::new([BylawSeverity]::Warning, 'BYL6009', "The converted file compiles with a warning$line, $($warning.Code): $($warning.Message)", $location))
    }
}
