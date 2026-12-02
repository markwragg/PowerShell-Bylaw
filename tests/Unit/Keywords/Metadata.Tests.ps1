BeforeAll {
    Import-Module -Name (Join-Path $PSScriptRoot '../../../src/Bylaw.psd1') -Force
    . (Join-Path $PSScriptRoot '../../Helpers/BylawTestHelpers.ps1')
}

AfterAll {
    Remove-Module -Name Bylaw -Force -ErrorAction SilentlyContinue
}

Describe 'Properties' {
    It 'maps every valid key' {
        $script = (Format-BylawTestPolicy).Replace(
            "Properties @{ DisplayName = 'Test policy' }",
            "Properties @{ displayname = 'D'; Description = 'Desc'; Category = 'Storage'; Version = '1.0.0'; Mode = 'Indexed'; Preview = `$true; Deprecated = `$false; Metadata = @{ owner = 'team' } }"
        )
        $result = Invoke-BylawTestScript -Script $script
        $result.Diagnostics | Should -BeNullOrEmpty
        $properties = $result.Policies[0].Properties
        $properties.DisplayName | Should -Be 'D'
        $properties.Description | Should -Be 'Desc'
        $properties.Category | Should -Be 'Storage'
        $properties.Version | Should -Be '1.0.0'
        $properties.Mode | Should -Be 'Indexed'
        $properties.Preview | Should -BeTrue
        $properties.Deprecated | Should -BeFalse
        $properties.Metadata.owner | Should -Be 'team'
        $properties.Location.Keyword | Should -Be 'Properties'
    }

    It 'rejects an unknown key and suggests the closest one' {
        $script = (Format-BylawTestPolicy).Replace("DisplayName = 'Test policy'", "DisplayNmae = 'Test policy'")
        $result = Invoke-BylawTestScript -Script $script
        $result.Codes | Should -Be @('BYL1011')
        $result.Diagnostics[0].Message | Should -BeLike "Unknown Properties key 'DisplayNmae'. Did you mean 'DisplayName'?*"
    }

    It 'rejects <Key> with the wrong type' -ForEach @(
        @{ Key = 'DisplayName'; Value = '42' }
        @{ Key = 'Preview'; Value = "'yes'" }
        @{ Key = 'Metadata'; Value = "'x'" }
    ) {
        $script = (Format-BylawTestPolicy).Replace("DisplayName = 'Test policy'", "$Key = $Value")
        $result = Invoke-BylawTestScript -Script $script
        $result.Codes | Should -Be @('BYL1012')
    }
}

