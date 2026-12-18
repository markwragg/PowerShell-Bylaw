function Test-BylawCompliance {
    <#
    .SYNOPSIS
        Evaluates a policy against an example resource: whether it applies, and whether the resource
        complies.

    .DESCRIPTION
        Tests what a policy does, without Azure (ADR-0038). Give it a policy, such as the result of
        Build-Bylaw -PassThru, and a resource in the shape Azure Resource Manager returns, as
        Get-AzResource -ExpandProperties and the portal's JSON view show it: type, name, location,
        tags, kind and properties.

        It returns one result for each resource:

        - Result: Compliant, NonCompliant, NotApplicable or Inconclusive.
        - Applies: whether the policy applies to the resource, or $null when that couldn't be
          decided.
        - Effect: the policy's effect, with its parameter's value.
        - Reason: why the result is what it is.
        - Summary: the policy rule in plain English, as an outline of its if and then its effect,
          with the value used for each parameter it reads. It describes the rule, not the
          resource: the trace says what each condition read.
        - Trace: each condition, with where it is in the rule, the value it read and its result.
        - Remediated: for a Modify or Append policy that acts on the resource, a copy of it with the
          operations applied, as Azure would change the request (ADR-0069). $null otherwise, and
          when an operation is Unknown or Denied.
        - Operations: each operation of a Modify or Append policy that acts, with where it is in the
          rule, the value it resolved to, its state and a reason. The state is:
          - Applied: it changed the copy.
          - Skipped: its condition is false, the field already has the value, there is nothing to
            remove, or another operation conflicts and the policy's conflictEffect is audit, so
            Azure applies none of them.
          - Denied: Azure rejects the request. An Append would change a field that has another
            value, or an add would and the policy's conflictEffect is deny, the default.
          - Unknown: neither Microsoft Learn nor a sandbox recording says what Azure does, or Azure
            refuses the definition, such as a conflictEffect of disabled.

        Whether a policy applies follows Azure's rules. For AuditIfNotExists and DeployIfNotExists,
        the whole if decides. For every other effect, only the if's type, name and kind conditions
        decide, so a resource of another type doesn't apply. A Disabled policy applies to nothing.

        A NonCompliant result means the if condition is true. For Deny, Azure denies the request
        that would make the resource so. For Audit, it reports the resource. For Modify and Append,
        Azure would remediate it, and Remediated shows the result: test it against the same policy
        with Should -BeRemediatedBy. Values and conditions are read from the resource as it was.
        Where Microsoft Learn is silent, the evaluator does what Azure was measured to do in a
        sandbox: an add on a field that has another value conflicts, and the policy's
        conflictEffect decides the request. A case neither Learn nor the recording decides is
        Unknown, and Remediated is then $null. For DenyAction, Azure denies a request to delete
        the resource, and reports it as protected.

        Inconclusive means the evaluator can't say what Azure would. Some examples:
        - an ARM function it doesn't cover yet;
        - an alias with no known path;
        - requestContext() without -RequestContext;
        - values Azure would compare with an error;
        - a parameter with no value;
        - related resources it can't evaluate the existence condition on.
        Reason names what couldn't be evaluated. It never guesses.

        In a Pester test, Should -BeCompliantWith, Should -ViolatePolicy and Should -NotApplyTo do
        the same, and show the trace when they fail. Should -BeRemediatedBy passes when the
        resource violates a Modify or Append policy and its remediated copy complies with it.
        They're added when Bylaw is imported and Pester 5 or later is already loaded, as it is in
        a test file. An Inconclusive result fails each of them.

    .PARAMETER Policy
        The policy: a Build-Bylaw -PassThru result, policy JSON as text, the path of a policy JSON
        file, or a hashtable. One policy. Use Where-Object to pick one from a build's results.

    .PARAMETER Resource
        The example resource: a hashtable, an object such as ConvertFrom-Json gives, JSON text, or an
        object from Get-AzResource -ExpandProperties, whose names are ARM's. Without -ExpandProperties
        it has no properties, and a warning says so. Objects with names of their own, such as
        Get-AzStorageAccount's, aren't in ARM's shape, so they are refused: get the same resource with
        Get-AzResource -ResourceId $account.Id -ExpandProperties. Give several as a list, or pipe them:
        there is one result for each.

    .PARAMETER Parameters
        The values an assignment would give the policy's parameters. A parameter not given takes
        its default value.

    .PARAMETER Related
        For AuditIfNotExists and DeployIfNotExists: the resources that exist beside the example
        resource, in the same shape, such as its diagnostic settings or extensions. The evaluator
        picks those Azure would look at: of then.details.type, under the resource for a child type,
        and otherwise in its resource group or subscription, which it checks when both have an id,
        and with then.details.name. The resource complies when one of them satisfies the existence
        condition, or, without one, when one exists. Give -Related @() for a resource with none.
        Without -Related, the result for an IfNotExists policy that applies is Inconclusive.

    .PARAMETER ResourceGroup
        The resource group, for resourceGroup(): a hashtable such as
        @{ name = 'rg'; location = 'westeurope'; tags = @{} }.

    .PARAMETER Subscription
        The subscription, for subscription(): a hashtable such as
        @{ subscriptionId = '...'; displayName = '...' }.

    .PARAMETER RequestContext
        The request, for requestContext(), which a policy reads to test who makes a request or
        from where, as Caller does (ADR-0044): a hashtable such as
        @{ identity = @{ idtyp = 'app'; appid = '<application ID>' }; clientIpAddress = '203.0.113.5' }.
        identity holds the claims of the caller's token, by their names. A claim the identity
        doesn't have is missing, as in a token without it: a policy that reads one without a
        contains() guard is Inconclusive, since Azure fails its evaluation, which denies. Without
        -RequestContext, a policy that reads requestContext() is Inconclusive.

    .PARAMETER AliasCachePath
        The alias snapshot whose paths to read fields with, such as one Update-BylawAliasCache
        wrote, which has its paths beside it. Without it, the snapshot is the one a build uses:
        aliasCache in bylaw.json, then the alias cache at ~/.bylaw/aliases.json, then the bundled
        snapshot. bylaw.json is looked for above the .bylaw.ps1 file a Build-Bylaw result came from,
        or above a policy JSON file, and otherwise above the current folder.

    .EXAMPLE
        $policy = Build-Bylaw ./policies/storage-tls.bylaw.ps1 -PassThru
        Test-BylawCompliance -Policy $policy -Resource @{
            type       = 'Microsoft.Storage/storageAccounts'
            name       = 'st1'
            properties = @{ minimumTlsVersion = 'TLS1_0' }
        }

    .EXAMPLE
        $nsg | Should -ViolatePolicy $policy

        In a Pester test: passes when the policy finds the resource non-compliant, and otherwise
        fails, showing the trace.

    .EXAMPLE
        Get-AzResource -ResourceGroupName rg -ExpandProperties | ConvertTo-Json -Depth 20 | ConvertFrom-Json |
            Test-BylawCompliance -Policy ./out/storage-tls.json

        Evaluates real resources, copied from Azure, against a compiled policy.
    #>
    [CmdletBinding()]
    [OutputType('Bylaw.ComplianceResult')]
    param(
        [Parameter(Mandatory, Position = 0)]
        [object] $Policy,

        [Parameter(Mandatory, Position = 1, ValueFromPipeline)]
        [AllowNull()]
        [object[]] $Resource,

        [System.Collections.IDictionary] $Parameters,

        [AllowEmptyCollection()]
        [object[]] $Related,

        [object] $ResourceGroup,

        [object] $Subscription,

        [object] $RequestContext,

        [string] $AliasCachePath
    )

    begin {
        try {
            $definition = ConvertTo-BylawEvaluatorPolicy -Policy $Policy
            $values = Get-BylawEvaluatorParameterValue -Definitions $definition.Parameters -Values $Parameters
        }
        catch [System.ArgumentException] {
            $PSCmdlet.ThrowTerminatingError((New-BylawErrorRecord -Message $_.Exception.Message -Id 'BylawComplianceInvalidPolicy' -Category InvalidArgument))
        }
        # The same for every resource: it describes the rule, with the parameter values used.
        $summary = Get-BylawEvaluatorRuleSummary -Rule $definition.Rule -Parameters $values
        $snapshot = if ($AliasCachePath) {
            $full = $PSCmdlet.GetUnresolvedProviderPathFromPSPath($AliasCachePath)
            if (-not [System.IO.File]::Exists($full) -and -not [System.IO.File]::Exists((Get-BylawAliasPathFilePath -SnapshotPath $full))) {
                $PSCmdlet.ThrowTerminatingError((New-BylawErrorRecord -Message "No alias snapshot or paths file at $full." -Id 'BylawComplianceAliasCacheNotFound' -Category ObjectNotFound))
            }
            $full
        }
        else {
            # As a build finds it: aliasCache in the bylaw.json above the policy's source, or above
            # the current folder, then the user cache, then the bundled snapshot.
            $settingsFile = Find-BylawSettingsFile -StartPath (Get-BylawEvaluatorPolicyFolder -Policy $Policy)
            $settings = Read-BylawSettingsFile -Path $settingsFile
            $problem = @($settings.Diagnostics | Where-Object Severity -EQ ([BylawSeverity]::Error)) | Select-Object -First 1
            if ($problem) {
                $PSCmdlet.ThrowTerminatingError((New-BylawErrorRecord -Message "$($problem.Code): $($problem.Message) ($settingsFile)" -Id 'BylawComplianceInvalidSettings' -Category InvalidData))
            }
            try {
                Resolve-BylawAliasSnapshotPath -SettingsAliasCache $settings.Settings.AliasCache
            }
            catch [System.IO.FileNotFoundException] {
                $PSCmdlet.ThrowTerminatingError((New-BylawErrorRecord -Message "$($_.Exception.Message) ($settingsFile)" -Id 'BylawComplianceAliasCacheNotFound' -Category ObjectNotFound))
            }
        }
        $aliasPaths = Read-BylawAliasPathData -SnapshotPath $snapshot

        # $null when -Related isn't given, which isn't the same as none.
        $relatedResources = $null
        if ($PSBoundParameters.ContainsKey('Related')) {
            try {
                $relatedResources = [object[]] @(foreach ($item in $Related) { , (ConvertTo-BylawEvaluatorResource -InputObject $item -Parameter '-Related') })
            }
            catch [System.ArgumentException] {
                $PSCmdlet.ThrowTerminatingError((New-BylawErrorRecord -Message $_.Exception.Message -Id 'BylawComplianceInvalidRelated' -Category InvalidArgument))
            }
        }
    }

    process {
        # One result for each resource, given as a list or piped. $null is one resource, which is refused.
        $items = $Resource
        if ($null -eq $items) { $items = [object[]] @($null) }
        foreach ($item in $items) {
            try {
                $converted = ConvertTo-BylawEvaluatorResource -InputObject $item
            }
            catch [System.ArgumentException] {
                $PSCmdlet.WriteError((New-BylawErrorRecord -Message $_.Exception.Message -Id 'BylawComplianceInvalidResource' -Category InvalidArgument))
                continue
            }

            $evaluation = Invoke-BylawEvaluatorPolicy -Definition $definition -Resource $converted -Parameters $values -AliasPaths $aliasPaths -ResourceGroup $ResourceGroup -Subscription $Subscription -RequestContext $RequestContext -Related $relatedResources
            $trace = foreach ($entry in $evaluation.Trace) {
                $traceEntry = [pscustomobject]@{
                    PSTypeName = 'Bylaw.ComplianceTrace'
                    Path       = $entry.Path
                    Condition  = $entry.Condition
                    Value      = $entry.Value
                    State      = $entry.State
                    Reason     = $entry.Reason
                }
                $traceEntry.PSObject.Methods.Add([System.Management.Automation.PSScriptMethod]::new('ToString', $script:BylawTraceToString))
                $traceEntry
            }
            $name = if ($converted.ContainsKey('name') -and $converted['name'] -is [string]) { $converted['name'] } elseif ($converted.ContainsKey('id')) { [string] $converted['id'] } else { '' }
            $result = [pscustomobject]@{
                PSTypeName = 'Bylaw.ComplianceResult'
                Policy     = $definition.Name
                Resource   = $name
                Result     = $evaluation.Result
                Applies    = $evaluation.Applies
                Effect     = $evaluation.Effect
                Reason     = $evaluation.Reason
                Summary    = $summary
                Trace      = [object[]] @($trace)
                Remediated = $evaluation.Remediated
                Operations = [object[]] @(foreach ($entry in $evaluation.Operations) {
                        $operation = [pscustomobject]@{
                            PSTypeName = 'Bylaw.ComplianceOperation'
                            Path       = $entry.Path
                            Operation  = $entry.Operation
                            Value      = $entry.Value
                            State      = $entry.State
                            Reason     = $entry.Reason
                        }
                        $operation.PSObject.Methods.Add([System.Management.Automation.PSScriptMethod]::new('ToString', $script:BylawOperationToString))
                        $operation
                    })
            }
            $result.PSObject.Methods.Add([System.Management.Automation.PSScriptMethod]::new('ToString', $script:BylawResultToString))
            $result
        }
    }
}

# How a result and its trace read as text. Each object gets a script method of its own, added
# directly: Add-Member on each of them took about as long as evaluating a simple policy, and type
# data (Update-TypeData) keeps every runspace that imports Bylaw alive, as Build-Bylaw's parallel
# runspaces do, which ran a CI runner out of memory.
$script:BylawTraceToString = {
    $read = if ($this.Value) { ", read $($this.Value)" } else { '' }
    $why = if ($this.Reason) { ". $($this.Reason)" } else { '' }
    '{0,-7} {1}: {2}{3}{4}' -f $this.State, $this.Path, $this.Condition, $read, $why
}
$script:BylawOperationToString = {
    $value = if ($null -ne $this.Value) { ", value $($this.Value)" } else { '' }
    $why = if ($this.Reason) { ". $($this.Reason)" } else { '' }
    '{0,-7} {1}: {2}{3}{4}' -f $this.State, $this.Path, $this.Operation, $value, $why
}
$script:BylawResultToString = {
    "$($this.Result): '$($this.Policy)' on '$($this.Resource)'. $($this.Reason)"
}

# The Pester assertions, when Pester is loaded (ADR-0038).
Register-BylawShouldOperator
