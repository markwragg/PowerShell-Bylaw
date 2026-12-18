# Behaviour tests written from a policy (ADR-0063), for New-BylawTest: a Pester file for a
# .bylaw.ps1 file's policies, for the user to rename and add to.
#
# Each test's resource is one Test-BylawCompliance gave the result the test expects. For each policy:
# the fields its if reads, from the compiled JSON, each with values its conditions suggest; a
# resource with those values that complies; then each value changed in turn, kept as a test when the
# result is NonCompliant or NotApplicable. For AuditIfNotExists and DeployIfNotExists, the same for
# the related resource's existence condition. A resource that can't be found is left with a TODO, so
# the test fails until it is filled in, rather than claiming what wasn't checked.

$script:BylawScaffoldAbsent = [pscustomobject]@{ Absent = $true }
$script:BylawScaffoldExampleTypes = 'Microsoft.Storage/storageAccounts', 'Microsoft.Network/virtualNetworks'
$script:BylawScaffoldOpposites = @{ Enabled = 'Disabled'; Disabled = 'Enabled'; Allow = 'Deny'; Deny = 'Allow'; On = 'Off'; Off = 'On'; True = 'False'; False = 'True' }
$script:BylawScaffoldMaxCandidates = 128
# The most values a field is tried with. Some built-in rules list hundreds of images, such as 441
# imagePublisher conditions in one Community Policy rule, and trying each of them in each search took
# minutes for a test the first few values already find.
$script:BylawScaffoldMaxValues = 16
# The subscription the tests give a policy that reads subscription().
$script:BylawScaffoldSubscription = [ordered]@{
    id             = '/subscriptions/00000000-0000-0000-0000-000000000000'
    subscriptionId = '00000000-0000-0000-0000-000000000000'
    tenantId       = '00000000-0000-0000-0000-000000000001'
    displayName    = 'example'
}
# A candidate resource keeps the request it's made in under this key, which no resource has, so
# the request's claims and address are searched and changed as its fields are (ADR-0044).
$script:BylawScaffoldRequestKey = ' requestContext'
# The API version of the request for a policy that reads requestContext().apiVersion, when the
# policy's comparisons of it allow it, or it compares it with none (Get-BylawScaffoldApiVersion): a
# recent one, as a deployment today would use.
$script:BylawScaffoldApiVersion = '2023-05-01'

function Get-BylawScaffoldText {
    # The test file's text, for the Build-Bylaw -PassThru results of one .bylaw.ps1 file, with at
    # least one policy.
    [OutputType([string])]
    param(
        [Parameter(Mandatory)] [object[]] $Results,
        [Parameter(Mandatory)] [string] $SourceFile,
        # How the test imports Bylaw.
        [string] $ImportLine = 'Import-Module Bylaw -Force',
        # The source is a policy definition's JSON file, which the tests read as it is.
        [switch] $Json,
        # The scope the build needed for its initiatives' members, which nothing else sets.
        [string] $DefinitionScope,
        # The project the file is built in, as its initiative's members are in other files.
        [string] $ProjectPath
    )

    $policies = @($Results | Where-Object Kind -EQ 'Policy')
    $aliasPaths = Get-BylawScaffoldAliasPath -Policy $policies[0]
    $file = [System.IO.Path]::GetFileName($SourceFile)
    $single = $policies.Count -eq 1 -and @($Results).Count -eq 1

    $lines = [System.Collections.Generic.List[string]]::new()
    $lines.Add("# Behaviour tests for $file, written by New-BylawTest.")
    $lines.Add('# Each resource is one Test-BylawCompliance gave the result its test expects. Rename the')
    $lines.Add('# tests for what they mean, change the values to ones that matter to you, and add the')
    $lines.Add('# cases that are missing. Run them with Invoke-Pester.')
    $lines.Add('')
    $lines.Add('BeforeAll {')
    $lines.Add("    $ImportLine")
    $lines.Add('')
    $quotedFile = ConvertTo-BylawQuotedContent $file
    $build = "Build-Bylaw (Join-Path `$PSScriptRoot '$quotedFile') -PassThru"
    if ($ProjectPath) {
        # The file doesn't build alone, so the tests build its project and keep its results.
        $relative = [System.IO.Path]::GetRelativePath([System.IO.Path]::GetDirectoryName($SourceFile), $ProjectPath)
        $project = if ($relative -eq '.') { '$PSScriptRoot' } else { "(Join-Path `$PSScriptRoot '$(ConvertTo-BylawQuotedContent $relative)')" }
        $lines.Add("    # The initiative's members are in other files, so its project is built, for this file's results.")
        $build = "Build-Bylaw $project -PassThru"
    }
    if ($DefinitionScope -and @($Results | Where-Object Kind -EQ 'Initiative')) {
        $lines.Add("    # The initiative's members need a scope to build, and these tests read only its policies.")
        $build += " -DefinitionScope '$(ConvertTo-BylawQuotedContent $DefinitionScope)'"
    }
    if ($ProjectPath) {
        $build += " | Where-Object { [System.IO.Path]::GetFullPath(`$_.SourceFile) -eq (Join-Path `$PSScriptRoot '$quotedFile') }"
    }
    if ($Json) {
        # Test-BylawCompliance and the assertions read a policy definition's JSON file by its path.
        $lines.Add("    `$script:Policy = Join-Path `$PSScriptRoot '$(ConvertTo-BylawQuotedContent $file)'")
    }
    elseif ($single) {
        $lines.Add("    `$script:Policy = $build")
    }
    else {
        $lines.Add("    `$script:Results = $build")
    }
    $lines.Add('}')

    foreach ($policy in $policies) {
        $lines.Add('')
        foreach ($line in (Get-BylawScaffoldDescribe -Policy $policy -AliasPaths $aliasPaths -Single:$single)) {
            $lines.Add($line)
        }
    }
    ($lines -join "`n") + "`n"
}

function Get-BylawScaffoldAliasPath {
    # Each alias's path, from the snapshot Test-BylawCompliance reads for the policy: aliasCache in
    # the bylaw.json above its source, the user cache, or the bundled snapshot. None when that can't
    # be read: then an alias of the policy's type is taken to be under properties, which
    # Test-BylawCompliance checks.
    param([Parameter(Mandatory)] [object] $Policy)

    try {
        $settings = Read-BylawSettingsFile -Path (Find-BylawSettingsFile -StartPath (Get-BylawEvaluatorPolicyFolder -Policy $Policy))
        Read-BylawAliasPathData -SnapshotPath (Resolve-BylawAliasSnapshotPath -SettingsAliasCache $settings.Settings.AliasCache)
    }
    catch {
        Write-Verbose "No alias paths for $($Policy.Name): $($_.Exception.Message)"
        $null
    }
}

# The scope an initiative's members are given when nothing sets one, for the scaffold's build and
# the tests it writes. Only plain JSON initiatives read the scope, and the tests read only policies,
# so any scope will do.
$script:BylawScaffoldDefinitionScope = '/providers/Microsoft.Management/managementGroups/bylaw-tests'

function Get-BylawScaffoldBuildResult {
    # The Build-Bylaw -PassThru results for a file or folder, built in memory, as { Results;
    # DefinitionScope; ProjectPath }. A file builds alone, except one whose initiative's members are
    # in other files (BYL3120): then its project is built, the folder of the bylaw.json above it or
    # its own, which ProjectPath returns, and its results are kept. A plain JSON initiative with no scope to give its members (BYL4012)
    # is built with $script:BylawScaffoldDefinitionScope, which DefinitionScope then returns. A
    # build that fails throws its errors, one a line. Its blocks and summary on the console are
    # dropped.
    param([Parameter(Mandatory)] [string] $Path, [bool] $IsFile, [bool] $Restricted)

    $build = @{ PassThru = $true; Restricted = $Restricted; ErrorAction = 'Stop'; WarningAction = 'SilentlyContinue'; InformationAction = 'Ignore'; WhatIf = $false; Confirm = $false }
    $target = $Path
    $scope = $null
    while ($true) {
        try {
            $results = @(Build-Bylaw -Path $target @build 6>$null)
            if ($target -ne $Path) {
                $comparison = if ($IsWindows) { [System.StringComparison]::OrdinalIgnoreCase } else { [System.StringComparison]::Ordinal }
                $results = @($results | Where-Object { [string]::Equals([System.IO.Path]::GetFullPath($_.SourceFile), $Path, $comparison) })
            }
            $project = if ($target -ne $Path) { $target } else { $null }
            return [pscustomobject]@{ Results = $results; DefinitionScope = $scope; ProjectPath = $project }
        }
        catch {
            $failure = $_
        }
        # Build again only when every error is one of these, and each is fixed once.
        $codes = @(if ($failure.Exception -is [BylawCompileException]) { $failure.Exception.Diagnostics | Where-Object Severity -EQ ([BylawSeverity]::Error) | ForEach-Object { $_.Code } | Select-Object -Unique })
        $again = $codes.Count -gt 0
        foreach ($code in $codes) {
            if ($code -eq 'BYL3120' -and $IsFile -and $target -eq $Path) {
                $folder = [System.IO.Path]::GetDirectoryName($Path)
                $settings = Find-BylawSettingsFile -StartPath $folder
                $target = if ($settings) { [System.IO.Path]::GetDirectoryName($settings) } else { $folder }
            }
            elseif ($code -eq 'BYL4012' -and -not $scope) {
                $scope = $script:BylawScaffoldDefinitionScope
                $build['DefinitionScope'] = $scope
            }
            else {
                $again = $false
            }
        }
        if (-not $again) {
            break
        }
    }
    throw (New-BylawErrorRecord -Message "$Path doesn't build, so there are no tests to write:`n$($failure.Exception.Message)" -Id 'BylawTestBuildFailed' -Category InvalidData)
}

