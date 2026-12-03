# Kubernetes, for Mode = 'Microsoft.Kubernetes.Data' (ADR-0051). It takes the place of Effect: the
# rule's logic is in an OPA Gatekeeper constraint template, or for Mutate in a Gatekeeper mutation,
# which details points to, and the policy picks the clusters and what in them it applies to.

$script:BylawKubernetesMode = 'Microsoft.Kubernetes.Data'
# The cluster types a Kubernetes policy applies to.
$script:BylawKubernetesClusterTypes = @('Microsoft.ContainerService/managedClusters', 'Microsoft.Kubernetes/connectedClusters')
# The effects: Audit, Deny and Disabled with a constraint template; Mutate and Disabled with a
# mutation. Azure accepts all four in a custom definition (measured 2026-12-02).
$script:BylawKubernetesTemplateEffects = @('Audit', 'Deny', 'Disabled')
$script:BylawKubernetesMutationEffects = @('Mutate', 'Disabled')
# The kinds of Gatekeeper mutator a mutation file can be.
$script:BylawKubernetesMutatorKinds = @('Assign', 'AssignMetadata', 'ModifySet', 'AssignImage')
# What ConvertTo-Bylaw reports for the form before templateInfo, which deprecated built-ins and
# older Community Policy definitions have.
$script:BylawKubernetesLegacyProblem = 'Its details have constraintTemplate and constraint, the form before templateInfo, for the retired Gatekeeper v2 add-on. Bylaw writes templateInfo (ADR-0051).'
# The options that emit a details key of their own, in the order they are emitted.
$script:BylawKubernetesMatchOptions = [ordered]@{
    ApiGroups          = 'apiGroups'
    Kinds              = 'kinds'
    Namespaces         = 'namespaces'
    ExcludedNamespaces = 'excludedNamespaces'
    LabelSelector      = 'labelSelector'
    Source             = 'source'
    Warn               = 'warn'
}

