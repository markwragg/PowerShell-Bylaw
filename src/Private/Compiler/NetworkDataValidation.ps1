# Validation of a Virtual Network Manager policy (ADR-0056): AddToNetworkGroup and Mode =
# 'Microsoft.Network.Data' go together, the rule tests only the fields the mode allows, and selects
# what to add rather than requiring anything of it.

function Test-BylawNetworkDataPolicy {
    # The mode and AddToNetworkGroup go together (BYL3163); fields other than id, name, type,
    # location and tags (BYL3164); Require blocks (BYL3165); and a type a network group can't hold
    # (BYL3166, a warning).
    param([Parameter(Mandatory)] [BylawPolicy] $Policy, [Parameter(Mandatory)] [scriptblock] $Add)

    $mode = if ($Policy.Properties) { $Policy.Properties.Mode } else { $null }
    $networkMode = $mode -and $mode -eq $script:BylawNetworkDataMode
    $keyword = $Policy.Effect -is [BylawAddToNetworkGroup]
    if ($keyword -and -not $networkMode) {
        $now = if ($mode) { "Mode is '$mode'" } else { 'the policy has no Mode' }
        & $Add 'BYL3163' "AddToNetworkGroup needs Mode = '$script:BylawNetworkDataMode', but ${now}: Azure allows the addToNetworkGroup effect in no other mode. Set Mode = '$script:BylawNetworkDataMode' in Properties." $Policy.Effect.Location
    }
    elseif ($networkMode -and $null -ne $Policy.Effect -and -not $keyword) {
        & $Add 'BYL3163' "Mode = '$script:BylawNetworkDataMode' needs AddToNetworkGroup in place of $(Get-BylawEffectKeyword -Effect $Policy.Effect): Azure allows only the addToNetworkGroup and Disabled effects in it. For example: AddToNetworkGroup -NetworkGroupId '/subscriptions/.../networkGroups/ng-production'." $Policy.Effect.Location
    }
    if (-not $networkMode) {
        return
    }

    # Each Resource block (ADR-0055).
    foreach ($scope in $Policy.ResourceScopes()) {
        foreach ($assertion in @(Get-BylawAssertion -Scope $scope)) {
            $field = $assertion.Field
            if ($field -isnot [BylawFieldRef] -or $field.Kind -eq [BylawFieldKind]::Tag) {
                continue
            }
            $resolved = if ($field.Resolved) { $field.Resolved } else { $field.Name }
            $allowed = $resolved -in 'id', 'name', 'type', 'location' -or $resolved -eq 'tags' -or $resolved -like 'tags.*' -or $resolved -like 'tags`[*'
            if (-not $allowed) {
                & $Add 'BYL3164' "Field '$($field.Name)' can't be tested under Mode = '$script:BylawNetworkDataMode', which allows only $($script:BylawNetworkDataFields -join ', ') and no aliases (ADR-0056)." $field.Location
            }
        }
        if ($scope.Requirements.Count -gt 0) {
            & $Add 'BYL3165' "Resource can't have Require blocks under Mode = '$script:BylawNetworkDataMode'. The policy adds what it selects to the network group, so say which virtual networks with When, e.g. When { Tag Environment | Must -Be 'Production' }." $scope.Location
        }
        $others = @($scope.AllTypes() | Where-Object { $_ -ne '*' -and $_ -notin $script:BylawNetworkDataTypes })
        if ($others.Count -gt 0) {
            & $Add 'BYL3166' "A network group holds virtual networks or subnets, not $($others -join ', '), so this policy adds nothing. Use Resource '$($script:BylawNetworkDataTypes[0])', or '$($script:BylawNetworkDataTypes[1])' for a group of subnets." $scope.Location ([BylawSeverity]::Warning)
        }
    }
}
