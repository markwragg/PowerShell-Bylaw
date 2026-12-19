# Pester assertions for policy behaviour tests (ADR-0038): Should -BeCompliantWith, -ViolatePolicy,
# -NotApplyTo and -BeRemediatedBy (ADR-0069), registered with Pester's Add-ShouldOperator when Bylaw is imported and Pester 5
# or later is loaded. Bylaw doesn't need Pester: without it, nothing is registered, and
# Test-BylawCompliance works on its own.
#
# An inconclusive result fails every assertion, with or without -Not, naming what the evaluator
# couldn't evaluate: a wrong "compliant" is worse than no answer, and a skipped test is easy to miss.

function Format-BylawComplianceFailure {
    # A failed assertion's message: what was expected, what the evaluator found and why, and the
    # trace.
    [OutputType([string])]
    param([Parameter(Mandatory)] [psobject] $Result, [Parameter(Mandatory)] [string] $Expected, [AllowNull()] [string] $Because)

    $resource = if ($Result.Resource) { "'$($Result.Resource)'" } else { 'the resource' }
    $because = if ($Because) { ", because $($Because.TrimStart())" } else { '' }
    $lines = [System.Collections.Generic.List[string]]::new()
    if ($Result.Result -eq 'Inconclusive') {
        $lines.Add("Expected $resource $Expected '$($Result.Policy)'$because, but the evaluator couldn't decide: $($Result.Reason)")
        $lines.Add('An inconclusive result fails the assertion. To expect one, check (Test-BylawCompliance ...).Result instead.')
    }
    else {
        $lines.Add("Expected $resource $Expected '$($Result.Policy)'$because, but it is $($Result.Result). $($Result.Reason)")
    }
    if ($Result.Summary) {
        $lines.Add('Rule:')
        foreach ($line in $Result.Summary -split '\r?\n') {
            $lines.Add("  $line")
        }
    }
    if ($Result.Trace.Count) {
        $lines.Add('Trace:')
        foreach ($entry in $Result.Trace) {
            $lines.Add("  $entry")
        }
    }
    $lines -join [System.Environment]::NewLine
}

function Test-BylawShouldCompliance {
    # One assertion: whether Test-BylawCompliance's result is the one expected, or with -Negate
    # isn't, and never when it is Inconclusive. Returns what Pester's Add-ShouldOperator expects.
    param(
        [Parameter(Mandatory)] [ValidateSet('Compliant', 'NonCompliant', 'NotApplicable')] [string] $Expected,
        [AllowNull()] [object] $ActualValue,
        [AllowNull()] [object] $Policy,
        [AllowNull()] [object] $Parameters,
        [AllowNull()] [object] $Related,
        [AllowNull()] [object] $ResourceGroup,
        [AllowNull()] [object] $Subscription,
        [AllowNull()] [object] $AliasCachePath,
        [AllowNull()] [object] $RequestContext,
        [switch] $Negate,
        [AllowNull()] [string] $Because
    )

    $fail = { param($Message) [pscustomobject]@{ Succeeded = $false; FailureMessage = $Message } }
    if ($null -eq $Policy) {
        return (& $fail 'Give the policy to test against, such as Should -BeCompliantWith $policy, where $policy = Build-Bylaw <file> -PassThru.')
    }
    $arguments = @{ Policy = $Policy; Resource = $ActualValue; ErrorAction = 'Stop' }
    if ($null -ne $Parameters) { $arguments.Parameters = $Parameters }
    if ($null -ne $Related) { $arguments.Related = [object[]] @($Related) }
    if ($null -ne $ResourceGroup) { $arguments.ResourceGroup = $ResourceGroup }
    if ($null -ne $Subscription) { $arguments.Subscription = $Subscription }
    if ($AliasCachePath) { $arguments.AliasCachePath = [string] $AliasCachePath }
    if ($null -ne $RequestContext) { $arguments.RequestContext = $RequestContext }
    try {
        # One result for each resource: several piped to Should come as one list.
        $results = @(Test-BylawCompliance @arguments)
    }
    catch {
        return (& $fail "Test-BylawCompliance failed: $($_.Exception.Message)")
    }

    $phrase = switch ($Expected) {
        'Compliant' { if ($Negate) { 'not to comply with' } else { 'to comply with' } }
        'NonCompliant' { if ($Negate) { 'not to violate' } else { 'to violate' } }
        'NotApplicable' { if ($Negate) { 'to be in the scope of' } else { 'not to be in the scope of' } }
    }
    if ($results.Count -eq 0) {
        return (& $fail 'Give a resource to test, such as $resource | Should -BeCompliantWith $policy.')
    }
    # Every resource has to meet the expectation, and the first that doesn't is reported.
    foreach ($result in $results) {
        if ($result.Result -eq 'Inconclusive' -or -not (($result.Result -eq $Expected) -xor [bool] $Negate)) {
            return (& $fail (Format-BylawComplianceFailure -Result $result -Expected $phrase -Because $Because))
        }
    }
    [pscustomobject]@{ Succeeded = $true; FailureMessage = $null }
}

