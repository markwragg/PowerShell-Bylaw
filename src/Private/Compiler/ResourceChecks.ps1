# Resource-model traps (#77, group 2 of ADR-0053): a policy that looks right but doesn't apply to
# some requests, because of how a resource provider behaves. They follow azure-policy-linter's
# rules, and are warnings, since Azure accepts the definitions.
#
#   BYL3143  the VM OS type alias, which Azure sets only after the VM is created
#            (vm-os-type-field-alias)
#   BYL3144  an App Service siteConfig setting required without -IfPresent, which Azure can return
#            as null (app-service-config-field-alias)
#   BYL3145  NSG security rules checked one way only, through the security group or as their own
#            resource, with no policy in the build checking the other way. A policy can check both,
#            on more than one type
#            (nsg-security-rule-parent-only-enforcement, nsg-security-rule-child-only-enforcement)
#   BYL3146  an App Service setting checked through siteConfig or sites/config only, with no policy
#            in the build checking the other (app-service-config-field-alias)
#
# A Bylaw policy has one resource type, so the fix for BYL3145 and BYL3146 is a second policy.
# They are checked across the build, once every file has compiled, so a policy that has its
# partner isn't reported, as the linter, reading one definition at a time, would.

$script:BylawVmOsTypeAlias = 'Microsoft.Compute/virtualMachines/storageProfile.osDisk.osType'
$script:BylawNsgType = 'Microsoft.Network/networkSecurityGroups'
$script:BylawNsgRuleType = 'Microsoft.Network/networkSecurityGroups/securityRules'
# sites/siteConfig.X and sites/slots/siteConfig.X; sites/config/X and config/web.X.
$script:BylawSiteConfigPattern = '^Microsoft\.Web/sites(?<slots>/slots)?/siteConfig\.(?<setting>[A-Za-z0-9]+)'
$script:BylawWebConfigPattern = '^Microsoft\.Web/sites(?<slots>/slots)?/config/(?:web\.)?(?<setting>[A-Za-z0-9]+)'

function Get-BylawRuleField {
    # Every field a compiled condition tests, as @{ Name; Location }, including counts and their
    # -Where.
    param([AllowNull()] [object] $Condition, [BylawSourceLocation] $Fallback)

    if ($null -eq $Condition) {
        return
    }
    $here = if ($Condition.Origin -and $Condition.Origin.Location) { $Condition.Origin.Location } else { $Fallback }
    if ($Condition -is [BylawGroup]) {
        foreach ($child in $Condition.Children) {
            Get-BylawRuleField -Condition $child -Fallback $here
        }
        return
    }
    if ($Condition -is [BylawNot]) {
        Get-BylawRuleField -Condition $Condition.Child -Fallback $here
        return
    }
    if ($Condition.PSObject.Properties['Field'] -and $null -ne $Condition.Field) {
        [pscustomobject]@{ Name = (Get-BylawFieldName -Field $Condition.Field); Location = $here }
    }
    if ($Condition -is [BylawCountCondition]) {
        Get-BylawRuleField -Condition $Condition.Where -Fallback $here
    }
}

function Get-BylawStrictRequirement {
    # The assertions in Require blocks where a missing field is a violation by default: at the top
    # level and in groups, not inside Each, Count -Where or When (ADR-0004).
    param([Parameter(Mandatory)] [BylawResourceScope] $Scope)

    $queue = [System.Collections.Generic.List[object]]::new()
    foreach ($requirement in $Scope.Requirements) {
        $queue.AddRange($requirement.Children)
    }
    $index = 0
    while ($index -lt $queue.Count) {
        $node = $queue[$index]
        $index++
        if ($node -is [BylawConditionGroup]) {
            $queue.InsertRange($index, $node.Children)
        }
        elseif ($node -is [BylawAssertion] -and $null -ne $node.Field) {
            $node
        }
    }
}

