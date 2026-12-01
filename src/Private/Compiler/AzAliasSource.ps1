# The only code in Bylaw that talks to Azure (ADR-0007): read-only alias metadata for
# Update-BylawAliasCache and built-in role definitions for Update-BylawRoleCache. Kept behind
# these functions so tests can mock them without Az.

function Assert-BylawAzContext {
    # Imports Az.Resources on demand and checks there is a signed-in context.
    param([string] $Command = 'Update-BylawAliasCache')

    try {
        Import-Module -Name Az.Resources -ErrorAction Stop
    }
    catch {
        throw [System.InvalidOperationException]::new(
            "$Command needs the Az.Resources module (Install-Module Az.Resources). Compiling policies doesn't. $($_.Exception.Message)"
        )
    }
    $context = Az.Accounts\Get-AzContext -ErrorAction SilentlyContinue
    if ($null -eq $context) {
        throw [System.InvalidOperationException]::new("$Command needs a signed-in Azure context. Run Connect-AzAccount first.")
    }
}

function Get-BylawAzBuiltInRole {
    # Built-in role definitions, as returned by Get-AzRoleDefinition: Name, Id, IsCustom.
    Az.Resources\Get-AzRoleDefinition -ErrorAction Stop | Where-Object { -not $_.IsCustom }
}

function Get-BylawAzPolicyAlias {
    # Resource provider alias data, as returned by Get-AzPolicyAlias -ListAvailable: every resource
    # type, including those with no aliases, such as Microsoft.Resources/subscriptions (#80).
    param([string] $NamespaceMatch)

    $query = @{ ErrorAction = 'Stop'; ListAvailable = $true }
    if ($NamespaceMatch) {
        $query['NamespaceMatch'] = $NamespaceMatch
    }
    Az.Resources\Get-AzPolicyAlias @query
}

function Test-BylawAliasEndpointType {
    # True for a resource type with no aliases that is an API endpoint rather than a resource a
    # policy could target: operations, region-scoped APIs under locations/, operation statuses and
    # results, name checks, usages and the like. Update-BylawAliasCache leaves these out, so
    # BYL2003 still catches a name such as Microsoft.Storage/operations (#80). Only types with no
    # aliases are tested: a type with aliases is always kept.
    param([Parameter(Mandatory)] [string] $ResourceType)

    $segments = $ResourceType.Split('/')
    $last = $segments[-1]
    if ($segments[0] -eq 'locations') {
        return $true
    }
    if ($last -in 'operations', 'usages', 'registeredSubscriptions', 'eventGridFilters', 'privateLinkResources', 'privateEndpointConnectionProxies') {
        return $true
    }
    # checkNameAvailability, checkresourcename, checkZonePeers and the like, but not checkpoints.
    ($last -match '^check' -and $last -notmatch '^checkpoint') -or ($last -match 'operations?(status(es)?|results?)$|^notify|^validate|^calculate')
}