function Get-BylawScaffoldJsonResult {
    # A policy definition's JSON file as a Build-Bylaw -PassThru result, for the scaffold: its name,
    # and its JSON with a properties object. Throws, with what is wrong, for a policy set definition
    # or anything else that isn't a policy definition.
    param([Parameter(Mandatory)] [string] $Path)

    $name = [System.IO.Path]::GetFileName($Path)
    $fail = {
        param([string] $Message, [string] $Id)
        throw (New-BylawErrorRecord -Message $Message -Id $Id -Category InvalidData)
    }
    try {
        $definition = ConvertFrom-Json -InputObject ([System.IO.File]::ReadAllText($Path)) -AsHashtable -Depth 100
    }
    catch {
        & $fail "$name isn't JSON: $($_.Exception.Message)" 'BylawTestInvalidJson'
    }
    if ($definition -isnot [System.Collections.IDictionary]) { & $fail "$name isn't a policy definition: it holds no JSON object." 'BylawTestNotPolicy' }
    $properties = if ($definition['properties'] -is [System.Collections.IDictionary]) { $definition['properties'] } else { $definition }
    if ($properties.Contains('policyDefinitions')) {
        & $fail "$name is an initiative (a policy set definition), so it has no policies to test: an initiative's behaviour is its policies'. Give New-BylawTest its policies' files." 'BylawTestNoPolicies'
    }
    if ($properties['policyRule'] -isnot [System.Collections.IDictionary]) {
        & $fail "$name isn't a policy definition: it has no policyRule." 'BylawTestNotPolicy'
    }
    $policyName = if ($definition['name'] -is [string] -and $definition['name']) { $definition['name'] } else { [System.IO.Path]::GetFileNameWithoutExtension($Path) }
    $json = [ordered]@{ name = $policyName; properties = $properties } | ConvertTo-Json -Depth 100
    [pscustomobject]@{ PSTypeName = 'Bylaw.BuildResult'; Kind = 'Policy'; Name = $policyName; Json = $json; SourceFile = $Path }
}

function Get-BylawScaffoldImportLine {
    # How a test imports Bylaw: by name, or a module's path from the test's folder, as the
    # repository's examples import its source.
    param([string] $ModulePath, [Parameter(Mandatory)] [string] $TestFolder, [Parameter(Mandatory)] [System.Management.Automation.PSCmdlet] $Cmdlet)

    if (-not $ModulePath) {
        return 'Import-Module Bylaw -Force'
    }
    $full = [System.IO.Path]::GetFullPath($Cmdlet.GetUnresolvedProviderPathFromPSPath($ModulePath))
    $relative = [System.IO.Path]::GetRelativePath($TestFolder, $full)
    if ([System.IO.Path]::IsPathRooted($relative)) {
        return "Import-Module '$(ConvertTo-BylawQuotedContent $full)' -Force"
    }
    "Import-Module (Join-Path `$PSScriptRoot '$(ConvertTo-BylawQuotedContent $relative.Replace([string][char]92, '/'))') -Force"
}

