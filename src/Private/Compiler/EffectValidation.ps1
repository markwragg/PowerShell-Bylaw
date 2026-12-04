# Validation of the effect: Effect's name or parameter, and an effect keyword's allowed effects
# (ADR-0017), and DenyAction. Modify, Append, AuditIfNotExists and DeployIfNotExists have files of
# their own.

$script:BylawLaterEffects = [ordered]@{
    Modify            = "Modify has its own block, which takes the place of Effect: Modify -Role 'Tag Contributor' { Tag Environment | AddOrReplace 'Production' } (ADR-0024)."
    Append            = 'Append has its own block, which takes the place of Effect: Append { Field supportsHttpsTrafficOnly | Add $true } (ADR-0029).'
    AuditIfNotExists  = "AuditIfNotExists has its own block, which takes the place of Effect: AuditIfNotExists 'Microsoft.Compute/virtualMachines/extensions' { Require ... } (ADR-0030)."
    DeployIfNotExists = "DeployIfNotExists has its own block, which takes the place of Effect: DeployIfNotExists '...' -Role 'Contributor' { Require ...; Deployment -TemplateFile ./template.json } (ADR-0030, ADR-0031)."
    DenyAction        = 'DenyAction has its own keyword, which takes the place of Effect: DenyAction Delete (ADR-0017).'
    Manual            = 'Manual has its own keyword, which takes the place of Effect: Manual -DefaultState Unknown (ADR-0017).'
    AddToNetworkGroup = "AddToNetworkGroup has its own keyword, which takes the place of Effect, with Mode = 'Microsoft.Network.Data': AddToNetworkGroup -NetworkGroupId '/subscriptions/.../networkGroups/ng-production' (ADR-0056)."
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

function Test-BylawKeywordEffectName {
    # An allowed value of the effect parameter of a keyword in place of Effect: Modify, Audit or
    # Disabled for Modify (ADR-0024, BYL3062); the keyword's effect or Disabled for the others
    # (ADR-0017, BYL3072). Audit and Deny read nothing from details, so Azure accepts them on any
    # policy and applies them to whatever matches the if: a warning, BYL3076.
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
    # Kubernetes takes Audit and Deny itself, with a template, and Mode = 'Microsoft.Network.Data'
    # allows neither (ADR-0056), so for those any other value is an error.
    $effect = if ($Keyword -notin 'Kubernetes', 'AddToNetworkGroup') { Get-BylawCanonicalEffect -Effect $Name -Supported 'Audit', 'Deny' }
    if ($effect) {
        $verb = if ($effect -eq 'Audit') { 'audits' } else { 'denies' }
        & $Add 'BYL3076' "Effect parameter '$($Parameter.Name)' of $article $Keyword policy allows '$effect', which ignores the $Keyword details: an assignment that chooses it $verb every resource that matches the policy rule's if. Remove '$effect' from -AllowedValues unless that is intended." $Parameter.Location ([BylawSeverity]::Warning)
        return
    }
    $code = if ($Keyword -eq 'Modify') { 'BYL3062' } else { 'BYL3072' }
    & $Add $code "Effect parameter '$($Parameter.Name)' of $article $Keyword policy allows '$Name'. Allowed values: $($Allowed -join ', ')." $Parameter.Location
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
    # Each type of each Resource block (ADR-0055).
    foreach ($scope in $Policy.ResourceScopes()) {
        $exempt = @($scope.AllTypes() | Where-Object { $script:BylawDenyActionExemptTypes -contains $_ })
        foreach ($type in $exempt) {
            $effectOn = if (@($Policy.ResourceTypes()).Count -gt 1) { 'so the policy has no effect on it' } else { 'so this policy has no effect' }
            & $Add 'BYL3074' "DenyAction never applies to $type, $effectOn." $scope.Location ([BylawSeverity]::Warning)
        }
    }
}
