# Validation pass (ADR-0010, ADR-0015, ADR-0016, ADR-0017, plus Azure limits).
#
# Invoke-BylawValidation checks the DSL layer after alias resolution. Test-BylawRuleLimit checks
# the compiled rule against the limits Azure enforces when a definition is created.

$script:BylawLaterEffects = [ordered]@{
    Modify            = "Modify has its own block, which takes the place of Effect: Modify -Role 'Tag Contributor' { Tag Environment | AddOrReplace 'Production' } (ADR-0024)."
    Append            = 'Append has its own block, which takes the place of Effect: Append { Field supportsHttpsTrafficOnly | Add $true } (ADR-0029).'
    AuditIfNotExists  = "AuditIfNotExists has its own block, which takes the place of Effect: AuditIfNotExists 'Microsoft.Compute/virtualMachines/extensions' { Require ... } (ADR-0030)."
    DeployIfNotExists = "DeployIfNotExists has its own block, which takes the place of Effect: DeployIfNotExists '...' -Role 'Contributor' { Require ...; Deployment -TemplateFile ./template.json } (ADR-0030, ADR-0031)."
    DenyAction        = 'DenyAction has its own keyword, which takes the place of Effect: DenyAction Delete (ADR-0017).'
    Manual            = 'Manual has its own keyword, which takes the place of Effect: Manual -DefaultState Unknown (ADR-0017).'
}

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

function Invoke-BylawValidation {
    [CmdletBinding()]
    [OutputType([BylawDiagnostic])]
    param(
        [Parameter(Mandatory)] [BylawPolicy] $Policy,
        # For the Modifiable check of Modify operations (ADR-0024).
        [BylawAliasSnapshot] $Snapshot
    )

    $diagnostics = [System.Collections.Generic.List[object]]::new()
    $add = {
        param([string] $Code, [string] $Message, [BylawSourceLocation] $Location, [BylawSeverity] $Severity = [BylawSeverity]::Error)
        $diagnostics.Add([BylawDiagnostic]::new($Severity, $Code, $Message, $Location))
    }

    # Name (ADR-0010).
    $nameProblem = Get-BylawNameProblem -Name $Policy.Name
    if ($nameProblem) {
        & $add 'BYL3001' "Policy name '$($Policy.Name)' $nameProblem (ADR-0010)." $Policy.Location
    }

    Test-BylawPolicyProperty -Policy $Policy -Add $add
    Test-BylawPolicyParameter -Policy $Policy -Add $add
    Test-BylawEffect -Policy $Policy -Add $add
    Test-BylawKubernetesPolicy -Policy $Policy -Add $add

    $scope = $Policy.Resource
    $assertions = if ($null -ne $scope) { @(Get-BylawAssertion -Scope $scope) } else { @() }
    # Assertions in an existence condition describe the related resource (ADR-0030).
    $relatedAssertions = if ($Policy.Effect -is [BylawIfNotExists]) { @(Get-BylawAssertion -Requirements $Policy.Effect.Requirements) } else { @() }
    # Condition statements (ADR-0040) use parameters too.
    $rawStatements = @(if ($null -ne $scope) { Get-BylawRawStatement -Scope $scope }) + @(if ($Policy.Effect -is [BylawIfNotExists]) { Get-BylawRawStatement -Requirements @($Policy.Effect.Requirements) })
    $used = Get-BylawUsedParameterName -Policy $Policy -Assertions (@($assertions) + @($relatedAssertions)) -RawStatements $rawStatements
    foreach ($parameter in $Policy.Parameters) {
        if (-not $used.Contains($parameter.Name)) {
            & $add 'BYL3029' "Parameter '$($parameter.Name)' is declared but never used." $parameter.Location ([BylawSeverity]::Warning)
        }
    }

    if ($null -ne $scope) {
        foreach ($assertion in @($assertions) + @($relatedAssertions)) {
            Test-BylawAssertionValue -Assertion $assertion -Policy $Policy -Add $add
            Test-BylawTagParameter -Assertion $assertion -Policy $Policy -Add $add
        }
        foreach ($statement in $rawStatements) {
            Test-BylawRawConditionParameter -Statement $statement -Policy $Policy -Add $add
        }
        if ($Policy.Effect -is [BylawIfNotExists]) {
            Test-BylawIfNotExistsEffect -Effect $Policy.Effect -Policy $Policy -Add $add
        }
        if ($Policy.Effect -is [BylawModify]) {
            Test-BylawModify -Modify $Policy.Effect -Policy $Policy -Snapshot $Snapshot -Add $add
        }
        if ($Policy.Effect -is [BylawAppend]) {
            Test-BylawAppend -Append $Policy.Effect -Policy $Policy -Add $add
        }
        if ($Policy.Effect -is [BylawDenyAction]) {
            Test-BylawDenyAction -DenyAction $Policy.Effect -Policy $Policy -Add $add
        }

        # DenyAction and Manual apply to every resource that matches the type and When: those are
        # the resources that can't be deleted, or whose compliance is attested (ADR-0017). For
        # AuditIfNotExists and DeployIfNotExists, the existence condition decides (ADR-0030).
        $selectsOnly = $Policy.Effect -is [BylawDenyAction] -or $Policy.Effect -is [BylawManual] -or $Policy.Effect -is [BylawIfNotExists] -or $Policy.Effect -is [BylawKubernetes]
        if ($scope.Requirements.Count -eq 0 -and -not $selectsOnly) {
            $message = if ($scope.IsAnyType() -and $scope.When.Count -eq 0) {
                $null
            }
            else {
                "Policy '$($Policy.Name)' has no Require block, so every resource that matches the type and When conditions is non-compliant."
            }
            if ($message) {
                & $add 'BYL3041' $message $scope.Location ([BylawSeverity]::Warning)
            }
        }
        if ($scope.IsAnyType() -and $scope.When.Count -eq 0 -and $scope.Requirements.Count -eq 0) {
            & $add 'BYL3042' "Policy '$($Policy.Name)' has no conditions at all: Resource * with no When or Require would match every resource." $scope.Location
        }

        $mode = if ($Policy.Properties -and $Policy.Properties.Mode) { $Policy.Properties.Mode } else { 'All' }
        if ($mode -eq 'All') {
            $tagOrLocation = $assertions | Where-Object {
                $null -ne $_.Field -and (
                    $_.Field.Kind -eq [BylawFieldKind]::Tag -or
                    ($_.Field.Resolved -and ($_.Field.Resolved -eq 'location' -or $_.Field.Resolved -like 'tags*'))
                )
            } | Select-Object -First 1
            if ($tagOrLocation) {
                & $add 'BYL3040' "Mode is All but the rule checks '$($tagOrLocation.Field)'. Policies on tags or location usually want Mode = 'Indexed', so resources that don't support them aren't evaluated (ADR-0016)." $tagOrLocation.Location ([BylawSeverity]::Warning)
            }
        }
        elseif ($mode -eq 'Indexed') {
            Test-BylawIndexedModeType -Scope $scope -Add $add
        }
    }

    $diagnostics
}