Describe 'Parameter' {
    It 'infers String from the one-line storage form' {
        $result = Invoke-BylawTestScript -Script (Format-BylawTestPolicy -Extra 'Parameter Effect -AllowedValues Audit, Deny, Disabled -Default Deny')
        $result.Diagnostics | Should -BeNullOrEmpty
        $parameter = $result.Policies[0].Parameters[0]
        $parameter.Name | Should -Be 'Effect'
        $parameter.Type | Should -Be 'String'
        $parameter.AllowedValues | Should -Be @('Audit', 'Deny', 'Disabled')
        $parameter.HasDefault | Should -BeTrue
        $parameter.DefaultValue | Should -Be 'Deny'
    }

    It 'infers <Expected> from a default of <Default>' -ForEach @(
        @{ Default = '$true'; Expected = 'Boolean' }
        @{ Default = '5'; Expected = 'Integer' }
        @{ Default = '1.5'; Expected = 'Float' }
        @{ Default = "@('a', 'b')"; Expected = 'Array' }
        @{ Default = '@{ a = 1 }'; Expected = 'Object' }
    ) {
        $result = Invoke-BylawTestScript -Script (Format-BylawTestPolicy -Extra "Parameter P -Default $Default")
        $result.Diagnostics | Should -BeNullOrEmpty
        $result.Policies[0].Parameters[0].Type | Should -Be $Expected
    }

    It 'accepts the hashtable form with metadata and a JSON name' {
        $extra = "Parameter @{ Name = 'Locations'; Type = 'array'; DisplayName = 'Allowed locations'; JsonName = 'listOfAllowedLocations'; Metadata = @{ strongType = 'location' } }"
        $result = Invoke-BylawTestScript -Script (Format-BylawTestPolicy -Extra $extra)
        $result.Diagnostics | Should -BeNullOrEmpty
        $parameter = $result.Policies[0].Parameters[0]
        $parameter.Type | Should -Be 'Array'
        $parameter.DisplayName | Should -Be 'Allowed locations'
        $parameter.JsonName | Should -Be 'listOfAllowedLocations'
        $parameter.Metadata.strongType | Should -Be 'location'
        $parameter.HasDefault | Should -BeFalse
    }

    It 'takes a JSON Schema for an Object parameter, in either form, and emits it in order after the default' -ForEach @(
        @{ Form = "Parameter Window @{ Type = 'Object'; Default = @{ days = 1 }; Schema = [ordered]@{ type = 'object'; required = @('days'); properties = [ordered]@{ days = [ordered]@{ type = 'integer'; minimum = 1 } } } }" }
        @{ Form = "Parameter Window -Type Object -Default @{ days = 1 } -Schema ([ordered]@{ type = 'object'; required = @('days'); properties = [ordered]@{ days = [ordered]@{ type = 'integer'; minimum = 1 } } })" }
    ) {
        $result = Invoke-BylawTestCompile -Script (Format-BylawTestPolicy -Extra $Form -Requirements "Require 'r' { Field publicNetworkAccess | Must -Be (Arm `"[string(parameters('window').days)]`") }")
        $result.Diagnostics | Should -BeNullOrEmpty
        $result.Policy.Parameters[0].Schema['type'] | Should -Be 'object'
        $json = InModuleScope Bylaw -Parameters @{ Policy = $result.Policy } { param($Policy) (Invoke-BylawEmitter -Policy $Policy -Format PlainJson).Text }
        $json -replace '\s+', '' | Should -BeLike '*"defaultValue":{"days":1},"schema":{"type":"object","required":`["days"`],"properties":{"days":{"type":"integer","minimum":1}}}*'
    }

    It 'emits a plain hashtable Schema with its keys sorted, as its written order is already lost' {
        $form = "Parameter Window @{ Type = 'Object'; Schema = @{ type = 'object'; required = @('days'); properties = @{ days = @{ type = 'integer'; minimum = 1 } } } }"
        $result = Invoke-BylawTestCompile -Script (Format-BylawTestPolicy -Extra $form -Requirements "Require 'r' { Field publicNetworkAccess | Must -Be (Arm `"[string(parameters('window').days)]`") }")
        $result.Diagnostics | Should -BeNullOrEmpty
        $json = InModuleScope Bylaw -Parameters @{ Policy = $result.Policy } { param($Policy) (Invoke-BylawEmitter -Policy $Policy -Format PlainJson).Text }
        $json -replace '\s+', '' | Should -BeLike '*"schema":{"properties":{"days":{"minimum":1,"type":"integer"}},"required":`["days"`],"type":"object"}*'
    }

    It 'rejects a Schema that isn''t a hashtable' {
        $result = Invoke-BylawTestScript -Script (Format-BylawTestPolicy -Extra "Parameter Window @{ Type = 'Object'; Schema = 'object' }")
        $result.Codes | Should -Contain 'BYL1015'
        ($result.Diagnostics | Where-Object Code -EQ 'BYL1015').Message | Should -BeLike "*Window*Schema that isn't a hashtable*"
    }

    It 'accepts the name before a hashtable of options' {
        $extra = "Parameter Classifications @{`n    Type = 'Array'`n    Default = 'Public', 'Private'`n    DisplayName = 'Allowed values'`n    Description = 'Allowed classifications'`n}"
        $result = Invoke-BylawTestScript -Script (Format-BylawTestPolicy -Extra $extra)
        $result.Diagnostics | Should -BeNullOrEmpty
        $parameter = $result.Policies[0].Parameters[0]
        $parameter.Name | Should -BeExactly 'Classifications'
        $parameter.Type | Should -Be 'Array'
        $parameter.DefaultValue | Should -Be @('Public', 'Private')
        $parameter.DisplayName | Should -Be 'Allowed values'
        $parameter.Description | Should -Be 'Allowed classifications'
    }

    It 'infers the type in the name-and-hashtable form' {
        $result = Invoke-BylawTestScript -Script (Format-BylawTestPolicy -Extra "Parameter P @{ Default = 5 }")
        $result.Diagnostics | Should -BeNullOrEmpty
        $result.Policies[0].Parameters[0].Type | Should -Be 'Integer'
    }

    It 'gives the same parameter in every form' {
        $forms = @(
            "Parameter Sku -Type String -AllowedValues a, b -Default a -DisplayName 'SKU' -JsonName 'skuName'"
            "Parameter Sku @{ Type = 'String'; AllowedValues = 'a', 'b'; Default = 'a'; DisplayName = 'SKU'; JsonName = 'skuName' }"
            "Parameter @{ Name = 'Sku'; Type = 'String'; AllowedValues = 'a', 'b'; Default = 'a'; DisplayName = 'SKU'; JsonName = 'skuName' }"
        )
        $parameters = foreach ($form in $forms) {
            $result = Invoke-BylawTestScript -Script (Format-BylawTestPolicy -Extra $form)
            $result.Diagnostics | Should -BeNullOrEmpty
            $result.Policies[0].Parameters[0]
        }
        foreach ($parameter in $parameters) {
            $parameter.Name | Should -BeExactly 'Sku'
            $parameter.Type | Should -Be 'String'
            $parameter.AllowedValues | Should -Be @('a', 'b')
            $parameter.DefaultValue | Should -Be 'a'
            $parameter.DisplayName | Should -Be 'SKU'
            $parameter.JsonName | Should -Be 'skuName'
        }
    }

    It 'rejects <Case>' -ForEach @(
        @{ Case = 'a name and a hashtable with Name'; Extra = "Parameter P @{ Name = 'P'; Default = 'x' }" }
        @{ Case = 'a name, a hashtable and a named option'; Extra = "Parameter P @{ Default = 'x' } -Type String" }
        @{ Case = 'two hashtables'; Extra = "Parameter @{ Name = 'P' } @{ Default = 'x' }" }
        @{ Case = 'a value that is not a hashtable after the name'; Extra = 'Parameter P x' }
        @{ Case = 'an unknown key after the name'; Extra = "Parameter P @{ Default = 'x'; Strongtype = 'location' }" }
        @{ Case = 'an empty name before a hashtable'; Extra = "Parameter '' @{ Default = 'x' }" }
    ) {
        $result = Invoke-BylawTestScript -Script (Format-BylawTestPolicy -Extra $Extra)
        $result.Codes | Should -Contain 'BYL1015'
    }

    It 'rejects <Case>' -ForEach @(
        @{ Case = 'an unknown type'; Extra = 'Parameter P -Type Text -Default x' }
        @{ Case = 'a type that cannot be inferred'; Extra = 'Parameter P' }
        @{ Case = 'a duplicate name'; Extra = 'Parameter P -Default x; Parameter p -Default y' }
        @{ Case = 'an invalid name'; Extra = "Parameter 'my-param' -Default x" }
        @{ Case = 'mixed forms'; Extra = "Parameter @{ Name = 'P'; Default = 'x' } -Type String" }
        @{ Case = 'an unknown hashtable key'; Extra = "Parameter @{ Name = 'P'; Default = 'x'; Strongtype = 'location' }" }
        @{ Case = 'a hashtable without Name'; Extra = "Parameter @{ Default = 'x' }" }
    ) {
        $result = Invoke-BylawTestScript -Script (Format-BylawTestPolicy -Extra $Extra)
        $result.Codes | Should -Contain 'BYL1015'
    }

    It 'suggests the type meant for <Type>, a type from ARM templates' -ForEach @(
        @{ Type = 'int'; Meant = 'Integer' }
        @{ Type = 'Bool'; Meant = 'Boolean' }
        @{ Type = 'secureString'; Meant = 'String' }
    ) {
        $result = Invoke-BylawTestScript -Script (Format-BylawTestPolicy -Extra "Parameter P -Type $Type")
        ($result.Diagnostics | Where-Object Code -EQ 'BYL1015').Message | Should -Be "Parameter 'P' has unknown type '$Type'. Did you mean ${Meant}? Valid types: String, Array, Object, Boolean, Integer, Float, DateTime."
    }

    It 'suggests nothing for a type that isn''t a near miss' {
        $result = Invoke-BylawTestScript -Script (Format-BylawTestPolicy -Extra 'Parameter P -Type Text -Default x')
        ($result.Diagnostics | Where-Object Code -EQ 'BYL1015').Message | Should -Be "Parameter 'P' has unknown type 'Text'. Valid types: String, Array, Object, Boolean, Integer, Float, DateTime."
    }
}

