# Validation of AuditIfNotExists and DeployIfNotExists (ADR-0030). Called by Invoke-BylawValidation
# after alias resolution. Assertions in the existence condition are checked with the rest.

$script:BylawSameResourceNames = @("[field('name')]", "[field('fullName')]")

function Test-BylawDeployment {
    # The values passed to the template match its parameters (ADR-0031): every name is a template
    # parameter (BYL3093), and every template parameter without a defaultValue is given (BYL3094).
    # Policy parameters used as values must be declared (BYL3020).
    param(
        [Parameter(Mandatory)] [BylawDeployment] $Deployment,
        [Parameter(Mandatory)] [BylawPolicy] $Policy,
        [Parameter(Mandatory)] [scriptblock] $Add
    )

    $source = if ($Deployment.TemplateFile) { "template file '$([System.IO.Path]::GetFileName($Deployment.TemplateFile))'" } else { 'template' }
    $declared = Get-BylawTemplateKey -Object $Deployment.Template -Key 'parameters'
    $templateParameters = if ($null -ne $declared -and $declared.Value -is [System.Collections.IDictionary]) { $declared.Value } else { [ordered]@{} }
    $names = @($templateParameters.PSBase.Keys | ForEach-Object { [string] $_ })

    foreach ($entry in $Deployment.Parameters.GetEnumerator()) {
        $match = $names | Where-Object { [string]::Equals($_, $entry.Key, [System.StringComparison]::OrdinalIgnoreCase) } | Select-Object -First 1
        if (-not $match) {
            $known = if ($names.Count -gt 0) { " Its parameters: $($names -join ', ')." } else { ' It has no parameters.' }
            & $Add 'BYL3093' "Deployment passes '$($entry.Key)', which is not a parameter of the $source.$known" $Deployment.Location
        }
        # A Key Vault secret's parts may be parameters too (ADR-0043).
        $values = if ($entry.Value -is [BylawKeyVaultSecret]) { @($entry.Value.VaultId, $entry.Value.SecretName, $entry.Value.SecretVersion) } else { @($entry.Value) }
        foreach ($value in $values) {
            if ($value -is [BylawParamRef] -and $null -eq $Policy.FindParameter($value.Name)) {
                & $Add 'BYL3020' "Parameter '$($value.Name)' is passed to the template but not declared. Add a Parameter $($value.Name) declaration." $value.Location
            }
        }
    }
    foreach ($name in $names) {
        $definition = $templateParameters[$name]
        $hasDefault = $definition -is [System.Collections.IDictionary] -and $null -ne (Get-BylawTemplateKey -Object $definition -Key 'defaultValue')
        $given = @($Deployment.Parameters.PSBase.Keys | Where-Object { [string]::Equals([string] $_, $name, [System.StringComparison]::OrdinalIgnoreCase) }).Count -gt 0
        if (-not $hasDefault -and -not $given) {
            & $Add 'BYL3094' "The $source requires parameter '$name', which has no defaultValue. Pass it: Deployment ... -Parameters @{ $name = ... }." $Deployment.Location
        }
    }
    if ($Deployment.DeploymentLocation -is [BylawParamRef] -and $null -eq $Policy.FindParameter($Deployment.DeploymentLocation.Name)) {
        & $Add 'BYL3020' "Parameter '$($Deployment.DeploymentLocation.Name)' is used in -Location but not declared. Add: Parameter $($Deployment.DeploymentLocation.Name) -Type String." $Deployment.DeploymentLocation.Location
    }
}

function Test-BylawEvaluationDelayParameter {
    # A parameter passed to -EvaluationDelay is a String whose default and allowed values are
    # evaluation delays, as a literal -EvaluationDelay must be (BYL3095).
    param(
        [AllowNull()] [BylawParameter] $Parameter,
        [BylawSourceLocation] $Location,
        [Parameter(Mandatory)] [scriptblock] $Add
    )

    if ($null -eq $Parameter) {
        return
    }
    if ($Parameter.Type -ne 'String') {
        & $Add 'BYL3095' "Parameter '$($Parameter.Name)' is used in -EvaluationDelay, so it must be a String, not $($Parameter.Type)." $Location
        return
    }
    $values = [System.Collections.Generic.List[object]]::new()
    foreach ($value in @($Parameter.AllowedValues)) {
        $values.Add($value)
    }
    if ($Parameter.HasDefault) {
        $values.Add($Parameter.DefaultValue)
    }
    $invalid = @($values | Where-Object { $_ -isnot [string] -or -not (Get-BylawEvaluationDelay -Value $_) } | Select-Object -Unique)
    if ($invalid.Count -gt 0) {
        & $Add 'BYL3095' "Parameter '$($Parameter.Name)' is used in -EvaluationDelay, but $(($invalid | ForEach-Object { "'$_'" }) -join ', ') isn't an evaluation delay. Use AfterProvisioning, AfterProvisioningSuccess, AfterProvisioningFailure, or an ISO 8601 duration from 0 to 360 minutes, e.g. PT30M." $Location
    }
}

