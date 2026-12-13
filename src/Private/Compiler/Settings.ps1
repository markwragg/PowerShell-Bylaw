# bylaw.json project settings (ADR-0012).
#
#   { "languageVersion": "1.0", "aliasCache": "./aliases.json", "roleCache": "./roles.json",
#     "initiativeOutputPath": "./Definitions/policySetDefinitions",
#     "definitionScope": "/providers/Microsoft.Management/managementGroups/contoso" }
#
# Found with -Settings, else by searching upward from the build path, stopping at the first folder
# that contains .git, or at the filesystem root. aliasCache, roleCache and initiativeOutputPath are
# relative to the settings file.

$script:BylawSettingsFileName = 'bylaw.json'
$script:BylawSettingsKeys = @('languageVersion', 'aliasCache', 'roleCache', 'initiativeOutputPath', 'definitionScope', 'format', 'suppress', 'warningsAsErrors', 'restricted', 'provenance', 'fileSuffix', 'targetScope')
# Keys an editor reads and Bylaw ignores: $schema names the file's JSON schema,
# docs/site/schemas/bylaw.json, published at https://bylaw.cloud/latest/schemas/bylaw.json.
$script:BylawSettingsIgnoredKeys = @('$schema')
# The output formats, as -Format and format in bylaw.json spell them (ADR-0011).
$script:BylawFormats = @('PlainJson', 'Epac', 'Bicep')
# The scope the build's policies are deployed at: a management group or a subscription (ADR-0035),
# or a {token} that a deployment replaces with one, such as AzPolicyFactory's
# {policyLocationResourceId}. ConvertTo-Bylaw reads a member ID scoped by a token with the same pattern.
$script:BylawDefinitionScopeTokenPattern = '\{[A-Za-z_][A-Za-z0-9_]*\}'
$script:BylawDefinitionScopePattern = "^(/providers/Microsoft\.Management/managementGroups/[^/]+|/subscriptions/[^/]+|$script:BylawDefinitionScopeTokenPattern)$"
$script:BylawSupportedLanguageVersions = @('1.0')

function Find-BylawSettingsFile {
    # The nearest bylaw.json at or above StartPath, or $null.
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)] [string] $StartPath)

    $folder = [System.IO.Path]::GetFullPath($StartPath)
    if (-not [System.IO.Directory]::Exists($folder)) {
        $folder = [System.IO.Path]::GetDirectoryName($folder)
    }
    while ($folder) {
        $candidate = [System.IO.Path]::Combine($folder, $script:BylawSettingsFileName)
        if ([System.IO.File]::Exists($candidate)) {
            return $candidate
        }
        $git = [System.IO.Path]::Combine($folder, '.git')
        if ([System.IO.Directory]::Exists($git) -or [System.IO.File]::Exists($git)) {
            return $null
        }
        $folder = [System.IO.Path]::GetDirectoryName($folder)
    }
    $null
}

