# Semantic comparison of definitions (ADR-0041).

BeforeDiscovery {
    $root = (Resolve-Path (Join-Path $PSScriptRoot '../../..')).Path
    $script:GoldenFiles = @(Get-ChildItem -Path (Join-Path $root 'tests/Golden'), (Join-Path $root 'tests/GoldenPlainJson'), (Join-Path $root 'examples') -Recurse -Filter '*.json' |
            Where-Object { $_.Directory.Name -ne 'templates' -and $_.Name -ne 'bylaw.json' } | ForEach-Object { @{ Name = $_.Name; Path = $_.FullName } })
}

BeforeAll {
    Import-Module -Name (Join-Path $PSScriptRoot '../../../src/Bylaw.psd1') -Force

    function Compare-TestRule {
        # Compares two if conditions, given as JSON, in otherwise identical policies.
        param([Parameter(Mandatory)] [string] $Left, [Parameter(Mandatory)] [string] $Right)
        InModuleScope Bylaw -Parameters @{ Left = $Left; Right = $Right } {
            param($Left, $Right)
            $wrap = { param($If) [ordered]@{ properties = [ordered]@{ displayName = 'p'; policyRule = [ordered]@{ if = (ConvertFrom-BylawJson -Json $If); then = [ordered]@{ effect = 'Deny' } } } } }
            Compare-BylawDefinition -Reference (& $wrap $Left) -Difference (& $wrap $Right)
        }
    }

    function Compare-TestDefinition {
        param([Parameter(Mandatory)] [string] $Left, [Parameter(Mandatory)] [string] $Right)
        InModuleScope Bylaw -Parameters @{ Left = $Left; Right = $Right } {
            param($Left, $Right)
            Compare-BylawDefinition -Reference $Left -Difference $Right
        }
    }
}

AfterAll {
    Remove-Module -Name Bylaw -Force -ErrorAction SilentlyContinue
}