function Get-BylawScaffoldDescribe {
    param([Parameter(Mandatory)] [object] $Policy, [AllowNull()] [object] $AliasPaths, [switch] $Single)

    $json = $Policy.Json | ConvertFrom-Json -AsHashtable
    $properties = $json['properties']
    $rule = $properties['policyRule']
    $title = if ($properties['displayName']) { $properties['displayName'] } else { $Policy.Name }

    # Values for the parameters: the defaults, and for one with none, a value to change.
    $definitions = if ($properties['parameters']) { $properties['parameters'] } else { @{} }
    $values = [ordered]@{}
    $chosen = [ordered]@{}
    # The parameters a type condition reads, such as type equals [parameters('resourceType')].
    $typeLeaves = [System.Collections.Generic.List[hashtable]]::new()
    Get-BylawScaffoldLeaf -Condition $rule['if'] -Leaves $typeLeaves -Parameters @{}
    $typeParameters = @(foreach ($leaf in $typeLeaves) {
            if ($leaf.Field -eq 'type' -and $leaf.Operator -in 'equals', 'in' -and $leaf.Value -is [string] -and $leaf.Value -match "^\[parameters\('([^']+)'\)\]$") { $Matches[1] }
        })
    foreach ($name in @($definitions.PSBase.Keys)) {
        $definition = $definitions[$name]
        $allowed = @(if ($definition['allowedValues']) { $definition['allowedValues'] })
        if ($definition.ContainsKey('defaultValue')) {
            $values[$name] = $definition['defaultValue']
            # A Disabled effect applies to nothing, so the tests take the first other one.
            if ("$($definition['defaultValue'])" -eq 'Disabled' -and $rule['then']['effect'] -match "parameters\('$([regex]::Escape($name))'\)") {
                $other = @($allowed | Where-Object { "$_" -ne 'Disabled' }) | Select-Object -First 1
                if ($other) { $values[$name] = $other; $chosen[$name] = $other }
            }
            continue
        }
        $value = if ($allowed.Count) { $allowed[0] }
        elseif ($name -in $typeParameters) {
            if ($definition['type'] -eq 'Array') { , @($script:BylawScaffoldExampleTypes[0]) } else { $script:BylawScaffoldExampleTypes[0] }
        }
        else {
            switch ($definition['type']) {
                'Array' { , @(if ($definition['metadata'] -and $definition['metadata']['strongType'] -eq 'location') { 'uksouth' } else { 'example' }) }
                'Integer' { 1 }
                'Float' { 1 }
                'Boolean' { $true }
                'Object' { @{} }
                'DateTime' { '2026-01-01T00:00:00Z' }
                default { if ($definition['metadata'] -and $definition['metadata']['strongType'] -eq 'location') { 'uksouth' } else { 'example' } }
            }
        }
        $values[$name] = $value
        $chosen[$name] = $value
    }

    $effect = Resolve-BylawScaffoldValue -Value $rule['then']['effect'] -Parameters $values
    $details = $rule['then']['details']
    $ifNotExists = "$effect" -match '^(audit|deploy)IfNotExists$' -and $details -is [System.Collections.IDictionary] -and $details['type']

    $leaves = [System.Collections.Generic.List[hashtable]]::new()
    Get-BylawScaffoldLeaf -Condition $rule['if'] -Leaves $leaves -Parameters $values
    $type = Get-BylawScaffoldType -Leaves $leaves -Parameters $values
    $knownType = [bool] $type
    if (-not $type) { $type = $script:BylawScaffoldExampleTypes[0] }
    $apiVersion = if ($Policy.Json -match 'requestContext\(\)\.apiVersion') { Get-BylawScaffoldApiVersion -Rule $rule -Parameters $values } else { $null }
    $main = New-BylawScaffoldSubject -Type $type -Leaves $leaves -Parameters $values -AliasPaths $AliasPaths -WithId:$ifNotExists -WithRequest:($Policy.Json -match 'requestContext\(\)') -ApiVersion $(if ($apiVersion) { $apiVersion.Version })

    $usesGroup = $Policy.Json -match 'resourceGroup\(\)'
    $usesSubscription = $Policy.Json -match 'subscription\(\)'
    $usesRequest = $Policy.Json -match 'requestContext\(\)'
    $groupTags = [ordered]@{}
    foreach ($leaf in $leaves) {
        if ($leaf.Field -match "^tags\[\s*'?([^'\]]+)'?\s*\]$" -or $leaf.Field -match '^tags\.(.+)$') { $groupTags[$Matches[1]] = 'example' }
    }
    $context = @{
        Policy       = $Policy
        Parameters   = $values
        # The resource group's id, the one the example resources' ids are under, for
        # resourceGroup().id, and its tags, for resourceGroup().tags: each tag the policy reads.
        Group        = if ($usesGroup) { [ordered]@{ id = '/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-example'; name = 'rg-example'; location = 'uksouth'; tags = $groupTags } } else { $null }
        Subscription = if ($usesSubscription) { $script:BylawScaffoldSubscription } else { $null }
    }
    $tail = ''
    if ($chosen.Count) { $tail += ' -Parameters $Parameters' }
    if ($usesGroup) { $tail += ' -ResourceGroup $ResourceGroup' }
    if ($usesSubscription) { $tail += ' -Subscription $Subscription' }
    # The arguments without the request, for a test that changes it.
    $plainTail = $tail
    if ($usesRequest) { $tail += ' -RequestContext (New-RequestContext)' }
    $verb = Get-BylawScaffoldVerb -Effect "$effect"

    $mainName = Get-BylawScaffoldFunctionName -Type $type
    $setup = [System.Collections.Generic.List[string]]::new()
    $tests = [System.Collections.Generic.List[string]]::new()

    if ($ifNotExists) {
        $relatedType = [string] $details['type']
        # A type given by an expression, such as one that picks a virtual machine's or an Arc
        # machine's extension type from field('type'), worked out for the resource.
        if (Test-BylawEvaluatorExpression -Value $relatedType) {
            $worked = Resolve-BylawScaffoldExpression -Value $relatedType -Resource $main.Base -Context $context -AliasPaths $AliasPaths
            if ($worked -is [string] -and $worked) { $relatedType = $worked }
        }
        $relatedName = Get-BylawScaffoldFunctionName -Type $relatedType
        if ($relatedName -eq $mainName) { $relatedName = $relatedName -replace '^New-', 'New-Related' }
        $relatedLeaves = [System.Collections.Generic.List[hashtable]]::new()
        if ($details['existenceCondition']) {
            Get-BylawScaffoldLeaf -Condition $details['existenceCondition'] -Leaves $relatedLeaves -Parameters $values
        }
        # The name the related resource must have: as written, or a parameter's value, such as a
        # diagnostic setting's profileName.
        $named = $null
        if ($details['name'] -is [string]) {
            $resolvedName = Resolve-BylawScaffoldValue -Value $details['name'] -Parameters $values
            if ($resolvedName -is [string] -and $resolvedName) { $named = $resolvedName }
        }
        $related = New-BylawScaffoldSubject -Type $relatedType -Leaves $relatedLeaves -Parameters $values -AliasPaths $AliasPaths -RelatedTo $main.Base -Name $named

        # The resource the policy applies to: one that is NonCompliant with no related resources.
        $applies = Find-BylawScaffoldResource -Subject $main -Context $context -Expected 'NonCompliant' -Related @()
        # The related resource that satisfies the existence condition, for the resource found.
        $mainResource = if ($applies) { $applies.Resource } else { New-BylawScaffoldResource -Subject $main -Choice $main.First }
        # An existence condition often compares a related field with the resource's own, such as
        # targetResourceId with [concat(resourceGroup().id, '/providers/...', field('name'))]: with
        # the resource found, those values can be worked out.
        if ($applies) {
            $worked = @(Resolve-BylawScaffoldRelatedLeaf -Leaves $relatedLeaves -Resource $mainResource -Context $context -AliasPaths $AliasPaths)
            if (@($worked | Where-Object { $_.ContainsKey('Worked') }).Count) {
                $relatedLeaves = [System.Collections.Generic.List[hashtable]]::new()
                foreach ($leaf in $worked) { $relatedLeaves.Add($leaf) }
                $related = New-BylawScaffoldSubject -Type $relatedType -Leaves $relatedLeaves -Parameters $values -AliasPaths $AliasPaths -RelatedTo $main.Base -Name $named
            }
        }
        $satisfies = if ($applies) { Find-BylawScaffoldResource -Subject $related -Context $context -Expected 'Compliant' -Resource $mainResource } else { $null }
        $relatedResource = if ($satisfies) { $satisfies.Resource } else { New-BylawScaffoldResource -Subject $related -Choice $related.First }

        $parts = Split-BylawScaffoldRequest -Resource $mainResource
        Add-BylawScaffoldFunction -Lines $setup -Name $mainName -Resource $parts.Resource -Comment $(if ($applies) { "$(Get-BylawScaffoldNoun $type -Article -Capital) the policy applies to." } else { "TODO: $(Get-BylawScaffoldNoun $type -Article) the policy applies to. Bylaw couldn't find one." })
        $setup.Add('')
        if ($usesRequest) {
            Add-BylawScaffoldFunction -Lines $setup -Name 'New-RequestContext' -Resource $parts.Request -Comment (Get-BylawScaffoldRequestComment -Request $parts.Request -ApiVersion $apiVersion)
            $setup.Add('')
        }
        Add-BylawScaffoldFunction -Lines $setup -Name $relatedName -Resource $relatedResource -Comment $(if ($satisfies) { "$(Get-BylawScaffoldNoun $relatedType -Article -Capital) that satisfies the existence condition." } else { "TODO: $(Get-BylawScaffoldNoun $relatedType -Article) that satisfies the existence condition. Bylaw couldn't find one." })

        $relatedNoun = Get-BylawScaffoldNoun $relatedType
        $aRelated = Get-BylawScaffoldNoun $relatedType -Article
        Add-BylawScaffoldIt -Lines $tests -Name "complies with $aRelated" -Body @("$mainName | Should -BeCompliantWith `$Policy -Related ($relatedName)$tail")
        Add-BylawScaffoldIt -Lines $tests -Name "$verb without $aRelated" -Body @("$mainName | Should -ViolatePolicy `$Policy -Related @()$tail")

        if ($applies -and $satisfies) {
            foreach ($change in (Get-BylawScaffoldChange -Subject $related -Choice $satisfies.Choice -Context $context -Resource $mainResource)) {
                if ($change.Result -ne 'NonCompliant') { continue }
                $body = @("`$related = $relatedName") + (Get-BylawScaffoldAssignment -Variable 'related' -Change $change) + @("$mainName | Should -ViolatePolicy `$Policy -Related `$related$tail")
                Add-BylawScaffoldIt -Lines $tests -Name "$verb when its $relatedNoun's $($change.Description)" -Body $body
            }
            foreach ($change in (Get-BylawScaffoldChange -Subject $main -Choice $applies.Choice -Context $context -Related @($relatedResource))) {
                if ($change.Result -ne 'NotApplicable') { continue }
                $body = Get-BylawScaffoldChangeBody -Change $change -Function $mainName -Assertion 'Should -NotApplyTo $Policy -Related @()' -Tail $tail -PlainTail $plainTail
                Add-BylawScaffoldIt -Lines $tests -Name "isn't checked when $($change.Description)" -Body $body
            }
        }
    }
    else {
        $noun = Get-BylawScaffoldNoun $type
        $aNoun = Get-BylawScaffoldNoun $type -Article -Capital
        # A resource that complies, and one a single change makes violate it, when there is one.
        $found = Find-BylawScaffoldResource -Subject $main -Context $context -Expected 'Compliant' -Near 'NonCompliant'
        # A policy nothing complies with, such as a Manual one or one on the request, starts from a
        # resource that violates it.
        $violating = if (-not $found) { Find-BylawScaffoldResource -Subject $main -Context $context -Expected 'NonCompliant' } else { $null }
        $base = if ($found) { $found } else { $violating }
        $resource = if ($base) { $base.Resource } else { New-BylawScaffoldResource -Subject $main -Choice $main.First }
        $comment = if ($found) { "$aNoun that complies." } elseif ($violating) { "$aNoun the policy finds non-compliant. Bylaw couldn't find one that complies." } else { "$aNoun, for the tests to change." }
        $parts = Split-BylawScaffoldRequest -Resource $resource
        Add-BylawScaffoldFunction -Lines $setup -Name $mainName -Resource $parts.Resource -Comment $comment
        if ($usesRequest) {
            $setup.Add('')
            Add-BylawScaffoldFunction -Lines $setup -Name 'New-RequestContext' -Resource $parts.Request -Comment (Get-BylawScaffoldRequestComment -Request $parts.Request -ApiVersion $apiVersion)
        }
        $violations = 0
        $exempt = 0
        # A Modify or Append policy's violations are tested by what remediation makes of them
        # (ADR-0069).
        $remediates = "$effect" -in 'Modify', 'Append'
        $undecided = $null
        if (-not $base) {
            # Nothing either complies or violates: say why, rather than write tests that fail.
            $arguments = @{ Policy = $Policy; Resource = $parts.Resource; Parameters = $values; WarningAction = 'SilentlyContinue' }
            if ($context.Group) { $arguments.ResourceGroup = $context.Group }
            if ($context.Subscription) { $arguments.Subscription = $context.Subscription }
            if ($null -ne $parts.Request) { $arguments.RequestContext = $parts.Request }
            $undecided = (Test-BylawCompliance @arguments).Reason
        }
        if ($undecided) {
            $tests.Add('')
            $tests.Add("    # Test-BylawCompliance can't say whether $(Get-BylawScaffoldNoun $type -Article) complies with this policy:")
            foreach ($line in (Split-BylawScaffoldComment -Text $undecided)) { $tests.Add("    # $line") }
        }
        elseif ($violating) {
            $violations++
            $remediation = if ($remediates) { Get-BylawScaffoldRemediation -Context $context -Resource $violating.Resource } else { $null }
            $test = Get-BylawScaffoldViolationTest -Name $verb -Body @("$mainName | Should -ViolatePolicy `$Policy$tail") -Remediation $remediation
            Add-BylawScaffoldIt -Lines $tests -Name $test.Name -Body $test.Body
        }
        else {
            Add-BylawScaffoldIt -Lines $tests -Name 'complies' -Body @("$mainName | Should -BeCompliantWith `$Policy$tail")
        }
        if ($base) {
            $changes = @(Get-BylawScaffoldChange -Subject $main -Choice $base.Choice -Context $context)
            # The violations first, then what the policy doesn't check.
            foreach ($change in @($changes | Where-Object Result -EQ 'NonCompliant') + @($changes | Where-Object Result -EQ 'NotApplicable')) {
                if ($change.Result -eq 'NonCompliant' -and $found -and $violations -lt 6) {
                    $violations++
                    $body = Get-BylawScaffoldChangeBody -Change $change -Function $mainName -Assertion 'Should -ViolatePolicy $Policy' -Tail $tail -PlainTail $plainTail
                    $remediation = if ($remediates) { Get-BylawScaffoldRemediation -Context $context -Resource $change.Resource } else { $null }
                    $test = Get-BylawScaffoldViolationTest -Name "$verb when $($change.Description)" -Body $body -Remediation $remediation
                    Add-BylawScaffoldIt -Lines $tests -Name $test.Name -Body $test.Body
                }
                elseif ($change.Result -eq 'NotApplicable' -and $exempt -lt 3) {
                    $exempt++
                    $body = Get-BylawScaffoldChangeBody -Change $change -Function $mainName -Assertion 'Should -NotApplyTo $Policy' -Tail $tail -PlainTail $plainTail
                    Add-BylawScaffoldIt -Lines $tests -Name "isn't checked when $($change.Description)" -Body $body
                }
            }
        }
        if ($violations -eq 0 -and -not $undecided) {
            $tests.Add('')
            $tests.Add("    It '$(ConvertTo-BylawScaffoldTestName "$verb when TODO")' {")
            $tests.Add("        # TODO: change what makes the $noun break the policy. Bylaw couldn't find a change that does.")
            $tests.Add("        `$resource = $mainName")
            $tests.Add("        `$resource | Should -ViolatePolicy `$Policy$tail")
            $tests.Add('    }')
        }
        if ($exempt -eq 0 -and $knownType) {
            $other = @($script:BylawScaffoldExampleTypes | Where-Object { $_ -ne $type })[0]
            $resource = [ordered]@{ type = $other; name = 'example' }
            if ($null -ne $parts.Request) { $resource[$script:BylawScaffoldRequestKey] = $parts.Request }
            if (@(Invoke-BylawScaffoldEvaluation -Context $context -Resources @(, $resource))[0] -eq 'NotApplicable') {
                Add-BylawScaffoldIt -Lines $tests -Name "doesn't apply to $(Get-BylawScaffoldNoun $other -Article)" -Body @("@{ type = '$other'; name = 'example' } | Should -NotApplyTo `$Policy$tail")
            }
        }
    }

    $out = [System.Collections.Generic.List[string]]::new()
    $out.Add("Describe '$(ConvertTo-BylawScaffoldTestName $title)' {")
    $out.Add('    BeforeAll {')
    if (-not $Single) {
        $out.Add("        `$script:Policy = `$Results | Where-Object Name -EQ '$(ConvertTo-BylawQuotedContent $Policy.Name)'")
    }
    if ($chosen.Count) {
        $out.Add('        # Values for the parameters with no default, or a Disabled one: change them to ones you assign.')
        $out.Add("        `$script:Parameters = $(ConvertTo-BylawScaffoldLiteral -Value $chosen -Indent 8)")
    }
    if ($usesGroup) {
        $out.Add("        `$script:ResourceGroup = $(ConvertTo-BylawScaffoldLiteral -Value $context.Group -Indent 8)")
    }
    if ($usesSubscription) {
        $out.Add("        `$script:Subscription = $(ConvertTo-BylawScaffoldLiteral -Value $context.Subscription -Indent 8)")
    }
    if ($out.Count -gt 2) { $out.Add('') }
    foreach ($line in $setup) { $out.Add($(if ($line) { "        $line" } else { '' })) }
    $out.Add('    }')
    foreach ($line in $tests) { $out.Add($line) }
    $out.Add('}')
    $out
}

function Resolve-BylawScaffoldValue {
    # A condition's value, with [parameters('x')], a resource group's tag and current() replaced by
    # their values. $script:BylawScaffoldAbsent for any other expression, which the scaffold can't work
    # out.
    param([AllowNull()] [object] $Value, [System.Collections.IDictionary] $Parameters, [System.Collections.IDictionary] $Currents)

    if ($Value -is [string] -and $Value.StartsWith('[[')) { return $Value.Substring(1) }
    if ($Value -isnot [string] -or -not $Value.StartsWith('[')) { return (Write-BylawScaffoldValue $Value) }
    if ($Value -match "^\[parameters\('([^']+)'\)\]$" -and $Parameters -and $Parameters.Contains($Matches[1])) {
        return (Write-BylawScaffoldValue $Parameters[$Matches[1]])
    }
    if ($Value -match "^\[resourceGroup\(\)\.tags\[") { return 'example' }
    if ($Value -match "^\[subscription\(\)\.(\w+)\]$" -and $script:BylawScaffoldSubscription.Contains($Matches[1])) { return $script:BylawScaffoldSubscription[$Matches[1]] }
    if ($Value -match "^\[current\(('([^']*)')?\)\]$" -and $Currents) {
        $name = if ($Matches[2]) { $Matches[2] } else { '' }
        if ($Currents.Contains($name)) {
            $source = Resolve-BylawScaffoldValue -Value $Currents[$name] -Parameters $Parameters
            if (-not [object]::ReferenceEquals($source, $script:BylawScaffoldAbsent) -and @($source).Count) { return @($source)[0] }
        }
    }
    $script:BylawScaffoldAbsent
}