function Test-BylawResourceTrap {
    # BYL3143 and BYL3144 for one compiled policy.
    [CmdletBinding()]
    [OutputType([BylawDiagnostic])]
    param([Parameter(Mandatory)] [BylawPolicy] $Policy)

    if ($null -eq $Policy.Rule) {
        return
    }
    # AuditIfNotExists and DeployIfNotExists evaluate after the resource is created, and
    # DenyAction and Manual don't look at the request, so the OS type is set when they read it.
    $effect = $Policy.Effect
    $atCreation = -not ($effect -is [BylawIfNotExists] -or $effect -is [BylawDenyAction] -or $effect -is [BylawManual])
    if ($atCreation) {
        $osType = @(Get-BylawRuleField -Condition $Policy.Rule.If -Fallback $Policy.Location | Where-Object { $_.Name -eq $script:BylawVmOsTypeAlias }) | Select-Object -First 1
        if ($osType) {
            [BylawDiagnostic]::new([BylawSeverity]::Warning, 'BYL3143', "The rule tests storageProfile.osDisk.osType, which Azure sets only after the VM is created, so a request to create one doesn't have it, and the policy doesn't apply as intended. Identify the OS from the request instead: osProfile.linuxConfiguration or osProfile.windowsConfiguration exists, or the image (Microsoft.Compute/imagePublisher, imageOffer, imageSku or imageId). Compliance of existing VMs is unaffected.", $osType.Location)
        }
    }

    if ($null -ne $Policy.Resource) {
        $seen = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
        foreach ($assertion in @(Get-BylawStrictRequirement -Scope $Policy.Resource)) {
            $name = Get-BylawFieldName -Field $assertion.Field
            if ($name -notmatch $script:BylawSiteConfigPattern -or $assertion.DslOperator -eq 'Exist' -or $assertion.MissingMode -eq [BylawMissingMode]::IfPresent) {
                continue
            }
            if ($seen.Add($name)) {
                $setting = $Matches['setting']
                [BylawDiagnostic]::new([BylawSeverity]::Warning, 'BYL3144', "Field siteConfig.$setting is required here, so a missing value is a violation, but Azure returns some siteConfig settings as null when it reads an app, and a request can leave them out without changing them. Add -IfPresent, so only a value that is set is checked, and check the setting through Microsoft.Web/sites/config too, which reports it reliably.", $assertion.Location)
            }
        }
    }
}

function Get-BylawPolicyResourceCheck {
    # What a policy checks that has another way in, as strings that cross the runspace boundary:
    # 'nsg|parent' or 'nsg|child', and 'web|<sites or slots>|<setting>|<siteConfig or config>' for
    # an App Service setting that has an alias both ways in the snapshot.
    [OutputType([string])]
    param([Parameter(Mandatory)] [BylawPolicy] $Policy, [BylawAliasSnapshot] $Snapshot)

    if ($null -eq $Policy.Rule) {
        return
    }
    $type = if ($Policy.Resource) { if ($Policy.Resource.ResolvedType) { $Policy.Resource.ResolvedType } else { $Policy.Resource.Type } } else { '' }
    $checks = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    if ($type -eq $script:BylawNsgRuleType) {
        $null = $checks.Add('nsg|child')
    }
    foreach ($field in @(Get-BylawRuleField -Condition $Policy.Rule.If -Fallback $Policy.Location)) {
        $name = $field.Name
        # A property of a rule in the group: securityRules[*].access. A count of securityRules[*]
        # alone, as in ALZ's Modify-NSG, is about the group, which a rule on its own can't change.
        if ($name.StartsWith("$script:BylawNsgType/securityRules[*].", [System.StringComparison]::OrdinalIgnoreCase)) {
            $null = $checks.Add('nsg|parent')
            continue
        }
        # A rule on its own, in a policy on more than one type, as in ALZ's Deny-MgmtPorts-From-Internet.
        if ($name.StartsWith("$script:BylawNsgRuleType/", [System.StringComparison]::OrdinalIgnoreCase)) {
            $null = $checks.Add('nsg|child')
            continue
        }
        foreach ($way in 'siteConfig', 'config') {
            $pattern = if ($way -eq 'siteConfig') { $script:BylawSiteConfigPattern } else { $script:BylawWebConfigPattern }
            if ($name -notmatch $pattern) {
                continue
            }
            $scope = if ($Matches['slots']) { 'slots' } else { 'sites' }
            $setting = $Matches['setting']
            $root = if ($scope -eq 'slots') { 'Microsoft.Web/sites/slots' } else { 'Microsoft.Web/sites' }
            # Only a setting that can be changed both ways: a config alias with a siteConfig one.
            $counterparts = if ($way -eq 'siteConfig') { @("$root/config/$setting", "$root/config/web.$setting") } else { @("$root/siteConfig.$setting") }
            if ($null -eq $Snapshot -or @($counterparts | Where-Object { $Snapshot.FindAlias($_) }).Count -gt 0) {
                $null = $checks.Add("web|$scope|$setting|$way")
            }
        }
    }
    @($checks)
}