function Read-BylawSettingsFile {
    # Settings from a bylaw.json path, or the defaults when Path is empty.
    # Returns @{ Settings = @{ Path; LanguageVersion; AliasCache; RoleCache; InitiativeOutputPath;
    # DefinitionScope; Format; Suppress; WarningsAsErrors; Restricted; Provenance; FileSuffix; TargetScope }; Diagnostics = @(...) }.
    [CmdletBinding()]
    [OutputType([hashtable])]
    param([string] $Path)

    $settings = @{ Path = $null; LanguageVersion = '1.0'; AliasCache = $null; RoleCache = $null; InitiativeOutputPath = $null; DefinitionScope = $null; Format = $null; Suppress = @{}; WarningsAsErrors = $false; Restricted = $false; Provenance = $false; FileSuffix = $false; TargetScope = $null }
    $diagnostics = [System.Collections.Generic.List[object]]::new()
    $result = @{ Settings = $settings; Diagnostics = $diagnostics }
    if (-not $Path) {
        return $result
    }

    # A relative -SettingsPath is relative to the current location, as PowerShell resolves paths:
    # .NET resolves it against the process's folder, which Set-Location doesn't change.
    $fullPath = [System.IO.Path]::GetFullPath($ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Path))
    $location = [BylawSourceLocation]::new($fullPath, 0, 0, $null)
    $add = {
        param([string] $Code, [string] $Message)
        $diagnostics.Add([BylawDiagnostic]::new([BylawSeverity]::Error, $Code, $Message, $location))
    }
    $settings.Path = $fullPath

    if (-not [System.IO.File]::Exists($fullPath)) {
        & $add 'BYL5003' "Settings file '$fullPath' was not found."
        return $result
    }
    $data = $null
    try {
        $data = ConvertFrom-BylawJson -Json ([System.IO.File]::ReadAllText($fullPath))
    }
    catch {
        & $add 'BYL5001' "Settings file is not valid JSON: $($_.Exception.Message)"
        return $result
    }
    if ($data -isnot [System.Collections.IDictionary]) {
        & $add 'BYL5001' 'Settings file must contain a JSON object, e.g. { "languageVersion": "1.0" }.'
        return $result
    }

    foreach ($key in $data.PSBase.Keys) {
        if ($key -cnotin $script:BylawSettingsKeys -and $key -cnotin $script:BylawSettingsIgnoredKeys) {
            $suggestion = Get-BylawClosestMatch -Value $key -Candidates $script:BylawSettingsKeys
            $hint = if ($suggestion) { " Did you mean '$suggestion'?" } else { '' }
            & $add 'BYL5002' "Unknown settings key '$key'.$hint Valid keys: $($script:BylawSettingsKeys -join ', ')."
        }
    }

    if ($data.Contains('languageVersion')) {
        $version = $data['languageVersion']
        if ($version -isnot [string] -or $version -notin $script:BylawSupportedLanguageVersions) {
            & $add 'BYL5004' "languageVersion '$version' is not supported. Supported versions: $($script:BylawSupportedLanguageVersions -join ', ') (a string, e.g. ""1.0"")."
        }
        else {
            $settings.LanguageVersion = $version
        }
    }

    foreach ($entry in @(
            @{ Key = 'aliasCache'; Setting = 'AliasCache'; What = 'an alias snapshot file' }
            @{ Key = 'roleCache'; Setting = 'RoleCache'; What = 'a role map file' }
            @{ Key = 'initiativeOutputPath'; Setting = 'InitiativeOutputPath'; What = 'the folder to write initiatives to' }
        )) {
        if (-not $data.Contains($entry.Key)) {
            continue
        }
        $value = $data[$entry.Key]
        if ($value -isnot [string] -or -not $value) {
            & $add 'BYL5005' "$($entry.Key) must be a path to $($entry.What), relative to bylaw.json."
        }
        else {
            $settings[$entry.Setting] = [System.IO.Path]::GetFullPath([System.IO.Path]::Combine([System.IO.Path]::GetDirectoryName($fullPath), $value))
        }
    }

    if ($data.Contains('definitionScope')) {
        $scope = $data['definitionScope']
        $problem = Get-BylawDefinitionScopeProblem -Scope $scope
        if ($problem) {
            & $add 'BYL5006' "definitionScope $problem"
        }
        else {
            $settings.DefinitionScope = $scope
        }
    }

    # The output format, spelled as -Format spells it (ADR-0011).
    if ($data.Contains('format')) {
        $format = $data['format']
        $match = if ($format -is [string]) { $script:BylawFormats | Where-Object { $_ -eq $format } } else { $null }
        if (-not $match) {
            & $add 'BYL5007' "format '$format' is not an output format. Use ""PlainJson"", ""Epac"" or ""Bicep"", as -Format does."
        }
        else {
            $settings.Format = $match
        }
    }

    # Codes the project has accepted, each with its reason (ADR-0054).
    if ($data.Contains('suppress')) {
        $suppress = $data['suppress']
        if ($suppress -isnot [System.Collections.IDictionary]) {
            & $add 'BYL5008' 'suppress must be an object of codes and the reasons they are accepted, e.g. { "BYL3029": "Parameters are kept for assignments that set them." }.'
        }
        else {
            foreach ($code in @($suppress.PSBase.Keys)) {
                $reason = $suppress[$code]
                if ([string] $code -notmatch '^BYL\d{4}$') {
                    & $add 'BYL5008' "suppress has '$code', which isn't a Bylaw diagnostic code, such as BYL3029."
                }
                elseif ($reason -isnot [string] -or [string]::IsNullOrWhiteSpace($reason)) {
                    & $add 'BYL5008' "suppress has $code without a reason. Say why the project accepts it, as the value."
                }
                else {
                    $settings.Suppress[([string] $code).ToUpperInvariant()] = $reason
                }
            }
        }
    }
    if ($data.Contains('warningsAsErrors')) {
        if ($data['warningsAsErrors'] -isnot [bool]) {
            & $add 'BYL5008' "warningsAsErrors must be true or false (it is '$($data['warningsAsErrors'])')."
        }
        else {
            $settings.WarningsAsErrors = $data['warningsAsErrors']
        }
    }
    # Restricted mode for every build of the project (ADR-0047). false doesn't turn off -Restricted.
    if ($data.Contains('restricted')) {
        if ($data['restricted'] -isnot [bool]) {
            & $add 'BYL5008' "restricted must be true or false (it is '$($data['restricted'])')."
        }
        else {
            $settings.Restricted = $data['restricted']
        }
    }
    # metadata.generatedBy: "bylaw" in every definition (ADR-0019). Off by default, since turning it
    # on changes every output file once.
    if ($data.Contains('provenance')) {
        if ($data['provenance'] -isnot [bool]) {
            & $add 'BYL5008' "provenance must be true or false (it is '$($data['provenance'])')."
        }
        else {
            $settings.Provenance = $data['provenance']
        }
    }
    # <name>.policy.json and <name>.initiative.json. Off by default, since switching renames every
    # output file.
    if ($data.Contains('fileSuffix')) {
        if ($data['fileSuffix'] -isnot [bool]) {
            & $add 'BYL5008' "fileSuffix must be true or false (it is '$($data['fileSuffix'])')."
        }
        else {
            $settings.FileSuffix = $data['fileSuffix']
        }
    }
    # The scope Bicep files target (ADR-0064). Other formats ignore it, so one bylaw.json can
    # serve several.
    if ($data.Contains('targetScope')) {
        $scope = $data['targetScope']
        $match = if ($scope -is [string]) { $script:BylawBicepTargetScopes | Where-Object { $_ -eq $scope } } else { $null }
        if (-not $match) {
            & $add 'BYL5015' "targetScope '$scope' is not a scope Bicep output can target. Use ""managementGroup"", the default, or ""subscription"", as -TargetScope does."
        }
        else {
            $settings.TargetScope = $match
        }
    }
    $result
}

function Get-BylawDefinitionScopeProblem {
    # Why a definition scope isn't valid, or $null (ADR-0035).
    [OutputType([string])]
    param([AllowNull()] [object] $Scope)

    if ($Scope -is [string] -and $Scope -match $script:BylawDefinitionScopePattern) {
        return $null
    }
    "'$Scope' must be a management group or subscription ID, /providers/Microsoft.Management/managementGroups/<id> or /subscriptions/<id>, or a token your deployment replaces with one, such as {policyLocationResourceId}."
}