function Test-BylawShouldRemediation {
    # Should -BeRemediatedBy (ADR-0069): the resource violates a Modify or Append policy, and the
    # copy with its operations applied complies with the same policy and arguments; with -Negate,
    # the copy still violates it. Anything else fails, with the operations and both traces.
    param(
        [AllowNull()] [object] $ActualValue,
        [AllowNull()] [object] $Policy,
        [AllowNull()] [object] $Parameters,
        [AllowNull()] [object] $ResourceGroup,
        [AllowNull()] [object] $Subscription,
        [AllowNull()] [object] $AliasCachePath,
        [AllowNull()] [object] $RequestContext,
        [switch] $Negate,
        [AllowNull()] [string] $Because
    )

    $fail = { param($Message) [pscustomobject]@{ Succeeded = $false; FailureMessage = $Message } }
    if ($null -eq $Policy) {
        return (& $fail 'Give the policy to test against, such as Should -BeRemediatedBy $policy, where $policy = Build-Bylaw <file> -PassThru.')
    }
    $arguments = @{ Policy = $Policy; ErrorAction = 'Stop' }
    if ($null -ne $Parameters) { $arguments.Parameters = $Parameters }
    if ($null -ne $ResourceGroup) { $arguments.ResourceGroup = $ResourceGroup }
    if ($null -ne $Subscription) { $arguments.Subscription = $Subscription }
    if ($AliasCachePath) { $arguments.AliasCachePath = [string] $AliasCachePath }
    if ($null -ne $RequestContext) { $arguments.RequestContext = $RequestContext }
    try {
        $results = @(Test-BylawCompliance @arguments -Resource $ActualValue)
    }
    catch {
        return (& $fail "Test-BylawCompliance failed: $($_.Exception.Message)")
    }
    if ($results.Count -eq 0) {
        return (& $fail 'Give a resource to test, such as $resource | Should -BeRemediatedBy $policy.')
    }
    $phrase = if ($Negate) { 'not to be fixed by remediating it with' } else { 'to be fixed by remediating it with' }
    $because = if ($Because) { ", because $($Because.TrimStart())" } else { '' }
    $nl = [System.Environment]::NewLine
    $listOperations = {
        param($Result)
        if (@($Result.Operations).Count) {
            $lines = @('', 'Operations:') + @($Result.Operations | ForEach-Object { "  $_" })
            $lines -join $nl
        }
    }
    foreach ($result in $results) {
        $resource = if ($result.Resource) { "'$($result.Resource)'" } else { 'the resource' }
        if ($result.Result -ne 'NonCompliant') {
            if ($result.Result -eq 'Inconclusive') {
                return (& $fail (Format-BylawComplianceFailure -Result $result -Expected $phrase -Because $Because))
            }
            return (& $fail ("Expected $resource $phrase '$($result.Policy)'$because, but it is $($result.Result), so there is nothing to remediate. $($result.Reason)"))
        }
        if ($result.Effect -notin 'Modify', 'Append') {
            return (& $fail ("Expected $resource $phrase '$($result.Policy)'$because, but its effect is $($result.Effect), which doesn't change the resource. Only Modify and Append do."))
        }
        if ($null -eq $result.Remediated) {
            $problem = @($result.Operations | Where-Object { $_.State -in 'Unknown', 'Denied' }) | Select-Object -First 1
            $why = if ($problem -and $problem.State -eq 'Denied') { "Azure would deny the request: $($problem.Reason)" } elseif ($problem) { "the evaluator couldn't apply $($problem.Path), $($problem.Operation): $($problem.Reason)" } else { 'the evaluator couldn''t apply its operations.' }
            return (& $fail ("Expected $resource $phrase '$($result.Policy)'$because, but $why" + (& $listOperations $result)))
        }
        try {
            $after = @(Test-BylawCompliance @arguments -Resource $result.Remediated)[0]
        }
        catch {
            return (& $fail "Test-BylawCompliance failed on the remediated copy: $($_.Exception.Message)")
        }
        $expected = if ($Negate) { 'NonCompliant' } else { 'Compliant' }
        if ($after.Result -ne $expected) {
            $state = if ($after.Result -eq 'Inconclusive') { "the evaluator couldn't decide whether the remediated copy complies: $($after.Reason)" } else { "the remediated copy is $($after.Result). $($after.Reason)" }
            $lines = [System.Collections.Generic.List[string]]::new()
            $lines.Add("Expected $resource $phrase '$($result.Policy)'$because, but $state")
            $operations = & $listOperations $result
            if ($operations) { $lines.Add($operations.TrimStart()) }
            if (@($after.Trace).Count) {
                $lines.Add('Trace of the remediated copy:')
                foreach ($entry in $after.Trace) { $lines.Add("  $entry") }
            }
            if (@($result.Trace).Count) {
                $lines.Add('Trace of the resource:')
                foreach ($entry in $result.Trace) { $lines.Add("  $entry") }
            }
            return (& $fail ($lines -join $nl))
        }
    }
    [pscustomobject]@{ Succeeded = $true; FailureMessage = $null }
}