Describe 'Effect, Param and Arm' {
    It 'takes a literal effect' {
        $result = Invoke-BylawTestScript -Script (Format-BylawTestPolicy)
        $result.Policies[0].Effect.Value.Value | Should -Be 'Deny'
    }

    It 'takes a parameter reference' {
        $script = (Format-BylawTestPolicy -Extra 'Parameter Effect -AllowedValues Audit, Deny -Default Deny').Replace('Effect Deny', 'Effect (Param Effect)')
        $result = Invoke-BylawTestScript -Script $script
        $result.Diagnostics | Should -BeNullOrEmpty
        $value = $result.Policies[0].Effect.Value
        InModuleScope Bylaw -Parameters @{ Value = $value } {
            param($Value)
            $Value | Should -BeOfType ([BylawParamRef])
        }
        $value.Name | Should -Be 'Effect'
        $value.Location.Keyword | Should -Be 'Param'
    }

    It 'rejects a non-string effect' {
        $result = Invoke-BylawTestScript -Script (Format-BylawTestPolicy).Replace('Effect Deny', 'Effect 42')
        $result.Codes | Should -Be @('BYL1019')
    }

    It 'keeps Arm text verbatim' {
        $requirements = "Require 'r' { Field location | Must -Be (Arm `"[resourceGroup().location]`") }"
        $result = Invoke-BylawTestScript -Script (Format-BylawTestPolicy -Requirements $requirements)
        $result.Diagnostics | Should -BeNullOrEmpty
        $result.Policies[0].Resource.Requirements[0].Children[0].Value.Text | Should -BeExactly '[resourceGroup().location]'
    }
}