function Resolve-BylawScaffoldRelatedLeaf {
    # An existence condition's field conditions, with each value that is an expression
    # Resolve-BylawScaffoldValue can't work out, such as one that reads field() or resourceGroup(),
    # evaluated for the resource the policy applies to: in an existence condition, field() reads it
    # (ADR-0038). Each one worked out is a copy, marked Worked; the others are as they were.
    param(
        [Parameter(Mandatory)] [AllowEmptyCollection()] [System.Collections.Generic.List[hashtable]] $Leaves,
        [Parameter(Mandatory)] [System.Collections.IDictionary] $Resource,
        [Parameter(Mandatory)] [hashtable] $Context,
        [AllowNull()] [object] $AliasPaths
    )

    foreach ($leaf in $Leaves) {
        $alone = Resolve-BylawScaffoldValue -Value $leaf.Value -Parameters $Context.Parameters
        $open = (Test-BylawEvaluatorExpression -Value $leaf.Value) -and $leaf.Currents.Count -eq 0 -and [object]::ReferenceEquals($alone, $script:BylawScaffoldAbsent)
        if ($open) {
            $value = Resolve-BylawScaffoldExpression -Value $leaf.Value -Resource $Resource -Context $Context -AliasPaths $AliasPaths
            if (-not [object]::ReferenceEquals($value, $script:BylawScaffoldAbsent)) {
                $copy = $leaf.Clone()
                $copy.Value = $value
                $copy.Worked = $true
                $copy
                continue
            }
        }
        $leaf
    }
}

function Resolve-BylawScaffoldExpression {
    # An expression evaluated for a resource, as an existence condition's are, where field() reads
    # the resource the policy applies to (ADR-0038). $script:BylawScaffoldAbsent when the evaluator
    # can't, or when its value is null or reads as an expression again.
    param(
        [Parameter(Mandatory)] [string] $Value,
        [Parameter(Mandatory)] [System.Collections.IDictionary] $Resource,
        [Parameter(Mandatory)] [hashtable] $Context,
        [AllowNull()] [object] $AliasPaths
    )

    $parts = Split-BylawScaffoldRequest -Resource $Resource
    $evaluation = New-BylawEvaluatorContext -Resource $parts.Resource -Parameters $Context.Parameters -AliasPaths $AliasPaths -ResourceGroup $Context.Group -Subscription $Context.Subscription -RequestContext $parts.Request
    try {
        $worked = Resolve-BylawEvaluatorOperand -Value $Value -Context $evaluation
        if ($null -ne $worked -and -not ($worked -is [string] -and $worked.StartsWith('['))) { return , $worked }
    }
    catch [System.NotSupportedException] {
        Write-Verbose $_.Exception.Message
    }
    $script:BylawScaffoldAbsent
}

function Write-BylawScaffoldValue {
    # A value as one object: a list whole, and anything else as it is.
    param([AllowNull()] [object] $Value)
    if ($Value -is [System.Collections.IList]) { , $Value } else { $Value }
}

function Resolve-BylawScaffoldField {
    # A field, with [concat(...)] of text and parameters worked out, such as tags[costCenter] for
    # [concat('tags[', parameters('tagName'), ']')]. $null for any other expression.
    param([string] $Field, [System.Collections.IDictionary] $Parameters)

    if (-not $Field.StartsWith('[')) { return $Field }
    if ($Field -notmatch '^\[concat\((.*)\)\]$') { return $null }
    $arguments = $Matches[1]
    $text = ''
    # Each argument, one after another: anything else, such as field('name'), isn't worked out.
    $at = 0
    foreach ($part in [regex]::Matches($arguments, "\G\s*(?:'((?:[^']|'')*)'|parameters\('([^']+)'\))\s*(?:,|$)")) {
        $at = $part.Index + $part.Length
        if ($part.Groups[1].Success) { $text += $part.Groups[1].Value.Replace("''", "'") }
        elseif ($Parameters -and $Parameters.Contains($part.Groups[2].Value) -and $Parameters[$part.Groups[2].Value] -is [string]) { $text += $Parameters[$part.Groups[2].Value] }
        else { return $null }
    }
    if ($at -ne $arguments.Length) { return $null }
    $text
}

function Get-BylawScaffoldLeaf {
    # The field conditions in a condition, each @{ Field; Operator; Value; Currents }, with those in
    # a count's where. Currents are the value counts' values, by name, for current().
    param(
        [AllowNull()] [object] $Condition,
        [Parameter(Mandatory)] [AllowEmptyCollection()] [System.Collections.Generic.List[hashtable]] $Leaves,
        [System.Collections.IDictionary] $Parameters,
        [hashtable] $Currents = @{}
    )

    if ($Condition -isnot [System.Collections.IDictionary]) { return }
    foreach ($group in 'allOf', 'anyOf') {
        if ($Condition.Contains($group)) {
            foreach ($child in @($Condition[$group])) { Get-BylawScaffoldLeaf -Condition $child -Leaves $Leaves -Parameters $Parameters -Currents $Currents }
            return
        }
    }
    if ($Condition.Contains('not')) {
        Get-BylawScaffoldLeaf -Condition $Condition['not'] -Leaves $Leaves -Parameters $Parameters -Currents $Currents
        return
    }
    if ($Condition.Contains('count')) {
        $count = $Condition['count']
        if ($count -is [System.Collections.IDictionary] -and $count['where']) {
            $inner = $Currents.Clone()
            if ($count.Contains('value')) {
                $inner[$(if ($count['name']) { [string] $count['name'] } else { '' })] = $count['value']
                if (-not $inner.ContainsKey('')) { $inner[''] = $count['value'] }
            }
            Get-BylawScaffoldLeaf -Condition $count['where'] -Leaves $Leaves -Parameters $Parameters -Currents $inner
        }
        return
    }
    if ($Condition.Contains('value') -and $Condition['value'] -is [string]) {
        $leaf = Get-BylawScaffoldRequestLeaf -Condition $Condition -Currents $Currents
        if ($leaf) { $Leaves.Add($leaf) }
        return
    }
    if ($Condition.Contains('field') -and $Condition['field'] -is [string]) {
        $field = Resolve-BylawScaffoldField -Field $Condition['field'] -Parameters $Parameters
        if (-not $field) { return }
        foreach ($operator in 'equals', 'notEquals', 'like', 'notLike', 'match', 'notMatch', 'matchInsensitively', 'notMatchInsensitively', 'contains', 'notContains', 'in', 'notIn', 'containsKey', 'notContainsKey', 'less', 'lessOrEquals', 'greater', 'greaterOrEquals', 'exists') {
            if ($Condition.Contains($operator)) {
                $value = $Condition[$operator]
                if ($field -eq 'tags' -and $operator -match 'ontainsKey$') {
                    # A tag by its name, present or not.
                    $key = Resolve-BylawScaffoldValue -Value $value -Parameters $Parameters
                    if ($key -is [string]) { $Leaves.Add(@{ Field = "tags[$key]"; Operator = 'exists'; Value = $true; Currents = $Currents }) }
                    return
                }
                $Leaves.Add(@{ Field = $field; Operator = $operator; Value = $value; Currents = $Currents })
                return
            }
        }
    }
}

function Get-BylawScaffoldRequestLeaf {
    # A value condition on the request, as Caller compiles it (ADR-0044), as a leaf whose Path is in
    # the request: a claim read with tryGet, whether the identity has a claim, whether a list claim
    # holds a member, and whether the client's address is in a range. $null for any other.
    param([System.Collections.IDictionary] $Condition, [hashtable] $Currents)

    $operator = @('equals', 'notEquals', 'like', 'notLike', 'match', 'notMatch', 'matchInsensitively', 'notMatchInsensitively', 'contains', 'notContains', 'in', 'notIn', 'less', 'lessOrEquals', 'greater', 'greaterOrEquals', 'exists') |
        Where-Object { $Condition.Contains($_) } | Select-Object -First 1
    if (-not $operator) { return }
    $expression = $Condition['value']
    $identity = "requestContext\(\)\.identity,\s*'((?:[^']|'')+)'"
    $request = @{ Name = $script:BylawScaffoldRequestKey; Array = $false }
    # An argument as a condition's value: a string, or [parameters('x')].
    $argument = {
        param([string] $Text)
        if ($Text -match "^'((?:[^']|'')*)'$") { return $Matches[1].Replace("''", "'") }
        if ($Text -match "^parameters\('[^']+'\)$") { return "[$Text]" }
        $null
    }
    # A leaf on a claim of the identity.
    $claimLeaf = {
        param([string] $Claim, [string] $Operator, [AllowNull()] [object] $Value)
        @{
            Field    = "requestContext().identity['$Claim']"
            Operator = $Operator
            Value    = $Value
            Currents = $Currents
            Path     = @($request, @{ Name = 'identity'; Array = $false }, @{ Name = $Claim; Array = $false })
            Label    = "the caller's $Claim claim"
        }
    }
    if ($expression -match "^\[tryGet\($identity\)\]$") {
        return (& $claimLeaf $Matches[1].Replace("''", "'") $operator $Condition[$operator])
    }
    if ($expression -match "^\[contains\($identity\)\]$") {
        return (& $claimLeaf $Matches[1].Replace("''", "'") 'exists' $true)
    }
    if ($expression -match "^\[contains\(split\(tryGet\($identity\),\s*','\),\s*(.+)\)\]$") {
        $claim = $Matches[1].Replace("''", "'")
        $member = & $argument $Matches[2].Trim()
        if ($null -eq $member) { return }
        return (& $claimLeaf $claim 'equals' $member)
    }
    if ($expression -match '^\[ipRangeContains\((.+),\s*requestContext\(\)\.clientIpAddress\)\]$') {
        $range = & $argument $Matches[1].Trim()
        if ($null -eq $range) { return }
        return @{
            Field    = 'requestContext().clientIpAddress'
            Operator = 'ipRange'
            Value    = $range
            Currents = $Currents
            Path     = @($request, @{ Name = 'clientIpAddress'; Array = $false })
            Label    = "the caller's IP address"
        }
    }
    $null
}