function Test-BylawResourceCheckSet {
    # BYL3145 and BYL3146 across the build: a policy that checks one way in, when no policy in the
    # build checks the other. Policies: @{ Name; File; Line; Checks }.
    [CmdletBinding()]
    [OutputType([BylawDiagnostic])]
    param([AllowEmptyCollection()] [object[]] $Policies = @())

    $all = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($policy in $Policies) {
        foreach ($check in @($policy.Checks)) {
            $null = $all.Add($check)
        }
    }
    foreach ($policy in $Policies) {
        $location = [BylawSourceLocation]::new($policy.File, $policy.Line, 0, $null)
        foreach ($check in @($policy.Checks | Sort-Object)) {
            $parts = $check.Split('|')
            if ($parts[0] -eq 'nsg') {
                $other = if ($parts[1] -eq 'parent') { 'nsg|child' } else { 'nsg|parent' }
                if ($all.Contains($other)) {
                    continue
                }
                $message = if ($parts[1] -eq 'parent') {
                    "Policy '$($policy.Name)' checks security rules through the security group's securityRules[*], but a rule can also be created or changed on its own, as a $script:BylawNsgRuleType resource, which Azure evaluates only against that type, and no policy in this build checks it. Add a policy for $script:BylawNsgRuleType, as the network-deny-inbound-from-internet example does."
                }
                else {
                    "Policy '$($policy.Name)' checks security rules as $script:BylawNsgRuleType resources, but they can also be created or changed in the security group's securityRules property, which Azure evaluates only against $script:BylawNsgType, and no policy in this build checks that. Add a policy for $script:BylawNsgType that counts its securityRules[*], as the network-deny-inbound-from-internet example does."
                }
                [BylawDiagnostic]::new([BylawSeverity]::Warning, 'BYL3145', $message, $location)
            }
            elseif ($parts[0] -eq 'web') {
                $otherWay = if ($parts[3] -eq 'siteConfig') { 'config' } else { 'siteConfig' }
                if ($all.Contains("web|$($parts[1])|$($parts[2])|$otherWay")) {
                    continue
                }
                $root = if ($parts[1] -eq 'slots') { 'Microsoft.Web/sites/slots' } else { 'Microsoft.Web/sites' }
                $message = if ($parts[3] -eq 'siteConfig') {
                    "Policy '$($policy.Name)' checks the App Service setting '$($parts[2])' through $root siteConfig, but it can also be changed through the $root/config resource, which Azure evaluates only against that type, and no policy in this build checks it there. Add a policy for $root/config, which also reports compliance on the setting reliably."
                }
                else {
                    "Policy '$($policy.Name)' checks the App Service setting '$($parts[2])' through $root/config, but it can also be changed in the app's siteConfig, which Azure evaluates only against $root, and no policy in this build checks it there. Add a policy for $root that checks siteConfig.$($parts[2]) with -IfPresent."
                }
                [BylawDiagnostic]::new([BylawSeverity]::Warning, 'BYL3146', $message, $location)
            }
        }
    }
}
