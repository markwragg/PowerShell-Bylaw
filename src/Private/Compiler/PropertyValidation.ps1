# Validation of a definition's name (ADR-0010) and Properties (ADR-0016), with the rules on Mode,
# for policies and initiatives.

# Azure Resource Manager rejects these in a definition name; '"' and '|' aren't safe in file names.
$script:BylawNameInvalidCharacters = [char[]] '<>*%&:\?.+/"|'

$script:BylawReservedFileNames = @('CON', 'PRN', 'AUX', 'NUL') + @(1..9 | ForEach-Object { "COM$_"; "LPT$_" })

function Get-BylawNameProblem {
    # Returns why a definition name is invalid (ADR-0010), or $null when it is valid.
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)] [AllowEmptyString()] [string] $Name
    )

    if ($Name.Length -lt 1 -or $Name.Length -gt 64) {
        return "is $($Name.Length) characters; names must be 1 to 64 characters"
    }
    $invalid = @($Name.ToCharArray() | Where-Object { $script:BylawNameInvalidCharacters -contains $_ } | Select-Object -Unique)
    if ($invalid.Count -gt 0) {
        $list = ($invalid | ForEach-Object { "'$_'" }) -join ', '
        return "contains $list. Names can't contain any of < > * % & : \ ? . + / "" |"
    }
    if ($Name -match '[\x00-\x1F\x7F]') {
        return 'contains a control character'
    }
    if ($Name -ne $Name.Trim(' ')) {
        return 'starts or ends with a space'
    }
    if ($script:BylawReservedFileNames -contains $Name) {
        return 'is a reserved file name on Windows'
    }
    return $null
}

# Modes Azure allows only in built-in definitions: it rejects a custom definition in each with
# InvalidPolicyDefinitionMode, measured in a sandbox (ADR-0051).
$script:BylawBuiltInOnlyModes = @(
    'Microsoft.KeyVault.Data', 'Microsoft.ManagedHSM.Data', 'Microsoft.CognitiveServices.Data',
    'Microsoft.MachineLearningServices.Data', 'Microsoft.MachineLearningServices.v2.Data',
    'Microsoft.DataFactory.Data', 'Microsoft.LoadTestService.Data', 'Microsoft.ContainerService.Data'
)

# The longest metadata Azure accepts, in characters of compact JSON (ADR-0016).
$script:BylawMetadataMaxLength = 32768

function Test-BylawPolicyProperty {
    param([Parameter(Mandatory)] [BylawNode] $Policy, [Parameter(Mandatory)] [scriptblock] $Add)

    $properties = $Policy.Properties
    $location = if ($properties) { $properties.Location } else { $Policy.Location }

    if (-not $properties -or [string]::IsNullOrWhiteSpace($properties.DisplayName)) {
        & $Add 'BYL3002' "$(if ($Policy -is [BylawInitiative]) { 'Initiative' } else { 'Policy' }) '$($Policy.Name)' needs a DisplayName: Properties @{ DisplayName = '...' } (ADR-0016)." $location
    }
    elseif ($properties.DisplayName.Length -gt 128) {
        & $Add 'BYL3002' "DisplayName is $($properties.DisplayName.Length) characters; Azure allows at most 128." $location
    }
    if (-not $properties) {
        return
    }
    if ($properties.Description -and $properties.Description.Length -gt 512) {
        & $Add 'BYL3003' "Description is $($properties.Description.Length) characters; Azure allows at most 512." $location
    }
    # azure-policy-linter's description-duplicates-display-name, as Information (ADR-0053).
    if ($properties.Description -and $properties.DisplayName -and [string]::Equals($properties.Description.Trim(), $properties.DisplayName.Trim(), [System.StringComparison]::OrdinalIgnoreCase)) {
        & $Add 'BYL3150' 'Description repeats DisplayName. The portal shows both, so say what the policy checks and why instead.' $location ([BylawSeverity]::Information)
    }
    if ($properties.Mode -and $properties.Mode -notin 'All', 'Indexed', $script:BylawKubernetesMode, $script:BylawNetworkDataMode) {
        $builtInOnly = $script:BylawBuiltInOnlyModes | Where-Object { $_ -eq $properties.Mode } | Select-Object -First 1
        $message = if ($builtInOnly) {
            "Mode '$builtInOnly' is one Azure allows only in built-in definitions: it rejects a custom definition in it (InvalidPolicyDefinitionMode). Bylaw builds custom definitions, so it can't use it (ADR-0051)."
        }
        else {
            "Mode '$($properties.Mode)' is not supported. Use 'All', 'Indexed', 'Microsoft.Kubernetes.Data' with the Kubernetes keyword, or 'Microsoft.Network.Data' with AddToNetworkGroup (ADR-0016, ADR-0051, ADR-0056)."
        }
        & $Add 'BYL3004' $message $location
    }
    if ($properties.Version -and $properties.Version -notmatch '^\d+\.\d+\.\d+(-preview|-deprecated)?$') {
        & $Add 'BYL3005' "Version '$($properties.Version)' must be major.minor.patch, optionally with -preview or -deprecated, e.g. '1.0.0'." $location
    }
    # Learn: the top-level version is {Major}.{Minor}.{Patch}, with -preview for a preview.
    if ($properties.PolicyVersion -and $properties.PolicyVersion -notmatch '^\d+\.\d+\.\d+(-preview)?$') {
        & $Add 'BYL3005' "PolicyVersion '$($properties.PolicyVersion)' must be major.minor.patch, optionally with -preview, e.g. '1.0.0'." $location
    }
    $unserializable = $false
    if ($properties.Metadata) {
        foreach ($key in $properties.Metadata.PSBase.Keys) {
            # A value of the type Properties takes belongs there. One of another type, such as
            # preview = 'true', can't be set from Properties, so it is kept as written (ADR-0016),
            # unless Properties sets the key too, which would overwrite it.
            $value = $properties.Metadata[$key]
            $propertyName = (Get-Culture).TextInfo.ToTitleCase(([string] $key).ToLowerInvariant())
            $generated = [string] $key -in 'version', 'category', 'preview', 'deprecated'
            $sameType = ([string] $key -in 'version', 'category' -and $value -is [string]) -or ([string] $key -in 'preview', 'deprecated' -and $value -is [bool])
            $set = if ($generated) { $properties.$propertyName }
            if ($generated -and ($sameType -or $set -is [bool] -or [string] $set)) {
                & $Add 'BYL3006' "Metadata key '$key' is set from Properties; use Properties @{ $((Get-Culture).TextInfo.ToTitleCase([string] $key)) = ... } instead." $location
                continue
            }
            if ([string] $key -eq 'deployedBy') {
                & $Add 'BYL3006' "Metadata key 'deployedBy' is set by EPAC at deploy time; don't set it in the definition (ADR-0011)." $location
                continue
            }
            if ([string] $key -eq 'generatedBy') {
                & $Add 'BYL3006' "Metadata key 'generatedBy' is written by Bylaw, with ""provenance"": true in bylaw.json; don't set it in the definition (ADR-0019)." $location
                continue
            }
            $serialized = try { ConvertTo-BylawJson -InputObject $properties.Metadata[$key] } catch { $null }
            if ($null -eq $serialized) {
                & $Add 'BYL3007' "Metadata key '$key' has a value with no JSON form." $location
                $unserializable = $true
            }
        }
    }
    # Azure limits the whole metadata to 65536 bytes, counting two per character of its JSON, so
    # 32768 characters. Learn's 1024 per property isn't applied, as a sandbox showed (ADR-0016).
    $metadata = if (-not $unserializable) { ConvertTo-BylawMetadataObject -Properties $properties }
    if ($metadata -and $metadata.PSBase.Count) {
        $length = (ConvertTo-Json -InputObject $metadata -Depth 100 -Compress).Length
        if ($length -gt $script:BylawMetadataMaxLength) {
            & $Add 'BYL3007' "Metadata is $length characters as JSON; Azure allows at most $script:BylawMetadataMaxLength (65536 bytes) for the whole metadata." $location
        }
    }
}