function Get-BylawScaffoldAddress {
    # Two addresses for a range: one in it, and one just past it, or just before it at the top of its
    # family's addresses. @() for text that isn't a range.
    param([string] $Range)

    try { $parsed = ConvertTo-BylawEvaluatorIpRange -Text $Range -Expression $Range }
    catch { return @() }
    $length = if ($parsed.Family -eq 'InterNetworkV6') { 16 } else { 4 }
    $top = [System.Numerics.BigInteger]::Subtract([System.Numerics.BigInteger]::Pow(2, $length * 8), [System.Numerics.BigInteger]::One)
    # The second address of a range larger than one, as the first of a CIDR range is its network's.
    $inside = if ($parsed.End.CompareTo($parsed.Start) -gt 0) { [System.Numerics.BigInteger]::Add($parsed.Start, [System.Numerics.BigInteger]::One) } else { $parsed.Start }
    $outside = if ($parsed.End.CompareTo($top) -lt 0) { [System.Numerics.BigInteger]::Add($parsed.End, [System.Numerics.BigInteger]::One) }
    elseif ($parsed.Start.CompareTo([System.Numerics.BigInteger]::Zero) -gt 0) { [System.Numerics.BigInteger]::Subtract($parsed.Start, [System.Numerics.BigInteger]::One) }
    else { $null }
    @(foreach ($number in @($inside, $outside)) {
            if ($null -eq $number) { continue }
            $bytes = [byte[]]::new($length)
            $little = $number.ToByteArray()
            for ($index = 0; $index -lt $length -and $index -lt $little.Length; $index++) { $bytes[$length - 1 - $index] = $little[$index] }
            [System.Net.IPAddress]::new($bytes).ToString()
        })
}

function Split-BylawScaffoldRequest {
    # A candidate resource as @{ Resource; Request }: the resource without the request it's made in,
    # and that request, or $null.
    param([Parameter(Mandatory)] [System.Collections.IDictionary] $Resource)

    if (-not $Resource.Contains($script:BylawScaffoldRequestKey)) { return @{ Resource = $Resource; Request = $null } }
    $copy = [ordered]@{}
    foreach ($key in @($Resource.PSBase.Keys)) { if ($key -ne $script:BylawScaffoldRequestKey) { $copy[$key] = $Resource[$key] } }
    @{ Resource = $copy; Request = $Resource[$script:BylawScaffoldRequestKey] }
}

function Get-BylawScaffoldRequestComment {
    # What the request function gives, as comment lines: the request, with its API version, the
    # caller's claims or IP address, and where the API version came from.
    param([AllowNull()] [System.Collections.IDictionary] $Request, [hashtable] $ApiVersion)

    $what = @(
        if ($Request -and $Request.Contains('apiVersion') -and -not $ApiVersion) { 'its API version' }
        if ($Request -and $Request.Contains('identity')) { "the caller's claims" }
        if ($Request -and $Request.Contains('clientIpAddress')) { "the caller's IP address" }
    )
    $text = if ($what.Count -gt 1) { "The request it is made in, with $(($what | Select-Object -SkipLast 1) -join ', ') and $($what[-1])." }
    elseif ($what.Count) { "The request it is made in, with $($what[0])." }
    else { 'The request it is made in.' }
    if ($Request -and $Request.Contains('apiVersion') -and $ApiVersion) {
        $text += switch ($ApiVersion.Source) {
            'Recent' { " The policy's conditions take API versions $($ApiVersion.Conditions), and this is a recent one" }
            'Policy' { " The policy's conditions take API versions $($ApiVersion.Conditions), and this is one" }
            'Some' { " No API version meets all the policy's conditions on it ($($ApiVersion.Conditions)), and this one meets the most" }
            default { ' Its API version is a placeholder, as the policy compares it with none' }
        }
        $text += ': change it to the one your deployments use.'
    }
    Split-BylawScaffoldComment -Text $text
}

function Get-BylawScaffoldApiVersion {
    # The API version the scaffold's request has, for a policy that reads requestContext().apiVersion,
    # as @{ Version; Source; Conditions }. The policy's comparisons of it with a version, written out
    # or a parameter's value, in an ARM function, such as a Modify operation's condition
    # [greaterOrEquals(requestContext().apiVersion, '2019-04-01')], or in a value condition, are
    # cut-offs: Bylaw doesn't know which API versions have which properties, so it takes them at
    # their word. Source is Recent for $script:BylawScaffoldApiVersion when it meets them all, Policy
    # for a version near a cut-off when it doesn't but that one does, Some when no version meets them
    # all and it meets the most, and Placeholder, for $script:BylawScaffoldApiVersion, when the policy
    # compares it with none. Conditions are the comparisons in words, for the comment.
    param([AllowNull()] [object] $Rule, [System.Collections.IDictionary] $Parameters)

    $values = $Parameters
    $constraints = [System.Collections.Generic.List[hashtable]]::new()
    $argument = "'(?:[^']|'')*'|parameters\(\s*'[^']+'\s*\)"
    $api = 'requestContext\(\)\.apiVersion'
    # The operator with the API version on its right, as one with it on the left.
    $flipped = @{ less = 'greater'; lessorequals = 'greaterOrEquals'; greater = 'less'; greaterorequals = 'lessOrEquals'; equals = 'equals' }
    $resolve = {
        param([string] $Text)
        if ($Text -match "^'((?:[^']|'')*)'$") { return $Matches[1].Replace("''", "'") }
        if ($Text -match "^parameters\(\s*'([^']+)'\s*\)$" -and $values -and $values.Contains($Matches[1]) -and $values[$Matches[1]] -is [string]) {
            return $values[$Matches[1]]
        }
        $null
    }
    $add = {
        param([string] $Operator, [AllowNull()] [object] $Version)
        if ($Version -is [string] -and $Version) { $constraints.Add(@{ Operator = $Operator; Version = $Version }) }
    }
    $visit = {
        param([AllowNull()] [object] $Node)
        if ($Node -is [string]) {
            foreach ($match in [regex]::Matches($Node, "(?i)\b(lessOrEquals|less|greaterOrEquals|greater|equals)\(\s*$api\s*,\s*($argument)\s*\)")) {
                & $add $match.Groups[1].Value (& $resolve $match.Groups[2].Value)
            }
            foreach ($match in [regex]::Matches($Node, "(?i)\b(lessOrEquals|less|greaterOrEquals|greater|equals)\(\s*($argument)\s*,\s*$api\s*\)")) {
                & $add $flipped[$match.Groups[1].Value.ToLowerInvariant()] (& $resolve $match.Groups[2].Value)
            }
        }
        elseif ($Node -is [System.Collections.IDictionary]) {
            if ($Node.Contains('value') -and $Node['value'] -is [string] -and $Node['value'] -match "^\[\s*$api\s*\]$") {
                foreach ($operator in 'equals', 'notEquals', 'less', 'lessOrEquals', 'greater', 'greaterOrEquals') {
                    if (-not $Node.Contains($operator)) { continue }
                    $value = $Node[$operator]
                    if ($value -is [string] -and $value -match "^\[\s*($argument)\s*\]$") { $value = & $resolve $Matches[1] }
                    elseif ($value -is [string] -and $value.StartsWith('[[')) { $value = $value.Substring(1) }
                    elseif ($value -is [string] -and $value.StartsWith('[')) { $value = $null }
                    & $add $operator $value
                }
            }
            foreach ($key in @($Node.PSBase.Keys)) { & $visit $Node[$key] }
        }
        elseif ($Node -is [System.Collections.IEnumerable]) {
            foreach ($item in $Node) { & $visit $item }
        }
    }
    & $visit $Rule
    if ($constraints.Count -eq 0) { return @{ Version = $script:BylawScaffoldApiVersion; Source = 'Placeholder'; Conditions = '' } }

    # Compared as ARM's functions compare text, ordinally.
    $meets = {
        param([string] $Candidate, [hashtable] $Constraint)
        $order = [string]::CompareOrdinal($Candidate, $Constraint.Version)
        switch ($Constraint.Operator) {
            'equals' { $order -eq 0 }
            'notEquals' { $order -ne 0 }
            'less' { $order -lt 0 }
            'lessOrEquals' { $order -le 0 }
            'greater' { $order -gt 0 }
            default { $order -ge 0 }
        }
    }
    # The comparisons in words, for the comment, such as 'from 2019-04-01 on'.
    $phrases = [System.Collections.Generic.List[string]]::new()
    foreach ($constraint in $constraints) {
        $phrase = switch ($constraint.Operator) {
            'equals' { $constraint.Version }
            'notEquals' { "other than $($constraint.Version)" }
            'less' { "before $($constraint.Version)" }
            'lessOrEquals' { "up to $($constraint.Version)" }
            'greater' { "after $($constraint.Version)" }
            default { "from $($constraint.Version) on" }
        }
        if (-not $phrases.Contains($phrase)) { $phrases.Add($phrase) }
    }
    $conditions = $phrases -join ' and '

    # A recent version, as a deployment today uses, when it meets them all: the policy's versions are
    # cut-offs, not ones a deployment uses.
    if (@($constraints | Where-Object { -not (& $meets $script:BylawScaffoldApiVersion $_) }).Count -eq 0) {
        return @{ Version = $script:BylawScaffoldApiVersion; Source = 'Recent'; Conditions = $conditions }
    }

    # Each version compared with, and the ones just before and after it: a day either way for a
    # date, and the date's preview after it otherwise.
    $candidates = [System.Collections.Generic.List[string]]::new()
    foreach ($constraint in $constraints) {
        $version = $constraint.Version
        $near = @($version)
        $date = [datetime]::MinValue
        if ($version -match '^(\d{4}-\d{2}-\d{2})(.*)$' -and [datetime]::TryParseExact($Matches[1], 'yyyy-MM-dd', [cultureinfo]::InvariantCulture, 'None', [ref] $date)) {
            $near += $date.AddDays(-1).ToString('yyyy-MM-dd', [cultureinfo]::InvariantCulture), $date.AddDays(1).ToString('yyyy-MM-dd', [cultureinfo]::InvariantCulture)
        }
        else {
            $near += "$version-preview"
        }
        foreach ($candidate in $near) { if (-not $candidates.Contains($candidate)) { $candidates.Add($candidate) } }
    }
    # Of those that meet the most, one the policy names, then the newest.
    $named = @($constraints | ForEach-Object { $_.Version })
    $best = $null
    $bestCount = -1
    $bestNamed = $false
    foreach ($candidate in $candidates) {
        $count = @($constraints | Where-Object { & $meets $candidate $_ }).Count
        $isNamed = $candidate -cin $named
        $better = $count -gt $bestCount -or ($count -eq $bestCount -and (
                ($isNamed -and -not $bestNamed) -or ($isNamed -eq $bestNamed -and [string]::CompareOrdinal($candidate, $best) -gt 0)))
        if ($better) {
            $best = $candidate
            $bestCount = $count
            $bestNamed = $isNamed
        }
    }
    @{ Version = $best; Source = $(if ($bestCount -eq $constraints.Count) { 'Policy' } else { 'Some' }); Conditions = $conditions }
}

