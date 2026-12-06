# The JSON schemas for plain JSON output, docs/site/schemas/policy.json and initiative.json
# (ADR-0059), published on the site for editors. They must accept what Bylaw writes, which the golden
# and ALZ tests check, and follow the module's own lists of modes, types and effects.

BeforeAll {
    Import-Module -Name (Join-Path $PSScriptRoot '../../../src/Bylaw.psd1') -Force

    $script:SchemaRoot = Join-Path $PSScriptRoot '../../../docs/site/schemas'
    $script:PolicySchema = Get-Content -LiteralPath (Join-Path $SchemaRoot 'policy.json') -Raw
    $script:InitiativeSchema = Get-Content -LiteralPath (Join-Path $SchemaRoot 'initiative.json') -Raw
    $script:Policy = $PolicySchema | ConvertFrom-Json -AsHashtable
    $script:Initiative = $InitiativeSchema | ConvertFrom-Json -AsHashtable

    function script:Test-PolicyJson([string] $Json) {
        Test-Json -Json $Json -Schema $PolicySchema -ErrorAction SilentlyContinue
    }

    function script:Test-InitiativeJson([string] $Json) {
        Test-Json -Json $Json -Schema $InitiativeSchema -ErrorAction SilentlyContinue
    }

    # A policy whose rule is the given condition, or whose properties have the given extra JSON.
    function script:New-PolicyJson([string] $If = '{ "field": "type", "equals": "Microsoft.Storage/storageAccounts" }', [string] $Then = '{ "effect": "Deny" }', [string] $Extra = '') {
        "{ ""name"": ""p"", ""properties"": { ""displayName"": ""P"", ""mode"": ""All""$Extra, ""policyRule"": { ""if"": $If, ""then"": $Then } } }"
    }

    function script:New-InitiativeJson([string] $Member = '{ "policyDefinitionReferenceId": "a", "policyDefinitionId": "/providers/Microsoft.Authorization/policyDefinitions/a" }') {
        "{ ""name"": ""i"", ""properties"": { ""displayName"": ""I"", ""policyDefinitions"": [ $Member ] } }"
    }
}

AfterAll {
    Remove-Module -Name Bylaw -Force -ErrorAction SilentlyContinue
}

Describe 'The output schemas' {
    It 'are draft-07 schemas with the published addresses' {
        $Policy['$schema'] | Should -Be 'http://json-schema.org/draft-07/schema#'
        $Policy['$id'] | Should -Be 'https://bylaw.cloud/latest/schemas/policy.json'
        $Initiative['$schema'] | Should -Be 'http://json-schema.org/draft-07/schema#'
        $Initiative['$id'] | Should -Be 'https://bylaw.cloud/latest/schemas/initiative.json'
    }

    It 'stand alone, so a versioned copy never reads the latest one' {
        foreach ($text in $PolicySchema, $InitiativeSchema) {
            [regex]::Matches($text, '"\$ref":\s*"([^"]*)"') | ForEach-Object { $_.Groups[1].Value } | Should -Match '^#/'
        }
    }

    It 'share the definition of <Name> word for word' -ForEach @(
        @{ Name = 'metadata' }
        @{ Name = 'parameters' }
        @{ Name = 'parameter' }
    ) {
        $policyText = ConvertTo-Json -InputObject $Policy['definitions'][$Name] -Depth 20 -Compress
        $initiativeText = ConvertTo-Json -InputObject $Initiative['definitions'][$Name] -Depth 20 -Compress
        $initiativeText | Should -BeExactly $policyText
    }

    It 'list the modes Bylaw writes' {
        $modes = InModuleScope Bylaw { @('All', 'Indexed', $script:BylawKubernetesMode, $script:BylawNetworkDataMode) }
        $Policy['properties']['properties']['properties']['mode']['enum'] | Should -Be $modes
    }

    It 'list the parameter types Bylaw accepts' {
        $types = InModuleScope Bylaw { $script:BylawParameterTypes }
        $Policy['definitions']['parameter']['properties']['type']['enum'] | Should -Be $types
    }

    It 'list every literal effect Bylaw can write' {
        $effects = InModuleScope Bylaw {
            @($script:BylawEffectKeywords.Values | ForEach-Object { $_.Allowed }) + $script:BylawSupportedEffects + $script:BylawKubernetesMutationEffects + $script:BylawNetworkDataEffects
        }
        $enum = @($Policy['properties']['properties']['properties']['policyRule']['properties']['then']['properties']['effect']['anyOf'][0]['enum'])
        foreach ($effect in @($effects | Sort-Object -Unique)) {
            $enum | Should -Contain $effect
        }
    }
}

