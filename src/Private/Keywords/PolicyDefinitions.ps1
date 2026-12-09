# PolicyDefinition and DefinitionGroup, inside Initiative (ADR-0033).

# definitionVersion, as Azure accepts it, measured in a sandbox (ADR-0033): {major}.{minor|*}[.*][-preview],
# each number without leading zeros, and the major version above 0. The patch is always * or left
# out: Azure always takes the newest patch, and rejects 1.0.3 on an initiative member or assignment.
$script:BylawDefinitionVersionPattern = '^[1-9]\d*\.(0|[1-9]\d*|\*)(\.\*)?(-preview)?$'

function PolicyDefinition {
    <#
    .SYNOPSIS
        A policy the initiative includes: a policy from this build by name, or any definition by ID.

    .DESCRIPTION
        One-line form:  PolicyDefinition 'policy-name' -Version '1.*.*' -Group AC-2
        Hashtable form: PolicyDefinition 'policy-name' @{ Version = '1.*.*'; Group = 'AC-2' }
                        PolicyDefinition @{ Id = '<guid>'; ReferenceId = 'Name'; Version = '1.*.*' }

        The hashtable form takes the same options as keys, one per line, for a member too long for
        one line (ADR-0033). A member by Id has no name, so its options all go in the hashtable.

    .EXAMPLE
        PolicyDefinition 'general-require-tag' -Parameters @{ tagName = Param RequiredTag }

    .EXAMPLE
        PolicyDefinition -Id cd3aa116-8754-49c9-a813-ad46512ece54 -ReferenceId 'InheritCostCenter' -Parameters @{ tagName = 'CostCenter' }

    .EXAMPLE
        PolicyDefinition @{
            Id          = 'cd3aa116-8754-49c9-a813-ad46512ece54'
            ReferenceId = 'InheritCostCenter'
            Version     = '1.*.*'
            Group       = 'Tags', 'Cost Management'
            Parameters  = @{ tagName = 'CostCenter' }
        }
    #>
    [CmdletBinding()]
    param(
        # The name of a policy in this build, or a hashtable with the keys Name, Id, ReferenceId,
        # Parameters, Version and Group.
        [Parameter(Position = 0)]
        [object] $Name,

        # The options as a hashtable, after the name: the same keys as above, without Name.
        [Parameter(Position = 1)]
        [object] $Options,

        # A definition ID, for a built-in policy or one outside this build. A GUID on its own is a
        # built-in policy: /providers/Microsoft.Authorization/policyDefinitions/<guid>.
        [string] $Id,

        # The member's policyDefinitionReferenceId. Defaults to the policy name; required with -Id.
        [string] $ReferenceId,

        # Values for the member's parameters: a literal, Param, Arm or ResourceGroupTag.
        [System.Collections.IDictionary] $Parameters,

        # The definition version to use, e.g. '1.*.*', or '1.2.*' to pin the minor version. The patch
        # is always *: Azure always takes the newest patch, and rejects a fixed one (BYL1053).
        [string] $Version,

        # The definition groups the member belongs to.
        [string[]] $Group
    )

    $location = [BylawSourceLocation]::FromInvocation($MyInvocation, 'PolicyDefinition')
    $frame = Test-BylawParent -Keyword 'PolicyDefinition' -Allowed 'Initiative' -Location $location
    if ($null -eq $frame) {
        return
    }
    # Initiative reports "no PolicyDefinition" only when there was none at all, not when each one failed.
    $frame.Singletons['PolicyDefinition'] = $location

    $resolve = @{
        Keyword   = 'PolicyDefinition'
        Code      = 'BYL1064'
        Bound     = $PSBoundParameters
        ValidKeys = 'Id', 'ReferenceId', 'Parameters', 'Version', 'Group'
        Example   = "PolicyDefinition 'policy-name' @{ Version = '1.*.*' }"
        Location  = $location
    }
    $spec = Resolve-BylawOptionTable @resolve
    if ($null -eq $spec) {
        return
    }
    # A hashtable's values aren't bound by PowerShell, so they are checked here as binding would.
    foreach ($key in 'Name', 'Id', 'ReferenceId', 'Version') {
        if ($spec.Contains($key)) {
            $text = $null
            if (-not (ConvertTo-BylawOptionString -Value $spec[$key] -Result ([ref] $text))) {
                Add-BylawDiagnostic -Severity Error -Code 'BYL1064' -Location $location -Message "PolicyDefinition's $key is a $($spec[$key].GetType().Name). Give it as a string."
                return
            }
            $spec[$key] = $text
        }
    }
    if ($null -ne $spec['Parameters'] -and $spec['Parameters'] -isnot [System.Collections.IDictionary]) {
        Add-BylawDiagnostic -Severity Error -Code 'BYL1064' -Location $location -Message "PolicyDefinition's Parameters is a $($spec['Parameters'].GetType().Name). Give it as a hashtable, e.g. Parameters = @{ tagName = 'CostCenter' }."
        return
    }
    $groupNames = [System.Collections.Generic.List[string]]::new()
    foreach ($item in @($spec['Group'] | Where-Object { $null -ne $_ })) {
        $text = $null
        if (-not (ConvertTo-BylawOptionString -Value $item -Result ([ref] $text))) {
            Add-BylawDiagnostic -Severity Error -Code 'BYL1064' -Location $location -Message "PolicyDefinition's Group has a $($item.GetType().Name). Give the names of definition groups, e.g. Group = 'AC-2', 'AC-3'."
            return
        }
        $groupNames.Add($text)
    }
    $policyName = [string] $spec['Name']
    $definitionId = [string] $spec['Id']

    $hasName = -not [string]::IsNullOrWhiteSpace($policyName)
    $hasId = -not [string]::IsNullOrWhiteSpace($definitionId)
    if ($hasName -eq $hasId) {
        Add-BylawDiagnostic -Severity Error -Code 'BYL1055' -Location $location -Message (
            "PolicyDefinition takes a policy name or -Id, not both: PolicyDefinition 'policy-name' for a policy in this build, or PolicyDefinition -Id '/providers/Microsoft.Authorization/policyDefinitions/<guid>' -ReferenceId 'Name'."
        )
        return
    }
    $member = [BylawInitiativeMember]::new()
    $member.Location = $location
    $valid = $true

    if ($hasName) {
        $member.PolicyName = $policyName
    }
    elseif ($definitionId -match '^[0-9a-fA-F]{8}-([0-9a-fA-F]{4}-){3}[0-9a-fA-F]{12}$') {
        # Built-in policies are named by GUID, at the tenant root (ADR-0033).
        $member.DefinitionId = "/providers/Microsoft.Authorization/policyDefinitions/$definitionId"
    }
    else {
        $member.DefinitionId = $definitionId
    }
    if ($spec.Contains('ReferenceId')) {
        $referenceIdValue = [string] $spec['ReferenceId']
        if ([string]::IsNullOrWhiteSpace($referenceIdValue)) {
            Add-BylawDiagnostic -Severity Error -Code 'BYL1056' -Location $location -Message '-ReferenceId needs a value, e.g. -ReferenceId InheritCostCenter.'
            $valid = $false
        }
        $member.ReferenceId = $referenceIdValue
    }
    elseif ($hasId) {
        Add-BylawDiagnostic -Severity Error -Code 'BYL1056' -Location $location -Message (
            'PolicyDefinition -Id needs -ReferenceId: the short name the initiative uses for the member, e.g. -ReferenceId InheritCostCenter.'
        )
        $valid = $false
    }
    else {
        $member.ReferenceId = $policyName
    }

    if ($spec.Contains('Version')) {
        $versionValue = [string] $spec['Version']
        if ($versionValue -notmatch $script:BylawDefinitionVersionPattern) {
            # A fixed patch, such as 1.0.3, is the likely mistake, so it gets its own advice.
            $message = if ($versionValue -match '^(?<prefix>\d+\.(\d+|\*)\.)\d+(?<suffix>(-preview)?)$') {
                "-Version '$versionValue' fixes the patch, which Azure rejects: it always takes the newest patch. Use -Version '$($Matches['prefix'])*$($Matches['suffix'])'."
            }
            else {
                "-Version '$versionValue' is not a definition version. Use a major version above 0, then a minor version or *, then optionally .*, e.g. '1.*.*' or '2.1.*', without leading zeros."
            }
            Add-BylawDiagnostic -Severity Error -Code 'BYL1053' -Location $location -Message $message
            $valid = $false
        }
        $member.Version = $versionValue
    }

    if ($null -ne $spec['Parameters']) {
        $memberParameters = $spec['Parameters']
        # An [ordered] hashtable keeps its order; a plain one is sorted, so the output is stable.
        $keys = [string[]] @($memberParameters.PSBase.Keys)
        if ($memberParameters -isnot [System.Collections.Specialized.IOrderedDictionary]) {
            [array]::Sort($keys, [System.StringComparer]::Ordinal)
        }
        foreach ($key in $keys) {
            $value = ConvertTo-BylawValue -Value $memberParameters[$key] -Location $location
            if ($null -eq $value) {
                $valid = $false
                continue
            }
            $member.Parameters[$key] = $value
        }
    }

    if (@($groupNames | Where-Object { [string]::IsNullOrWhiteSpace($_) }).Count -gt 0) {
        Add-BylawDiagnostic -Severity Error -Code 'BYL1057' -Location $location -Message '-Group needs the names of definition groups, e.g. -Group AC-2.'
        $valid = $false
    }
    $member.GroupNames = [string[]] $groupNames

    if ($valid) {
        $frame.Node.Members.Add($member)
    }
}