function Get-BylawScaffoldChangeBody {
    # The lines of a test that changes one field: of the resource, or of the request it's made in.
    param([hashtable] $Change, [string] $Function, [string] $Assertion, [string] $Tail, [string] $PlainTail)

    if (@($Change.Path)[0].Name -eq $script:BylawScaffoldRequestKey) {
        $inRequest = @{ Path = @($Change.Path | Select-Object -Skip 1); Value = $Change.Value }
        return @('$request = New-RequestContext') + (Get-BylawScaffoldAssignment -Variable 'request' -Change $inRequest) + @("$Function | $Assertion$PlainTail -RequestContext `$request")
    }
    @("`$resource = $Function") + (Get-BylawScaffoldAssignment -Variable 'resource' -Change $Change) + @("`$resource | $Assertion$Tail")
}

function Get-BylawScaffoldRemediation {
    # What a Modify or Append policy's remediation makes of a resource that violates it (ADR-0069):
    # @{ State; Reason }. State is Fixed when the remediated copy complies, NotFixed when it
    # doesn't, Denied when Azure would deny the request rather than change it, and Unapplied when
    # the evaluator couldn't apply the operations.
    param([hashtable] $Context, [System.Collections.IDictionary] $Resource)

    $parts = Split-BylawScaffoldRequest -Resource $Resource
    $arguments = @{ Policy = $Context.Policy; Parameters = $Context.Parameters; WarningAction = 'SilentlyContinue' }
    if ($Context.Group) { $arguments.ResourceGroup = $Context.Group }
    if ($Context.Subscription) { $arguments.Subscription = $Context.Subscription }
    if ($null -ne $parts.Request) { $arguments.RequestContext = $parts.Request }
    try {
        $result = Test-BylawCompliance @arguments -Resource $parts.Resource
        if ($result.Result -ne 'NonCompliant') { return $null }
        if ($null -eq $result.Remediated) {
            $blocked = @($result.Operations | Where-Object { $_.State -in 'Unknown', 'Denied' }) | Select-Object -First 1
            if ($blocked -and $blocked.State -eq 'Denied') {
                return @{ State = 'Denied'; Reason = "$($blocked.Path), $($blocked.Operation): $($blocked.Reason)" }
            }
            $why = if ($blocked) { "$($blocked.Path), $($blocked.Operation), is $($blocked.State): $($blocked.Reason)" } else { 'no operation applied' }
            return @{ State = 'Unapplied'; Reason = $why }
        }
        $again = Test-BylawCompliance @arguments -Resource $result.Remediated
        if ($again.Result -eq 'Compliant') { return @{ State = 'Fixed'; Reason = '' } }
        @{ State = 'NotFixed'; Reason = "$($again.Result): $($again.Reason)" }
    }
    catch {
        Write-Verbose $_.Exception.Message
        $null
    }
}

function Get-BylawScaffoldViolationTest {
    # A violation test for a Modify or Append policy, by what remediation makes of the resource:
    # Should -BeRemediatedBy when the remediated copy complies; when it doesn't, the same, marked
    # TODO, as it fails until the policy or the test is changed; and when Azure would deny the
    # request, or the operations can't be applied, Should -ViolatePolicy with the reason.
    # @{ Name; Body }.
    param([string] $Name, [string[]] $Body, [AllowNull()] [hashtable] $Remediation)

    if ($null -eq $Remediation) { return @{ Name = $Name; Body = $Body } }
    $remediated = [string[]] $Body.Clone()
    $remediated[-1] = $remediated[-1].Replace('Should -ViolatePolicy', 'Should -BeRemediatedBy')
    switch ($Remediation.State) {
        'Fixed' {
            return @{ Name = $Name; Body = $remediated }
        }
        'NotFixed' {
            $text = "TODO: the policy's operations leave it non-compliant. $($Remediation.Reason) Fix the operations, or assert Should -Not -BeRemediatedBy if that's intended."
            $lines = @(foreach ($line in (Split-BylawScaffoldComment -Text $text)) { "# $line" })
            return @{ Name = "$Name, TODO: it is still non-compliant once remediated"; Body = $lines + $remediated }
        }
        'Denied' {
            $lines = @(foreach ($line in (Split-BylawScaffoldComment -Text "It isn't remediated: $($Remediation.Reason)")) { "# $line" })
            return @{ Name = $Name; Body = $lines + $Body }
        }
        default {
            $lines = @(foreach ($line in (Split-BylawScaffoldComment -Text "Test-BylawCompliance can't apply the operations, so this tests only the violation. $($Remediation.Reason)")) { "# $line" })
            return @{ Name = $Name; Body = $lines + $Body }
        }
    }
}

function Get-BylawScaffoldType {
    # The resource type the conditions name: the first a type condition equals, or is in.
    param([System.Collections.Generic.List[hashtable]] $Leaves, [System.Collections.IDictionary] $Parameters)

    foreach ($leaf in $Leaves) {
        if ($leaf.Field -eq 'type' -and $leaf.Operator -in 'equals', 'in') {
            $value = Resolve-BylawScaffoldValue -Value $leaf.Value -Parameters $Parameters
            if ([object]::ReferenceEquals($value, $script:BylawScaffoldAbsent)) { continue }
            $first = @($value) | Select-Object -First 1
            if ($first -is [string] -and -not $first.StartsWith('[')) { return $first }
        }
    }
    $null
}

function ConvertTo-BylawScaffoldPath {
    # Where a field is in a resource: a list of @{ Name; Array }, or $null when it can't be placed.
    param([Parameter(Mandatory)] [string] $Field, [Parameter(Mandatory)] [string] $Type, [AllowNull()] [object] $AliasPaths)

    $lower = $Field.ToLowerInvariant()
    $text = $null
    if ($lower -in 'type', 'fullname', 'id') { return }
    if ($lower -in 'name', 'kind', 'location') { $text = $lower }
    elseif ($Field -match "^tags\[\s*'?([^'\]]+)'?\s*\]$" -or $Field -match '^tags\.(.+)$') { return @(@{ Name = 'tags'; Array = $false }, @{ Name = $Matches[1]; Array = $false }) }
    elseif ($lower -eq 'tags') { return }
    elseif ($lower.StartsWith('identity.') -or $lower.StartsWith('sku.') -or $lower -eq 'identity') { $text = $Field }
    elseif ($Field.Contains('/')) {
        if ($AliasPaths -and $AliasPaths.ContainsKey($Type) -and $AliasPaths[$Type].ContainsKey($Field)) {
            $text = $AliasPaths[$Type][$Field]
        }
        elseif ($Field.StartsWith("$Type/", [System.StringComparison]::OrdinalIgnoreCase)) {
            $text = 'properties.' + $Field.Substring($Type.Length + 1)
        }
        else { return }
    }
    else { return }
    @(foreach ($segment in $text.Split('.')) {
            if ($segment.EndsWith('[*]')) { @{ Name = $segment.Substring(0, $segment.Length - 3); Array = $true } }
            else { @{ Name = $segment; Array = $false } }
        })
}

function Get-BylawScaffoldCandidate {
    # Values to try for a field condition: ones that make it true and ones that make it false.
    param([Parameter(Mandatory)] [hashtable] $Leaf, [System.Collections.IDictionary] $Parameters)

    $value = Resolve-BylawScaffoldValue -Value $Leaf.Value -Parameters $Parameters -Currents $Leaf.Currents
    if ([object]::ReferenceEquals($value, $script:BylawScaffoldAbsent)) { return @() }
    $other = 'other-value'
    switch -Regex ($Leaf.Operator) {
        '^exists$' { return @('example') }
        '^ipRange$' { return @(Get-BylawScaffoldAddress -Range ([string] (@($value) | Select-Object -First 1))) }
        '^(equals|notEquals)$' {
            if ($value -is [bool]) { return @($value, -not $value) }
            if ($value -is [int] -or $value -is [long] -or $value -is [double] -or $value -is [decimal]) { return @($value, ($value + 1)) }
            if ($value -is [string]) {
                $opposite = if ($script:BylawScaffoldOpposites.ContainsKey($value)) { $script:BylawScaffoldOpposites[$value] } else { $other }
                return @($value, $opposite)
            }
            return @(, $value)
        }
        '^(in|notIn)$' {
            $first = @($value) | Select-Object -First 1
            return @($(if ($null -ne $first) { $first }), $other)
        }
        '^(like|notLike)$' { return @(([string] $value).Replace('*', 'example').Replace('?', 'x'), $other) }
        'atch' {
            $sample = -join @(foreach ($character in ([string] $value).ToCharArray()) { switch ($character) { '#' { '0' } '?' { 'a' } '.' { 'x' } default { $character } } })
            return @($sample, $other)
        }
        'ontainsKey' { return @(@{ $value = 'example' }, @{}) }
        'ontains' { return @("example-$value", $other) }
        '^(less|greater)' {
            if ($value -isnot [ValueType] -or $value -is [bool]) { return @() }
            switch ($Leaf.Operator) {
                'less' { return @(($value - 1), $value) }
                'lessOrEquals' { return @($value, ($value + 1)) }
                'greater' { return @(($value + 1), $value) }
                default { return @($value, ($value - 1)) }
            }
        }
    }
    @()
}