Describe 'The policy schema' {
    It 'accepts <Case>' -ForEach @(
        @{ Case = 'a minimal policy'; Parts = @{} }
        @{ Case = 'nested conditions with a count'; Parts = @{ If = '{ "allOf": [ { "not": { "field": "location", "in": ["uksouth"] } }, { "count": { "field": "Microsoft.Network/networkSecurityGroups/securityRules[*]", "where": { "field": "Microsoft.Network/networkSecurityGroups/securityRules[*].access", "equals": "Allow" } }, "greater": 0 } ] }' } }
        @{ Case = 'a value condition with an expression'; Parts = @{ If = '{ "value": "[resourceGroup().name]", "like": "rg-*" }' } }
        @{ Case = 'an effect parameter'; Parts = @{ Then = '{ "effect": "[parameters(''effect'')]" }'; Extra = ', "parameters": { "effect": { "type": "String", "allowedValues": ["Audit", "Deny"], "defaultValue": "Audit" } }' } }
        @{ Case = 'Append details, an array'; Parts = @{ Then = '{ "effect": "Append", "details": [ { "field": "tags[''env'']", "value": "prod" } ] }' } }
        @{ Case = 'metadata and a version'; Parts = @{ Extra = ', "metadata": { "version": "1.0.0", "category": "Storage", "owner": "platform" }, "version": "1.0.0"' } }
    ) {
        Test-PolicyJson (New-PolicyJson @Parts) | Should -BeTrue
    }

    It 'rejects <Case>' -ForEach @(
        @{ Case = 'a key outside the layout'; Parts = @{}; Replace = '"name": "p"', '"name": "p", "id": "/x"' }
        @{ Case = 'a mode custom definitions can''t have'; Parts = @{}; Replace = '"All"', '"Microsoft.KeyVault.Data"' }
        @{ Case = 'a name with a dot'; Parts = @{}; Replace = '"name": "p"', '"name": "p.q"' }
        @{ Case = 'two operators in one comparison'; Parts = @{ If = '{ "field": "type", "equals": "a", "notEquals": "b" }' } }
        @{ Case = 'a comparison with no operator'; Parts = @{ If = '{ "field": "type" }' } }
        @{ Case = 'an operator in another casing'; Parts = @{ If = '{ "field": "type", "notequals": "a" }' } }
        @{ Case = 'an unknown effect'; Parts = @{ Then = '{ "effect": "Block" }' } }
        @{ Case = 'an unknown parameter type'; Parts = @{ Extra = ', "parameters": { "p": { "type": "Number" } }' } }
    ) {
        $json = New-PolicyJson @Parts
        # Only some cases have Replace, and the build runs tests in strict mode.
        $replace = Get-Variable -Name Replace -ValueOnly -ErrorAction SilentlyContinue
        if ($replace) {
            $json = $json.Replace($replace[0], $replace[1])
        }
        Test-PolicyJson $json | Should -BeFalse
    }
}

Describe 'The initiative schema' {
    It 'accepts a member with a version, parameters and groups' {
        $member = '{ "policyDefinitionReferenceId": "a", "policyDefinitionId": "/providers/Microsoft.Management/managementGroups/mg/providers/Microsoft.Authorization/policyDefinitions/a", "definitionVersion": "1.*.*", "parameters": { "effect": { "value": "[parameters(''effect'')]" } }, "groupNames": ["g"] }'
        Test-InitiativeJson (New-InitiativeJson -Member $member) | Should -BeTrue
    }

    It 'rejects <Case>' -ForEach @(
        @{ Case = 'a member without a reference ID'; Member = '{ "policyDefinitionId": "/providers/Microsoft.Authorization/policyDefinitions/a" }' }
        @{ Case = 'a member by name, as EPAC writes it'; Member = '{ "policyDefinitionReferenceId": "a", "policyDefinitionName": "a" }' }
        @{ Case = 'a member ID that isn''t a policy definition'; Member = '{ "policyDefinitionReferenceId": "a", "policyDefinitionId": "/providers/Microsoft.Authorization/policySetDefinitions/a" }' }
        @{ Case = 'a parameter without a value'; Member = '{ "policyDefinitionReferenceId": "a", "policyDefinitionId": "/providers/Microsoft.Authorization/policyDefinitions/a", "parameters": { "effect": "Deny" } }' }
    ) {
        Test-InitiativeJson (New-InitiativeJson -Member $Member) | Should -BeFalse
    }
}