# The operators' functions. Pester makes each parameter after ActualValue a parameter of Should, in
# order, so the policy, given after the operator, binds to ExpectedValue.

function Test-BylawShouldBeCompliantWith {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter', 'CallerSessionState', Justification = 'Pester passes it to every operator.')]
    param($ActualValue, $ExpectedValue, $Parameters, $Related, $ResourceGroup, $Subscription, $AliasCachePath, $RequestContext, [switch] $Negate, [string] $Because, $CallerSessionState)
    Test-BylawShouldCompliance -Expected Compliant -ActualValue $ActualValue -Policy $ExpectedValue -Parameters $Parameters -Related $Related -ResourceGroup $ResourceGroup -Subscription $Subscription -AliasCachePath $AliasCachePath -RequestContext $RequestContext -Negate:$Negate -Because $Because
}

function Test-BylawShouldViolatePolicy {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter', 'CallerSessionState', Justification = 'Pester passes it to every operator.')]
    param($ActualValue, $ExpectedValue, $Parameters, $Related, $ResourceGroup, $Subscription, $AliasCachePath, $RequestContext, [switch] $Negate, [string] $Because, $CallerSessionState)
    Test-BylawShouldCompliance -Expected NonCompliant -ActualValue $ActualValue -Policy $ExpectedValue -Parameters $Parameters -Related $Related -ResourceGroup $ResourceGroup -Subscription $Subscription -AliasCachePath $AliasCachePath -RequestContext $RequestContext -Negate:$Negate -Because $Because
}

function Test-BylawShouldNotApplyTo {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter', 'CallerSessionState', Justification = 'Pester passes it to every operator.')]
    param($ActualValue, $ExpectedValue, $Parameters, $Related, $ResourceGroup, $Subscription, $AliasCachePath, $RequestContext, [switch] $Negate, [string] $Because, $CallerSessionState)
    Test-BylawShouldCompliance -Expected NotApplicable -ActualValue $ActualValue -Policy $ExpectedValue -Parameters $Parameters -Related $Related -ResourceGroup $ResourceGroup -Subscription $Subscription -AliasCachePath $AliasCachePath -RequestContext $RequestContext -Negate:$Negate -Because $Because
}

function Test-BylawShouldBeRemediatedBy {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter', 'CallerSessionState', Justification = 'Pester passes it to every operator.')]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter', 'Related', Justification = 'The same parameters as the other operators; Modify and Append have no related resources.')]
    param($ActualValue, $ExpectedValue, $Parameters, $Related, $ResourceGroup, $Subscription, $AliasCachePath, $RequestContext, [switch] $Negate, [string] $Because, $CallerSessionState)
    Test-BylawShouldRemediation -ActualValue $ActualValue -Policy $ExpectedValue -Parameters $Parameters -ResourceGroup $ResourceGroup -Subscription $Subscription -AliasCachePath $AliasCachePath -RequestContext $RequestContext -Negate:$Negate -Because $Because
}

function Register-BylawShouldOperator {
    # Adds the operators to Pester, when Pester 5 or later is loaded. An import with the same
    # operators again is ignored by Pester; one whose operators changed can't replace the earlier
    # ones in the same session, so it says so.
    [CmdletBinding()]
    param()

    $pester = Get-Module -Name Pester | Sort-Object -Property Version -Descending | Select-Object -First 1
    if (-not $pester -or $pester.Version.Major -lt 5) {
        return
    }
    $operators = [ordered]@{
        BeCompliantWith = ${function:Test-BylawShouldBeCompliantWith}
        ViolatePolicy   = ${function:Test-BylawShouldViolatePolicy}
        NotApplyTo      = ${function:Test-BylawShouldNotApplyTo}
        BeRemediatedBy  = ${function:Test-BylawShouldBeRemediatedBy}
    }
    foreach ($name in $operators.PSBase.Keys) {
        try {
            Pester\Add-ShouldOperator -Name $name -Test $operators[$name]
        }
        catch {
            Write-Warning "Bylaw couldn't add Should -$name to Pester: $($_.Exception.Message) Start a new session to use this version's assertions."
        }
    }
}