function New-BylawScaffoldSubject {
    # A resource to search for: its fixed fields, and each field the conditions read with the values
    # to try, $script:BylawScaffoldAbsent last for the field left out.
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Creates an in-memory object only.')]
    param(
        [Parameter(Mandatory)] [string] $Type,
        [System.Collections.Generic.List[hashtable]] $Leaves,
        [System.Collections.IDictionary] $Parameters,
        [AllowNull()] [object] $AliasPaths,
        [switch] $WithId,
        # Whether the policy reads the request it is made in, kept under the request key.
        [switch] $WithRequest,
        # The request's API version, for a policy that reads it.
        [string] $ApiVersion,
        [System.Collections.IDictionary] $RelatedTo,
        [string] $Name
    )

    $group = '/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-example'
    $base = [ordered]@{ type = $Type; name = if ($Name) { $Name } else { 'example' } }
    if ($RelatedTo) {
        $parentType = [string] $RelatedTo['type']
        if ($Type.StartsWith("$parentType/", [System.StringComparison]::OrdinalIgnoreCase) -and $Type.Split('/').Count -eq $parentType.Split('/').Count + 1) {
            $base['name'] = "$($RelatedTo['name'])/$($base['name'])"
            $base['id'] = "$($RelatedTo['id'])/$($Type.Split('/')[-1])/$($base['name'].Split('/')[-1])"
        }
        elseif ($Type.Split('/')[0] -eq 'Microsoft.Insights' -or $Type -match '^Microsoft\.(Security|Authorization)/') {
            # An extension resource, on the resource.
            $base['id'] = "$($RelatedTo['id'])/providers/$Type/$($base['name'])"
        }
        else {
            $base['id'] = "$group/providers/$Type/$($base['name'])"
        }
    }
    elseif ($WithId) {
        $base['id'] = "$group/providers/$Type/$($base['name'])"
    }
    if ($Type -notmatch '^Microsoft\.(Insights|Authorization|Security)/') { $base['location'] = 'uksouth' }
    if ($WithRequest) {
        $base[$script:BylawScaffoldRequestKey] = [ordered]@{}
        if ($ApiVersion) { $base[$script:BylawScaffoldRequestKey]['apiVersion'] = $ApiVersion }
    }

    $fields = [System.Collections.Generic.List[hashtable]]::new()
    foreach ($leaf in $Leaves) {
        if ($leaf.Field -eq 'type') { continue }
        if ($leaf.ContainsKey('Path') -and -not $WithRequest) { continue }
        $path = @(if ($leaf.ContainsKey('Path')) { $leaf.Path } else { ConvertTo-BylawScaffoldPath -Field $leaf.Field -Type $Type -AliasPaths $AliasPaths })
        if ($path.Count -eq 0) { continue }
        $key = ($path | ForEach-Object { $_.Name + $(if ($_.Array) { '[*]' }) }) -join '.'
        $entry = $fields | Where-Object { $_.Key -eq $key } | Select-Object -First 1
        if (-not $entry) {
            $label = if ($leaf.ContainsKey('Label')) { $leaf.Label } else { Get-BylawScaffoldLabel -Field $leaf.Field -Type $Type -Path $path }
            $entry = @{ Key = $key; Path = $path; Label = $label; Values = [System.Collections.Generic.List[object]]::new() }
            $fields.Add($entry)
        }
        foreach ($candidate in (Get-BylawScaffoldCandidate -Leaf $leaf -Parameters $Parameters)) {
            $text = ConvertTo-Json -InputObject $candidate -Compress -Depth 5
            if ($null -ne $candidate -and -not @($entry.Values | Where-Object { (ConvertTo-Json -InputObject $_ -Compress -Depth 5) -eq $text })) {
                $entry.Values.Add($candidate)
            }
        }
    }
    foreach ($entry in $fields) {
        if ($entry.Values.Count -eq 0) { $entry.Values.Add('example') }
        if ($entry.Values.Count -gt $script:BylawScaffoldMaxValues) {
            # The first values, which the first conditions suggest, and a value none of them match.
            $kept = [System.Collections.Generic.List[object]]::new()
            foreach ($value in $entry.Values.GetRange(0, $script:BylawScaffoldMaxValues - 1)) { $kept.Add($value) }
            $other = if ($entry.Values.Contains('other-value')) { 'other-value' } else { $entry.Values[$script:BylawScaffoldMaxValues - 1] }
            if (-not $kept.Contains($other)) { $kept.Add($other) } else { $kept.Add($entry.Values[$script:BylawScaffoldMaxValues - 1]) }
            $entry.Values = $kept
        }
        $entry.Values.Add($script:BylawScaffoldAbsent)
    }
    @{ Base = $base; Fields = $fields; First = [int[]] @(foreach ($entry in $fields) { 0 }) }
}

function Get-BylawScaffoldLabel {
    param([string] $Field, [string] $Type, [object[]] $Path)

    if ($Path[0].Name -eq 'tags') { return "the $($Path[1].Name) tag" }
    if ($Field.StartsWith("$Type/", [System.StringComparison]::OrdinalIgnoreCase)) { return $Field.Substring($Type.Length + 1) }
    if ($Field.Contains('/')) { return $Field.Split('/')[-1] }
    $Field
}

function New-BylawScaffoldResource {
    # The resource for a choice of each field's value, by index.
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Creates an in-memory object only.')]
    param([Parameter(Mandatory)] [hashtable] $Subject, [Parameter(Mandatory)] [AllowEmptyCollection()] [int[]] $Choice)

    $resource = Copy-BylawScaffoldValue $Subject.Base
    for ($index = 0; $index -lt $Subject.Fields.Count; $index++) {
        $field = $Subject.Fields[$index]
        Set-BylawScaffoldField -Resource $resource -Path $field.Path -Value $field.Values[$Choice[$index]]
    }
    $resource
}

function Copy-BylawScaffoldValue {
    param([AllowNull()] [object] $Value)

    if ($Value -is [System.Collections.IDictionary]) {
        $copy = [ordered]@{}
        foreach ($key in @($Value.PSBase.Keys)) { $copy[$key] = Copy-BylawScaffoldValue $Value[$key] }
        return $copy
    }
    if ($Value -is [System.Collections.IList]) {
        return , [object[]] @(foreach ($item in $Value) { , (Copy-BylawScaffoldValue $item) })
    }
    $Value
}

function Set-BylawScaffoldField {
    # Sets a field, making the objects and one-element arrays above it; leaves it out for
    # $script:BylawScaffoldAbsent.
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Sets a field of an in-memory object only.')]
    param([System.Collections.IDictionary] $Resource, [object[]] $Path, [AllowNull()] [object] $Value)

    $node = $Resource
    for ($index = 0; $index -lt $Path.Count; $index++) {
        $segment = $Path[$index]
        $last = $index -eq $Path.Count - 1
        if ($last -and -not $segment.Array) {
            if ([object]::ReferenceEquals($Value, $script:BylawScaffoldAbsent)) { $node.Remove($segment.Name) } else { $node[$segment.Name] = Copy-BylawScaffoldValue $Value }
            return
        }
        if ($last) {
            if ([object]::ReferenceEquals($Value, $script:BylawScaffoldAbsent)) { $node.Remove($segment.Name) } else { $node[$segment.Name] = [object[]] @(Copy-BylawScaffoldValue $Value) }
            return
        }
        if ($segment.Array) {
            # An element that isn't an object, such as the 'false' a condition on logs[*] as a whole
            # gives, is replaced by one, for the field under it.
            $list = $node[$segment.Name]
            if ($list -isnot [System.Collections.IList] -or $list.Count -eq 0 -or $list[0] -isnot [System.Collections.IDictionary]) { $node[$segment.Name] = [object[]] @([ordered]@{}) }
            $node = $node[$segment.Name][0]
        }
        else {
            if ($node[$segment.Name] -isnot [System.Collections.IDictionary]) { $node[$segment.Name] = [ordered]@{} }
            $node = $node[$segment.Name]
        }
    }
}

function Invoke-BylawScaffoldEvaluation {
    # Each resource's result, Compliant, NonCompliant, NotApplicable or Inconclusive, in one
    # Test-BylawCompliance call. -Resource evaluates each against that resource, as its related one.
    param([hashtable] $Context, [object[]] $Resources, [object[]] $Related, [System.Collections.IDictionary] $Resource)

    # The searches read only each result, so the evaluator stops at what decides it (Quick).
    $script:BylawEvaluatorQuick = $true
    try {
        Invoke-BylawScaffoldEvaluationOnce -Context $Context -Resources $Resources -Related $Related -Resource $Resource -HasRelated:$PSBoundParameters.ContainsKey('Related')
    }
    finally {
        $script:BylawEvaluatorQuick = $false
    }
}

function Invoke-BylawScaffoldEvaluationOnce {
    # Invoke-BylawScaffoldEvaluation's work. -HasRelated says whether -Related was given, as an
    # empty list is a value too.
    param([hashtable] $Context, [object[]] $Resources, [object[]] $Related, [System.Collections.IDictionary] $Resource, [switch] $HasRelated)

    $arguments = @{ Policy = $Context.Policy; Parameters = $Context.Parameters; ErrorAction = 'Stop'; WarningAction = 'SilentlyContinue' }
    if ($Context.Group) { $arguments.ResourceGroup = $Context.Group }
    if ($Context.Subscription) { $arguments.Subscription = $Context.Subscription }
    if ($Resource) {
        $parts = Split-BylawScaffoldRequest -Resource $Resource
        if ($null -ne $parts.Request) { $arguments.RequestContext = $parts.Request }
        return @(foreach ($candidate in $Resources) { (Test-BylawCompliance @arguments -Resource $parts.Resource -Related @(, $candidate)).Result })
    }
    if ($HasRelated) { $arguments.Related = [object[]] $Related }
    # The request is one for each call, so the resources are evaluated together for each request.
    $results = [object[]]::new($Resources.Count)
    $groups = [ordered]@{}
    $plain = [object[]]::new($Resources.Count)
    $requests = @{}
    for ($index = 0; $index -lt $Resources.Count; $index++) {
        $parts = Split-BylawScaffoldRequest -Resource $Resources[$index]
        $plain[$index] = $parts.Resource
        $key = if ($null -eq $parts.Request) { '' } else { ConvertTo-Json -InputObject $parts.Request -Compress -Depth 10 }
        if (-not $groups.Contains($key)) { $groups[$key] = [System.Collections.Generic.List[int]]::new(); $requests[$key] = $parts.Request }
        $groups[$key].Add($index)
    }
    foreach ($key in @($groups.Keys)) {
        $indices = $groups[$key]
        $call = $arguments.Clone()
        if ($null -ne $requests[$key]) { $call.RequestContext = $requests[$key] }
        try {
            $found = @(Test-BylawCompliance @call -Resource @(foreach ($index in $indices) { , $plain[$index] }))
            if ($found.Count -eq $indices.Count) {
                for ($at = 0; $at -lt $indices.Count; $at++) { $results[$indices[$at]] = $found[$at].Result }
            }
        }
        catch {
            Write-Verbose $_.Exception.Message
        }
    }
    @(foreach ($result in $results) { if ($result) { $result } else { 'Inconclusive' } })
}