function Test-BylawIfNotExistsEffect {
    param(
        [Parameter(Mandatory)] [BylawIfNotExists] $Effect,
        [Parameter(Mandatory)] [BylawPolicy] $Policy,
        [Parameter(Mandatory)] [scriptblock] $Add
    )

    $keyword = Get-BylawEffectKeyword -Effect $Effect
    foreach ($entry in @(@('Name', $Effect.Name), @('ResourceGroupName', $Effect.ResourceGroupName), @('EvaluationDelay', $Effect.EvaluationDelay))) {
        $value = $entry[1]
        if ($value -is [BylawParamRef] -and $null -eq $Policy.FindParameter($value.Name)) {
            & $Add 'BYL3020' "Parameter '$($value.Name)' is used in -$($entry[0]) but not declared. Add: Parameter $($value.Name) -Type String." $value.Location
        }
    }
    if ($Effect.EvaluationDelay -is [BylawParamRef]) {
        Test-BylawEvaluationDelayParameter -Parameter $Policy.FindParameter($Effect.EvaluationDelay.Name) -Location $Effect.EvaluationDelay.Location -Add $Add
    }

    if ($Effect -is [BylawAuditIfNotExists] -and $Effect.Roles.Count -gt 0) {
        & $Add 'BYL3096' "AuditIfNotExists -Role has no effect: Azure uses roles only to deploy or modify, and AuditIfNotExists does neither. Remove -Role, unless the definition must match one that has roleDefinitionIds." $Effect.Location ([BylawSeverity]::Information)
        Resolve-BylawEffectRole -Effect $Effect -Add $Add
    }
    if ($Effect -is [BylawDeployIfNotExists]) {
        Resolve-BylawEffectRole -Effect $Effect -Add $Add
        Test-BylawDeployment -Deployment $Effect.Deployment -Policy $Policy -Add $Add
    }

    # Every type of every Resource block: the checks below compare -Type with each (ADR-0055).
    $resourceTypes = @($Policy.ResourceTypes())
    if ($resourceTypes.Count -eq 0) {
        return
    }
    $relatedType = if ($Effect.ResolvedType) { $Effect.ResolvedType } else { $Effect.Type }

    # Learn: when the related type is the evaluated type, name is required and must be the
    # resource's own name. Azure accepts other names, and published policies such as the Azure
    # Landing Zones library use them, so this is a warning.
    if (@($resourceTypes | Where-Object { [string]::Equals($relatedType, $_, [System.StringComparison]::OrdinalIgnoreCase) }).Count -gt 0) {
        $name = $Effect.Name
        $isOwnName = $name -is [BylawExpr] -and @($script:BylawSameResourceNames | Where-Object { [string]::Equals($_, $name.Text.Trim(), [System.StringComparison]::OrdinalIgnoreCase) }).Count -gt 0
        if (-not $isOwnName) {
            & $Add 'BYL3090' "$keyword -Type is the Resource type, so Learn requires -Name to be the resource's own name: -Name (Arm `"[field('name')]`"), or (Arm `"[field('fullName')]`") for a child resource. Otherwise the existence check may find a different resource of the same type." $Effect.Location ([BylawSeverity]::Warning)
        }
        elseif ($keyword -eq 'AuditIfNotExists') {
            & $Add 'BYL3091' "AuditIfNotExists checks the resource itself. Learn suggests the Audit effect for this: Effect Audit, with the existence condition as a Require block." $Effect.Location ([BylawSeverity]::Information)
        }
        return
    }

    # Learn: resourceGroupName and existenceScope don't apply to a child of the evaluated resource.
    $resourceType = $resourceTypes | Where-Object { $relatedType.StartsWith("$_/", [System.StringComparison]::OrdinalIgnoreCase) } | Select-Object -First 1
    if ($resourceType) {
        foreach ($set in @(@('ResourceGroupName', ($null -ne $Effect.ResourceGroupName)), @('ExistenceScope', [bool] $Effect.ExistenceScope))) {
            if ($set[1]) {
                & $Add 'BYL3092' "-$($set[0]) has no effect: '$relatedType' is a child of '$resourceType', and Azure only looks for child resources under the evaluated resource." $Effect.Location ([BylawSeverity]::Warning)
            }
        }
    }
}