function DefinitionGroup {
    <#
    .SYNOPSIS
        A policy definition group in an initiative, such as a regulatory compliance control.

    .DESCRIPTION
        One-line form:  DefinitionGroup 'AC-2' -DisplayName 'Account Management' -Category 'Access Control'
        Hashtable form: DefinitionGroup 'AC-2' @{ DisplayName = 'Account Management'; Category = 'Access Control' }
                        DefinitionGroup @{ Name = 'AC-2'; DisplayName = 'Account Management' }

        The hashtable form takes the same options as keys, one per line, for a group too long for
        one line (ADR-0033).

    .EXAMPLE
        DefinitionGroup 'AC-2' -DisplayName 'Account Management' -Category 'Access Control'

    .EXAMPLE
        DefinitionGroup 'Compute & VM Security' @{
            Category    = 'Compute & VM Security'
            DisplayName = 'Compute & VM Security'
            Description = 'The policies that cover compute and VM security'
        }
    #>
    [CmdletBinding()]
    param(
        # The group's name, which PolicyDefinition -Group refers to, or a hashtable with the keys
        # Name, DisplayName, Category, Description and AdditionalMetadataId.
        [Parameter(Mandatory, Position = 0)]
        [AllowEmptyString()]
        [object] $Name,

        # The options as a hashtable, after the name: the same keys as above, without Name.
        [Parameter(Position = 1)]
        [object] $Options,

        # The group's name as shown in the portal. Not allowed in EPAC output.
        [string] $DisplayName,

        # The group's category, such as a regulatory domain. Not allowed in EPAC output.
        [string] $Category,

        # A description of the group. Not allowed in EPAC output.
        [string] $Description,

        # The ID of a policyMetadata object with more about the group, such as a control's details.
        [string] $AdditionalMetadataId
    )

    $location = [BylawSourceLocation]::FromInvocation($MyInvocation, 'DefinitionGroup')
    $frame = Test-BylawParent -Keyword 'DefinitionGroup' -Allowed 'Initiative' -Location $location
    if ($null -eq $frame) {
        return
    }
    $properties = 'DisplayName', 'Category', 'Description', 'AdditionalMetadataId'
    $resolve = @{
        Keyword   = 'DefinitionGroup'
        Code      = 'BYL1064'
        Bound     = $PSBoundParameters
        ValidKeys = $properties
        Example   = "DefinitionGroup 'AC-2' @{ DisplayName = 'Account Management' }"
        Location  = $location
    }
    $spec = Resolve-BylawOptionTable @resolve
    if ($null -eq $spec) {
        return
    }
    foreach ($key in @('Name') + $properties) {
        if ($spec.Contains($key)) {
            $text = $null
            if (-not (ConvertTo-BylawOptionString -Value $spec[$key] -Result ([ref] $text))) {
                Add-BylawDiagnostic -Severity Error -Code 'BYL1064' -Location $location -Message "DefinitionGroup's $key is a $($spec[$key].GetType().Name). Give it as a string."
                return
            }
            $spec[$key] = $text
        }
    }
    $groupName = [string] $spec['Name']
    if ([string]::IsNullOrWhiteSpace($groupName)) {
        Add-BylawDiagnostic -Severity Error -Code 'BYL1057' -Location $location -Message "DefinitionGroup needs a name, e.g. DefinitionGroup 'AC-2' -DisplayName 'Account Management'."
        return
    }
    $group = [BylawDefinitionGroup]::new($groupName)
    $group.Location = $location
    foreach ($property in $properties) {
        if ($spec.Contains($property)) {
            $group.$property = $spec[$property]
        }
    }
    $frame.Node.Groups.Add($group)
}