function Find-BylawScaffoldResource {
    # The first choice of values whose resource has the result expected: @{ Choice; Resource }, or
    # $null. -Resource is the resource the subject is related to. With -Near, the first choice that
    # also has a neighbour, a choice with one value changed, with that result, if there is one.
    param([hashtable] $Subject, [hashtable] $Context, [string] $Expected, [object[]] $Related, [System.Collections.IDictionary] $Resource, [string] $Near)

    $choices = [System.Collections.Generic.List[int[]]]::new()
    $choice = [int[]] $Subject.First.Clone()
    while ($choices.Count -lt $script:BylawScaffoldMaxCandidates) {
        $choices.Add([int[]] $choice.Clone())
        # The next choice, counting in each field's number of values.
        $index = 0
        while ($index -lt $choice.Count) {
            $choice[$index]++
            if ($choice[$index] -lt $Subject.Fields[$index].Values.Count) { break }
            $choice[$index] = 0
            $index++
        }
        if ($index -ge $choice.Count) { break }
    }
    $resources = @(foreach ($each in $choices) { , (New-BylawScaffoldResource -Subject $Subject -Choice $each) })
    $arguments = @{ Context = $Context; Resources = $resources }
    if ($Resource) { $arguments.Resource = $Resource } elseif ($PSBoundParameters.ContainsKey('Related')) { $arguments.Related = $Related }
    $results = @(Invoke-BylawScaffoldEvaluation @arguments)
    if ($Near) {
        $others = @(for ($index = 0; $index -lt $results.Count; $index++) { if ($results[$index] -eq $Near) { , $choices[$index] } })
        for ($index = 0; $index -lt $results.Count; $index++) {
            if ($results[$index] -ne $Expected) { continue }
            foreach ($other in $others) {
                $differences = 0
                for ($field = 0; $field -lt $other.Count; $field++) { if ($other[$field] -ne $choices[$index][$field]) { $differences++ } }
                if ($differences -eq 1) { return @{ Choice = $choices[$index]; Resource = $resources[$index] } }
            }
        }
    }
    for ($index = 0; $index -lt $results.Count; $index++) {
        if ($results[$index] -eq $Expected) { return @{ Choice = $choices[$index]; Resource = $resources[$index] } }
    }
    $null
}

function Get-BylawScaffoldChange {
    # Each field changed in turn to each of its other values: @{ Path; Value; Description; Result }.
    param([hashtable] $Subject, [int[]] $Choice, [hashtable] $Context, [object[]] $Related, [System.Collections.IDictionary] $Resource)

    $changes = [System.Collections.Generic.List[hashtable]]::new()
    $resources = [System.Collections.Generic.List[object]]::new()
    for ($field = 0; $field -lt $Subject.Fields.Count; $field++) {
        for ($value = 0; $value -lt $Subject.Fields[$field].Values.Count; $value++) {
            if ($value -eq $Choice[$field]) { continue }
            $changed = [int[]] $Choice.Clone()
            $changed[$field] = $value
            $entry = $Subject.Fields[$field]
            $new = $entry.Values[$value]
            $description = if ([object]::ReferenceEquals($new, $script:BylawScaffoldAbsent)) { "$($entry.Label) is missing" }
            else { "$($entry.Label) is $(Format-BylawScaffoldShort $new)" }
            $changedResource = New-BylawScaffoldResource -Subject $Subject -Choice $changed
            $changes.Add(@{ Path = $entry.Path; Value = $new; Description = $description; Field = $field; Resource = $changedResource })
            $resources.Add($changedResource)
        }
    }
    if ($changes.Count -eq 0) { return @() }
    $arguments = @{ Context = $Context; Resources = $resources.ToArray() }
    if ($Resource) { $arguments.Resource = $Resource } elseif ($PSBoundParameters.ContainsKey('Related')) { $arguments.Related = $Related }
    $results = @(Invoke-BylawScaffoldEvaluation @arguments)
    for ($index = 0; $index -lt $changes.Count; $index++) { $changes[$index].Result = $results[$index] }
    # One test for each field and result.
    $seen = @{}
    foreach ($change in $changes) {
        $key = "$($change.Field)|$($change.Result)"
        if ($seen.ContainsKey($key)) { continue }
        $seen[$key] = $true
        $change
    }
}

function Split-BylawScaffoldComment {
    # Text as comment lines of up to 90 characters.
    param([string] $Text)

    $line = ''
    foreach ($word in ($Text -split '\s+')) {
        if ($line -and ($line.Length + $word.Length + 1) -gt 90) { $line; $line = $word }
        else { $line = if ($line) { "$line $word" } else { $word } }
    }
    if ($line) { $line }
}

function Format-BylawScaffoldShort {
    param([AllowNull()] [object] $Value)

    if ($Value -is [bool]) { return $Value.ToString().ToLowerInvariant() }
    if ($Value -is [string] -and $Value.Length -le 40) { return $Value }
    if ($Value -is [ValueType]) { return "$Value" }
    'changed'
}

function Get-BylawScaffoldAssignment {
    # The lines that make a change to a resource in a variable.
    param([string] $Variable, [hashtable] $Change)

    $target = "`$$Variable"
    $path = $Change.Path
    for ($index = 0; $index -lt $path.Count - 1; $index++) {
        $target += (Format-BylawScaffoldMember $path[$index].Name)
        if ($path[$index].Array) { $target += '[0]' }
    }
    $last = $path[-1]
    if ([object]::ReferenceEquals($Change.Value, $script:BylawScaffoldAbsent)) {
        return "$target.Remove('$(ConvertTo-BylawQuotedContent $last.Name)')"
    }
    $value = if ($last.Array) { ConvertTo-BylawScaffoldLiteral -Value ([object[]] @($Change.Value)) -Indent 8 } else { ConvertTo-BylawScaffoldLiteral -Value $Change.Value -Indent 8 }
    "$target$(Format-BylawScaffoldMember $last.Name) = $value"
}

function Format-BylawScaffoldMember([string] $Name) {
    if ($Name -match '^[A-Za-z_][A-Za-z0-9_]*$') { ".$Name" } else { "['$(ConvertTo-BylawQuotedContent $Name)']" }
}

function ConvertTo-BylawScaffoldLiteral {
    # A value as PowerShell: a hashtable on one line when it's short, and otherwise one key a line.
    param([AllowNull()] [object] $Value, [int] $Indent = 0)

    if ($null -eq $Value) { return '$null' }
    if ($Value -is [bool]) { return $(if ($Value) { '$true' } else { '$false' }) }
    if ($Value -is [string]) { return "'$(ConvertTo-BylawQuotedContent $Value)'" }
    if ($Value -is [ValueType]) { return [string]::Format([System.Globalization.CultureInfo]::InvariantCulture, '{0}', $Value) }
    if ($Value -is [System.Collections.IDictionary]) {
        if ($Value.Count -eq 0) { return '@{}' }
        $entries = @(foreach ($key in @($Value.PSBase.Keys)) {
                $name = if ($key -match '^[A-Za-z_][A-Za-z0-9_]*$') { $key } else { "'$(ConvertTo-BylawQuotedContent $key)'" }
                @{ Name = $name; Value = (ConvertTo-BylawScaffoldLiteral -Value $Value[$key] -Indent ($Indent + 4)) }
            })
        $inline = '@{ ' + (($entries | ForEach-Object { "$($_.Name) = $($_.Value)" }) -join '; ') + ' }'
        if ($inline.Length + $Indent -le 100 -and $inline -notmatch "`n") { return $inline }
        $width = ($entries | ForEach-Object { $_.Name.Length } | Measure-Object -Maximum).Maximum
        $pad = ' ' * ($Indent + 4)
        $lines = @('@{') + @($entries | ForEach-Object { "$pad$($_.Name.PadRight($width)) = $($_.Value)" }) + @((' ' * $Indent) + '}')
        return $lines -join "`n"
    }
    if ($Value -is [System.Collections.IEnumerable]) {
        $items = @(foreach ($item in $Value) { ConvertTo-BylawScaffoldLiteral -Value $item -Indent $Indent })
        return '@(' + ($items -join ', ') + ')'
    }
    "'$Value'"
}

function Add-BylawScaffoldFunction {
    param([System.Collections.Generic.List[string]] $Lines, [string] $Name, [System.Collections.IDictionary] $Resource, [string[]] $Comment)

    $Lines.Add("function script:$Name {")
    foreach ($line in $Comment) { $Lines.Add("    # $line") }
    # The literal's first line is indented here; the rest already are.
    $literal = @((ConvertTo-BylawScaffoldLiteral -Value $Resource -Indent 4) -split "`n")
    $Lines.Add("    $($literal[0])")
    foreach ($line in @($literal | Select-Object -Skip 1)) { $Lines.Add($line) }
    $Lines.Add('}')
}

function ConvertTo-BylawScaffoldTestName {
    # A name for a Describe or It, in single quotes: every kind of single quote doubled, and < escaped, as Pester reads <name>
    # as a template, such as <base /> in an API Management policy's display name.
    param([Parameter(Mandatory)] [AllowEmptyString()] [string] $Name)

    (ConvertTo-BylawQuotedContent $Name).Replace('<', '`<')
}

function Add-BylawScaffoldIt {
    param([System.Collections.Generic.List[string]] $Lines, [string] $Name, [string[]] $Body)

    $Lines.Add('')
    $Lines.Add("    It '$(ConvertTo-BylawScaffoldTestName $Name)' {")
    foreach ($line in $Body) {
        foreach ($part in ($line -split "`n")) { $Lines.Add("        $part") }
    }
    $Lines.Add('    }')
}

function Get-BylawScaffoldFunctionName {
    # New-StorageAccount for Microsoft.Storage/storageAccounts.
    param([string] $Type)

    # Letters and digits only, so the name is a command's, whatever the type is.
    $last = $Type.Split('/')[-1] -replace '[^A-Za-z0-9]', ''
    if (-not $last) { $last = 'Resource' }
    $singular = if ($last -match 'ies$') { $last -replace 'ies$', 'y' } elseif ($last -match '(ss|sh|ch|x)es$') { $last -replace 'es$', '' } elseif ($last -match '[^s]s$') { $last -replace 's$', '' } else { $last }
    'New-' + $singular.Substring(0, 1).ToUpperInvariant() + $singular.Substring(1)
}

function Get-BylawScaffoldNoun {
    # storage account for Microsoft.Storage/storageAccounts, and with -Article, a storage account.
    param([string] $Type, [switch] $Article, [switch] $Capital)

    $name = (Get-BylawScaffoldFunctionName -Type $Type).Substring(4)
    $noun = ([regex]::Replace($name, '(?<=[a-z0-9])([A-Z])', ' $1')).ToLowerInvariant()
    if ($Article) { $noun = $(if ($noun -match '^[aeiou]') { 'an' } else { 'a' }) + " $noun" }
    if ($Capital) { $noun = $noun.Substring(0, 1).ToUpperInvariant() + $noun.Substring(1) }
    $noun
}

function Get-BylawScaffoldVerb {
    param([string] $Effect)

    switch ($Effect) {
        'Deny' { 'is denied' }
        'Audit' { 'is audited' }
        'AuditIfNotExists' { 'is audited' }
        'DeployIfNotExists' { 'needs a deployment' }
        'Modify' { 'is modified' }
        'Append' { 'is appended to' }
        'DenyAction' { "can't be deleted" }
        default { 'violates the policy' }
    }
}
