BeforeDiscovery {
    # The -ForEach test data below is built with Format-BylawTestPolicy during discovery.
    . (Join-Path $PSScriptRoot '../../Helpers/BylawTestHelpers.ps1')
}

BeforeAll {
    Import-Module -Name (Join-Path $PSScriptRoot '../../../src/Bylaw.psd1') -Force
    . (Join-Path $PSScriptRoot '../../Helpers/BylawTestHelpers.ps1')

    function Get-BylawNameProblemForTest {
        param([AllowEmptyString()] [string] $Name)
        InModuleScope Bylaw -Parameters @{ Name = $Name } {
            param($Name)
            Get-BylawNameProblem -Name $Name
        }
    }
}

AfterAll {
    Remove-Module -Name Bylaw -Force -ErrorAction SilentlyContinue
}

Describe 'Validation pass' {
    It 'accepts a valid policy without diagnostics' {
        $result = Invoke-BylawTestCompile -Script (Format-BylawTestPolicy)
        $result.Diagnostics | Should -BeNullOrEmpty
        $result.Policy.Rule | Should -Not -BeNullOrEmpty
    }

    It 'reports <Code> for <Case>' -ForEach @(
        @{ Code = 'BYL3002'; Case = 'no Properties'; Script = (Format-BylawTestPolicy).Replace("Properties @{ DisplayName = 'Test policy' }", '') }
        @{ Code = 'BYL3002'; Case = 'a DisplayName over 128 characters'; Script = (Format-BylawTestPolicy).Replace("DisplayName = 'Test policy'", "DisplayName = '$('d' * 129)'") }
        @{ Code = 'BYL3003'; Case = 'a Description over 512 characters'; Script = (Format-BylawTestPolicy).Replace("DisplayName = 'Test policy'", "DisplayName = 'x'; Description = '$('d' * 513)'") }
        @{ Code = 'BYL3004'; Case = 'a resource provider mode Azure allows only in built-in definitions'; Script = (Format-BylawTestPolicy).Replace("DisplayName = 'Test policy'", "DisplayName = 'x'; Mode = 'Microsoft.KeyVault.Data'") }
        @{ Code = 'BYL3005'; Case = 'a version that is not SemVer'; Script = (Format-BylawTestPolicy).Replace("DisplayName = 'Test policy'", "DisplayName = 'x'; Version = '1.0'") }
        @{ Code = 'BYL3005'; Case = 'a PolicyVersion that is not SemVer'; Script = (Format-BylawTestPolicy).Replace("DisplayName = 'Test policy'", "DisplayName = 'x'; PolicyVersion = '1.0'") }
        @{ Code = 'BYL3005'; Case = 'a deprecated PolicyVersion, which Learn doesn''t give'; Script = (Format-BylawTestPolicy).Replace("DisplayName = 'Test policy'", "DisplayName = 'x'; PolicyVersion = '1.0.0-deprecated'") }
        @{ Code = 'BYL3006'; Case = 'a generated metadata key'; Script = (Format-BylawTestPolicy).Replace("DisplayName = 'Test policy'", "DisplayName = 'x'; Metadata = @{ category = 'x' }") }
        @{ Code = 'BYL3006'; Case = 'metadata deployedBy'; Script = (Format-BylawTestPolicy).Replace("DisplayName = 'Test policy'", "DisplayName = 'x'; Metadata = @{ deployedBy = 'me' }") }
        @{ Code = 'BYL3007'; Case = 'metadata over 32768 characters as JSON'; Script = (Format-BylawTestPolicy).Replace("DisplayName = 'Test policy'", "DisplayName = 'x'; Metadata = @{ notes = '$('n' * 32760)' }") }
        @{ Code = 'BYL3010'; Case = '-Be with an array'; Script = (Format-BylawTestPolicy -Requirements "Require 'r' { Field publicNetworkAccess | Must -Be @('a', 'b') }") }
        @{ Code = 'BYL3011'; Case = '-BeLike with two wildcards'; Script = (Format-BylawTestPolicy -Requirements "Require 'r' { Field publicNetworkAccess | Must -BeLike '*a*' }") }
        @{ Code = 'BYL3014'; Case = '-BeLike with a number'; Script = (Format-BylawTestPolicy -Requirements "Require 'r' { Field publicNetworkAccess | Must -BeLike 5 }") }
        @{ Code = 'BYL3016'; Case = '-BeGreaterThan with a boolean'; Script = (Format-BylawTestPolicy -Requirements "Require 'r' { Field publicNetworkAccess | Must -BeGreaterThan `$true }") }
        @{ Code = 'BYL3020'; Case = 'an undeclared parameter'; Script = (Format-BylawTestPolicy -Requirements "Require 'r' { Field location | Must -BeIn (Param Locations) }") }
        @{ Code = 'BYL3020'; Case = 'an undeclared effect parameter'; Script = (Format-BylawTestPolicy).Replace('Effect Deny', 'Effect (Param Effect)') }
        @{ Code = 'BYL3021'; Case = 'a default outside the allowed values'; Script = (Format-BylawTestPolicy -Extra 'Parameter Tier -AllowedValues Hot, Cool -Default Archive') }
        @{ Code = 'BYL3022'; Case = 'two parameters with the same JSON name'; Script = (Format-BylawTestPolicy -Extra "Parameter Sku -Default x; Parameter @{ Name = 'Other'; Default = 'y'; JsonName = 'sku' }") }
        @{ Code = 'BYL3021'; Case = 'an array default element outside the allowed values'; Script = (Format-BylawTestPolicy -Requirements "Require 'r' { Field location | Must -BeIn (Param Locations) }" -Extra "Parameter Locations -Type Array -AllowedValues uksouth, ukwest -Default @('uksouth', 'eastus')") }
        @{ Code = 'BYL3023'; Case = 'an Array parameter with -Be'; Script = (Format-BylawTestPolicy -Requirements "Require 'r' { Field location | Must -Be (Param Locations) }" -Extra "Parameter Locations -Default @('uksouth')") }
        @{ Code = 'BYL3023'; Case = 'an Array parameter with -BeLike'; Script = (Format-BylawTestPolicy -Requirements "Require 'r' { Field location | Must -BeLike (Param Locations) }" -Extra "Parameter Locations -Default @('uk*')") }
        @{ Code = 'BYL3024'; Case = 'a String parameter with -BeIn'; Script = (Format-BylawTestPolicy -Requirements "Require 'r' { Field location | Must -BeIn (Param Location) }" -Extra 'Parameter Location -Default uksouth') }
        @{ Code = 'BYL3025'; Case = 'a Boolean parameter with -Match'; Script = (Format-BylawTestPolicy -Requirements "Require 'r' { Field location | Must -Match (Param Flag) }" -Extra 'Parameter Flag -Default $true') }
        @{ Code = 'BYL3025'; Case = 'an Object parameter with -ContainText'; Script = (Format-BylawTestPolicy -Requirements "Require 'r' { Field location | Must -ContainText (Param Thing) }" -Extra 'Parameter Thing -Default @{ a = 1 }') }
        @{ Code = 'BYL3026'; Case = 'a Boolean parameter with -BeGreaterThan'; Script = (Format-BylawTestPolicy -Requirements "Require 'r' { Field location | Must -BeGreaterThan (Param Flag) }" -Extra 'Parameter Flag -Default $true') }
        @{ Code = 'BYL3027'; Case = 'a default that does not match the type'; Script = (Format-BylawTestPolicy -Requirements "Require 'r' { Field location | Must -Be (Param Location) }" -Extra 'Parameter Location -Type String -Default 5') }
        @{ Code = 'BYL3027'; Case = 'a DateTime default that is not a date'; Script = (Format-BylawTestPolicy -Requirements "Require 'r' { Field location | Must -BeLessThan (Param Cutoff) }" -Extra 'Parameter Cutoff -Type DateTime -Default soon') }
        @{ Code = 'BYL3028'; Case = 'allowed values that do not match the type'; Script = (Format-BylawTestPolicy -Requirements "Require 'r' { Field location | Must -BeGreaterThan (Param Size) }" -Extra 'Parameter Size -Type Integer -AllowedValues 1, two -Default 1') }
        @{ Code = 'BYL3030'; Case = 'an unsupported literal effect'; Script = (Format-BylawTestPolicy).Replace('Effect Deny', 'Effect Modify') }
        @{ Code = 'BYL3031'; Case = 'an effect parameter that is not a string'; Script = (Format-BylawTestPolicy -Extra 'Parameter Effect -Type Array -AllowedValues Audit').Replace('Effect Deny', 'Effect (Param Effect)') }
        @{ Code = 'BYL3032'; Case = 'an effect parameter without allowed values'; Script = (Format-BylawTestPolicy -Extra 'Parameter Effect -Default Deny').Replace('Effect Deny', 'Effect (Param Effect)') }
        @{ Code = 'BYL3033'; Case = 'an unsupported allowed effect'; Script = (Format-BylawTestPolicy -Extra 'Parameter Effect -AllowedValues Audit, Append -Default Audit').Replace('Effect Deny', 'Effect (Param Effect)') }
        @{ Code = 'BYL3042'; Case = 'Resource * with no conditions'; Script = "Policy 'nothing' { Properties @{ DisplayName = 'x' }; Resource * { }; Effect Audit }" }
        @{ Code = 'BYL3043'; Case = 'Mode Indexed on resource groups'; Script = (Format-BylawTestPolicy -Type 'Microsoft.Resources/subscriptions/resourceGroups' -Properties "DisplayName = 'x'; Mode = 'Indexed'" -Requirements "Require 'r' { Tag owner | Must -Exist }") }
        @{ Code = 'BYL3043'; Case = 'Mode Indexed on subscriptions'; Script = (Format-BylawTestPolicy -Type 'Microsoft.Resources/subscriptions' -Properties "DisplayName = 'x'; Mode = 'Indexed'" -Requirements "Require 'r' { Tag owner | Must -Exist }") }
    ) {
        $result = Invoke-BylawTestCompile -Script $Script
        $result.Errors | Should -Contain $Code -Because ($result.Diagnostics -join '; ')
        $result.Policy.Rule | Should -BeNullOrEmpty -Because 'a policy with errors is not compiled'
    }

    It 'accepts metadata up to Azure''s limit of 32768 characters as JSON, whatever the length of one value' {
        # {"notes":"..."} is 12 characters around the value. Azure accepts a value over Learn's 1024 (#118).
        $script = (Format-BylawTestPolicy).Replace("DisplayName = 'Test policy'", "DisplayName = 'x'; Metadata = @{ notes = '$('n' * (32768 - 12))' }")
        $result = Invoke-BylawTestCompile -Script $script
        $result.Codes | Should -Not -Contain 'BYL3007'
        $result.Errors | Should -BeNullOrEmpty
    }

    It 'reports BYL3007 one character over Azure''s metadata limit, counting the generated keys' {
        $script = (Format-BylawTestPolicy).Replace("DisplayName = 'Test policy'", "DisplayName = 'x'; Category = 'c'; Metadata = @{ notes = '$('n' * (32768 - 12 - 15 + 1))' }")
        $result = Invoke-BylawTestCompile -Script $script
        $result.Errors | Should -Contain 'BYL3007'
        ($result.Diagnostics | Where-Object Code -EQ 'BYL3007').Message | Should -Be 'Metadata is 32769 characters as JSON; Azure allows at most 32768 (65536 bytes) for the whole metadata.'
    }

    It 'reports a description that repeats the display name as Information, which compiles (BYL3150)' {
        $result = Invoke-BylawTestCompile -Script (Format-BylawTestPolicy).Replace("DisplayName = 'Test policy'", "DisplayName = 'Test policy'; Description = ' TEST POLICY '")
        $result.Errors | Should -BeNullOrEmpty
        $diagnostic = @($result.Diagnostics | Where-Object Code -EQ 'BYL3150')
        $diagnostic.Count | Should -Be 1
        "$($diagnostic[0].Severity)" | Should -Be 'Information'
        $result.Policy.Rule | Should -Not -BeNullOrEmpty
        $other = Invoke-BylawTestCompile -Script (Format-BylawTestPolicy).Replace("DisplayName = 'Test policy'", "DisplayName = 'Test policy'; Description = 'Denies storage accounts open to the internet.'")
        $other.Codes | Should -Not -Contain 'BYL3150'
    }

    It 'reports a parameter name that starts with two capitals as Information, unless JsonName is set (BYL3037)' {
        $require = "Require 'r' { Field publicNetworkAccess | Must -Be (Param VMSku) }"
        $result = Invoke-BylawTestCompile -Script (Format-BylawTestPolicy -Requirements $require -Extra "Parameter VMSku -Default 'x'")
        $result.Errors | Should -BeNullOrEmpty
        $diagnostic = @($result.Diagnostics | Where-Object Code -EQ 'BYL3037')
        $diagnostic.Count | Should -Be 1
        "$($diagnostic[0].Severity)" | Should -Be 'Information'
        $diagnostic[0].Message | Should -BeLike "*'VMSku' is emitted as 'vMSku'*To emit it exactly as written, set JsonName = 'VMSku'*"
        $named = Invoke-BylawTestCompile -Script (Format-BylawTestPolicy -Requirements $require -Extra "Parameter VMSku @{ Default = 'x'; JsonName = 'vmSku' }")
        $named.Codes | Should -Not -Contain 'BYL3037'
        $plain = Invoke-BylawTestCompile -Script (Format-BylawTestPolicy -Requirements $require.Replace('VMSku', 'VmSku') -Extra "Parameter VmSku -Default 'x'")
        $plain.Codes | Should -Not -Contain 'BYL3037'
    }

    It 'warns but compiles for <Code> (<Case>)' -ForEach @(
        @{ Code = 'BYL3012'; Case = 'a * in -ContainText, which contains looks for literally'; Script = (Format-BylawTestPolicy -Requirements "Require 'r' { Field publicNetworkAccess | Must -ContainText 'a*' }") }
        @{ Code = 'BYL3013'; Case = 'a regex-looking -Match pattern'; Script = (Format-BylawTestPolicy -Requirements "Require 'r' { Field publicNetworkAccess | Must -Match '^Dis.*$' }") }
        @{ Code = 'BYL3040'; Case = 'Mode All with a tag check'; Script = (Format-BylawTestPolicy -Requirements "Require 'r' { Field `"tags['env']`" | Must -Exist }") }
        @{ Code = 'BYL3029'; Case = 'a parameter that is never used'; Script = (Format-BylawTestPolicy -Extra 'Parameter Unused -Default x') }
        @{ Code = 'BYL3044'; Case = 'Mode Indexed with a When on resource groups'; Script = (Format-BylawTestPolicy -Type '*' -Properties "DisplayName = 'x'; Mode = 'Indexed'" -Requirements "When { Field type | Must -BeIn @('Microsoft.Storage/storageAccounts', 'Microsoft.Resources/subscriptions/resourceGroups') }; Require 'r' { Tag owner | Must -Exist }") }
        @{ Code = 'BYL3041'; Case = 'no Require block'; Script = (Format-BylawTestPolicy -Requirements "When { Field kind | Must -Be 'Storage' }") }
        @{ Code = 'BYL3036'; Case = 'a Schema on a parameter that isn''t an Object'; Script = (Format-BylawTestPolicy -Requirements "Require 'r' { Field publicNetworkAccess | Must -Be (Param P) }" -Extra 'Parameter P @{ Default = ''x''; Schema = @{ type = ''string'' } }') }
        @{ Code = 'BYL3035'; Case = 'an empty -AllowedValues'; Script = (Format-BylawTestPolicy -Requirements "Require 'r' { Field publicNetworkAccess | Must -Be (Param P) }" -Extra 'Parameter P @{ Type = ''String''; AllowedValues = @(); Default = ''x'' }') }
    ) {
        $result = Invoke-BylawTestCompile -Script $Script
        $result.Codes | Should -Contain $Code
        $result.Errors | Should -BeNullOrEmpty
        $result.Policy.Rule | Should -Not -BeNullOrEmpty
    }

    It 'accepts a <Suffix> version' -ForEach @(@{ Suffix = '-preview' }, @{ Suffix = '-deprecated' }) {
        $result = Invoke-BylawTestCompile -Script (Format-BylawTestPolicy).Replace("DisplayName = 'Test policy'", "DisplayName = 'x'; Version = '1.2.0$Suffix'")
        $result.Errors | Should -BeNullOrEmpty
        $result.Policy.Rule | Should -Not -BeNullOrEmpty
    }

    It 'keeps a generated metadata key of a type Properties can''t take, such as preview = ''true''' {
        $result = Invoke-BylawTestCompile -Script (Format-BylawTestPolicy).Replace("DisplayName = 'Test policy'", "DisplayName = 'x'; Version = '1.0.0'; Category = 'Storage'; Metadata = @{ preview = 'true'; deprecated = 'no' }")
        $result.Codes | Should -Not -Contain 'BYL3006'
        $result.Errors | Should -BeNullOrEmpty
        $result.Emitted.Text | Should -BeLike '*"preview": "true"*' -Because (($result.Emitted.Diagnostics | ForEach-Object { "$_" }) -join '; ')
        # Of the type Properties takes, or set by Properties too, it is still an error.
        $preview = Invoke-BylawTestCompile -Script (Format-BylawTestPolicy).Replace("DisplayName = 'Test policy'", "DisplayName = 'x'; Metadata = @{ preview = `$true }")
        $preview.Errors | Should -Be @('BYL3006')
        $both = Invoke-BylawTestCompile -Script (Format-BylawTestPolicy).Replace("DisplayName = 'Test policy'", "DisplayName = 'x'; Version = '1.0.0'; Metadata = @{ version = 2 }")
        $both.Errors | Should -Be @('BYL3006')
    }

    It 'shows a parameter value in <Code> as JSON, so an empty array reads [] (#117)' -ForEach @(
        @{ Code = 'BYL3027'; Extra = "Parameter Location -Type String -Default @()"; Message = "Parameter 'Location' is of type String, but its default [] is not." }
        @{ Code = 'BYL3027'; Extra = "Parameter Location -Type Integer -Default 'five'"; Message = "Parameter 'Location' is of type Integer, but its default `"five`" is not." }
        @{ Code = 'BYL3021'; Extra = "Parameter Location -AllowedValues uksouth, ukwest -Default eastus"; Message = "Parameter 'Location' has default `"eastus`", which is not one of its allowed values, [`"uksouth`", `"ukwest`"]." }
        @{ Code = 'BYL3028'; Extra = "Parameter Location -Type Integer -AllowedValues 1, two -Default 1"; Message = "Parameter 'Location' is of type Integer, but these allowed values are not: `"two`"." }
    ) {
        $result = Invoke-BylawTestCompile -Script (Format-BylawTestPolicy -Requirements "Require 'r' { Field location | Must -Be (Param Location) }" -Extra $Extra)
        @($result.Diagnostics | Where-Object Code -EQ $Code | ForEach-Object Message) | Should -Be @($Message)
    }

    It 'does not report BYL3043 or BYL3044 for <Case>' -ForEach @(
        @{ Case = 'Mode All on resource groups'; Script = (Format-BylawTestPolicy -Type 'Microsoft.Resources/subscriptions/resourceGroups' -Properties "DisplayName = 'x'; Mode = 'All'" -Requirements "Require 'r' { Tag owner | Must -Exist }") }
        @{ Case = 'Mode Indexed with a When that excludes resource groups'; Script = (Format-BylawTestPolicy -Type '*' -Properties "DisplayName = 'x'; Mode = 'Indexed'" -Requirements "When { Field type | Must -Not -Be 'Microsoft.Resources/subscriptions/resourceGroups' }; Require 'r' { Tag owner | Must -Exist }") }
    ) {
        $result = Invoke-BylawTestCompile -Script $Script
        $result.Codes | Should -Not -Contain 'BYL3043' -Because ($result.Diagnostics -join '; ')
        $result.Codes | Should -Not -Contain 'BYL3044'
    }

    It 'does not warn about Mode for tags when Mode is Indexed' {
        $script = (Format-BylawTestPolicy -Requirements "Require 'r' { Field `"tags['env']`" | Must -Exist }").Replace("DisplayName = 'Test policy'", "DisplayName = 'x'; Mode = 'Indexed'")
        $result = Invoke-BylawTestCompile -Script $script
        $result.Diagnostics | Should -BeNullOrEmpty
    }

    It 'accepts parameters used with matching operators' -ForEach @(
        @{ Case = 'Array with -BeIn'; Requirement = 'Field publicNetworkAccess | Must -BeIn (Param P)'; Parameter = "Parameter P -Default @('uksouth')" }
        @{ Case = 'String with -Be'; Requirement = 'Field publicNetworkAccess | Must -Be (Param P)'; Parameter = 'Parameter P -Default uksouth' }
        @{ Case = 'Integer with -BeGreaterThan'; Requirement = 'Field publicNetworkAccess | Must -BeGreaterThan (Param P)'; Parameter = 'Parameter P -Default 5' }
        @{ Case = 'Float with an integer default'; Requirement = 'Field publicNetworkAccess | Must -BeLessThan (Param P)'; Parameter = 'Parameter P -Type Float -Default 5' }
        @{ Case = 'DateTime with an ISO string'; Requirement = 'Field publicNetworkAccess | Must -BeLessThan (Param P)'; Parameter = "Parameter P -Type DateTime -Default '2026-01-01T00:00:00Z'" }
        @{ Case = 'Array allowed values per element'; Requirement = 'Field publicNetworkAccess | Must -BeIn (Param P)'; Parameter = "Parameter P -Type Array -AllowedValues uksouth, ukwest -Default @('ukwest')" }
        @{ Case = 'a parameter used only in Arm'; Requirement = "Field publicNetworkAccess | Must -Be (Arm `"[first(parameters('p'))]`")"; Parameter = "Parameter P -Default @('uksouth')" }
    ) {
        $result = Invoke-BylawTestCompile -Script (Format-BylawTestPolicy -Requirements "Require 'r' { $Requirement }" -Extra $Parameter)
        $result.Diagnostics | Should -BeNullOrEmpty
    }

    It 'points Effect Modify to the Modify block' {
        $result = Invoke-BylawTestCompile -Script (Format-BylawTestPolicy).Replace('Effect Deny', 'Effect Modify')
        ($result.Diagnostics | Where-Object Code -EQ 'BYL3030').Message | Should -BeLike '*Modify has its own block*'
    }

    It 'reports alias and validation errors from one run together' {
        $script = (Format-BylawTestPolicy -Requirements "Require 'r' { Field publicNetworkAcess | Must -BeLike '*a*' }").Replace("Policy 'test-policy'", "Policy 'Bad/Name'")
        $result = Invoke-BylawTestCompile -Script $script
        $result.Errors | Should -Contain 'BYL2001'
        $result.Errors | Should -Contain 'BYL3001'
        $result.Errors | Should -Contain 'BYL3011'
    }
}

Describe 'Policy names (ADR-0010)' {
    It 'accepts <Name>' -ForEach @(
        @{ Name = 'Deny-Storage-minTLS' }
        @{ Name = 'storage-deny-public-network-access' }
        @{ Name = 'Audit_VM Backup (prod)' }
        @{ Name = 'a' }
        @{ Name = ('a' * 64) }
        @{ Name = '0f8e1b6a-2c3d-4e5f-8a9b-0c1d2e3f4a5b' }
        @{ Name = 'CONSOLE' }
        @{ Name = 'COM0' }
    ) {
        $result = Invoke-BylawTestCompile -Script (Format-BylawTestPolicy).Replace("Policy 'test-policy'", "Policy '$Name'")
        $result.Diagnostics | Should -BeNullOrEmpty
        $result.Policy.Name | Should -BeExactly $Name
    }

    It 'rejects a name containing <Character>' -ForEach @(
        '<', '>', '*', '%', '&', ':', '\', '?', '.', '+', '/', '"', '|' | ForEach-Object { @{ Character = $_ } }
    ) {
        $name = "Deny$($Character)Storage"
        $result = Invoke-BylawTestCompile -Script (Format-BylawTestPolicy).Replace("Policy 'test-policy'", "Policy '$($name.Replace("'", "''"))'")
        $diagnostic = $result.Diagnostics | Where-Object Code -EQ 'BYL3001'
        $diagnostic.Message | Should -BeLike "*contains '$([WildcardPattern]::Escape($Character))'*"
        $diagnostic.Message | Should -BeLike '*ADR-0010*'
    }

    It 'lists each invalid character once' {
        Get-BylawNameProblemForTest 'a.b.c/d' | Should -BeLike "contains '.', '/'.*"
    }

    It 'rejects <Case>' -ForEach @(
        @{ Case = 'an empty name'; Name = ''; Message = 'is 0 characters*' }
        @{ Case = 'a name over 64 characters'; Name = ('a' * 65); Message = 'is 65 characters*' }
        @{ Case = 'a tab'; Name = "Deny`tStorage"; Message = 'contains a control character' }
        @{ Case = 'a newline'; Name = "Deny`nStorage"; Message = 'contains a control character' }
        @{ Case = 'DEL'; Name = "Deny$([char] 0x7F)Storage"; Message = 'contains a control character' }
        @{ Case = 'a leading space'; Name = ' Deny-Storage'; Message = 'starts or ends with a space' }
        @{ Case = 'a trailing space'; Name = 'Deny-Storage '; Message = 'starts or ends with a space' }
        @{ Case = 'CON'; Name = 'CON'; Message = 'is a reserved file name on Windows' }
        @{ Case = 'nul in lowercase'; Name = 'nul'; Message = 'is a reserved file name on Windows' }
        @{ Case = 'COM1'; Name = 'COM1'; Message = 'is a reserved file name on Windows' }
        @{ Case = 'Lpt9'; Name = 'Lpt9'; Message = 'is a reserved file name on Windows' }
    ) {
        Get-BylawNameProblemForTest $Name | Should -BeLike $Message
    }

    It 'reports BYL3001 at the Policy for an invalid name' {
        $result = Invoke-BylawTestCompile -Script (Format-BylawTestPolicy).Replace("Policy 'test-policy'", "Policy 'Deny-Storage '")
        $diagnostic = $result.Diagnostics | Where-Object Code -EQ 'BYL3001'
        $diagnostic.Message | Should -Be "Policy name 'Deny-Storage ' starts or ends with a space (ADR-0010)."
        $diagnostic.Location.Keyword | Should -Be 'Policy'
    }
}

Describe 'Azure rule limits' {
    It 'reports more than 5 field count expressions on one array' {
        $each = (1..6 | ForEach-Object { "Each networkAcls.ipRules[*] { Field value | Must -Not -Be '$_' }" }) -join '; '
        $result = Invoke-BylawTestCompile -Script (Format-BylawTestPolicy -Requirements "Require 'r' { $each }")
        $result.Errors | Should -Be @('BYL3050')
    }

    It 'allows 5 field count expressions on one array' {
        $each = (1..5 | ForEach-Object { "Each networkAcls.ipRules[*] { Field value | Must -Not -Be '$_' }" }) -join '; '
        $result = Invoke-BylawTestCompile -Script (Format-BylawTestPolicy -Requirements "Require 'r' { $each }")
        $result.Errors | Should -BeNullOrEmpty
    }
}
