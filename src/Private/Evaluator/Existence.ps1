# Existence conditions (ADR-0038): for AuditIfNotExists and DeployIfNotExists, whether a related
# resource exists that satisfies then.details.existenceCondition. The related resources are the
# ones the caller gives with -Related, as they are in Azure; the evaluator picks those Azure would
# look at, as Microsoft documents the effects (checked 2026-12-08):
#
# - of then.details.type;
# - for a type under the evaluated resource's, under that resource, and for an extension resource,
#   such as a diagnostic setting, on that resource; otherwise in its resource group,
#   or in then.details.resourceGroupName, or anywhere in its subscription with an existenceScope of
#   Subscription. Where a resource has no id to tell, it is taken to be where the caller says;
# - named then.details.name, when it is given, where ? as a segment matches any name.
#
# The existence condition is evaluated against each, and one that satisfies it is enough. Without
# one, any related resource is. Inside it, field conditions read the related resource, and the
# field() function reads the resource the if matched.

function Get-BylawEvaluatorResourceScope {
    # Where a resource is, from its id: @{ Id; Subscription; ResourceGroup }, each $null when not known.
    param([AllowNull()] [object] $Resource)

    $id = $null
    if ($Resource -is [System.Collections.IDictionary] -and $Resource.ContainsKey('id') -and $Resource['id'] -is [string]) {
        $id = $Resource['id'].TrimEnd('/')
    }
    $subscription = $null
    $group = $null
    if ($id -and $id -match '^/subscriptions/([^/]+)(?:/resourceGroups/([^/]+))?') {
        $subscription = $Matches[1]
        if ($Matches.Count -gt 2 -and $Matches[2]) { $group = $Matches[2] }
    }
    @{ Id = $id; Subscription = $subscription; ResourceGroup = $group }
}

function Get-BylawEvaluatorFullName {
    # A resource's name with its parents', such as srv/db: from its id, or else its name.
    [OutputType([string])]
    param([Parameter(Mandatory)] [System.Collections.IDictionary] $Resource)

    if ($Resource.ContainsKey('id') -and $Resource['id'] -is [string] -and $Resource['id'] -match '.*/providers/[^/]+/(.+)$') {
        $segments = $Matches[1].TrimEnd('/').Split('/')
        $names = for ($index = 1; $index -lt $segments.Count; $index += 2) { $segments[$index] }
        return (@($names) -join '/')
    }
    if ($Resource.ContainsKey('name') -and $Resource['name'] -is [string]) {
        return $Resource['name']
    }
    ''
}

function Test-BylawEvaluatorRelatedName {
    # Whether a related resource has the name then.details.name gives: its own name, or with its
    # parents' when the name has them, where ? matches any name in its segment.
    [OutputType([bool])]
    param([Parameter(Mandatory)] [string] $Pattern, [Parameter(Mandatory)] [AllowEmptyString()] [string] $FullName)

    $wanted = $Pattern.Trim('/').Split('/')
    $actual = $FullName.Split('/')
    # The last segments, as many as both have: a resource without an id may give only its own name.
    $count = [Math]::Min($wanted.Count, $actual.Count)
    for ($index = 1; $index -le $count; $index++) {
        $want = $wanted[$wanted.Count - $index]
        if ($want -ne '?' -and -not [string]::Equals($want, $actual[$actual.Count - $index], [System.StringComparison]::OrdinalIgnoreCase)) {
            return $false
        }
    }
    $true
}

