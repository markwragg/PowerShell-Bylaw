# Validation of a Kubernetes policy (ADR-0051): the Kubernetes keyword and its mode go together,
# and Resource names the cluster types.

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
