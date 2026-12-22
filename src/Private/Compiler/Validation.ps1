# Validation pass (ADR-0010, ADR-0015, ADR-0016, ADR-0017, plus Azure limits).
#
# Invoke-BylawValidation checks the DSL layer after alias resolution, calling the checks for each
# part of a policy, which are in the files beside it: PropertyValidation.ps1, ParameterValidation.ps1,
# AssertionValidation.ps1 and EffectValidation.ps1, then KubernetesValidation.ps1,
# ModifyValidation.ps1, AppendValidation.ps1 and IfNotExistsValidation.ps1 for the effects with
# rules of their own. Test-BylawRuleLimit, in RuleLimits.ps1, checks the compiled rule afterwards.

function Invoke-BylawValidation {
    [CmdletBinding()]
    [OutputType([BylawDiagnostic])]
    param(
        [Parameter(Mandatory)] [BylawPolicy] $Policy,
        # For the Modifiable check of Modify operations (ADR-0024), and alias data types (#78).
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
    Test-BylawNetworkDataPolicy -Policy $Policy -Add $add

    $scope = $Policy.Resource
    # Every Resource block's (ADR-0055).
    $scopes = @($Policy.ResourceScopes())
    $assertions = @(foreach ($one in $scopes) { Get-BylawAssertion -Scope $one })
    # Assertions in an existence condition describe the related resource (ADR-0030).
    $relatedAssertions = if ($Policy.Effect -is [BylawIfNotExists]) { @(Get-BylawAssertion -Requirements $Policy.Effect.Requirements) } else { @() }
    # Condition statements (ADR-0040) use parameters too.
    $rawStatements = @(foreach ($one in $scopes) { Get-BylawRawStatement -Scope $one }) + @(if ($Policy.Effect -is [BylawIfNotExists]) { Get-BylawRawStatement -Requirements @($Policy.Effect.Requirements) })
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
            Test-BylawAliasDataType -Assertion $assertion -Snapshot $Snapshot -Add $add
        }
        foreach ($statement in $rawStatements) {
            Test-BylawRawConditionParameter -Statement $statement -Policy $Policy -Add $add
        }
        Test-BylawCallerPolicy -Policy $Policy -Assertions $assertions -RelatedAssertions $relatedAssertions -Add $add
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
        $selectsOnly = $Policy.Effect -is [BylawDenyAction] -or $Policy.Effect -is [BylawManual] -or $Policy.Effect -is [BylawIfNotExists] -or $Policy.Effect -is [BylawKubernetes] -or $Policy.Effect -is [BylawAddToNetworkGroup]
        foreach ($one in $scopes) {
            if ($one.Requirements.Count -eq 0 -and -not $selectsOnly -and -not ($one.IsAnyType() -and $one.When.Count -eq 0)) {
                $message = if ($scopes.Count -gt 1) {
                    "This Resource block of policy '$($Policy.Name)' has no Require block, so every resource that matches its type and When conditions is non-compliant."
                }
                else {
                    "Policy '$($Policy.Name)' has no Require block, so every resource that matches the type and When conditions is non-compliant."
                }
                if ($one.When.Count -gt 0) {
                    $message += " When isn't inverted: it describes the resources to flag, not the compliant ones."
                }
                & $add 'BYL3041' $message $one.Location ([BylawSeverity]::Warning)
            }
            if ($one.IsAnyType() -and $one.When.Count -eq 0 -and $one.Requirements.Count -eq 0) {
                & $add 'BYL3042' "Policy '$($Policy.Name)' has no conditions at all: Resource * with no When or Require would match every resource." $one.Location
            }
        }
        Test-BylawRepeatedResource -Policy $Policy -Add $add

        $mode = if ($Policy.Properties -and $Policy.Properties.Mode) { $Policy.Properties.Mode } else { 'All' }
        if ($mode -eq 'All') {
            # Not in a Resource block on resource groups or subscriptions alone, which only Mode All
            # evaluates (ADR-0016).
            $indexable = @(foreach ($one in $scopes) {
                    if (-not (Test-BylawIndexedExcludedScope -Scope $one)) { Get-BylawAssertion -Scope $one }
                })
            $tagOrLocation = $indexable | Where-Object {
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
            foreach ($one in $scopes) {
                Test-BylawIndexedModeType -Scope $one -Add $add -OneOfSeveral:($scopes.Count -gt 1)
            }
        }
    }

    $diagnostics
}

function Test-BylawRepeatedResource {
    # Two Resource blocks with the same types and the same block are one branch twice: harmless,
    # since Azure evaluates each, but likely a copy that was meant to change (BYL3167, ADR-0055).
    param([Parameter(Mandatory)] [BylawPolicy] $Policy, [Parameter(Mandatory)] [scriptblock] $Add)

    $seen = @{}
    foreach ($scope in $Policy.ResourceScopes()) {
        $types = (@($scope.AllTypes() | ForEach-Object { $_.ToLowerInvariant() } | Sort-Object) -join ',')
        $key = "$types|$($scope.BodyText)"
        if ($seen.ContainsKey($key)) {
            & $Add 'BYL3167' "This Resource block is the same as the one at line $($seen[$key].Line), so it adds nothing to the rule. Remove it, or change what it checks." $scope.Location ([BylawSeverity]::Warning)
            continue
        }
        $seen[$key] = $scope.Location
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
