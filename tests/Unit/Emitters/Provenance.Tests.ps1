# The provenance marker (ADR-0019): "provenance": true in bylaw.json writes a static
# metadata.generatedBy: "bylaw" in every definition. Off by default.

BeforeAll {
    Import-Module -Name (Join-Path $PSScriptRoot '../../../src/Bylaw.psd1') -Force
    $PSDefaultParameterValues['Build-Bylaw:InformationAction'] = 'Ignore'
    $PSDefaultParameterValues['ConvertTo-Bylaw:InformationAction'] = 'Ignore'

    $script:PolicyText = @"
Policy 'storage-tls' {
    Properties @{ DisplayName = 'Storage TLS'; Category = 'Storage'; Version = '1.0.0'; Metadata = @{ owner = 'platform' } }
    Resource 'Microsoft.Storage/storageAccounts' {
        Require 'TLS 1.2' { Field minimumTlsVersion | Must -Be 'TLS1_2' }
    }
    Effect Deny
}

Initiative 'storage-baseline' {
    Properties @{ DisplayName = 'Storage baseline'; Category = 'Storage'; Version = '1.0.0' }
    PolicyDefinition 'storage-tls'
}
"@

    function script:New-TestProject {
        # A project in TestDrive: the policy and initiative above, and bylaw.json when given.
        param([string] $Settings)
        $root = Join-Path $TestDrive ([guid]::NewGuid().ToString('n').Substring(0, 8))
        $null = New-Item -ItemType Directory -Force -Path (Join-Path $root '.git')
        [System.IO.File]::WriteAllText((Join-Path $root 'storage.bylaw.ps1'), $PolicyText)
        if ($Settings) {
            [System.IO.File]::WriteAllText((Join-Path $root 'bylaw.json'), $Settings)
        }
        $root
    }

    function script:Get-DefinitionMetadataTable([object] $Result) {
        # A result's metadata, with its keys in order, on every PowerShell version:
        # ConvertFrom-Json -AsHashtable keeps the order only from 7.3.
        $document = [System.Text.Json.JsonDocument]::Parse($Result.Json)
        try {
            $table = [ordered]@{}
            foreach ($property in $document.RootElement.GetProperty('properties').GetProperty('metadata').EnumerateObject()) {
                $table[$property.Name] = $property.Value.ToString()
            }
            , $table
        }
        finally {
            $document.Dispose()
        }
    }
}

AfterAll {
    Remove-Module -Name Bylaw -Force -ErrorAction SilentlyContinue
}

Describe 'Provenance' {
    It 'writes no generatedBy by default' {
        $results = @(Build-Bylaw -Path (New-TestProject) -PassThru -DefinitionScope '/providers/Microsoft.Management/managementGroups/test')
        $results.Count | Should -Be 2
        foreach ($result in $results) {
            $result.Json | Should -Not -Match 'generatedBy'
        }
    }

    It 'writes generatedBy: bylaw last in the metadata of every <Format> definition with "provenance": true' -ForEach @(
        @{ Format = 'PlainJson' }
        @{ Format = 'Epac' }
    ) {
        $root = New-TestProject -Settings '{ "provenance": true, "definitionScope": "/providers/Microsoft.Management/managementGroups/test" }'
        $results = @(Build-Bylaw -Path $root -PassThru -Format $Format)
        $results.Count | Should -Be 2
        foreach ($result in $results) {
            $metadata = Get-DefinitionMetadataTable $result
            $metadata['generatedBy'] | Should -BeExactly 'bylaw'
            @($metadata.Keys)[-1] | Should -Be 'generatedBy'
        }
        (Get-DefinitionMetadataTable ($results | Where-Object Kind -EQ 'Policy'))['owner'] | Should -Be 'platform'
    }

    It 'changes nothing else in the output' {
        $without = @(Build-Bylaw -Path (New-TestProject -Settings '{ "provenance": false }') -PassThru -DefinitionScope '/providers/Microsoft.Management/managementGroups/test')
        $with = @(Build-Bylaw -Path (New-TestProject -Settings '{ "provenance": true }') -PassThru -DefinitionScope '/providers/Microsoft.Management/managementGroups/test')
        foreach ($result in $with) {
            $expected = ($without | Where-Object Name -EQ $result.Name).Json
            ($result.Json -replace ',\s*"generatedBy": "bylaw"', '') | Should -BeExactly $expected
        }
    }

    It 'reports a provenance setting that isn''t true or false, with BYL5008' {
        { Build-Bylaw -Path (New-TestProject -Settings '{ "provenance": "yes" }') -PassThru } | Should -Throw '*BYL5008*provenance must be true or false*'
    }

    It 'reports generatedBy set in Metadata, with BYL3006' {
        $root = New-TestProject
        $text = $PolicyText.Replace("Metadata = @{ owner = 'platform' }", "Metadata = @{ generatedBy = 'me' }")
        [System.IO.File]::WriteAllText((Join-Path $root 'storage.bylaw.ps1'), $text)
        { Build-Bylaw -Path $root -PassThru -DefinitionScope '/providers/Microsoft.Management/managementGroups/test' } | Should -Throw '*BYL3006*generatedBy*'
    }

    It 'is left out by ConvertTo-Bylaw, which still proves the conversion' {
        $root = New-TestProject -Settings '{ "provenance": true }'
        $policy = @(Build-Bylaw -Path $root -PassThru -DefinitionScope '/providers/Microsoft.Management/managementGroups/test') | Where-Object Kind -EQ 'Policy'
        $converted = $policy.Json | ConvertTo-Bylaw -WarningAction SilentlyContinue
        $converted.Status | Should -Be 'Converted'
        $converted.Script | Should -Not -Match 'generatedBy'
        $converted.Script | Should -Match "owner = 'platform'"
    }
}
