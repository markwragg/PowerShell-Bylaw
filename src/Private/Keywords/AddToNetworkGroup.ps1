# AddToNetworkGroup, for Mode = 'Microsoft.Network.Data' (ADR-0056). Azure Virtual Network Manager
# uses these policies to add virtual networks, or subnets, to a network group: the rule's if selects
# them, and the effect names the group. It takes the place of Effect.

$script:BylawNetworkDataMode = 'Microsoft.Network.Data'
# The effects the mode allows, as Azure spells them. Azure refuses every other effect in the mode,
# and addToNetworkGroup in any other, measured in a sandbox (ADR-0056).
$script:BylawNetworkDataEffects = @('addToNetworkGroup', 'Disabled')
# The only fields a rule in the mode may test: no aliases, measured in a sandbox (ADR-0056).
$script:BylawNetworkDataFields = @('id', 'name', 'type', 'location', 'tags')
# What a network group can hold: virtual networks, or subnets.
$script:BylawNetworkDataTypes = @('Microsoft.Network/virtualNetworks', 'Microsoft.Network/virtualNetworks/subnets')
# The network group ID, as Azure's schema for the effect's details checks it.
$script:BylawNetworkGroupIdPattern = '(?i)^/subscriptions/[0-9A-F]{8}[-][0-9A-F]{4}[-][0-9A-F]{4}[-][0-9A-F]{4}[-][0-9A-F]{12}/resourceGroups/[-\w\._\(\)]{1,90}/providers/Microsoft\.Network/networkManagers/[-\w\._]{2,64}/networkGroups/[-\w\._]{2,64}$'

function AddToNetworkGroup {
    <#
    .SYNOPSIS
        Adds the virtual networks the policy selects to an Azure Virtual Network Manager network
        group, for Mode = 'Microsoft.Network.Data'. Use it instead of Effect.

    .DESCRIPTION
        The policy's Resource and When select the virtual networks, or subnets, to add, by id, name,
        type, location and tags: the mode allows no other fields. -NetworkGroupId is the group's full
        resource ID, written out: Azure doesn't take a parameter there. When the definition is
        created, Azure checks that the group exists and that you can join virtual networks to it.

    .EXAMPLE
        AddToNetworkGroup -NetworkGroupId '/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-network/providers/Microsoft.Network/networkManagers/nm-hub/networkGroups/ng-production'
    #>
    [CmdletBinding()]
    param(
        # The network group's full resource ID:
        # /subscriptions/<id>/resourceGroups/<group>/providers/Microsoft.Network/networkManagers/<manager>/networkGroups/<name>.
        [Parameter(Position = 0)]
        [object] $NetworkGroupId,

        # The effect as a parameter, (Param Effect), which allows addToNetworkGroup and Disabled.
        # Without it, the effect is addToNetworkGroup.
        [object] $Effect
    )

    $location = [BylawSourceLocation]::FromInvocation($MyInvocation, 'AddToNetworkGroup')
    $frame = Test-BylawParent -Keyword 'AddToNetworkGroup' -Allowed 'Policy' -Location $location
    if ($null -eq $frame -or -not (Test-BylawEffectKeyword -Frame $frame -Keyword 'AddToNetworkGroup' -Location $location)) {
        return
    }

    $effectValue = Get-BylawKeywordEffectValue -Keyword 'AddToNetworkGroup' -Bound $PSBoundParameters -Location $location
    $fail = {
        param([string] $Message)
        Add-BylawDiagnostic -Severity Error -Code 'BYL1070' -Location $location -Message $Message
    }
    $example = "AddToNetworkGroup -NetworkGroupId '/subscriptions/<id>/resourceGroups/<group>/providers/Microsoft.Network/networkManagers/<manager>/networkGroups/<name>'"
    if (-not $PSBoundParameters.ContainsKey('NetworkGroupId')) {
        & $fail "AddToNetworkGroup needs -NetworkGroupId, the network group's full resource ID: $example."
        return
    }
    if ($NetworkGroupId -is [BylawParamRef] -or $NetworkGroupId -is [BylawExpr]) {
        & $fail "AddToNetworkGroup -NetworkGroupId takes the network group's ID written out, not a parameter or expression: Azure refuses one there (ADR-0056)."
        return
    }
    $id = $null
    if (-not (ConvertTo-BylawOptionString -Value $NetworkGroupId -Result ([ref] $id)) -or $id -notmatch $script:BylawNetworkGroupIdPattern) {
        & $fail "AddToNetworkGroup -NetworkGroupId '$NetworkGroupId' isn't a network group ID. Azure takes the full resource ID: $example."
        return
    }
    if ($null -eq $effectValue) {
        return
    }

    $node = [BylawAddToNetworkGroup]::new($effectValue)
    $node.Location = $location
    $node.NetworkGroupId = $id
    $frame.Node.Effect = $node
}
