# The conformance suite's cases (ADR-0038): policy rules whose answer in Azure the sandbox script
# records, and Conformance.Tests.ps1 compares with Test-BylawCompliance's. Dot-sourced by both, so
# a case is defined once.
#
# Each case is evaluated against one fixture: a free resource the script deploys. A rule made from
# a Condition is "type and name are the fixture's, and the condition", with effect Audit, so
# NonCompliant means the condition is true. A case with If or Then gives that part of the rule
# itself.
#
# Changing a case's rule makes its recording stale: the test skips it until the script records it
# again. Add cases at the end, so the definitions keep their numbers.

$script:BylawConformanceResourceGroup = 'rg-bylaw-conf'

function Get-BylawConformanceFixture {
    # The resources the sandbox script deploys, by key: what to PUT, and the child resources the
    # existence cases look at, which Azure returns inside the parent's properties.
    $tags = [ordered]@{ bylawPresent = 'abc'; bylawEmpty = ''; Env = 'Prod' }
    $rule = {
        param($Name, $Priority, $Port, $Source)
        $properties = [ordered]@{
            protocol                 = 'Tcp'
            sourcePortRange          = '*'
            destinationPortRange     = $Port
            destinationAddressPrefix = '*'
            access                   = 'Allow'
            priority                 = $Priority
            direction                = 'Inbound'
        }
        if ($Source -is [array]) { $properties.sourceAddressPrefixes = $Source } else { $properties.sourceAddressPrefix = $Source }
        [ordered]@{ name = $Name; properties = $properties }
    }
    [ordered]@{
        rt       = [ordered]@{
            Type       = 'Microsoft.Network/routeTables'
            Name       = 'rt-bylaw-conf'
            ApiVersion = '2023-09-01'
            Tags       = $tags
            # No subnets use it, so it has no subnets property: a missing alias of its own type.
            Properties = [ordered]@{
                disableBgpRoutePropagation = $false
                routes                     = @([ordered]@{ name = 'bylaw-route'; properties = [ordered]@{ addressPrefix = '10.0.0.0/24'; nextHopType = 'VnetLocal' } })
            }
            Children   = [ordered]@{ routes = 'Microsoft.Network/routeTables/routes' }
        }
        nsg      = [ordered]@{
            Type       = 'Microsoft.Network/networkSecurityGroups'
            Name       = 'nsg-bylaw-conf'
            ApiVersion = '2023-09-01'
            Tags       = $tags
            Properties = [ordered]@{
                securityRules = @(
                    (& $rule 'ssh' 100 '22' 'Internet')
                    (& $rule 'https' 110 '443' @('10.0.0.0/8', '192.168.0.0/16'))
                )
            }
            Children   = [ordered]@{ securityRules = 'Microsoft.Network/networkSecurityGroups/securityRules' }
        }
        nsgEmpty = [ordered]@{
            Type       = 'Microsoft.Network/networkSecurityGroups'
            Name       = 'nsg-bylaw-conf-empty'
            ApiVersion = '2023-09-01'
            Tags       = [ordered]@{}
            Properties = [ordered]@{ securityRules = @() }
            Children   = [ordered]@{ securityRules = 'Microsoft.Network/networkSecurityGroups/securityRules' }
        }
    }
}