# Learn: Mode Indexed evaluates only resource types that support tags and location, and leaves out
# resource groups and subscriptions, which Mode All evaluates.
$script:BylawIndexedExcludedTypes = @(
    'Microsoft.Resources/subscriptions/resourceGroups'
    'Microsoft.Resources/subscriptions'
)

function Test-BylawIndexedExcludedScope {
    # Whether a Resource block names only resource groups or subscriptions, which only Mode All
    # evaluates, so a warning that recommends Indexed doesn't apply to it.
    param([Parameter(Mandatory)] [BylawResourceScope] $Scope)

    if ($Scope.IsAnyType()) {
        return $false
    }
    $types = @($Scope.AllTypes())
    $types.Count -gt 0 -and @($types | Where-Object { $script:BylawIndexedExcludedTypes -notcontains $_ }).Count -eq 0
}

function Test-BylawIndexedModeType {
    # Mode Indexed on resource groups or subscriptions, which it never evaluates (ADR-0016).
    # An error, BYL3043, when Resource names only those types, since the policy can never apply;
    # a warning, BYL3044, when Resource names one among others, or Resource * and a When on type
    # lists one, since only that part never applies (ADR-0055).
    param(
        [Parameter(Mandatory)] [BylawResourceScope] $Scope,
        [Parameter(Mandatory)] [scriptblock] $Add,

        # The scope is one of several Resource blocks, so only it never applies.
        [switch] $OneOfSeveral
    )

    $fix = "Use Mode = 'All', which evaluates resource groups and subscriptions."
    if (-not $Scope.IsAnyType()) {
        $types = @($Scope.AllTypes())
        $excluded = @($types | Where-Object { $script:BylawIndexedExcludedTypes -contains $_ })
        if ($excluded.Count -eq 0) {
            return
        }
        if ($excluded.Count -eq $types.Count) {
            $never = if ($excluded.Count -eq 1) { $excluded[0] } else { $excluded -join ' or ' }
            & $Add 'BYL3043' "Mode is Indexed, which never evaluates $never, so this $(if ($OneOfSeveral) { 'Resource block' } else { 'policy' }) never applies. $fix" $Scope.Location
        }
        else {
            & $Add 'BYL3044' "Mode is Indexed, which never evaluates $($excluded[0]), so the policy never applies to it. $fix" $Scope.Location ([BylawSeverity]::Warning)
        }
        return
    }
    foreach ($assertion in @(Get-BylawAssertion -Requirements @($Scope.When))) {
        if ($null -eq $assertion.Field -or $assertion.Field.Resolved -ne 'type' -or $assertion.Negated -or
            $assertion.DslOperator -notin 'Be', 'BeIn' -or $assertion.Value -isnot [BylawLiteral]) {
            continue
        }
        $type = @($assertion.Value.Value) | Where-Object { $_ -is [string] -and $script:BylawIndexedExcludedTypes -contains $_ } | Select-Object -First 1
        if ($type) {
            & $Add 'BYL3044' "Mode is Indexed, which never evaluates $type, so the policy never applies to it. $fix" $assertion.Location ([BylawSeverity]::Warning)
            return
        }
    }
}
