# The JSON schema for bylaw.json, docs/site/schemas/bylaw.json, published on the site for editors.
# It must accept what Build-Bylaw accepts and reject what it rejects.

BeforeAll {
    Import-Module -Name (Join-Path $PSScriptRoot '../../../src/Bylaw.psd1') -Force

    $script:schemaPath = Join-Path $PSScriptRoot '../../../docs/site/schemas/bylaw.json'
    $script:schema = Get-Content -LiteralPath $schemaPath -Raw

    function script:Test-Schema([string] $Json) {
        Test-Json -Json $Json -Schema $schema -ErrorAction SilentlyContinue
    }

    function script:Read-TestSettingsFile([string] $Json) {
        $path = Join-Path $TestDrive 'schema/bylaw.json'
        $null = New-Item -ItemType Directory -Force -Path (Split-Path $path)
        Set-Content -LiteralPath $path -Value $Json -NoNewline
        InModuleScope Bylaw -Parameters @{ Path = $path } { param($Path) Read-BylawSettingsFile -Path $Path }
    }
}

AfterAll {
    Remove-Module -Name Bylaw -Force -ErrorAction SilentlyContinue
}

Describe 'The bylaw.json schema' {
    It 'is a draft-07 schema with the published address' {
        $parsed = $schema | ConvertFrom-Json -AsHashtable
        $parsed['$schema'] | Should -Be 'http://json-schema.org/draft-07/schema#'
        $parsed['$id'] | Should -Be 'https://bylaw.cloud/latest/schemas/bylaw.json'
    }

    It 'describes every key Bylaw reads, and no other' {
        $properties = @(($schema | ConvertFrom-Json -AsHashtable)['properties'].Keys | Sort-Object)
        $keys = InModuleScope Bylaw { @($script:BylawSettingsKeys) + @($script:BylawSettingsIgnoredKeys) }
        $properties | Should -Be @($keys | Sort-Object)
    }

    It 'gives the values Bylaw accepts for languageVersion and format' {
        $properties = ($schema | ConvertFrom-Json -AsHashtable)['properties']
        $lists = InModuleScope Bylaw { @{ Versions = $script:BylawSupportedLanguageVersions; Formats = $script:BylawFormats } }
        $properties['languageVersion']['enum'] | Should -Be $lists.Versions
        $properties['format']['enum'] | Should -Be $lists.Formats
        $properties['definitionScope']['pattern'] | Should -BeExactly (InModuleScope Bylaw { $script:BylawDefinitionScopePattern })
    }

    It 'accepts the building guide''s example' {
        $guide = Get-Content -LiteralPath (Join-Path $PSScriptRoot '../../../docs/site/guide/building.md') -Raw
        $example = [regex]::Match($guide, '(?s)## `bylaw\.json`.*?```json\r?\n(?<json>.*?)```').Groups['json'].Value
        $example | Should -Not -BeNullOrEmpty
        Test-Schema $example | Should -BeTrue
        (Read-TestSettingsFile $example).Diagnostics | Should -BeNullOrEmpty
    }

    It 'accepts <Case>, as Bylaw does' -ForEach @(
        @{ Case = 'an empty object'; Json = '{}' }
        @{ Case = '$schema'; Json = '{ "$schema": "https://bylaw.cloud/latest/schemas/bylaw.json" }' }
        @{ Case = 'a subscription as definitionScope'; Json = '{ "definitionScope": "/subscriptions/00000000-0000-0000-0000-000000000000" }' }
        @{ Case = 'a token as definitionScope'; Json = '{ "definitionScope": "{policyLocationResourceId}" }' }
        @{ Case = 'a lower-case code in suppress'; Json = '{ "suppress": { "byl3029": "Kept for assignments that set them." } }' }
        @{ Case = 'every switch off'; Json = '{ "warningsAsErrors": false, "restricted": false, "provenance": false, "fileSuffix": false }' }
        @{ Case = 'Bicep, targeting a subscription'; Json = '{ "format": "Bicep", "targetScope": "subscription" }' }
    ) {
        Test-Schema $Json | Should -BeTrue
        (Read-TestSettingsFile $Json).Diagnostics | Should -BeNullOrEmpty
    }

    It 'rejects <Case>, as Bylaw does' -ForEach @(
        @{ Case = 'a JSON array'; Json = '[]' }
        @{ Case = 'an unknown key'; Json = '{ "languageVersoin": "1.0" }' }
        @{ Case = 'a key in the wrong case'; Json = '{ "LanguageVersion": "1.0" }' }
        @{ Case = 'an unsupported language version'; Json = '{ "languageVersion": "2.0" }' }
        @{ Case = 'a numeric language version'; Json = '{ "languageVersion": 1.0 }' }
        @{ Case = 'an aliasCache that is not a string'; Json = '{ "aliasCache": 5 }' }
        @{ Case = 'an empty roleCache'; Json = '{ "roleCache": "" }' }
        @{ Case = 'an initiativeOutputPath that is not a string'; Json = '{ "initiativeOutputPath": true }' }
        @{ Case = 'a definitionScope that is a resource group'; Json = '{ "definitionScope": "/subscriptions/x/resourceGroups/rg" }' }
        @{ Case = 'a definitionScope token in another form'; Json = '{ "definitionScope": "#{policyLocationResourceId}#" }' }
        @{ Case = 'a format that is not an output format'; Json = '{ "format": "Terraform" }' }
        @{ Case = 'suppress that isn''t an object'; Json = '{ "suppress": ["BYL3029"] }' }
        @{ Case = 'a code that isn''t a Bylaw code'; Json = '{ "suppress": { "PSAvoidUsingWriteHost": "x" } }' }
        @{ Case = 'a code without a reason'; Json = '{ "suppress": { "BYL3029": " " } }' }
        @{ Case = 'warningsAsErrors that isn''t a boolean'; Json = '{ "warningsAsErrors": "yes" }' }
        @{ Case = 'restricted that isn''t a boolean'; Json = '{ "restricted": 1 }' }
        @{ Case = 'a targetScope Bicep can''t target'; Json = '{ "targetScope": "tenant" }' }
    ) {
        Test-Schema $Json | Should -BeFalse
        (Read-TestSettingsFile $Json).Diagnostics | Should -Not -BeNullOrEmpty
    }
}