function Get-BylawConformanceCase {
    # Id: the policy definition's reference in the initiative, and the recording's key.
    # Inconclusive: why the evaluator may answer Inconclusive here, which then passes.
    $case = {
        param([string] $Id, [string] $Fixture, [string] $Condition, [string] $If, [string] $Then, [string] $Note, [string] $Inconclusive)
        [pscustomobject]@{ Id = $Id; Fixture = $Fixture; Condition = $Condition; If = $If; Then = $Then; Note = $Note; Inconclusive = $Inconclusive }
    }
    $rules = 'Microsoft.Network/networkSecurityGroups/securityRules'
    $routes = 'Microsoft.Network/routeTables/routes'

    # Operators and comparison, on the route table.
    & $case 'equals-case' rt '{ "field": "name", "equals": "RT-BYLAW-CONF" }' -Note 'equals ignores case.'
    & $case 'like-case' rt '{ "field": "name", "like": "RT-*" }' -Note 'like ignores case.'
    & $case 'match-case' rt '{ "field": "name", "match": "RT-?????-????" }' -Note 'match is case-sensitive.'
    & $case 'match-insensitive' rt '{ "field": "name", "matchInsensitively": "RT-?????-????" }'
    & $case 'in-case' rt '{ "field": "tags[''Env'']", "in": [ "prod", "dev" ] }' -Note 'in ignores case.'
    & $case 'contains-case' rt '{ "field": "tags[''Env'']", "contains": "RO" }' -Note 'contains ignores case.'
    & $case 'tag-name-case' rt '{ "field": "tags[''env'']", "equals": "Prod" }' -Note 'A tag name ignores case.'
    & $case 'containskey-tags' rt '{ "field": "tags", "containsKey": "env" }'
    & $case 'bool-equals-false' rt '{ "field": "Microsoft.Network/routeTables/disableBgpRoutePropagation", "equals": false }'
    & $case 'bool-equals-string' rt '{ "field": "Microsoft.Network/routeTables/disableBgpRoutePropagation", "equals": "false" }' -Note 'A boolean compared with text.'
    & $case 'bool-equals-capital' rt '{ "field": "Microsoft.Network/routeTables/disableBgpRoutePropagation", "equals": "False" }'
    & $case 'number-string' rt '{ "field": "Microsoft.Network/routeTables/routes[*].addressPrefix", "greater": "10.0.0.0/23" }' -Note 'Text ordered ordinally.'
    & $case 'missing-alias-notequals' rt '{ "field": "Microsoft.Network/routeTables/subnets", "notEquals": "x" }'
    & $case 'missing-alias-count' rt '{ "count": { "field": "Microsoft.Network/routeTables/subnets[*]" }, "equals": 0 }'

    # ARM expressions in value conditions.
    & $case 'expr-concat' rt '{ "value": "[concat(field(''name''), ''-x'')]", "equals": "rt-bylaw-conf-x" }'
    & $case 'expr-tolower' rt '{ "value": "[toLower(field(''tags[Env]''))]", "equals": "prod" }'
    & $case 'expr-if' rt '{ "value": "[if(equals(field(''name''), ''rt-bylaw-conf''), ''yes'', ''no'')]", "equals": "yes" }'
    & $case 'expr-equals-case' rt '{ "value": "[equals(field(''tags[Env]''), ''prod'')]", "equals": true }' -Note 'Whether ARM equals ignores case.'
    & $case 'expr-length' rt '{ "value": "[length(field(''Microsoft.Network/routeTables/routes''))]", "equals": 1 }'
    & $case 'expr-empty-missing' rt '{ "value": "[empty(field(''Microsoft.Network/routeTables/subnets''))]", "equals": true }' -Note 'field() of a missing alias.' -Inconclusive 'field() of a missing alias is null, and ARM functions may reject it.'
    & $case 'expr-resourcegroup' rt '{ "value": "[resourceGroup().name]", "equals": "rg-bylaw-conf" }'
    & $case 'expr-location' rt '{ "value": "[resourceGroup().location]", "equals": "[field(''location'')]" }'
    & $case 'expr-escaped' rt '{ "value": "[[abc]", "like": "*abc]" }' -Note '[[ escapes an expression.'
    & $case 'expr-rg-tag-missing' rt '{ "value": "[resourceGroup().tags[''bylawMissing'']]", "equals": "" }'

    # Arrays: [*] outside a count, and counts, on the network security group. ssh has
    # sourceAddressPrefix Internet; https has sourceAddressPrefixes and no sourceAddressPrefix.
    & $case 'star-equals' nsg "{ `"field`": `"$rules[*].sourceAddressPrefix`", `"equals`": `"Internet`" }" -Note '[*] outside a count: every rule, where https has none.'
    & $case 'star-notequals' nsg "{ `"field`": `"$rules[*].sourceAddressPrefix`", `"notEquals`": `"Internet`" }"
    & $case 'star-exists' nsg "{ `"field`": `"$rules[*].sourceAddressPrefix`", `"exists`": true }"
    & $case 'star-in' nsg "{ `"field`": `"$rules[*].destinationPortRange`", `"in`": [ `"22`", `"443`" ] }"
    & $case 'star-nested' nsg "{ `"field`": `"$rules[*].sourceAddressPrefixes[*]`", `"like`": `"1*`" }" -Note 'Nested [*], where ssh has none.' -Inconclusive 'How Azure reads a nested [*] where an element has no list is not measured.'
    & $case 'count-all' nsg "{ `"count`": { `"field`": `"$rules[*]`" }, `"equals`": 2 }"
    & $case 'count-where' nsg "{ `"count`": { `"field`": `"$rules[*]`", `"where`": { `"field`": `"$rules[*].sourceAddressPrefix`", `"equals`": `"Internet`" } }, `"equals`": 1 }"
    & $case 'count-where-nested' nsg "{ `"count`": { `"field`": `"$rules[*]`", `"where`": { `"field`": `"$rules[*].sourceAddressPrefixes[*]`", `"like`": `"192.*`" } }, `"equals`": 0 }" -Note 'Nested [*] in a where: every prefix of the rule.'
    & $case 'count-nested' nsg "{ `"count`": { `"field`": `"$rules[*]`", `"where`": { `"count`": { `"field`": `"$rules[*].sourceAddressPrefixes[*]`", `"where`": { `"field`": `"$rules[*].sourceAddressPrefixes[*]`", `"like`": `"192.*`" } }, `"greater`": 0 } }, `"equals`": 1 }"
    & $case 'count-current' nsg "{ `"count`": { `"field`": `"$rules[*]`", `"where`": { `"value`": `"[current('$rules[*]').properties.priority]`", `"greater`": 105 } }, `"equals`": 1 }" -Inconclusive 'Azure refuses a property of current() in a field count (recorded 2026-12-08).'
    & $case 'count-field-function' nsg "{ `"count`": { `"field`": `"$rules[*]`", `"where`": { `"value`": `"[field('$rules[*].priority')]`", `"greater`": 105 } }, `"equals`": 1 }" -Note 'field() of a [*] field in a where.' -Inconclusive 'Azure reports field() of the counted array in a where as an error (recorded 2026-12-08).'
    & $case 'count-value' nsg "{ `"count`": { `"value`": [ `"Internet`", `"*`" ], `"name`": `"source`", `"where`": { `"count`": { `"field`": `"$rules[*]`", `"where`": { `"field`": `"$rules[*].sourceAddressPrefix`", `"equals`": `"[current('source')]`" } }, `"greater`": 0 } }, `"equals`": 1 }"
    & $case 'expr-length-star' nsg "{ `"value`": `"[length(field('$rules[*]'))]`", `"equals`": 2 }"
    & $case 'empty-star-equals' nsgEmpty "{ `"field`": `"$rules[*].access`", `"equals`": `"Allow`" }" -Note '[*] of an empty array.'
    & $case 'empty-star-notequals' nsgEmpty "{ `"field`": `"$rules[*].access`", `"notEquals`": `"Allow`" }"
    & $case 'empty-count' nsgEmpty "{ `"count`": { `"field`": `"$rules[*]`" }, `"equals`": 0 }"

    # Applicability: which conditions decide whether the policy applies to the route table.
    & $case 'applies-type-name' rt -If '{ "allOf": [ { "field": "type", "equals": "Microsoft.Network/routeTables" }, { "field": "name", "equals": "other" } ] }' -Note 'Type and name only: only type decides, so the route table is evaluated.'
    & $case 'applies-type-name-other' rt -If '{ "allOf": [ { "field": "type", "equals": "Microsoft.Network/routeTables" }, { "field": "name", "equals": "other" }, { "field": "tags[''Env'']", "equals": "Prod" } ] }' -Note 'Type, name and another: all three decide, so it does not apply.'
    & $case 'applies-name' rt -If '{ "field": "name", "equals": "other" }' -Note 'Name only: none decides.'
    & $case 'applies-other' rt -If '{ "field": "tags[''Env'']", "equals": "Dev" }' -Note 'No type or name: it applies.'
    & $case 'applies-not-type' rt -If '{ "allOf": [ { "not": { "field": "type", "equals": "Microsoft.Network/networkSecurityGroups" } }, { "field": "name", "equals": "rt-bylaw-conf" } ] }' -Note 'A type condition under not.'
    & $case 'applies-anyof' rt -If '{ "anyOf": [ { "field": "type", "equals": "Microsoft.Network/networkSecurityGroups" }, { "field": "tags[''Env'']", "equals": "Prod" } ] }'

    # Existence conditions: AuditIfNotExists on the route table's route, and on the network
    # security groups in its resource group.
    $exists = {
        param([string] $Details)
        "{ `"effect`": `"auditIfNotExists`", `"details`": $Details }"
    }
    & $case 'exists-any' rt -Then (& $exists "{ `"type`": `"$routes`" }")
    & $case 'exists-name' rt -Then (& $exists "{ `"type`": `"$routes`", `"name`": `"bylaw-route`" }")
    & $case 'exists-name-other' rt -Then (& $exists "{ `"type`": `"$routes`", `"name`": `"other`" }")
    & $case 'exists-condition' rt -Then (& $exists "{ `"type`": `"$routes`", `"existenceCondition`": { `"field`": `"$routes/nextHopType`", `"equals`": `"VnetLocal`" } }")
    & $case 'exists-condition-false' rt -Then (& $exists "{ `"type`": `"$routes`", `"existenceCondition`": { `"field`": `"$routes/nextHopType`", `"equals`": `"VirtualAppliance`" } }")
    & $case 'exists-field-function' rt -Then (& $exists "{ `"type`": `"$routes`", `"existenceCondition`": { `"field`": `"$routes/nextHopType`", `"equals`": `"[if(equals(field('name'), 'rt-bylaw-conf'), 'VnetLocal', 'x')]`" } }") -Note 'Whether field() in an existence condition reads the evaluated resource (Compliant) or the related one (NonCompliant).'
    & $case 'exists-sibling' rt -Then (& $exists "{ `"type`": `"Microsoft.Network/networkSecurityGroups`", `"existenceCondition`": { `"field`": `"name`", `"equals`": `"nsg-bylaw-conf`" } }") -Note 'A resource in the same resource group.'
    & $case 'exists-sibling-name' rt -Then (& $exists "{ `"type`": `"Microsoft.Network/networkSecurityGroups`", `"name`": `"nsg-bylaw-conf-empty`" }")
    & $case 'exists-none' nsgEmpty -Then (& $exists "{ `"type`": `"$rules`" }") -Note 'No child resources.'

    # indexOf(), lastIndexOf() and string(), as the ALZ library's Deny-APIM-TLS uses them.
    & $case 'expr-indexof-case' rt '{ "value": "[indexOf(field(''name''), ''BYLAW'')]", "equals": 3 }' -Note 'Whether indexOf ignores case, as Learn says.'
    & $case 'expr-indexof-missing' rt '{ "value": "[indexOf(field(''name''), ''zzz'')]", "equals": -1 }'
    & $case 'expr-lastindexof' rt '{ "value": "[lastIndexOf(field(''name''), ''-'')]", "equals": 8 }'
    & $case 'expr-string-object' rt '{ "value": "[string(field(''tags''))]", "equals": "{\"bylawPresent\":\"abc\",\"bylawEmpty\":\"\",\"Env\":\"Prod\"}" }' -Note 'string() of an object: compact JSON, in the order Azure keeps the keys.' -Inconclusive 'The order Azure keeps tags in may differ from the order they were written.'
    & $case 'expr-string-indexof' rt '{ "value": "[indexOf(toLower(string(field(''tags''))), ''\"env\":\"prod\"'')]", "greater": 0 }' -Note 'The form Deny-APIM-TLS uses.'

    # less(), lessOrEquals(), greater() and greaterOrEquals(), which compare strings ordinally, Learn says.
    & $case 'expr-less-case' rt '{ "value": "[less(field(''name''), ''RT'')]", "equals": false }' -Note 'Whether less compares case ordinally, so rt- is after RT, as Learn says.'
    & $case 'expr-greaterorequals-string' rt '{ "value": "[greaterOrEquals(field(''name''), ''rt-bylaw-conf'')]", "equals": true }'
    & $case 'expr-greater-number' rt '{ "value": "[greater(length(field(''name'')), 5)]", "equals": true }'
}