function Kubernetes {
    <#
    .SYNOPSIS
        A policy on what runs in Kubernetes clusters, for Mode = 'Microsoft.Kubernetes.Data'. Use it
        instead of Effect.

    .DESCRIPTION
        The rule is a Gatekeeper constraint template, or for Mutate a Gatekeeper mutation, given as
        a URL or a local file, which is embedded. The other options say what in the cluster the
        constraint applies to, and the values it is given. Resource names the cluster types,
        Microsoft.ContainerService/managedClusters and Microsoft.Kubernetes/connectedClusters, with
        no block.

        One-line form:  Kubernetes -Effect (Param Effect) -TemplateUrl https://... -Kinds Pod
        Hashtable form: Kubernetes @{ Effect = (Param Effect); TemplateUrl = 'https://...'; Kinds = 'Pod' }

    .EXAMPLE
        Kubernetes -Effect (Param Effect) -TemplateFile ./templates/block-host-namespace.yaml -Kinds Pod -ExcludedNamespaces (Param ExcludedNamespaces)
    #>
    [CmdletBinding()]
    param(
        # The options as a hashtable, with the keys below.
        [Parameter(Position = 0)]
        [object] $Options,

        # Audit, Deny or Disabled with a template; Mutate or Disabled with a mutation; or a
        # parameter, (Param Effect).
        [object] $Effect,

        # A constraint template at a public URL.
        [string] $TemplateUrl,

        # A constraint template file, YAML, relative to the .bylaw.ps1 file's folder. It is
        # embedded in the definition.
        [string] $TemplateFile,

        # A Gatekeeper mutation at a public URL, for Mutate.
        [string] $MutationUrl,

        # A Gatekeeper mutation file, YAML, relative to the .bylaw.ps1 file's folder, for Mutate.
        [string] $MutationFile,

        # The Kubernetes API groups the constraint applies to: a list, or a parameter.
        [object] $ApiGroups,

        # The Kubernetes kinds the constraint applies to, such as Pod: a list, or a parameter.
        [object] $Kinds,

        # The namespaces it applies to, or all of them without it: a list, or a parameter.
        [object] $Namespaces,

        # The namespaces it doesn't apply to: a list, or a parameter.
        [object] $ExcludedNamespaces,

        # A label selector the objects must match: an object, or a parameter.
        [object] $LabelSelector,

        # The constraint's parameter values: name -> a literal, Param or Arm.
        [System.Collections.IDictionary] $Values,

        # What Gatekeeper evaluates: All, Original or Generated, or a parameter.
        [object] $Source,

        # Whether Deny warns instead of denying: $true or $false, or a parameter.
        [object] $Warn
    )

    $location = [BylawSourceLocation]::FromInvocation($MyInvocation, 'Kubernetes')
    $frame = Test-BylawParent -Keyword 'Kubernetes' -Allowed 'Policy' -Location $location
    if ($null -eq $frame -or -not (Test-BylawEffectKeyword -Frame $frame -Keyword 'Kubernetes' -Location $location)) {
        return
    }
    $resolve = @{
        Keyword   = 'Kubernetes'
        Code      = 'BYL1066'
        Bound     = $PSBoundParameters
        ValidKeys = @('Effect', 'TemplateUrl', 'TemplateFile', 'MutationUrl', 'MutationFile') + @($script:BylawKubernetesMatchOptions.Keys) + @('Values')
        Example   = "Kubernetes @{ Effect = (Param Effect); TemplateUrl = 'https://...'; Kinds = 'Pod' }"
        Location  = $location
        NoName    = $true
    }
    $spec = Resolve-BylawOptionTable @resolve
    if ($null -eq $spec) {
        return
    }
    $fail = {
        param([string] $Code, [string] $Message)
        Add-BylawDiagnostic -Severity Error -Code $Code -Location $location -Message $Message
    }

    # Exactly one of a template and a mutation, as a URL or a file.
    $sources = @('TemplateUrl', 'TemplateFile', 'MutationUrl', 'MutationFile' | Where-Object { $spec.Contains($_) })
    if ($sources.Count -ne 1) {
        & $fail 'BYL1066' 'Kubernetes takes exactly one of -TemplateUrl or -TemplateFile, a constraint template for Audit and Deny, and -MutationUrl or -MutationFile, a mutation for Mutate.'
        return
    }
    $sourceKey = $sources[0]
    $text = $null
    if (-not (ConvertTo-BylawOptionString -Value $spec[$sourceKey] -Result ([ref] $text)) -or [string]::IsNullOrWhiteSpace($text)) {
        & $fail 'BYL1066' "Kubernetes -$sourceKey takes a string."
        return
    }
    $mutation = $sourceKey -like 'Mutation*'
    $node = [BylawKubernetes]::new()
    $node.Location = $location
    $node.Mutation = $mutation
    if ($sourceKey -like '*Url') {
        $uri = $null
        if (-not [System.Uri]::TryCreate($text, [System.UriKind]::Absolute, [ref] $uri) -or $uri.Scheme -ne 'https') {
            & $fail 'BYL1066' "Kubernetes -$sourceKey '$text' is not an https URL."
            return
        }
        $node.Url = $text
    }
    else {
        $content = Read-BylawKubernetesFile -Path $text -Mutation $mutation -Location $location
        if ($null -eq $content) {
            return
        }
        $node.File = $content.Path
        $node.Content = $content.Base64
    }

    # The effect: required, since Kubernetes has no effect of its own name.
    $allowed = if ($mutation) { $script:BylawKubernetesMutationEffects } else { $script:BylawKubernetesTemplateEffects }
    if (-not $spec.Contains('Effect')) {
        & $fail 'BYL1066' "Kubernetes needs -Effect: $($allowed -join ', '), or a parameter, (Param Effect)."
        return
    }
    $effect = $spec['Effect']
    if ($effect -is [BylawParamRef] -or $effect -is [BylawExpr]) {
        $node.Value = $effect
    }
    else {
        $name = $null
        $canonical = if (ConvertTo-BylawOptionString -Value $effect -Result ([ref] $name)) { $allowed | Where-Object { $_ -eq $name } | Select-Object -First 1 }
        if (-not $canonical) {
            $what = if ($mutation) { 'a mutation' } else { 'a constraint template' }
            & $fail 'BYL1066' "Kubernetes -Effect '$effect' isn't one $what can have. Use $($allowed -join ', '), or a parameter, (Param Effect)."
            return
        }
        $literal = [BylawLiteral]::new($canonical)
        $literal.Location = $location
        $node.Value = $literal
    }

    foreach ($option in $script:BylawKubernetesMatchOptions.Keys) {
        if ($spec.Contains($option)) {
            $value = ConvertTo-BylawValue -Value $spec[$option] -Location $location
            if ($null -eq $value) {
                return
            }
            $node.$option = $value
        }
    }
    if ($spec.Contains('Values')) {
        if ($spec['Values'] -isnot [System.Collections.IDictionary]) {
            & $fail 'BYL1066' 'Kubernetes -Values takes a hashtable of the constraint''s parameter names and values.'
            return
        }
        $node.Values = [ordered]@{}
        foreach ($key in $spec['Values'].Keys) {
            $value = ConvertTo-BylawValue -Value $spec['Values'][$key] -Location $location
            if ($null -eq $value) {
                return
            }
            $node.Values[[string] $key] = $value
        }
    }
    $frame.Node.Effect = $node
}

function Read-BylawKubernetesFile {
    # A constraint template or mutation file, checked only as far as Bylaw can without a YAML
    # reader: it exists, and says which kind it is (ADR-0051). @{ Path; Base64 }, or $null after
    # recording BYL1067.
    param([Parameter(Mandatory)] [string] $Path, [bool] $Mutation, [BylawSourceLocation] $Location)

    $option = if ($Mutation) { '-MutationFile' } else { '-TemplateFile' }
    $fullPath = Resolve-BylawTemplatePath -Path $Path -Location $Location
    if (-not [System.IO.File]::Exists($fullPath)) {
        Add-BylawDiagnostic -Severity Error -Code 'BYL1067' -Location $Location -Message "Kubernetes $option '$Path' was not found (looked for $fullPath). Paths are relative to the .bylaw.ps1 file's folder."
        return $null
    }
    $bytes = [System.IO.File]::ReadAllBytes($fullPath)
    $text = [System.Text.Encoding]::UTF8.GetString($bytes)
    $kind = if ($text -match '(?m)^kind:\s*(?<kind>[A-Za-z]+)\s*$') { $Matches['kind'] } else { $null }
    $expected = if ($Mutation) { $script:BylawKubernetesMutatorKinds } else { @('ConstraintTemplate') }
    if ($kind -cnotin $expected) {
        $found = if ($kind) { "its kind is $kind" } else { 'it has no kind: line' }
        $what = if ($Mutation) { "a Gatekeeper mutation, of kind $($expected -join ', ')" } else { 'a Gatekeeper constraint template, of kind ConstraintTemplate' }
        Add-BylawDiagnostic -Severity Error -Code 'BYL1067' -Location $Location -Message "Kubernetes $option '$Path' must be $what, but $found."
        return $null
    }
    [pscustomobject]@{ Path = $fullPath; Base64 = [System.Convert]::ToBase64String($bytes) }
}
