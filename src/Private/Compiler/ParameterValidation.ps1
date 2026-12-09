# Validation of Parameter declarations and their values (ADR-0021), for policies and initiatives,
# and of which declared parameters a policy uses. The initiative member checks use the value
# checks too (ADR-0034).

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
        # A name that starts with an acronym, such as VMSku, emits as vMSku (ADR-0018).
        if (-not $parameter.JsonName -and $parameter.Name -cmatch '^[A-Z]{2}') {
            & $Add 'BYL3037' "Parameter '$($parameter.Name)' is emitted as '$jsonName', as only its first letter is lower-cased. To emit it exactly as written, set JsonName = '$($parameter.Name)'." $parameter.Location ([BylawSeverity]::Information)
        }
        if ($parameter.AllowedValues -and -not $isArray) {
            $wrong = @($parameter.AllowedValues | Where-Object { -not (Test-BylawParameterValueType -Value $_ -Type $parameter.Type) })
            if ($wrong.Count -gt 0) {
                & $Add 'BYL3028' "Parameter '$($parameter.Name)' is of type $($parameter.Type), but these allowed values are not: $(@($wrong | ForEach-Object { Format-BylawDiagnosticValue -Value $_ }) -join ', ')." $parameter.Location
            }
        }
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

function Format-BylawDiagnosticValue {
    # A value for a diagnostic message, as JSON on one line, so an empty array reads [] and a
    # string "x", rather than PowerShell's '' and x. Long values are cut at 120 characters.
    param([AllowNull()] [object] $Value)

    $json = try { ConvertTo-BylawJson -InputObject $Value } catch { $null }
    if ($null -eq $json) {
        return "$Value"
    }
    # The writer puts one item per line; strings escape their own line breaks, so only layout goes.
    $one = ($json.Trim() -replace '\n\s*', ' ') -replace '([\[{]) ', '$1' -replace ' ([\]}])', '$1'
    if ($one.Length -gt 120) { $one.Substring(0, 117) + '...' } else { $one }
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
        foreach ($value in @($deployment.Parameters.PSBase.Values) + @($deployment.DeploymentLocation)) {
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
        foreach ($item in $Value.PSBase.Values) {
            Get-BylawLiteralExpressionText -Value $item
        }
    }
    elseif ($Value -is [System.Collections.IEnumerable]) {
        foreach ($item in $Value) {
            Get-BylawLiteralExpressionText -Value $item
        }
    }
}