function Get-BylawConformanceRule {
    # A case's policy rule, as compressed JSON: what the script deploys and records.
    [OutputType([string])]
    param([Parameter(Mandatory)] [pscustomobject] $Case)

    $fixture = (Get-BylawConformanceFixture)[$Case.Fixture]
    $if = if ($Case.If) {
        $Case.If | ConvertFrom-Json -AsHashtable
    }
    else {
        [ordered]@{
            allOf = @(
                [ordered]@{ field = 'type'; equals = $fixture.Type }
                [ordered]@{ field = 'name'; equals = $fixture.Name }
                if ($Case.Condition) { $Case.Condition | ConvertFrom-Json -AsHashtable }
            )
        }
    }
    $then = if ($Case.Then) { $Case.Then | ConvertFrom-Json -AsHashtable } else { [ordered]@{ effect = 'audit' } }
    ConvertTo-Json -InputObject ([ordered]@{ if = $if; then = $then }) -Depth 30 -Compress
}

function Get-BylawConformanceStandIn {
    # The fixtures as Azure would return them, made from their definitions, for checking that each
    # case evaluates before anything is recorded: @{ Resources; Related; ResourceGroup; Subscription }.
    $subscription = '00000000-0000-0000-0000-000000000000'
    $groupId = "/subscriptions/$subscription/resourceGroups/$script:BylawConformanceResourceGroup"
    $resources = [ordered]@{}
    $related = [System.Collections.Generic.List[object]]::new()
    $fixtures = Get-BylawConformanceFixture
    foreach ($key in $fixtures.Keys) {
        $fixture = $fixtures[$key]
        $id = "$groupId/providers/$($fixture.Type)/$($fixture.Name)"
        $properties = $fixture.Properties | ConvertTo-Json -Depth 30 | ConvertFrom-Json -AsHashtable
        foreach ($child in $fixture.Children.Keys) {
            foreach ($item in @($properties[$child])) {
                $item.id = "$id/$child/$($item.name)"
                $item.type = $fixture.Children[$child]
                $related.Add($item)
            }
        }
        $resources[$key] = @{ id = $id; name = $fixture.Name; type = $fixture.Type; location = 'uksouth'; tags = $fixture.Tags; properties = $properties }
        $related.Add($resources[$key])
    }
    @{
        Resources     = $resources
        Related       = $related.ToArray()
        ResourceGroup = @{ id = $groupId; name = $script:BylawConformanceResourceGroup; type = 'Microsoft.Resources/resourceGroups'; location = 'uksouth'; tags = @{} }
        Subscription  = @{ id = "/subscriptions/$subscription"; subscriptionId = $subscription; tenantId = $subscription; displayName = 'Sandbox' }
    }
}
