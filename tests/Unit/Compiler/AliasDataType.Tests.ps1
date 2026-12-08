# Operators that don't fit a field's data type, where the alias snapshot gives one (#78): ordering a
# Boolean, Array or Object (BYL3175), and comparing a whole Array or Object as one value (BYL3176).

BeforeAll {
    Import-Module -Name (Join-Path $PSScriptRoot '../../../src/Bylaw.psd1') -Force
    . (Join-Path $PSScriptRoot '../../Helpers/BylawTestHelpers.ps1')

    function script:Get-TypeWarning {
        # The BYL3175 and BYL3176 diagnostics of a policy with these requirements.
        param([string] $Requirements, [string] $Type = 'Microsoft.Storage/storageAccounts')
        $result = Invoke-BylawTestCompile -Script (Format-BylawTestPolicy -Type $Type -Requirements $Requirements)
        $result.Errors | Should -BeNullOrEmpty
        @($result.Diagnostics | Where-Object Code -In 'BYL3175', 'BYL3176')
    }
}

AfterAll {
    Remove-Module -Name Bylaw -Force -ErrorAction SilentlyContinue
}

Describe 'Alias data types in the snapshot' {
    It 'are read, ignoring case, with the compiled reader and without it alike' {
        InModuleScope Bylaw {
            $path = Get-BylawBundledAliasSnapshotPath
            $snapshot = Get-BylawAliasSnapshot -Path $path
            $snapshot.GetAliasType('microsoft.storage/storageaccounts/supportsHttpsTrafficOnly') | Should -Be 'Boolean'
            $snapshot.GetAliasType('Microsoft.Storage/storageAccounts/networkAcls.ipRules[*]') | Should -Be 'Object'
            $snapshot.GetAliasType('Microsoft.Storage/storageAccounts/accessTier') | Should -Be '' -Because 'Azure gives no type for it'

            $compiled = Read-BylawAliasSnapshotFile -Path $path
            $script:BylawAliasSnapshotDataCache.Remove([System.IO.Path]::GetFullPath($path))
            $script:BylawUseCompiledSnapshotReader = $false
            try {
                $powerShell = Read-BylawAliasSnapshotFile -Path $path
            }
            finally {
                $script:BylawUseCompiledSnapshotReader = $true
                $script:BylawAliasSnapshotDataCache.Remove([System.IO.Path]::GetFullPath($path))
            }
            $powerShell.AliasTypes.Count | Should -Be $compiled.AliasTypes.Count
            $powerShell.AliasTypes['Microsoft.Storage/storageAccounts/sasPolicy'] | Should -Be 'Object'
        }
    }

    It 'are kept by a limited cache over the bundled snapshot, which decides for what it covers' {
        InModuleScope Bylaw {
            $base = @{ Path = 'base'; Types = @{ 'A.B/c' = @('A.B/c/x'); 'D.E/f' = @('D.E/f/y') }; Modifiable = @(); AliasTypes = @{ 'A.B/c/x' = 'String'; 'D.E/f/y' = 'Boolean' }; Covers = $null }
            $cache = @{ Path = 'cache'; GeneratedAt = ''; Types = @{ 'A.B/c' = @('A.B/c/x') }; Modifiable = @(); AliasTypes = @{ 'A.B/c/x' = 'Array' }; Covers = @{ Namespaces = @('A.B'); ResourceTypes = @() } }
            $merged = Merge-BylawAliasSnapshotData -Base $base -Cache $cache
            $merged.AliasTypes['A.B/c/x'] | Should -Be 'Array'
            $merged.AliasTypes['D.E/f/y'] | Should -Be 'Boolean'
        }
    }
}

Describe 'BYL3175: ordering a Boolean, Array or Object field' {
    It 'warns for <Requirement>' -ForEach @(
        @{ Requirement = 'Field supportsHttpsTrafficOnly | Must -BeGreaterThan 0'; Type = 'Boolean' }
        @{ Requirement = 'Field networkAcls.ipRules | Must -BeLessOrEqual 5'; Type = 'Array' }
        @{ Requirement = 'Field sasPolicy | Must -Not -BeLessThan 1'; Type = 'Object' }
    ) {
        $found = Get-TypeWarning -Requirements "Require 'r' { $Requirement }"
        $found.Code | Should -Be 'BYL3175'
        $found.Severity.ToString() | Should -Be 'Warning'
        $found.Message | Should -BeLike "*is a$(if ($Type -match '^[AO]') { 'n' }) $Type*probably a mistake*"
    }

    It 'stays quiet for <Because>' -ForEach @(
        @{ Requirement = "Field minimumTlsVersion | Must -Not -BeLessThan 'TLS1_2'"; Because = 'text, which Azure orders, as the TLS policies rely on' }
        @{ Requirement = 'Field keyPolicy.keyExpirationPeriodInDays | Must -BeLessOrEqual 90'; Because = 'a number' }
        @{ Requirement = 'Field accessTier | Must -BeGreaterThan 1'; Because = 'an alias Azure gives no type for' }
        @{ Requirement = 'Count networkAcls.ipRules[*] | Must -BeLessOrEqual 5'; Because = 'a count of an array' }
    ) {
        Get-TypeWarning -Requirements "Require 'r' { $Requirement }" | Should -BeNullOrEmpty -Because $Because
    }
}

Describe 'BYL3176: a whole Array or Object compared as one value' {
    It 'warns for <Requirement>, with the way to test its <Hint>' -ForEach @(
        @{ Requirement = "Field networkAcls.ipRules | Must -Be 'x'"; Hint = 'elements'; Expected = '*an Array*Each Microsoft.Storage/storageAccounts/networkAcls.ipRules`[`*`]*' }
        @{ Requirement = "Field networkAcls.virtualNetworkRules | Must -Not -BeIn 'a', 'b'"; Hint = 'elements'; Expected = '*-Not -BeIn*an Array*Count*' }
        @{ Requirement = "Field sasPolicy | Must -BeLike 'x*'"; Hint = 'properties'; Expected = '*an Object*sasPolicy.<property>*' }
    ) {
        $found = Get-TypeWarning -Requirements "Require 'r' { $Requirement }"
        $found.Code | Should -Be 'BYL3176'
        $found.Message | Should -BeLike $Expected
    }

    It 'warns for an element that is an object, inside Each' {
        $found = Get-TypeWarning -Requirements "Require 'r' { Each 'networkAcls.ipRules[*]' { Element | Must -Be 'x' } }"
        $found.Code | Should -Be 'BYL3176'
    }

    It 'stays quiet for <Because>' -ForEach @(
        @{ Requirement = "Each 'networkAcls.ipRules[*]' { Field action | Must -Be 'Allow' }"; Because = 'an element''s text field' }
        @{ Requirement = 'Field networkAcls.ipRules | Must -Exist'; Because = 'exists, which any type has' }
        @{ Requirement = "Field sasPolicy | Must -ContainKey 'expirationAction'"; Because = 'containsKey, which is for objects' }
        @{ Requirement = "Field networkAcls.defaultAction | Must -Be 'Deny'"; Because = 'text' }
    ) {
        Get-TypeWarning -Requirements "Require 'r' { $Requirement }" | Should -BeNullOrEmpty -Because $Because
    }
}