function Invoke-BylawEvaluatorExistence {
    # Whether a related resource satisfies the existence condition: @{ State; Reason; Type }, State
    # True when one does, False when none does, and Unknown when the answer depends on what the
    # evaluator couldn't evaluate. Adds the related resources it looked at, and each existence
    # condition, to the context's trace.
    param(
        [Parameter(Mandatory)] [System.Collections.IDictionary] $Then,
        [Parameter(Mandatory)] [hashtable] $Context,
        [Parameter(Mandatory)] [AllowEmptyCollection()] [object[]] $Related
    )

    $details = if ($Then.ContainsKey('details')) { $Then['details'] } else { $null }
    if ($details -isnot [System.Collections.IDictionary]) {
        return @{ State = 'Unknown'; Reason = 'The policy rule has no then.details, which says what related resource to look for.'; Type = $null }
    }
    $read = {
        param($Key)
        if ($details.ContainsKey($Key)) { Resolve-BylawEvaluatorOperand -Value $details[$Key] -Context $Context }
    }
    try {
        $type = & $read 'type'
        $name = & $read 'name'
        $groupName = & $read 'resourceGroupName'
        $scopeName = & $read 'existenceScope'
    }
    catch [System.NotSupportedException] {
        return @{ State = 'Unknown'; Reason = "then.details couldn't be read: $($_.Exception.Message)"; Type = $null }
    }
    if ($type -isnot [string] -or -not $type) {
        return @{ State = 'Unknown'; Reason = 'then.details has no type, which says what related resource to look for.'; Type = $null }
    }

    $primary = Get-BylawEvaluatorResourceScope -Resource $Context.Resource
    $isChild = $Context.ResourceType -and $type.StartsWith("$($Context.ResourceType)/", [System.StringComparison]::OrdinalIgnoreCase)
    $wholeSubscription = $scopeName -is [string] -and $scopeName -eq 'Subscription'
    $targetGroup = if ($groupName -is [string] -and $groupName) { $groupName } else { $primary.ResourceGroup }
    $described = "$type$(if ($name -is [string] -and $name) { " named '$name'" })"

    $candidates = [System.Collections.Generic.List[hashtable]]::new()
    for ($index = 0; $index -lt $Related.Count; $index++) {
        $resource = ConvertTo-BylawEvaluatorValue -InputObject $Related[$index]
        if ($resource -isnot [System.Collections.IDictionary] -or -not $resource.ContainsKey('type') -or
            -not [string]::Equals([string] $resource['type'], $type, [System.StringComparison]::OrdinalIgnoreCase)) {
            continue
        }
        $scope = Get-BylawEvaluatorResourceScope -Resource $resource
        $fullName = Get-BylawEvaluatorFullName -Resource $resource
        $why = $null
        $sameSubscription = -not $primary.Subscription -or -not $scope.Subscription -or [string]::Equals($primary.Subscription, $scope.Subscription, [System.StringComparison]::OrdinalIgnoreCase)
        if ($isChild) {
            if ($primary.Id -and $scope.Id -and -not $scope.Id.StartsWith("$($primary.Id)/", [System.StringComparison]::OrdinalIgnoreCase)) {
                $why = "It isn't under the resource, where Azure looks for a $type."
            }
        }
        elseif ($scope.Id -and $scope.Id -match '/providers/.+/providers/') {
            # An extension resource, such as a diagnostic setting, is the resource it extends'.
            if ($primary.Id -and -not $scope.Id.StartsWith("$($primary.Id)/", [System.StringComparison]::OrdinalIgnoreCase)) {
                $why = 'It belongs to another resource.'
            }
        }
        elseif (-not $sameSubscription) {
            $why = 'It is in another subscription.'
        }
        elseif (-not $wholeSubscription -and $targetGroup -and $scope.ResourceGroup -and
            -not [string]::Equals($targetGroup, $scope.ResourceGroup, [System.StringComparison]::OrdinalIgnoreCase)) {
            $why = "It is in the resource group $($scope.ResourceGroup), and Azure looks in $targetGroup."
        }
        if (-not $why -and $name -is [string] -and $name -and -not (Test-BylawEvaluatorRelatedName -Pattern $name -FullName $fullName)) {
            $why = "It is named '$fullName', not '$name'."
        }
        Add-BylawEvaluatorTrace -Context $Context -Path "then.details.related[$index]" -Condition "a related $described" -Value "'$fullName'" -State $(if ($why) { 'False' } else { 'True' }) -Reason $why
        if (-not $why) {
            $candidates.Add(@{ Index = $index; Resource = $resource })
        }
    }

    if ($candidates.Count -eq 0) {
        return @{ State = 'False'; Reason = "No related $described$(if ($Related.Count) { ' is among the related resources given' } else { ' was given' })."; Type = $type }
    }
    if (-not $details.ContainsKey('existenceCondition')) {
        return @{ State = 'True'; Reason = "A related $described exists, and the policy has no existence condition."; Type = $type }
    }
    $states = foreach ($candidate in $candidates) {
        $relatedContext = New-BylawEvaluatorContext -Resource $candidate.Resource -Parameters $Context.Parameters -AliasPaths $Context.AliasPaths -ResourceGroup $Context['resourceGroup'] -Subscription $Context['subscription'] -RequestContext $Context['requestContext']
        $relatedContext.FieldContext = $Context
        $relatedContext.Trace = $Context.Trace
        Invoke-BylawEvaluatorCondition -Condition $details['existenceCondition'] -Context $relatedContext -Path "then.details.existenceCondition[related $($candidate.Index)]"
    }
    $state = Join-BylawEvaluatorState -States @($states)
    $reason = switch ($state) {
        'True' { "A related $described satisfies the existence condition." }
        'False' { "No related $described satisfies the existence condition." }
        default { Get-BylawEvaluatorUnknownReason -Trace $Context.Trace.ToArray() }
    }
    @{ State = $state; Reason = $reason; Type = $type }
}