Describe 'Compare-BylawDefinition' {
    Context 'rules that are equivalent' {
        It 'treats <Case> as equivalent' -ForEach @(
            @{
                # Azure ignores the case of template function names (Learn: template functions).
                Case  = 'an ARM expression whose function names are in another case'
                Left  = '{ "value": "[resourceGroup().tags[''a'']]", "equals": "[parameters(''x'')]" }'
                Right = '{ "value": "[RESOURCEGROUP().tags[''a'']]", "equals": "[Parameters(''x'')]" }'
            }
            @{
                Case  = 'reordered groups and nesting'
                Left  = '{ "allOf": [ { "field": "a", "equals": "1" }, { "allOf": [ { "field": "b", "equals": "2" }, { "field": "c", "equals": "3" } ] } ] }'
                Right = '{ "allOf": [ { "field": "c", "equals": "3" }, { "field": "a", "equals": "1" }, { "field": "b", "equals": "2" } ] }'
            }
            @{
                # Azure reads tags.<name>, tags[<name>] and tags['<name>'] as the same tag (#156).
                Case  = 'a tag written three ways'
                Left  = '{ "allOf": [ { "field": "tags.date", "equals": "1" }, { "field": "tags[env]", "equals": "2" } ] }'
                Right = '{ "allOf": [ { "field": "tags[''date'']", "equals": "1" }, { "field": "tags[''env'']", "equals": "2" } ] }'
            }
            @{
                Case  = 'a tag named by a parameter, spaced or not'
                Left  = '{ "field": "[concat(''tags['',parameters(''tagName''), '']'')]", "equals": "x" }'
                Right = '{ "field": "[concat(''tags['', parameters(''tagName''), '']'')]", "equals": "x" }'
            }
            @{
                Case  = 'a group of one'
                Left  = '{ "anyOf": [ { "field": "a", "equals": "1" } ] }'
                Right = '{ "field": "a", "equals": "1" }'
            }
            @{
                Case  = 'notEquals and not equals'
                Left  = '{ "field": "a", "notEquals": "x" }'
                Right = '{ "not": { "field": "a", "equals": "x" } }'
            }
            @{
                # Every element passes is the same as no element breaking it (ADR-0045), when the
                # operator is true on a missing field, as the count of a missing array's elements
                # is 0 (measured, ADR-0041).
                Case  = 'a [*] notEquals condition and a count of the elements that break it, equal to 0'
                Left  = '{ "field": "a[*].b", "notEquals": "x" }'
                Right = '{ "count": { "field": "a[*]", "where": { "field": "a[*].b", "equals": "x" } }, "equals": 0 }'
            }
            @{
                # An operator that is false on a missing field is false on a missing array too, so
                # the array must exist.
                Case  = 'a [*] equals condition and the array existing with no element breaking it'
                Left  = '{ "field": "a[*].b", "equals": "x" }'
                Right = '{ "allOf": [ { "field": "a", "exists": true }, { "count": { "field": "a[*]", "where": { "field": "a[*].b", "notEquals": "x" } }, "equals": 0 } ] }'
            }
            @{
                Case  = 'not a [*] in condition and the array missing or an element breaking it'
                Left  = '{ "not": { "field": "a[*].b", "in": [ "x", "y" ] } }'
                Right = '{ "anyOf": [ { "field": "a", "exists": false }, { "count": { "field": "a[*]", "where": { "field": "a[*].b", "notIn": [ "x", "y" ] } }, "greater": 0 } ] }'
            }
            @{
                Case  = 'not a [*] field condition and a count of the elements that break it, over 0'
                Left  = '{ "not": { "field": "a[*]", "notEquals": "*" } }'
                Right = '{ "count": { "field": "a[*]", "where": { "field": "a[*]", "equals": "*" } }, "greater": 0 }'
            }
            @{
                Case  = 'a [*] field of the element''s own array inside a count, and the nested count'
                Left  = '{ "count": { "field": "a[*]", "where": { "field": "a[*].b[*]", "notEquals": "x" } }, "greater": 0 }'
                Right = '{ "count": { "field": "a[*]", "where": { "not": { "count": { "field": "a[*].b[*]", "where": { "field": "a[*].b[*]", "equals": "x" } }, "greater": 0 } } }, "greater": 0 }'
            }
            @{
                Case  = 'exists false and not exists true'
                Left  = '{ "field": "a", "exists": false }'
                Right = '{ "not": { "field": "a", "exists": "true" } }'
            }
            @{
                Case  = 'field names and values in another case'
                Left  = '{ "field": "Microsoft.Storage/storageAccounts/kind", "in": [ "StorageV2", "BlobStorage" ] }'
                Right = '{ "field": "microsoft.storage/storageaccounts/KIND", "in": [ "blobstorage", "STORAGEV2" ] }'
            }
            @{
                Case  = 'in with one value and equals'
                Left  = '{ "field": "a", "in": [ "x" ] }'
                Right = '{ "field": "a", "equals": "x" }'
            }
            @{
                Case  = "De Morgan's laws"
                Left  = '{ "not": { "allOf": [ { "field": "a", "equals": "1" }, { "field": "b", "notEquals": "2" } ] } }'
                Right = '{ "anyOf": [ { "field": "a", "notEquals": "1" }, { "field": "b", "equals": "2" } ] }'
            }
            @{
                Case  = 'absorption'
                Left  = '{ "anyOf": [ { "field": "a", "equals": "1" }, { "allOf": [ { "field": "a", "equals": "1" }, { "field": "b", "equals": "2" } ] } ] }'
                Right = '{ "field": "a", "equals": "1" }'
            }
            @{
                Case  = 'a condition split differently between When and Require'
                Left  = '{ "allOf": [ { "field": "w", "equals": "1" }, { "anyOf": [ { "field": "v", "equals": "1" }, { "field": "u", "equals": "1" } ] } ] }'
                Right = '{ "anyOf": [ { "allOf": [ { "field": "w", "equals": "1" }, { "field": "v", "equals": "1" } ] }, { "allOf": [ { "field": "u", "equals": "1" }, { "field": "w", "equals": "1" } ] } ] }'
            }
            @{
                Case  = 'count greater 0 and notEquals 0'
                Left  = '{ "count": { "field": "a[*]" }, "greater": 0 }'
                Right = '{ "count": { "field": "a[*]" }, "notEquals": 0 }'
            }
            @{
                Case  = 'count greaterOrEquals 1 and not equals 0'
                Left  = '{ "count": { "field": "a[*]" }, "greaterOrEquals": 1 }'
                Right = '{ "not": { "count": { "field": "a[*]" }, "equals": 0 } }'
            }
            @{
                Case  = 'count lessOrEquals 0 and less 1'
                Left  = '{ "count": { "field": "a[*]" }, "lessOrEquals": 0 }'
                Right = '{ "count": { "field": "a[*]" }, "less": 1 }'
            }
            @{
                Case  = 'a count that always holds'
                Left  = '{ "allOf": [ { "field": "a", "equals": "1" }, { "count": { "field": "b[*]" }, "greaterOrEquals": 0 } ] }'
                Right = '{ "field": "a", "equals": "1" }'
            }
            @{
                # less is false on a missing field (ADR-0004), so the guard changes nothing.
                Case  = 'a redundant exists: true guard'
                Left  = '{ "allOf": [ { "field": "a", "exists": "true" }, { "field": "a", "less": "1.2" } ] }'
                Right = '{ "field": "a", "less": "1.2" }'
            }
            @{
                # notEquals is true on a missing field, so the guard changes nothing.
                Case  = 'a redundant exists: false guard'
                Left  = '{ "anyOf": [ { "field": "a", "exists": "false" }, { "field": "a", "notEquals": true } ] }'
                Right = '{ "field": "a", "notEquals": true }'
            }
            @{
                # greaterOrEquals is true on a missing field, as not(less) is.
                Case  = 'greaterOrEquals and not less, with a redundant guard'
                Left  = '{ "anyOf": [ { "field": "a", "exists": "false" }, { "field": "a", "greaterOrEquals": 2 } ] }'
                Right = '{ "not": { "field": "a", "less": 2 } }'
            }
            @{
                Case  = "count wheres written differently"
                Left  = '{ "count": { "field": "a[*]", "where": { "not": { "anyOf": [ { "field": "a[*].x", "equals": "1" }, { "field": "a[*].y", "equals": "2" } ] } } }, "greater": 0 }'
                Right = '{ "count": { "field": "a[*]", "where": { "allOf": [ { "field": "a[*].y", "notEquals": "2" }, { "field": "a[*].x", "notEquals": "1" } ] } }, "greater": 0 }'
            }
        ) {
            $result = Compare-TestRule -Left $Left -Right $Right
            $result.Result | Should -Be 'Equivalent' -Because (($result.Differences | ForEach-Object Message) -join '; ')
        }
    }

    Context 'rules that differ' {
        It 'reports <Case> as different as written, with an example' -ForEach @(
            @{ Case = 'another value'; Left = '{ "field": "a", "equals": "1" }'; Right = '{ "field": "a", "equals": "2" }' }
            @{ Case = 'match in another case'; Left = '{ "field": "a", "match": "AB##" }'; Right = '{ "field": "a", "match": "ab##" }' }
            # Function names' case is ignored, but a string inside the expression is compared exactly.
            @{ Case = 'an ARM expression with a string in another case'; Left = '{ "field": "a", "equals": "[parameters(''x'')]" }'; Right = '{ "field": "a", "equals": "[parameters(''X'')]" }' }
            # A guard that does change something: notEquals is true on a missing field.
            @{ Case = 'a needed exists: true guard'; Left = '{ "allOf": [ { "field": "a", "exists": "true" }, { "field": "a", "notEquals": "1" } ] }'; Right = '{ "field": "a", "notEquals": "1" }' }
            # The guard is on another field.
            @{ Case = 'a guard on another field'; Left = '{ "allOf": [ { "field": "b", "exists": "true" }, { "field": "a", "less": "1" } ] }'; Right = '{ "field": "a", "less": "1" }' }
            @{ Case = 'a different count range'; Left = '{ "count": { "field": "a[*]" }, "greater": 0 }'; Right = '{ "count": { "field": "a[*]" }, "greater": 1 }' }
            # On an array, "no element is x" isn't "not every element is x" (ADR-0045).
            @{ Case = 'notEquals and not equals on a [*] field'; Left = '{ "field": "a[*]", "notEquals": "x" }'; Right = '{ "not": { "field": "a[*]", "equals": "x" } }' }
            # On a missing array, equals is false and the count of no elements is 0 (ADR-0041).
            @{ Case = 'a [*] equals condition and only a count of the elements that break it'; Left = '{ "field": "a[*].b", "equals": "x" }'; Right = '{ "count": { "field": "a[*]", "where": { "field": "a[*].b", "notEquals": "x" } }, "equals": 0 }' }
            @{ Case = 'not a [*] equals condition and only a count of the elements that break it'; Left = '{ "not": { "field": "a[*].b", "equals": "x" } }'; Right = '{ "count": { "field": "a[*]", "where": { "field": "a[*].b", "notEquals": "x" } }, "greater": 0 }' }
            @{
                Case  = 'and instead of or'
                Left  = '{ "allOf": [ { "field": "a", "equals": "1" }, { "field": "b", "equals": "2" } ] }'
                Right = '{ "anyOf": [ { "field": "a", "equals": "1" }, { "field": "b", "equals": "2" } ] }'
            }
        ) {
            $result = Compare-TestRule -Left $Left -Right $Right
            $result.Result | Should -Be 'DifferentAsWritten'
            $result.Differences[0].Path | Should -Be 'properties.policyRule.if'
            $result.Differences[0].Message | Should -BeLike 'The conditions differ as written: with *, the * matches and the * doesn''t.*'
        }

        It 'reports more than 16 distinct leaf conditions as unproven' {
            $leaves = 1..17 | ForEach-Object { "{ ""field"": ""f$_"", ""equals"": ""1"" }" }
            $left = '{ "anyOf": [ ' + ($leaves -join ', ') + ' ] }'
            $right = '{ "allOf": [ ' + ($leaves -join ', ') + ' ] }'
            $result = Compare-TestRule -Left $left -Right $right
            $result.Result | Should -Be 'Unproven'
            $result.Differences[0].Message | Should -BeLike '*17 distinct leaf conditions, more than the 16*'
        }

        It 'proves 16 distinct leaf conditions' {
            $leaves = 1..16 | ForEach-Object { "{ ""field"": ""f$_"", ""equals"": ""1"" }" }
            $reversed = @($leaves)
            [array]::Reverse($reversed)
            $left = '{ "anyOf": [ ' + ($leaves -join ', ') + ' ] }'
            $right = '{ "not": { "allOf": [ ' + (($reversed | ForEach-Object { "{ ""not"": $_ }" }) -join ', ') + ' ] } }'
            (Compare-TestRule -Left $left -Right $right).Result | Should -Be 'Equivalent'
        }
    }

    Context 'everything else' {
        BeforeAll {
            $script:Base = '{ "name": "p", "properties": { "displayName": "P", "mode": "Indexed", "metadata": { "version": "1.0.0", "category": "Tags" }, "parameters": { "effect": { "type": "String", "allowedValues": [ "Audit", "Deny" ], "defaultValue": "Audit" } }, "policyRule": { "if": { "field": "type", "equals": "Microsoft.Storage/storageAccounts" }, "then": { "effect": "[parameters(''effect'')]" } } } }'
        }

        It 'ignores the EPAC schema, key order, the case of names and kinds, and metadata Azure adds' {
            $other = '{ "$schema": "https://example/schema.json", "properties": { "policyRule": { "then": { "effect": "[parameters(''effect'')]" }, "if": { "equals": "microsoft.storage/storageaccounts", "field": "TYPE" } }, "parameters": { "effect": { "defaultValue": "Audit", "type": "string", "allowedValues": [ "Audit", "Deny" ] } }, "metadata": { "category": "Tags", "version": "1.0.0", "createdBy": "someone", "deployedBy": "epac/abc" }, "mode": "indexed", "displayName": "P" }, "name": "P" }'
            (Compare-TestDefinition -Left $Base -Right $other).Result | Should -Be 'Equivalent'
        }

        It 'reports <Case> as different, with its path' -ForEach @(
            @{ Case = 'a display name'; Old = '"displayName": "P"'; New = '"displayName": "Q"'; Path = 'properties.displayname' }
            @{ Case = 'a default value'; Old = '"defaultValue": "Audit"'; New = '"defaultValue": "Deny"'; Path = 'properties.parameters.effect.defaultvalue' }
            @{ Case = 'a category'; Old = '"category": "Tags"'; New = '"category": "Storage"'; Path = 'properties.metadata.category' }
            @{ Case = 'the effect'; Old = '"effect": "[parameters(''effect'')]" }'; New = '"effect": "Deny" }'; Path = 'properties.policyRule.then.effect' }
        ) {
            $result = Compare-TestDefinition -Left $Base -Right $Base.Replace($Old, $New)
            $result.Result | Should -Be 'Different'
            $result.Differences.Path | Should -Contain $Path
        }

        It 'treats a null allowedValues as none, as the built-in CIS_Azure_Foundations_v3.0.0 has it (#156)' {
            $other = $Base.Replace('"defaultValue": "Audit" }', '"defaultValue": "Audit" }, "days": { "type": "Integer", "allowedValues": null }')
            $none = $Base.Replace('"defaultValue": "Audit" }', '"defaultValue": "Audit" }, "days": { "type": "Integer" }')
            (Compare-TestDefinition -Left $other -Right $none).Result | Should -Be 'Equivalent'
        }

        It 'reads a flat definition''s name as its name, not one of its properties (#156)' {
            $flat = '{ "name": "p", "displayName": "P", "mode": "Indexed", "policyRule": { "if": { "field": "type", "equals": "x" }, "then": { "effect": "Deny" } } }'
            $wrapped = '{ "name": "p", "properties": { "displayName": "P", "mode": "Indexed", "policyRule": { "if": { "field": "type", "equals": "x" }, "then": { "effect": "Deny" } } } }'
            (Compare-TestDefinition -Left $flat -Right $wrapped).Result | Should -Be 'Equivalent'
            $renamed = Compare-TestDefinition -Left $flat -Right $wrapped.Replace('"name": "p"', '"name": "q"')
            $renamed.Result | Should -Be 'Different'
            $renamed.Differences.Path | Should -Contain 'name'
        }

        It 'ignores versions, which Azure sets on built-in and deployed definitions' {
            $other = $Base.Replace('"displayName": "P"', '"displayName": "P", "policyType": "BuiltIn", "versions": [ "1.0.0", "1.1.0" ]')
            (Compare-TestDefinition -Left $Base -Right $other).Result | Should -Be 'Equivalent'
        }

        It 'treats a policy without a mode as Indexed, as Azure does' {
            $none = $Base.Replace('"mode": "Indexed", ', '')
            (Compare-TestDefinition -Left $none -Right $Base).Result | Should -Be 'Equivalent'
            $all = Compare-TestDefinition -Left $none -Right $Base.Replace('"mode": "Indexed"', '"mode": "All"')
            $all.Result | Should -Be 'Different'
            $all.Differences.Path | Should -Contain 'properties.mode'
        }

        It 'compares role definition IDs by GUID' {
            $left = '{ "properties": { "policyRule": { "if": { "field": "type", "equals": "x" }, "then": { "effect": "modify", "details": { "roleDefinitionIds": [ "/providers/Microsoft.Authorization/roleDefinitions/4A9AE827-6DC8-4573-8AC7-8239D42AA03F" ], "operations": [] } } } } }'
            $right = $left.Replace('/providers/Microsoft.Authorization/roleDefinitions/4A9AE827-6DC8-4573-8AC7-8239D42AA03F', '/providers/microsoft.authorization/roleDefinitions/4a9ae827-6dc8-4573-8ac7-8239d42aa03f')
            (Compare-TestDefinition -Left $left -Right $right).Result | Should -Be 'Equivalent'
        }

        It 'ignores the case of the alias an Append detail or Modify operation changes, as Azure does' {
            $left = '{ "properties": { "policyRule": { "if": { "field": "type", "equals": "Microsoft.Cache/redis" }, "then": { "effect": "append", "details": [ { "field": "Microsoft.Cache/Redis/minimumTlsVersion", "value": "1.2" } ] } } } }'
            (Compare-TestDefinition -Left $left -Right $left.Replace('Microsoft.Cache/Redis/minimumTlsVersion', 'Microsoft.Cache/redis/minimumTlsVersion')).Result | Should -Be 'Equivalent'
            # The value it sets is data, so its case still counts.
            (Compare-TestDefinition -Left $left -Right $left.Replace('"1.2"', '"TLS1.2"')).Result | Should -Be 'Different'
        }

        It 'ignores the case of an ARM expression''s function names, as Azure does, but not of its strings' {
            $left = '{ "properties": { "policyRule": { "if": { "field": "tags[''CostCenter'']", "exists": "false" }, "then": { "effect": "modify", "details": { "roleDefinitionIds": [ "/providers/microsoft.authorization/roleDefinitions/b24988ac-6180-42a0-ab88-20f7382dd24c" ], "operations": [ { "operation": "add", "field": "tags[''CostCenter'']", "value": "[resourcegroup().tags[''CostCenter'']]" } ] } } } } }'
            (Compare-TestDefinition -Left $left -Right $left.Replace('[resourcegroup()', '[resourceGroup()')).Result | Should -Be 'Equivalent'
            (Compare-TestDefinition -Left $left -Right $left.Replace('.tags[''CostCenter'']]', '.tags[''costcenter'']]')).Result | Should -Be 'Different'
        }

        It 'compares an existence condition by meaning' {
            $left = '{ "properties": { "policyRule": { "if": { "field": "type", "equals": "x" }, "then": { "effect": "auditIfNotExists", "details": { "type": "y", "existenceCondition": { "allOf": [ { "field": "y/a", "equals": "1" }, { "field": "y/b", "notEquals": "2" } ] } } } } } }'
            $right = $left.Replace('{ "allOf": [ { "field": "y/a", "equals": "1" }, { "field": "y/b", "notEquals": "2" } ] }', '{ "not": { "anyOf": [ { "field": "y/b", "equals": "2" }, { "field": "y/a", "notEquals": "1" } ] } }')
            (Compare-TestDefinition -Left $left -Right $right).Result | Should -Be 'Equivalent'
            $wrong = $left.Replace('"notEquals": "2"', '"equals": "2"')
            $result = Compare-TestDefinition -Left $left -Right $wrong
            $result.Result | Should -Be 'DifferentAsWritten'
            $result.Differences[0].Path | Should -Be 'properties.policyRule.then.details.existenceCondition'
        }

        It 'compares an initiative''s members and groups as sets' {
            $left = '{ "properties": { "displayName": "I", "policyDefinitions": [ { "policyDefinitionReferenceId": "a", "policyDefinitionId": "/providers/Microsoft.Authorization/policyDefinitions/X", "groupNames": [ "g1", "g2" ] }, { "policyDefinitionReferenceId": "b", "policyDefinitionName": "local", "parameters": { "effect": { "value": "Audit" } } } ], "policyDefinitionGroups": [ { "name": "g1" }, { "name": "g2" } ] } }'
            $right = '{ "properties": { "policyDefinitionGroups": [ { "name": "G2" }, { "name": "g1" } ], "policyDefinitions": [ { "policyDefinitionReferenceId": "B", "policyDefinitionName": "local", "parameters": { "effect": { "value": "Audit" } } }, { "groupNames": [ "g2", "g1" ], "policyDefinitionId": "/providers/microsoft.authorization/policyDefinitions/x", "policyDefinitionReferenceId": "a" } ], "displayName": "I" } }'
            (Compare-TestDefinition -Left $left -Right $right).Result | Should -Be 'Equivalent'
            $changed = $right.Replace('"value": "Audit"', '"value": "Deny"')
            $result = Compare-TestDefinition -Left $left -Right $changed
            $result.Result | Should -Be 'Different'
            $result.Differences.Path | Should -Contain 'properties.policyDefinitions[b].parameters.effect.value'
        }

        It 'treats an empty parameters object as no parameters, as EPAC output writes one' {
            $left = '{ "properties": { "displayName": "I", "policyDefinitions": [ { "policyDefinitionReferenceId": "a", "policyDefinitionName": "a" } ] } }'
            (Compare-TestDefinition -Left $left -Right $left.Replace('"displayName": "I",', '"displayName": "I", "parameters": { },')).Result | Should -Be 'Equivalent'
        }

        It 'treats <Case> as none, as the portal shows nothing for it' -ForEach @(
            @{ Case = 'an empty description'; Empty = '"displayName": "I", "description": "",'; None = '"displayName": "I",' }
            @{ Case = 'an empty parameter display name'; Empty = '"displayName": "I", "parameters": { "x": { "type": "String", "metadata": { "displayName": "" } } },'; None = '"displayName": "I", "parameters": { "x": { "type": "String" } },' }
            @{ Case = 'an empty parameter description'; Empty = '"displayName": "I", "parameters": { "x": { "type": "String", "metadata": { "displayName": "X", "description": "" } } },'; None = '"displayName": "I", "parameters": { "x": { "type": "String", "metadata": { "displayName": "X" } } },' }
            @{ Case = 'empty parameter metadata'; Empty = '"displayName": "I", "parameters": { "x": { "type": "String", "metadata": { } } },'; None = '"displayName": "I", "parameters": { "x": { "type": "String" } },' }
            # null, as some Community Policy definitions have (#104).
            @{ Case = 'a null description'; Empty = '"displayName": "I", "description": null,'; None = '"displayName": "I",' }
            @{ Case = 'a null parameter display name'; Empty = '"displayName": "I", "parameters": { "x": { "type": "String", "metadata": { "displayName": null } } },'; None = '"displayName": "I", "parameters": { "x": { "type": "String" } },' }
            @{ Case = 'a null parameter description'; Empty = '"displayName": "I", "parameters": { "x": { "type": "String", "metadata": { "displayName": "X", "description": null } } },'; None = '"displayName": "I", "parameters": { "x": { "type": "String", "metadata": { "displayName": "X" } } },' }
        ) {
            $members = '"policyDefinitions": [ { "policyDefinitionReferenceId": "a", "policyDefinitionName": "a" } ]'
            (Compare-TestDefinition -Left "{ ""properties"": { $Empty $members } }" -Right "{ ""properties"": { $None $members } }").Result | Should -Be 'Equivalent'
        }

        It 'still tells a parameter description from none' {
            $members = '"policyDefinitions": [ { "policyDefinitionReferenceId": "a", "policyDefinitionName": "a" } ]'
            $set = "{ ""properties"": { ""displayName"": ""I"", ""parameters"": { ""x"": { ""type"": ""String"", ""metadata"": { ""displayName"": ""X"", ""description"": ""Says something."" } } }, $members } }"
            $none = "{ ""properties"": { ""displayName"": ""I"", ""parameters"": { ""x"": { ""type"": ""String"", ""metadata"": { ""displayName"": ""X"" } } }, $members } }"
            (Compare-TestDefinition -Left $set -Right $none).Result | Should -Be 'Different'
        }

        It 'treats a parameter''s empty allowedValues as none, as it restricts nothing' {
            $members = '"policyDefinitions": [ { "policyDefinitionReferenceId": "a", "policyDefinitionName": "a" } ]'
            $empty = "{ ""properties"": { ""displayName"": ""I"", ""parameters"": { ""x"": { ""type"": ""String"", ""allowedValues"": [ ] } }, $members } }"
            $none = "{ ""properties"": { ""displayName"": ""I"", ""parameters"": { ""x"": { ""type"": ""String"" } }, $members } }"
            (Compare-TestDefinition -Left $empty -Right $none).Result | Should -Be 'Equivalent'
            (Compare-TestDefinition -Left $empty -Right $empty.Replace('[ ]', '[ "a" ]')).Result | Should -Be 'Different'
        }

        It 'treats a parameter''s null schema as none, and still compares one that is set' {
            $members = '"policyDefinitions": [ { "policyDefinitionReferenceId": "a", "policyDefinitionName": "a" } ]'
            $none = "{ ""properties"": { ""displayName"": ""I"", ""parameters"": { ""x"": { ""type"": ""Object"" } }, $members } }"
            (Compare-TestDefinition -Left $none.Replace('"Object" }', '"Object", "schema": null }') -Right $none).Result | Should -Be 'Equivalent'
            $set = Compare-TestDefinition -Left $none.Replace('"Object" }', '"Object", "schema": { "type": "object", "required": [ "a" ] } }') -Right $none.Replace('"Object" }', '"Object", "schema": { "type": "object", "required": [ "b" ] } }')
            $set.Result | Should -Be 'Different'
            $set.Differences.Path | Should -Contain 'properties.parameters.x.schema.required'
        }

        It 'treats a deployment''s empty parameters object as none, as it passes the template nothing' {
            $then = '"then": { "effect": "DeployIfNotExists", "details": { "type": "Microsoft.Compute/virtualMachines/extensions", "roleDefinitionIds": [ "/providers/Microsoft.Authorization/roleDefinitions/9980e02c-c2be-4d73-94e8-173b1dc7cf3c" ], "deployment": { "properties": { "mode": "incremental", "template": { "resources": [] }PARAMETERS } } } }'
            $policy = '{ "properties": { "displayName": "P", "mode": "Indexed", "policyRule": { "if": { "field": "type", "equals": "Microsoft.Compute/virtualMachines" }, THEN } } }'.Replace('THEN', $then)
            $none = $policy.Replace('PARAMETERS', '')
            (Compare-TestDefinition -Left $policy.Replace('PARAMETERS', ', "parameters": { }') -Right $none).Result | Should -Be 'Equivalent'
            $one = Compare-TestDefinition -Left $policy.Replace('PARAMETERS', ', "parameters": { "vmName": { "value": "x" } }') -Right $none
            $one.Result | Should -Be 'Different'
            $one.Differences.Path | Should -Contain 'properties.policyRule.then.details.deployment.properties.parameters'
        }

        It 'still compares a description that isn''t empty, and a parameter''s other metadata' {
            $members = '"policyDefinitions": [ { "policyDefinitionReferenceId": "a", "policyDefinitionName": "a" } ]'
            (Compare-TestDefinition -Left "{ ""properties"": { ""displayName"": ""I"", ""description"": "" "", $members } }" -Right "{ ""properties"": { ""displayName"": ""I"", $members } }").Result | Should -Be 'Different'
            $withStrongType = '"parameters": { "x": { "type": "String", "metadata": { "description": "", "strongType": "location" } } },'
            (Compare-TestDefinition -Left "{ ""properties"": { ""displayName"": ""I"", $withStrongType $members } }" -Right "{ ""properties"": { ""displayName"": ""I"", ""parameters"": { ""x"": { ""type"": ""String"" } }, $members } }").Result | Should -Be 'Different'
        }

        It 'treats a member''s empty groupNames and parameters as none, as ALZ writes them' {
            $left = '{ "properties": { "displayName": "I", "policyDefinitions": [ { "policyDefinitionReferenceId": "a", "policyDefinitionName": "a" } ] } }'
            $right = $left.Replace('"policyDefinitionName": "a"', '"policyDefinitionName": "a", "groupNames": [], "parameters": {}')
            (Compare-TestDefinition -Left $left -Right $right).Result | Should -Be 'Equivalent'
        }

        It 'ignores a member''s effectiveDefinitionVersion and latestDefinitionVersion, which Azure sets' {
            $left = '{ "properties": { "displayName": "I", "policyDefinitions": [ { "policyDefinitionReferenceId": "a", "policyDefinitionName": "a", "definitionVersion": "1.*.*" } ] } }'
            $right = $left.Replace('"definitionVersion": "1.*.*"', '"definitionVersion": "1.*.*", "effectiveDefinitionVersion": "1.0.0", "latestDefinitionVersion": "1.2.0"')
            (Compare-TestDefinition -Left $left -Right $right).Result | Should -Be 'Equivalent'
            # The pin itself still counts.
            (Compare-TestDefinition -Left $left -Right $left.Replace('1.*.*', '2.*.*')).Result | Should -Be 'Different'
        }
    }

    Context 'golden files' {
        It '<Name> is equivalent to itself, and to its rule with every group reversed' -ForEach $GoldenFiles {
            $text = [System.IO.File]::ReadAllText($Path)
            InModuleScope Bylaw -Parameters @{ Text = $text } {
                param($Text)
                (Compare-BylawDefinition -Reference $Text -Difference $Text).Result | Should -Be 'Equivalent'
                $reversed = ConvertFrom-BylawJson -Json $Text
                $reverse = {
                    param($Node)
                    if ($Node -is [System.Collections.IDictionary]) {
                        foreach ($key in @($Node.Keys)) {
                            if ($key -in 'allOf', 'anyOf') {
                                $items = @($Node[$key])
                                [array]::Reverse($items)
                                $Node[$key] = $items
                            }
                            & $reverse $Node[$key]
                        }
                    }
                    elseif ($Node -is [object[]]) {
                        foreach ($item in $Node) { & $reverse $item }
                    }
                }
                & $reverse $reversed['properties']['policyRule']
                $result = Compare-BylawDefinition -Reference $Text -Difference $reversed
                $result.Result | Should -Be 'Equivalent' -Because (($result.Differences | ForEach-Object Message) -join '; ')
            }
        }
    }
}