# Learn: Mode Indexed evaluates only resource types that support tags and location, and leaves out
# resource groups and subscriptions, which Mode All evaluates.
$script:BylawIndexedExcludedTypes = @(
    'Microsoft.Resources/subscriptions/resourceGroups'
    'Microsoft.Resources/subscriptions'
)

function Test-BylawIndexedModeType {
    # Mode Indexed on resource groups or subscriptions, which it never evaluates (ADR-0016, #131).
    # An error, BYL3043, when Resource names one of those types, since the policy can never apply;
    # a warning, BYL3044, when Resource * and a When on type lists one, since only that part never
    # applies.
    param(
        [Parameter(Mandatory)] [BylawResourceScope] $Scope,
        [Parameter(Mandatory)] [scriptblock] $Add
    )

    $fix = "Use Mode = 'All', which evaluates resource groups and subscriptions."
    if (-not $Scope.IsAnyType()) {
        $type = $script:BylawIndexedExcludedTypes | Where-Object { $_ -eq $Scope.Type } | Select-Object -First 1
        if ($type) {
            & $Add 'BYL3043' "Mode is Indexed, which never evaluates $type, so this policy never applies. $fix" $Scope.Location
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
    if ($properties.Mode -and $properties.Mode -notin 'All', 'Indexed', $script:BylawKubernetesMode) {
        $builtInOnly = $script:BylawBuiltInOnlyModes | Where-Object { $_ -eq $properties.Mode } | Select-Object -First 1
        $message = if ($builtInOnly) {
            "Mode '$builtInOnly' is one Azure allows only in built-in definitions: it rejects a custom definition in it (InvalidPolicyDefinitionMode). Bylaw builds custom definitions, so it can't use it (ADR-0051)."
        }
        else {
            "Mode '$($properties.Mode)' is not supported. Use 'All', 'Indexed', or 'Microsoft.Kubernetes.Data' with the Kubernetes keyword (ADR-0016, ADR-0051)."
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
        foreach ($key in $properties.Metadata.Keys) {
            # A value of the type Properties takes belongs there. One of another type, such as
            # preview = 'true', can't be set from Properties, so it is kept as written (#115),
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
            $serialized = try { ConvertTo-BylawJson -InputObject $properties.Metadata[$key] } catch { $null }
            if ($null -eq $serialized) {
                & $Add 'BYL3007' "Metadata key '$key' has a value with no JSON form." $location
                $unserializable = $true
            }
        }
    }
    # Azure limits the whole metadata to 65536 bytes, counting two per character of its JSON, so
    # 32768 characters. Learn's 1024 per property isn't applied: measured 2026-12-02 (#118).
    $metadata = if (-not $unserializable) { ConvertTo-BylawMetadataObject -Properties $properties }
    if ($metadata -and $metadata.Count) {
        $length = (ConvertTo-Json -InputObject $metadata -Depth 100 -Compress).Length
        if ($length -gt $script:BylawMetadataMaxLength) {
            & $Add 'BYL3007' "Metadata is $length characters as JSON; Azure allows at most $script:BylawMetadataMaxLength (65536 bytes) for the whole metadata." $location
        }
    }
}

# The longest metadata Azure accepts, in characters of compact JSON (#118).
$script:BylawMetadataMaxLength = 32768

function Test-BylawPolicyParameter {
    param([Parameter(Mandatory)] [BylawNode] $Policy, [Parameter(Mandatory)] [scriptblock] $Add)

    $seen = @{}
    foreach ($parameter in $Policy.Parameters) {
        $jsonName = Get-BylawParameterJsonName -Name $parameter.Name -JsonName $parameter.JsonName
        $key = $jsonName.ToLowerInvariant()
        if ($seen.ContainsKey($key)) {
            & $Add 'BYL3022' "Parameters '$($seen[$key])' and '$($parameter.Name)' both emit the JSON name '$jsonName'. Set JsonName on one of them." $parameter.Location
        }
        else {
            $seen[$key] = $parameter.Name
        }
        # For an Array parameter, allowedValues lists the values each element may take.
        $isArray = $parameter.Type -eq 'Array'
        if ($parameter.HasDefault -and -not (Test-BylawParameterValueType -Value $parameter.DefaultValue -Type $parameter.Type)) {
            & $Add 'BYL3027' "Parameter '$($parameter.Name)' is of type $($parameter.Type), but its default $(Format-BylawDiagnosticValue -Value $parameter.DefaultValue) is not." $parameter.Location
        }
        elseif ($parameter.HasDefault -and $parameter.AllowedValues -and $null -ne $parameter.DefaultValue) {
            $defaults = if ($isArray) { @($parameter.DefaultValue) } else { , $parameter.DefaultValue }
            $outside = @($defaults | Where-Object { -not (Test-BylawValueIn -Value $_ -Values $parameter.AllowedValues) })
            if ($outside.Count -gt 0) {
                & $Add 'BYL3021' "Parameter '$($parameter.Name)' has default $(@($outside | ForEach-Object { Format-BylawDiagnosticValue -Value $_ }) -join ', '), which is not one of its allowed values, $(Format-BylawDiagnosticValue -Value ([object[]] $parameter.AllowedValues))." $parameter.Location
            }
        }
        if ($null -ne $parameter.AllowedValues -and $parameter.AllowedValues.Count -eq 0) {
            & $Add 'BYL3035' "Parameter '$($parameter.Name)' has an empty -AllowedValues, which allows any value. Remove it, or list the values." $parameter.Location ([BylawSeverity]::Warning)
        }
        if ($null -ne $parameter.Schema -and $parameter.Type -ne 'Object') {
            & $Add 'BYL3036' "Parameter '$($parameter.Name)' has a Schema, which Azure documents only for Object parameters, but it is $($parameter.Type)." $parameter.Location ([BylawSeverity]::Warning)
        }
        if ($parameter.AllowedValues -and -not $isArray) {
            $wrong = @($parameter.AllowedValues | Where-Object { -not (Test-BylawParameterValueType -Value $_ -Type $parameter.Type) })
            if ($wrong.Count -gt 0) {
                & $Add 'BYL3028' "Parameter '$($parameter.Name)' is of type $($parameter.Type), but these allowed values are not: $(@($wrong | ForEach-Object { Format-BylawDiagnosticValue -Value $_ }) -join ', ')." $parameter.Location
            }
        }
    }
}

function Format-BylawDiagnosticValue {
    # A value for a diagnostic message, as JSON on one line, so an empty array reads [] and a
    # string "x", rather than PowerShell's '' and x (#117). Long values are cut at 120 characters.
    param([AllowNull()] [object] $Value)

    $json = try { ConvertTo-BylawJson -InputObject $Value } catch { $null }
    if ($null -eq $json) {
        return "$Value"
    }
    # The writer puts one item per line; strings escape their own line breaks, so only layout goes.
    $one = ($json.Trim() -replace '\n\s*', ' ') -replace '([\[{]) ', '$1' -replace ' ([\]}])', '$1'
    if ($one.Length -gt 120) { $one.Substring(0, 117) + '...' } else { $one }
}

function Test-BylawEffect {
    param([Parameter(Mandatory)] [BylawPolicy] $Policy, [Parameter(Mandatory)] [scriptblock] $Add)

    $effect = $Policy.Effect
    if ($null -eq $effect) {
        return
    }
    $value = $effect.Value
    $keyword = Get-BylawEffectKeyword -Effect $effect
    if ($value -is [BylawLiteral]) {
        # The literal effect of a keyword in place of Effect is always the keyword's own.
        if ($keyword -eq 'Effect') {
            Test-BylawEffectName -Name ([string] $value.Value) -Location $effect.Location -Add $Add
        }
        return
    }
    if ($value -isnot [BylawParamRef]) {
        # An Arm expression: can't be checked at compile time.
        return
    }
    $allowedEffects = Get-BylawAllowedEffect -Effect $effect
    $example = "$($allowedEffects -join ', ') -Default $($allowedEffects[0])"
    if ($keyword -eq 'Effect') {
        $example = 'Audit, Deny, Disabled -Default Deny'
    }
    $parameter = $Policy.FindParameter($value.Name)
    if ($null -eq $parameter) {
        & $Add 'BYL3020' "Effect uses parameter '$($value.Name)', which is not declared. Add: Parameter $($value.Name) -AllowedValues $example." $value.Location
        return
    }
    if ($parameter.Type -ne 'String') {
        & $Add 'BYL3031' "Effect parameter '$($parameter.Name)' must be of type String (it is $($parameter.Type))." $parameter.Location
    }
    if (-not $parameter.AllowedValues) {
        & $Add 'BYL3032' "Effect parameter '$($parameter.Name)' needs -AllowedValues, e.g. -AllowedValues $($example -replace ' -Default .*$') (ADR-0017)." $parameter.Location
        return
    }
    foreach ($allowed in $parameter.AllowedValues) {
        if ($keyword -eq 'Effect') {
            Test-BylawEffectName -Name ([string] $allowed) -Location $parameter.Location -Add $Add -Code 'BYL3033' -Context "Allowed value of effect parameter '$($parameter.Name)'"
        }
        else {
            Test-BylawKeywordEffectName -Name ([string] $allowed) -Keyword $keyword -Allowed $allowedEffects -Parameter $parameter -Add $Add
        }
    }
}

# Learn: DenyAction never applies to these resource types.
$script:BylawDenyActionExemptTypes = @(
    'Microsoft.Authorization/policyAssignments'
    'Microsoft.Authorization/denyAssignments'
    'Microsoft.Blueprint/blueprintAssignments'
    'Microsoft.Resources/deploymentStacks'
    'Microsoft.Resources/subscriptions'
    'Microsoft.Authorization/locks'
)

# Modes Azure allows only in built-in definitions: it rejects a custom definition in each with
# InvalidPolicyDefinitionMode (measured 2026-12-02, ADR-0051).
$script:BylawBuiltInOnlyModes = @(
    'Microsoft.KeyVault.Data', 'Microsoft.ManagedHSM.Data', 'Microsoft.CognitiveServices.Data',
    'Microsoft.MachineLearningServices.Data', 'Microsoft.MachineLearningServices.v2.Data',
    'Microsoft.DataFactory.Data', 'Microsoft.LoadTestService.Data', 'Microsoft.ContainerService.Data'
)

function Test-BylawKubernetesPolicy {
    # Mode = 'Microsoft.Kubernetes.Data' and the Kubernetes keyword go together (BYL3160), and its
    # Resource names one or both cluster types, with no block (BYL3162). Several types in Resource
    # are for this mode only (ADR-0051).
    param([Parameter(Mandatory)] [BylawPolicy] $Policy, [Parameter(Mandatory)] [scriptblock] $Add)

    $mode = if ($Policy.Properties) { $Policy.Properties.Mode } else { $null }
    $kubernetesMode = $mode -and $mode -eq $script:BylawKubernetesMode
    $keyword = $Policy.Effect -is [BylawKubernetes]
    if ($keyword -and -not $kubernetesMode) {
        $now = if ($mode) { "Mode is '$mode'" } else { 'the policy has no Mode' }
        & $Add 'BYL3160' "Kubernetes needs Mode = '$script:BylawKubernetesMode', but $now. Set Mode = '$script:BylawKubernetesMode' in Properties." $Policy.Effect.Location
    }
    elseif ($kubernetesMode -and $null -ne $Policy.Effect -and -not $keyword) {
        & $Add 'BYL3160' "Mode = '$script:BylawKubernetesMode' needs Kubernetes in place of $(Get-BylawEffectKeyword -Effect $Policy.Effect), since a Kubernetes policy's rule is a constraint template or mutation. For example: Kubernetes -Effect (Param Effect) -TemplateUrl 'https://...'." $Policy.Effect.Location
    }

    if ($keyword) {
        foreach ($value in @(Get-BylawKubernetesValue -Kubernetes $Policy.Effect)) {
            if ($value -is [BylawParamRef] -and $null -eq $Policy.FindParameter($value.Name)) {
                & $Add 'BYL3020' "Parameter '$($value.Name)' is used by Kubernetes but not declared. Add a Parameter $($value.Name) declaration." $Policy.Effect.Location
            }
        }
    }

    $scope = $Policy.Resource
    if ($null -eq $scope) {
        return
    }
    # @( ): an if's output is unrolled, so one type would otherwise be a string, with no Count.
    $types = @(if (@($scope.Types).Count -gt 0) { $scope.Types } else { $scope.Type })
    if (-not $kubernetesMode) {
        if ($types.Count -gt 1) {
            & $Add 'BYL3161' "Resource takes several types only under Mode = '$script:BylawKubernetesMode', for the two cluster types. Write one type, or Resource * with When { Field type | Must -BeIn ... }." $scope.Location
        }
        return
    }
    $others = @($types | Where-Object { $_ -notin $script:BylawKubernetesClusterTypes })
    if ($others.Count -gt 0) {
        $noun = if ($others.Count -eq 1) { "isn't a cluster type" } else { "aren't cluster types" }
        & $Add 'BYL3162' "$(($others | ForEach-Object { "'$_'" }) -join ', ') $noun. Under Mode = '$script:BylawKubernetesMode', Resource names the clusters the policy applies to: $($script:BylawKubernetesClusterTypes -join ', '), or both." $scope.Location
    }
    if ($scope.When.Count -gt 0 -or $scope.Requirements.Count -gt 0) {
        & $Add 'BYL3162' "Resource can't have a block under Mode = '$script:BylawKubernetesMode'. The constraint template decides what complies, and Kubernetes -Kinds, -Namespaces and -LabelSelector what it applies to." $scope.Location
    }
}

function Get-BylawKubernetesValue {
    # The values in a Kubernetes effect's options: the match, Source, Warn and each of -Values.
    param([Parameter(Mandatory)] [BylawKubernetes] $Kubernetes)

    foreach ($option in $script:BylawKubernetesMatchOptions.Keys) {
        if ($null -ne $Kubernetes.$option) {
            $Kubernetes.$option
        }
    }
    if ($null -ne $Kubernetes.Values) {
        foreach ($value in $Kubernetes.Values.Values) {
            if ($null -ne $value) {
                $value
            }
        }
    }
}

function Test-BylawDenyAction {
    # -CascadeBehavior needs Mode Indexed (BYL3073); exempt resource types (BYL3074) (ADR-0017).
    param(
        [Parameter(Mandatory)] [BylawDenyAction] $DenyAction,
        [Parameter(Mandatory)] [BylawPolicy] $Policy,
        [Parameter(Mandatory)] [scriptblock] $Add
    )

    $mode = if ($Policy.Properties -and $Policy.Properties.Mode) { $Policy.Properties.Mode } else { 'All' }
    if ($DenyAction.CascadeBehavior -and $mode -ne 'Indexed') {
        & $Add 'BYL3073' "DenyAction -CascadeBehavior is only supported with Mode = 'Indexed' (Mode is $mode). Add Mode = 'Indexed' to Properties, or remove -CascadeBehavior." $DenyAction.Location
    }
    $type = $Policy.Resource.Type
    if ($script:BylawDenyActionExemptTypes -contains $type) {
        & $Add 'BYL3074' "DenyAction never applies to $type, so this policy has no effect." $Policy.Resource.Location ([BylawSeverity]::Warning)
    }
}

function Test-BylawKeywordEffectName {
    # An allowed value of the effect parameter of a keyword in place of Effect: Modify, Audit or
    # Disabled for Modify (ADR-0024, BYL3062); the keyword's effect or Disabled for the others
    # (ADR-0017, BYL3072). Audit and Deny read nothing from details, so Azure accepts them on any
    # policy and applies them to whatever matches the if: a warning, BYL3076 (#116).
    param(
        [Parameter(Mandatory)] [AllowEmptyString()] [string] $Name,
        [Parameter(Mandatory)] [string] $Keyword,
        [Parameter(Mandatory)] [string[]] $Allowed,
        [Parameter(Mandatory)] [BylawParameter] $Parameter,
        [Parameter(Mandatory)] [scriptblock] $Add
    )

    if (Get-BylawCanonicalEffect -Effect $Name -Supported $Allowed) {
        return
    }
    $article = if ($Keyword -match '^[AEIOU]') { 'an' } else { 'a' }
    # Kubernetes takes Audit and Deny itself, with a template, so any other value is an error.
    $effect = if ($Keyword -ne 'Kubernetes') { Get-BylawCanonicalEffect -Effect $Name -Supported 'Audit', 'Deny' }
    if ($effect) {
        $verb = if ($effect -eq 'Audit') { 'audits' } else { 'denies' }
        & $Add 'BYL3076' "Effect parameter '$($Parameter.Name)' of $article $Keyword policy allows '$effect', which ignores the $Keyword details: an assignment that chooses it $verb every resource that matches the policy rule's if. Remove '$effect' from -AllowedValues unless that is intended." $Parameter.Location ([BylawSeverity]::Warning)
        return
    }
    $code = if ($Keyword -eq 'Modify') { 'BYL3062' } else { 'BYL3072' }
    & $Add $code "Effect parameter '$($Parameter.Name)' of $article $Keyword policy allows '$Name'. Allowed values: $($Allowed -join ', ')." $Parameter.Location
}

function Test-BylawEffectName {
    param(
        [Parameter(Mandatory)] [AllowEmptyString()] [string] $Name,
        [BylawSourceLocation] $Location,
        [Parameter(Mandatory)] [scriptblock] $Add,
        [string] $Code = 'BYL3030',
        [string] $Context = 'Effect'
    )

    if (Get-BylawCanonicalEffect -Effect $Name) {
        return
    }
    $later = $script:BylawLaterEffects.Keys | Where-Object { $_ -eq $Name } | Select-Object -First 1
    $reason = if ($later) { ' ' + $script:BylawLaterEffects[$later] } else { '' }
    & $Add $Code "$Context '$Name' is not supported in language version 1.0. Supported effects: $($script:BylawSupportedEffects -join ', ').$reason" $Location
}

function Test-BylawCountAssertion {
    # A count is compared with whole numbers (BYL3100), and a value count's list parameter must be
    # declared and an Array (BYL3020, BYL3101) (ADR-0032).
    param(
        [Parameter(Mandatory)] [BylawAssertion] $Assertion,
        [Parameter(Mandatory)] [BylawPolicy] $Policy,
        [Parameter(Mandatory)] [scriptblock] $Add
    )

    $count = [BylawCount] $Assertion.Subject
    $source = $count.ValueSource
    if ($source -is [BylawParamRef]) {
        $parameter = $Policy.FindParameter($source.Name)
        if ($null -eq $parameter) {
            & $Add 'BYL3020' "Parameter '$($source.Name)' is counted but not declared. Add: Parameter $($source.Name) -Type Array." $source.Location
        }
        elseif ($parameter.Type -ne 'Array') {
            & $Add 'BYL3101' "Count -Value (Param $($parameter.Name)) needs an Array parameter to count the members of (it is $($parameter.Type))." $source.Location
        }
    }

    $value = $Assertion.Value
    $operatorName = '-' + $Assertion.DslOperator
    if ($value -is [BylawParamLength]) {
        # A length is a whole number, like the count (ADR-0020).
        Test-BylawParamLength -Length $value -DslOperator $Assertion.DslOperator -Policy $Policy -Add $Add
        return
    }
    if ($value -is [BylawParamRef]) {
        $parameter = $Policy.FindParameter($value.Name)
        if ($null -eq $parameter) {
            & $Add 'BYL3020' "Parameter '$($value.Name)' is used but not declared. Add a Parameter $($value.Name) declaration." $value.Location
            return
        }
        $expected = if ($Assertion.DslOperator -eq 'BeIn') { 'Array' } else { 'Integer' }
        if ($parameter.Type -ne $expected) {
            & $Add 'BYL3100' "$count is a whole number, so $operatorName needs an $expected parameter (Parameter '$($parameter.Name)' is $($parameter.Type))." $value.Location
        }
        return
    }
    if ($value -isnot [BylawLiteral]) {
        # Arm, ResourceGroupTag or Current: only known when the policy is evaluated.
        return
    }
    $items = if ($Assertion.DslOperator -eq 'BeIn') { @($value.Value) } else { , $value.Value }
    foreach ($item in $items) {
        $isWholeNumber = ($item -is [int] -or $item -is [long]) -and $item -ge 0
        if (-not $isWholeNumber) {
            $what = if ($Assertion.DslOperator -eq 'BeIn') { 'a list of whole numbers' } else { 'a whole number' }
            & $Add 'BYL3100' "$count is a whole number, so $operatorName needs $what, e.g. $count | Must -BeGreaterThan 0." $Assertion.Location
            return
        }
    }
}

function Test-BylawParamLength {
    # Param Name -Length (ADR-0020): the parameter must be declared (BYL3020) and something Azure's
    # length() takes, an Array, String or Object (BYL3130). The length is a whole number, so as a
    # value it is compared with -Be or a comparison, and as a subject also with -BeIn (BYL3130).
    param(
        [Parameter(Mandatory)] [BylawParamLength] $Length,
        [Parameter(Mandatory)] [string] $DslOperator,
        [switch] $AsSubject,
        [Parameter(Mandatory)] [BylawPolicy] $Policy,
        [Parameter(Mandatory)] [scriptblock] $Add
    )

    $reference = $Length.Parameter
    $parameter = $Policy.FindParameter($reference.Name)
    if ($null -eq $parameter) {
        & $Add 'BYL3020' "Parameter '$($reference.Name)' is used but not declared. Add a Parameter $($reference.Name) -Type Array declaration." $Length.Location
        return
    }
    if ($parameter.Type -notin 'Array', 'String', 'Object') {
        & $Add 'BYL3130' "$Length needs an Array, String or Object parameter, which length() takes (Parameter '$($parameter.Name)' is $($parameter.Type))." $Length.Location
        return
    }
    $allowed = @('Be', 'BeGreaterThan', 'BeGreaterOrEqual', 'BeLessThan', 'BeLessOrEqual')
    if ($AsSubject) {
        $allowed += 'BeIn'
    }
    if ($DslOperator -notin $allowed) {
        & $Add 'BYL3130' "$Length is a whole number, so it is tested with -Be or a comparison, not -$DslOperator." $Length.Location
    }
}

function Test-BylawAssertionValue {
    # Per-operator value rules (ADR-0015) and parameter references.
    param(
        [Parameter(Mandatory)] [BylawAssertion] $Assertion,
        [Parameter(Mandatory)] [BylawPolicy] $Policy,
        [Parameter(Mandatory)] [scriptblock] $Add
    )

    $value = $Assertion.Value
    $location = $Assertion.Location
    $operatorName = '-' + $Assertion.DslOperator

    if ($Assertion.Subject -is [BylawCount]) {
        Test-BylawCountAssertion -Assertion $Assertion -Policy $Policy -Add $Add
        return
    }
    if ($Assertion.Subject -is [BylawParamLength]) {
        Test-BylawParamLength -Length $Assertion.Subject -DslOperator $Assertion.DslOperator -AsSubject -Policy $Policy -Add $Add
    }
    if ($value -is [BylawParamLength]) {
        Test-BylawParamLength -Length $value -DslOperator $Assertion.DslOperator -Policy $Policy -Add $Add
        return
    }
    if ($value -is [BylawParamRef]) {
        $parameter = $Policy.FindParameter($value.Name)
        if ($null -eq $parameter) {
            & $Add 'BYL3020' "Parameter '$($value.Name)' is used but not declared. Add a Parameter $($value.Name) declaration." $value.Location
            return
        }
        Test-BylawParameterOperator -Parameter $parameter -DslOperator $Assertion.DslOperator -Location $value.Location -Add $Add
        return
    }
    if ($value -is [BylawResourceGroupTag] -and $Assertion.DslOperator -eq 'BeIn') {
        & $Add 'BYL3017' '-BeIn needs a list, but ResourceGroupTag is a single value. Use -Be.' $location
        return
    }
    if ($value -isnot [BylawLiteral]) {
        return
    }

    $literal = $value.Value
    $isArray = $literal -is [System.Array]
    $dslOperator = $Assertion.DslOperator

    if ($dslOperator -eq 'Be' -and $isArray) {
        & $Add 'BYL3010' '-Be compares with a single value; use -BeIn for a list of values.' $location
    }

    if ($dslOperator -in 'BeLike', 'Match', 'MatchCase', 'ContainText', 'ContainKey') {
        if ($literal -isnot [string]) {
            & $Add 'BYL3014' "$operatorName needs a string value." $location
            return
        }
        if ($dslOperator -eq 'BeLike' -and ($literal.Length - $literal.Replace('*', '').Length) -gt 1) {
            & $Add 'BYL3011' "-BeLike pattern '$literal' has more than one '*'; Azure allows at most one wildcard." $location
        }
        if ($dslOperator -eq 'ContainText' -and $literal.Contains('*')) {
            & $Add 'BYL3012' "-ContainText value '$literal' contains '*', which contains looks for literally, not as a wildcard. Use -BeLike for a wildcard match." $location ([BylawSeverity]::Warning)
        }
        if ($dslOperator -in 'Match', 'MatchCase' -and $literal -match '\^|\$|\\d|\[|\(|\+') {
            & $Add 'BYL3013' "$operatorName pattern '$literal' looks like a regular expression. Azure match patterns are not regex: '#' is a digit, '?' a letter, '.' any character; everything else is literal." $location ([BylawSeverity]::Warning)
        }
    }

    if ($dslOperator -in 'BeGreaterThan', 'BeGreaterOrEqual', 'BeLessThan', 'BeLessOrEqual') {
        if ($isArray -or $literal -is [bool] -or $literal -is [System.Collections.IDictionary]) {
            & $Add 'BYL3016' "$operatorName needs a number, string or date string to compare with." $location
        }
    }
}

function Test-BylawTagParameter {
    # Parameters used by Tag, by ResourceGroupTag, and as the subject of a value condition must be
    # declared. One that holds a tag name must be a String (ADR-0020, ADR-0025).
    param(
        [Parameter(Mandatory)] [BylawAssertion] $Assertion,
        [Parameter(Mandatory)] [BylawPolicy] $Policy,
        [Parameter(Mandatory)] [scriptblock] $Add
    )

    $tagNames = [System.Collections.Generic.List[object]]::new()
    if ($null -ne $Assertion.Field -and $Assertion.Field.Kind -eq [BylawFieldKind]::Tag) {
        $tagNames.Add($Assertion.Field.TagName)
    }
    foreach ($value in $Assertion.Subject, $Assertion.Value) {
        if ($value -is [BylawResourceGroupTag]) {
            $tagNames.Add($value.TagName)
        }
    }
    foreach ($tagName in $tagNames) {
        if ($tagName -isnot [BylawParamRef]) {
            continue
        }
        $parameter = $Policy.FindParameter($tagName.Name)
        if ($null -eq $parameter) {
            & $Add 'BYL3020' "Parameter '$($tagName.Name)' is used as a tag name but not declared. Add: Parameter $($tagName.Name) -Type String." $tagName.Location
        }
        elseif ($parameter.Type -ne 'String') {
            & $Add 'BYL3034' "Parameter '$($parameter.Name)' holds a tag name, so it must be of type String (it is $($parameter.Type))." $tagName.Location
        }
    }

    $subject = $Assertion.Subject
    if ($subject -is [BylawParamRef] -and $null -eq $Policy.FindParameter($subject.Name)) {
        & $Add 'BYL3020' "Parameter '$($subject.Name)' is used but not declared. Add a Parameter $($subject.Name) declaration." $subject.Location
    }
}

function Test-BylawParameterOperator {
    # A parameter's type against the operator that uses it (ADR-0021).
    param(
        [Parameter(Mandatory)] [BylawParameter] $Parameter,
        [Parameter(Mandatory)] [string] $DslOperator,
        [BylawSourceLocation] $Location,
        [Parameter(Mandatory)] [scriptblock] $Add
    )

    $name = $Parameter.Name
    $type = $Parameter.Type
    $operatorName = '-' + $DslOperator
    $singleValue = @('Be', 'BeLike', 'Match', 'MatchCase', 'ContainText', 'ContainKey', 'BeGreaterThan', 'BeGreaterOrEqual', 'BeLessThan', 'BeLessOrEqual')
    $comparison = @('BeGreaterThan', 'BeGreaterOrEqual', 'BeLessThan', 'BeLessOrEqual')
    $text = @('BeLike', 'Match', 'MatchCase', 'ContainText')

    if ($DslOperator -eq 'BeIn') {
        if ($type -ne 'Array') {
            & $Add 'BYL3024' "-BeIn needs a list, but parameter '$name' is of type $type. Declare it with -Type Array, or use -Be." $Location
        }
        return
    }
    if ($type -eq 'Array' -and $DslOperator -in $singleValue) {
        $hint = if ($DslOperator -eq 'Be') { ' Use -BeIn to match any value in the list.' } else { '' }
        & $Add 'BYL3023' "$operatorName compares with a single value, but parameter '$name' is an Array.$hint" $Location
        return
    }
    if ($type -in 'Boolean', 'Object' -and $DslOperator -in $text) {
        & $Add 'BYL3025' "$operatorName needs a string, but parameter '$name' is of type $type." $Location
        return
    }
    if ($DslOperator -in $comparison -and $type -notin 'Integer', 'Float', 'String', 'DateTime') {
        & $Add 'BYL3026' "$operatorName needs a number, string or date, but parameter '$name' is of type $type." $Location
    }
}

function Test-BylawParameterValueType {
    # Whether a PowerShell value fits an Azure parameter type (ADR-0021).
    param([AllowNull()] [object] $Value, [Parameter(Mandatory)] [string] $Type)

    if ($null -eq $Value) {
        return $true
    }
    switch ($Type) {
        'String' { return $Value -is [string] }
        'Boolean' { return $Value -is [bool] }
        'Integer' { return $Value -is [int] -or $Value -is [long] }
        'Float' { return $Value -is [int] -or $Value -is [long] -or $Value -is [double] -or $Value -is [decimal] }
        'DateTime' {
            if ($Value -is [datetime]) {
                return $true
            }
            $parsed = [datetime]::MinValue
            return $Value -is [string] -and [datetime]::TryParse($Value, [cultureinfo]::InvariantCulture, [System.Globalization.DateTimeStyles]::RoundtripKind, [ref] $parsed)
        }
        'Object' { return $Value -is [System.Collections.IDictionary] }
        'Array' { return $Value -is [System.Collections.IEnumerable] -and $Value -isnot [string] -and $Value -isnot [System.Collections.IDictionary] }
    }
    $false
}

function Get-BylawUsedParameterName {
    # DSL names of the parameters a policy references: Param values and value-condition subjects in
    # assertions, tag names in Tag and ResourceGroupTag, the effect, and parameters('...') inside
    # Arm expressions (ADR-0021).
    param([Parameter(Mandatory)] [BylawPolicy] $Policy, [object[]] $Assertions = @(), [object[]] $RawStatements = @())

    $values = [System.Collections.Generic.List[object]]::new()
    foreach ($statement in $RawStatements) {
        foreach ($value in Get-BylawRawConditionValue -Condition $statement.Condition) {
            $values.Add($value)
        }
    }
    foreach ($assertion in $Assertions) {
        foreach ($value in $assertion.Value, $assertion.Subject) {
            if ($null -ne $value) {
                $values.Add($value)
            }
        }
        if ($assertion.Subject -is [BylawCount] -and $null -ne $assertion.Subject.ValueSource) {
            $values.Add($assertion.Subject.ValueSource)
        }
        if ($null -ne $assertion.Field -and $null -ne $assertion.Field.TagName) {
            $values.Add($assertion.Field.TagName)
        }
    }
    if ($null -ne $Policy.Effect -and $null -ne $Policy.Effect.Value) {
        $values.Add($Policy.Effect.Value)
    }
    if ($Policy.Effect -is [BylawIfNotExists]) {
        foreach ($value in $Policy.Effect.Name, $Policy.Effect.ResourceGroupName, $Policy.Effect.EvaluationDelay) {
            if ($null -ne $value) {
                $values.Add($value)
            }
        }
    }
    if ($Policy.Effect -is [BylawDeployIfNotExists] -and $null -ne $Policy.Effect.Deployment) {
        # Values passed to the template, and its location (ADR-0031).
        $deployment = $Policy.Effect.Deployment
        foreach ($value in @($deployment.Parameters.Values) + @($deployment.DeploymentLocation)) {
            # A Key Vault secret's parts (ADR-0043).
            $parts = if ($value -is [BylawKeyVaultSecret]) { @($value.VaultId, $value.SecretName, $value.SecretVersion) } else { @($value) }
            foreach ($part in $parts) {
                if ($null -ne $part) {
                    $values.Add($part)
                }
            }
        }
    }
    if ($Policy.Effect -is [BylawModify] -or $Policy.Effect -is [BylawAppend]) {
        foreach ($operation in $Policy.Effect.Operations) {
            foreach ($value in $operation.Value, $operation.Condition, $operation.Field.TagName) {
                if ($null -ne $value) {
                    $values.Add($value)
                }
            }
        }
    }
    if ($Policy.Effect -is [BylawKubernetes]) {
        # What a Kubernetes constraint applies to, and its values (ADR-0051).
        foreach ($value in @(Get-BylawKubernetesValue -Kubernetes $Policy.Effect)) {
            $values.Add($value)
        }
    }
    # ResourceGroupTag (Param X) uses X.
    foreach ($value in @($values)) {
        if ($value -is [BylawResourceGroupTag]) {
            $values.Add($value.TagName)
        }
    }

    $used = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($value in $values) {
        if ($value -is [BylawParamRef]) {
            $null = $used.Add($value.Name)
        }
        elseif ($value -is [BylawParamLength]) {
            $null = $used.Add($value.Parameter.Name)
        }
        elseif ($value -is [BylawExpr] -or $value -is [BylawLiteral]) {
            # An Arm expression, or an expression string inside a literal, such as a hashtable
            # that Modify or Append sets: Azure evaluates "[parameters('x')]" there too.
            $texts = if ($value -is [BylawExpr]) { @($value.Text) } else { @(Get-BylawLiteralExpressionText -Value $value.Value) }
            foreach ($text in $texts) {
                foreach ($parameter in $Policy.Parameters) {
                    $jsonName = Get-BylawParameterJsonName -Name $parameter.Name -JsonName $parameter.JsonName
                    if ($text -match ("parameters\(\s*'" + [regex]::Escape($jsonName) + "'\s*\)")) {
                        $null = $used.Add($parameter.Name)
                    }
                }
            }
        }
    }
    , $used
}

function Get-BylawLiteralExpressionText {
    # The strings in a literal, at any depth, that are ARM expressions: "[...]", not "[[...]".
    param([AllowNull()] [object] $Value)

    if ($Value -is [string]) {
        if ($Value.StartsWith('[') -and -not $Value.StartsWith('[[')) {
            $Value
        }
    }
    elseif ($Value -is [System.Collections.IDictionary]) {
        foreach ($item in $Value.Values) {
            Get-BylawLiteralExpressionText -Value $item
        }
    }
    elseif ($Value -is [System.Collections.IEnumerable]) {
        foreach ($item in $Value) {
            Get-BylawLiteralExpressionText -Value $item
        }
    }
}

function Get-BylawAssertion {
    # Every assertion in a resource scope, or in a list of Require blocks, in source order,
    # including inside Each and groups.
    param(
        [Parameter(Mandatory, ParameterSetName = 'Scope')] [BylawResourceScope] $Scope,
        [Parameter(Mandatory, ParameterSetName = 'Requirements')] [AllowEmptyCollection()] [object[]] $Requirements
    )

    $queue = [System.Collections.Generic.List[object]]::new()
    if ($PSCmdlet.ParameterSetName -eq 'Scope') {
        foreach ($applicability in $Scope.When) {
            $queue.AddRange($applicability.Children)
        }
        $Requirements = @($Scope.Requirements)
    }
    foreach ($requirement in $Requirements) {
        $queue.AddRange($requirement.Children)
    }
    $index = 0
    while ($index -lt $queue.Count) {
        $node = $queue[$index]
        $index++
        if ($node -is [BylawEach] -or $node -is [BylawConditionGroup]) {
            $queue.InsertRange($index, $node.Children)
            # The statements in an Each -Where (ADR-0049).
            if ($node -is [BylawEach] -and $null -ne $node.Where) {
                $queue.InsertRange($index, $node.Where.Children)
            }
        }
        elseif ($node -is [BylawAssertion]) {
            $node
            # The statements in a Count -Where (ADR-0032).
            if ($node.Subject -is [BylawCount]) {
                $queue.InsertRange($index, $node.Subject.Children)
            }
        }
    }
}

function Test-BylawValueIn {
    param([AllowNull()] [object] $Value, [object[]] $Values)

    foreach ($candidate in $Values) {
        if ($Value -is [string] -and $candidate -is [string]) {
            if ([string]::Equals($Value, $candidate, [System.StringComparison]::OrdinalIgnoreCase)) {
                return $true
            }
        }
        elseif ($Value -eq $candidate) {
            return $true
        }
    }
    $false
}

function Test-BylawRuleLimit {
    # Limits Azure enforces when the definition is created (definition-structure-policy-rule).
    [CmdletBinding()]
    [OutputType([BylawDiagnostic])]
    param([Parameter(Mandatory)] [BylawPolicy] $Policy)

    if ($null -eq $Policy.Rule -or $null -eq $Policy.Rule.If) {
        return
    }
    $stats = @{ Conditions = 0; Counts = @{}; ValueCounts = 0; Iterations = $null }
    Measure-BylawCondition -Condition $Policy.Rule.If -Stats $stats
    # Counts in the existence condition of AuditIfNotExists and DeployIfNotExists are part of the
    # rule too. Its conditions aren't in 'if', so they don't count towards BYL3051.
    if ($Policy.Effect -is [BylawIfNotExists] -and $null -ne $Policy.Effect.ExistenceCondition) {
        $ifConditions = $stats.Conditions
        Measure-BylawCondition -Condition $Policy.Effect.ExistenceCondition -Stats $stats
        $stats.Conditions = $ifConditions
    }

    if ($stats.Conditions -gt 4096) {
        [BylawDiagnostic]::new([BylawSeverity]::Error, 'BYL3051', "The compiled rule has $($stats.Conditions) condition expressions in 'if'; Azure allows at most 4096.", $Policy.Location)
    }
    # Learn: at most 10 value counts per rule, and 100 iterations, nested counts included (ADR-0032).
    if ($stats.ValueCounts -gt 10) {
        [BylawDiagnostic]::new([BylawSeverity]::Error, 'BYL3052', "The compiled rule has $($stats.ValueCounts) value counts (Count -Value); Azure allows at most 10 per rule.", $Policy.Location)
    }
    if ($null -ne $stats.Iterations) {
        [BylawDiagnostic]::new([BylawSeverity]::Error, 'BYL3053', "This value count iterates $($stats.Iterations.Count) times, nested counts included; Azure allows at most 100. Count a shorter list, or a parameter.", $stats.Iterations.Location)
    }
    foreach ($entry in $stats.Counts.GetEnumerator()) {
        if ($entry.Value.Count -gt 5) {
            [BylawDiagnostic]::new([BylawSeverity]::Error, 'BYL3050', "The compiled rule has $($entry.Value.Count) field count expressions on '$($entry.Key)'; Azure allows at most 5 per array. Combine the Each blocks for this array.", $entry.Value.Location)
        }
    }
    Test-BylawClientIpAddressEffect -Policy $Policy
}

# IP filtering, requestContext().clientIpAddress, in preview. Azure matches the expression as text,
# ignoring case, and rejects the definition (InvalidClientIpAddressExpression) unless its effect is
# one of these, or, for an effect parameter, every allowed value is one of these or Disabled.
# Measured 2026-12-02 (#121): a literal Disabled is rejected too.
$script:BylawClientIpAddressPattern = '(?i)requestContext\(\)\s*\.\s*clientIpAddress'
$script:BylawClientIpAddressEffects = @('Deny', 'DenyAction', 'AuditAction')

function Test-BylawUsesClientIpAddress {
    # Whether the compiled rule uses requestContext().clientIpAddress anywhere.
    [OutputType([bool])]
    param([Parameter(Mandatory)] [BylawPolicy] $Policy)

    if ($null -eq $Policy.Rule) {
        return $false
    }
    $json = ConvertTo-Json -InputObject (ConvertTo-BylawPolicyRuleObject -Policy $Policy) -Depth 100 -Compress
    $json -match $script:BylawClientIpAddressPattern
}

function Test-BylawClientIpAddressEffect {
    # BYL3054: IP filtering with an effect Azure doesn't allow it with (#121).
    [OutputType([BylawDiagnostic])]
    param([Parameter(Mandatory)] [BylawPolicy] $Policy)

    if (-not (Test-BylawUsesClientIpAddress -Policy $Policy)) {
        return
    }
    $keyword = Get-BylawEffectKeyword -Effect $Policy.Effect
    $allowed = @(Get-BylawAllowedEffect -Effect $Policy.Effect | Where-Object { $_ -in $script:BylawClientIpAddressEffects })
    $usable = if ($allowed) { "Use $($allowed -join ' or ')." } else { "A $keyword policy can't use it." }
    $prefix = 'The rule uses requestContext().clientIpAddress (IP filtering), which Azure allows only with the Deny, DenyAction or AuditAction effect'
    $value = $Policy.Effect.Value
    if ($value -is [BylawLiteral]) {
        $name = [string] $value.Value
        if (-not (Get-BylawCanonicalEffect -Effect $name -Supported $script:BylawClientIpAddressEffects)) {
            [BylawDiagnostic]::new([BylawSeverity]::Error, 'BYL3054', "$prefix, and the effect is '$name'. $usable", $Policy.Effect.Location)
        }
        return
    }
    if ($value -isnot [BylawParamRef]) {
        # An Arm effect: can't be known at build time.
        return
    }
    $parameter = $Policy.FindParameter($value.Name)
    if ($null -eq $parameter -or -not $parameter.AllowedValues) {
        # BYL3020 or BYL3032 already reports it.
        return
    }
    $bad = @($parameter.AllowedValues | Where-Object { -not (Get-BylawCanonicalEffect -Effect ([string] $_) -Supported ($script:BylawClientIpAddressEffects + 'Disabled')) })
    if ($bad) {
        $fix = if ($allowed) { "Allow only $(@($allowed) + 'Disabled' -join ', ')." } else { "A $keyword policy can't use it." }
        [BylawDiagnostic]::new([BylawSeverity]::Error, 'BYL3054', "$prefix, or a parameter that allows only those and Disabled. Effect parameter '$($parameter.Name)' allows $(($bad | ForEach-Object { "'$_'" }) -join ', '). $fix", $parameter.Location)
    }
}

function Measure-BylawCondition {
    # Counts conditions, field counts per array and value counts. Iterations is how many times the
    # enclosing value counts over literal lists run, multiplied; the first count over 100 is kept.
    param([Parameter(Mandatory)] [BylawCondition] $Condition, [Parameter(Mandatory)] [hashtable] $Stats, [int] $Iterations = 1)

    $Stats.Conditions++
    if ($Condition -is [BylawGroup]) {
        foreach ($child in $Condition.Children) {
            Measure-BylawCondition -Condition $child -Stats $Stats -Iterations $Iterations
        }
    }
    elseif ($Condition -is [BylawNot]) {
        Measure-BylawCondition -Condition $Condition.Child -Stats $Stats -Iterations $Iterations
    }
    elseif ($Condition -is [BylawCountCondition]) {
        if ($null -ne $Condition.Field) {
            $key = (Get-BylawFieldName -Field $Condition.Field).ToLowerInvariant()
            if (-not $Stats.Counts.ContainsKey($key)) {
                $Stats.Counts[$key] = @{ Count = 0; Location = $Condition.Location }
            }
            $Stats.Counts[$key].Count++
        }
        elseif ($null -ne $Condition.ValueSource) {
            $Stats.ValueCounts++
            if ($Condition.ValueSource -is [BylawLiteral]) {
                $Iterations *= @($Condition.ValueSource.Value).Count
                if ($Iterations -gt 100 -and $null -eq $Stats.Iterations) {
                    $Stats.Iterations = @{ Count = $Iterations; Location = $Condition.Location }
                }
            }
        }
        if ($null -ne $Condition.Where) {
            Measure-BylawCondition -Condition $Condition.Where -Stats $Stats -Iterations $Iterations
        }
    }
}
