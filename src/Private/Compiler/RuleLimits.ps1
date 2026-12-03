# Checks of the compiled rule against what Azure rejects when a definition is created: its limits
# on a rule's size and counts, and IP filtering with an effect that doesn't allow it.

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

# IP filtering, requestContext().clientIpAddress, in preview. Azure matches the expression as text,
# ignoring case, and rejects the definition (InvalidClientIpAddressExpression) unless its effect is
# one of these, or, for an effect parameter, every allowed value is one of these or Disabled.
# Measured in a sandbox: a literal Disabled is rejected too (ADR-0017).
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
    # BYL3054: IP filtering with an effect Azure doesn't allow it with (ADR-0017).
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
