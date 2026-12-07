BeforeAll {
    Import-Module -Name (Join-Path $PSScriptRoot '../../../src/Bylaw.psd1') -Force
    . (Join-Path $PSScriptRoot '../../Helpers/BylawTestHelpers.ps1')

    function Invoke-CallerCompile {
        # A storage account policy with the given When and Require text.
        param(
            [Parameter(Mandatory)] [string] $Requirements,
            [string] $Extra = 'Parameter AllowedApps -Type Array',
            [string] $Effect = 'Deny'
        )
        Invoke-BylawTestCompile -Script (Format-BylawTestPolicy -Requirements $Requirements -Extra $Extra -Effect $Effect)
    }

    function Get-RuleCondition {
        # The compiled conditions after the type condition, as a list.
        param([Parameter(Mandatory)] $Result)
        $Result.Errors | Should -BeNullOrEmpty -Because ($Result.Diagnostics -join '; ')
        $all = $Result.RuleObject['if']['allOf']
        , @(for ($index = 1; $index -lt $all.Count; $index++) { $all[$index] })
    }

    function Get-Guard {
        param([Parameter(Mandatory)] [string] $Claim, [Parameter(Mandatory)] [bool] $Present)
        [ordered]@{ value = "[contains(requestContext().identity, '$Claim')]"; equals = $Present }
    }

    function ConvertTo-TestJson {
        param([Parameter(Mandatory, ValueFromPipeline)] $InputObject)
        process {
            ConvertTo-Json -InputObject $InputObject -Depth 20 -Compress
        }
    }
}

AfterAll {
    Remove-Module -Name Bylaw -Force -ErrorAction SilentlyContinue
}

Describe 'Caller (ADR-0044)' {
    Context 'Claims' {
        It 'Caller <Name> reads <Expected>' -ForEach @(
            @{ Name = 'Type'; Claim = 'idtyp'; Expected = "[tryGet(requestContext().identity, 'idtyp')]"; Test = "-Be 'user'" }
            @{ Name = 'AppId'; Claim = 'appid'; Expected = "[tryGet(requestContext().identity, 'appid')]"; Test = "-Be 'x'" }
            @{ Name = 'ObjectId'; Claim = 'http://schemas.microsoft.com/identity/claims/objectidentifier'; Expected = "[tryGet(requestContext().identity, 'http://schemas.microsoft.com/identity/claims/objectidentifier')]"; Test = "-Be 'x'" }
            @{ Name = 'Issuer'; Claim = 'iss'; Expected = "[tryGet(requestContext().identity, 'iss')]"; Test = "-Be 'x'" }
            @{ Name = 'ManagedIdentity'; Claim = 'xms_mirid'; Expected = "[tryGet(requestContext().identity, 'xms_mirid')]"; Test = "-BeLike '/subscriptions/*'" }
            @{ Name = 'AuthContext'; Claim = 'acrs'; Expected = "[contains(split(tryGet(requestContext().identity, 'acrs'), ','), 'p1')]"; Test = "-ContainText 'p1'" }
            @{ Name = 'AuthMethods'; Claim = 'http://schemas.microsoft.com/claims/authnmethodsreferences'; Expected = "[contains(split(tryGet(requestContext().identity, 'http://schemas.microsoft.com/claims/authnmethodsreferences'), ','), 'mfa')]"; Test = "-ContainText 'mfa'" }
        ) {
            $result = Invoke-CallerCompile -Extra '' -Requirements "Require 'r' { Caller $Name | Must $Test }"
            $conditions = Get-RuleCondition $result
            $conditions[0]['anyOf'][0] | ConvertTo-TestJson | Should -Be (Get-Guard -Claim $Claim -Present $false | ConvertTo-TestJson)
            $conditions[0]['anyOf'][1]['value'] | Should -BeExactly $Expected
        }

        It 'takes the claim name in any casing and records it as written in Bylaw' {
            $result = Invoke-BylawTestScript -Script (Format-BylawTestPolicy -Requirements "Require 'r' { Caller appID | Must -Be 'x' }")
            $result.Diagnostics | Should -BeNullOrEmpty
            $subject = $result.Policies[0].Resource.Requirements[0].Children[0].Subject
            $subject.Name | Should -BeExactly 'AppId'
            $subject.Claim | Should -BeExactly 'appid'
            [string] $subject | Should -BeExactly 'Caller AppId'
        }

        It 'reads a claim Azure accepts with -Claim, without a warning' {
            $result = Invoke-CallerCompile -Extra '' -Requirements "Require 'r' { Caller -Claim 'xms_idrel' | Must -Be '1' }"
            $result.Codes | Should -Not -Contain 'BYL1074'
            (Get-RuleCondition $result)[0]['anyOf'][1]['value'] | Should -BeExactly "[tryGet(requestContext().identity, 'xms_idrel')]"
        }

        It 'warns about a claim Azure did not accept: <Claim>' -ForEach @(
            @{ Claim = 'oid' }
            @{ Claim = 'AppId' }
            @{ Claim = 'upn' }
        ) {
            $result = Invoke-CallerCompile -Extra '' -Requirements "Require 'r' { Caller -Claim '$Claim' | Must -Be 'x' }"
            $result.Errors | Should -BeNullOrEmpty
            $result.Codes | Should -Contain 'BYL1074'
            ($result.Diagnostics | Where-Object Code -EQ 'BYL1074').Severity.ToString() | Should -Be 'Warning'
        }

        It 'rejects an unknown claim name' {
            $result = Invoke-BylawTestScript -Script (Format-BylawTestPolicy -Requirements "Require 'r' { Caller Upn | Must -Be 'x' }")
            $result.Codes | Should -Contain 'BYL1073'
        }
    }

    Context 'Missing claims' {
        It 'makes a request without the claim a violation in Require' {
            $conditions = Get-RuleCondition (Invoke-CallerCompile -Requirements "Require 'r' { Caller AppId | Must -BeIn (Param AllowedApps) }")
            $conditions | Should -HaveCount 1
            $conditions[0] | ConvertTo-TestJson | Should -Be (ConvertTo-TestJson ([ordered]@{ anyOf = @(
                            (Get-Guard -Claim 'appid' -Present $false)
                            [ordered]@{ value = "[tryGet(requestContext().identity, 'appid')]"; notIn = "[parameters('allowedApps')]" }
                        )
                    }))
        }

        It 'lets a request without the claim through with -IfPresent, the guard first' {
            $conditions = Get-RuleCondition (Invoke-CallerCompile -Extra '' -Requirements "Require 'r' { Caller AppId | Must -Be 'x' -IfPresent }")
            $conditions | Should -HaveCount 2
            $conditions[0] | ConvertTo-TestJson | Should -Be (Get-Guard -Claim 'appid' -Present $true | ConvertTo-TestJson)
            $conditions[1] | ConvertTo-TestJson | Should -Be (ConvertTo-TestJson ([ordered]@{ value = "[tryGet(requestContext().identity, 'appid')]"; notEquals = 'x' }))
        }

        It 'applies When only to requests that have the claim, the guard first' {
            $conditions = Get-RuleCondition (Invoke-CallerCompile -Extra '' -Requirements "When { Caller Type | Must -Be 'user' }; Require 'r' { Field publicNetworkAccess | Must -Be 'Disabled' }")
            $conditions[0] | ConvertTo-TestJson | Should -Be (Get-Guard -Claim 'idtyp' -Present $true | ConvertTo-TestJson)
            $conditions[1]['value'] | Should -BeExactly "[tryGet(requestContext().identity, 'idtyp')]"
            $conditions[1]['equals'] | Should -Be 'user'
        }

        It 'tests whether the claim is there with -Exist, without reading it' -ForEach @(
            @{ Test = '-Exist'; Present = $false }
            @{ Test = '-Not -Exist'; Present = $true }
        ) {
            $result = Invoke-CallerCompile -Extra '' -Requirements "Require 'r' { Caller ManagedIdentity | Must $Test }"
            $conditions = Get-RuleCondition $result
            $conditions | Should -HaveCount 1
            $conditions[0] | ConvertTo-TestJson | Should -Be (Get-Guard -Claim 'xms_mirid' -Present $Present | ConvertTo-TestJson)
            $result.RuleJson | Should -Not -BeLike '*tryGet*'
        }

        It 'writes one guard for several tests of the same claim' {
            $conditions = Get-RuleCondition (Invoke-CallerCompile -Extra '' -Requirements "Require 'r' { Caller AppId | Must -Not -Be 'x'; Caller AppId | Must -Not -Be 'y' }")
            $conditions[0]['anyOf'] | Should -HaveCount 3
            $conditions[0]['anyOf'][0] | ConvertTo-TestJson | Should -Be (Get-Guard -Claim 'appid' -Present $false | ConvertTo-TestJson)
        }

        It 'keeps each guard with its claim inside AnyOf' {
            $conditions = Get-RuleCondition (Invoke-CallerCompile -Extra '' -Requirements "Require 'r' { AnyOf { Caller AppId | Must -Be 'x'; Field publicNetworkAccess | Must -Be 'Disabled' } }")
            # The AnyOf's violation is an allOf, merged into the rule's.
            $guarded = $conditions[0]
            $guarded['anyOf'][0] | ConvertTo-TestJson | Should -Be (Get-Guard -Claim 'appid' -Present $false | ConvertTo-TestJson)
            $guarded['anyOf'][1]['notEquals'] | Should -Be 'x'
        }
    }

    Context 'Where it can be used' {
        It 'is rejected <Where>' -ForEach @(
            @{ Where = 'inside Each'; Requirements = "Require 'r' { Each networkAcls.ipRules[*] { Caller AppId | Must -Be 'x' } }"; Code = 'BYL1002' }
            @{ Where = 'inside AnyOf in Each'; Requirements = "Require 'r' { Each networkAcls.ipRules[*] { AnyOf { Caller AppId | Must -Be 'x'; Field value | Must -Be 'y' } } }"; Code = 'BYL1002' }
            @{ Where = 'as a value'; Requirements = "Require 'r' { Field publicNetworkAccess | Must -Be (Caller AppId) }"; Code = 'BYL1007' }
            @{ Where = 'with -Strict'; Requirements = "Require 'r' { Caller AppId | Must -Be 'x' -Strict }"; Code = 'BYL1010' }
            @{ Where = 'with -IfPresent in When'; Requirements = "When { Caller AppId | Must -Be 'x' -IfPresent }"; Code = 'BYL1010' }
        ) {
            $result = Invoke-BylawTestScript -Script (Format-BylawTestPolicy -Requirements $Requirements)
            $result.Codes | Should -Contain $Code
        }

        It 'tests a list claim only for a member: -<Operator>' -ForEach @(
            @{ Operator = 'Be' }
            @{ Operator = 'BeLike' }
        ) {
            $result = Invoke-BylawTestScript -Script (Format-BylawTestPolicy -Requirements "Require 'r' { Caller AuthContext | Must -$Operator 'p1' }")
            $result.Codes | Should -Contain 'BYL1075'
        }

        It 'is rejected in the Require of an existence condition' {
            $script = @'
Policy 'test-policy' {
    Properties @{ DisplayName = 'Test policy'; Mode = 'Indexed' }
    Resource 'Microsoft.Compute/virtualMachines' {
        When { Field name | Must -Exist }
    }
    AuditIfNotExists 'Microsoft.Compute/virtualMachines/extensions' {
        Require 'r' { Caller AppId | Must -Be 'x' }
    }
}
'@
            $result = Invoke-BylawTestCompile -Script $script
            $result.Errors | Should -Contain 'BYL3171'
        }
    }

    Context 'IpAddress' {
        BeforeAll {
            function Get-Family([bool] $IsIpv6) {
                [ordered]@{ value = "[contains(requestContext().clientIpAddress, ':')]"; equals = $IsIpv6 }
            }
            function Get-Range([string] $Range, [bool] $InRange) {
                [ordered]@{ value = "[ipRangeContains($Range, requestContext().clientIpAddress)]"; equals = $InRange }
            }
        }

        It 'tests a range from a parameter as Learn writes it' {
            $conditions = Get-RuleCondition (Invoke-CallerCompile -Extra 'Parameter AllowedRange -Type String' -Requirements "Require 'r' { Caller IpAddress | Must -BeInRange (Param AllowedRange) }")
            $conditions | Should -HaveCount 1
            $conditions[0] | ConvertTo-TestJson | Should -Be (Get-Range "parameters('allowedRange')" $false | ConvertTo-TestJson)
        }

        It 'tests the literal range <Range> only for a client of its family' -ForEach @(
            @{ Range = '203.0.113.0/24'; IsIpv6 = $false }
            @{ Range = '2001:db8::/32'; IsIpv6 = $true }
        ) {
            # The violation: a client of the other family, or one outside the range.
            $conditions = Get-RuleCondition (Invoke-CallerCompile -Extra '' -Requirements "Require 'r' { Caller IpAddress | Must -BeInRange '$Range' }")
            $conditions[0] | ConvertTo-TestJson | Should -Be (ConvertTo-TestJson ([ordered]@{ anyOf = @((Get-Family (-not $IsIpv6)), (Get-Range "'$Range'" $false)) }))
        }

        It 'puts each family check ahead of its range in a list of both families' {
            $conditions = Get-RuleCondition (Invoke-CallerCompile -Extra '' -Requirements "When { Caller IpAddress | Must -BeInRange '203.0.113.0/24', '2001:db8::/32' }; Require 'r' { Field publicNetworkAccess | Must -Be 'Disabled' }")
            $conditions[0] | ConvertTo-TestJson | Should -Be (ConvertTo-TestJson ([ordered]@{ anyOf = @(
                            [ordered]@{ allOf = @((Get-Family $false), (Get-Range "'203.0.113.0/24'" $true)) }
                            [ordered]@{ allOf = @((Get-Family $true), (Get-Range "'2001:db8::/32'" $true)) }
                        )
                    }))
        }

        It 'escapes a quote in a range' {
            # Not a valid range, so BYL3173, but the JSON is still well formed.
            $result = Invoke-CallerCompile -Extra '' -Requirements "Require 'r' { Caller IpAddress | Must -BeInRange `"1.2.3.4'`" }"
            $result.Codes | Should -Contain 'BYL3173'
        }

        It 'rejects <Case>' -ForEach @(
            @{ Case = 'another operator'; Requirements = "Require 'r' { Caller IpAddress | Must -Be '203.0.113.10' }"; Code = 'BYL1076' }
            @{ Case = '-IfPresent'; Requirements = "Require 'r' { Caller IpAddress | Must -BeInRange '203.0.113.0/24' -IfPresent }"; Code = 'BYL1076' }
            @{ Case = '-BeInRange on a field'; Requirements = "Require 'r' { Field name | Must -BeInRange '203.0.113.0/24' }"; Code = 'BYL1076' }
            @{ Case = '-BeInRange on a claim'; Requirements = "Require 'r' { Caller AppId | Must -BeInRange '203.0.113.0/24' }"; Code = 'BYL1076' }
        ) {
            $result = Invoke-BylawTestScript -Script (Format-BylawTestPolicy -Requirements $Requirements)
            $result.Codes | Should -Contain $Code
        }

        It 'rejects the range <Range>' -ForEach @(
            @{ Range = '10.0.0.0/33' }
            @{ Range = '10' }
            @{ Range = 'not-an-address' }
            @{ Range = '10.0.0.1-2001:db8::1' }
            @{ Range = '2001:db8::/129' }
        ) {
            $result = Invoke-CallerCompile -Extra '' -Requirements "Require 'r' { Caller IpAddress | Must -BeInRange '$Range' }"
            $result.Errors | Should -Contain 'BYL3173'
        }

        It 'takes the range <Range>' -ForEach @(
            @{ Range = '203.0.113.10' }
            @{ Range = '203.0.113.0/24' }
            @{ Range = '192.168.0.1-192.168.0.9' }
            @{ Range = '2001:0DB8::3:FFFE' }
            @{ Range = '2001:0DB8::/110' }
            @{ Range = '2001:0DB8::-2001:0DB8::3:FFFF' }
        ) {
            $result = Invoke-CallerCompile -Extra '' -Requirements "Require 'r' { Caller IpAddress | Must -BeInRange '$Range' }"
            $result.Errors | Should -BeNullOrEmpty -Because ($result.Diagnostics -join '; ')
        }

        It 'needs a String parameter' {
            $result = Invoke-CallerCompile -Extra 'Parameter Ranges -Type Array' -Requirements "Require 'r' { Caller IpAddress | Must -BeInRange (Param Ranges) }"
            $result.Errors | Should -Contain 'BYL3174'
        }

        It 'follows BYL3054 for its effects, not the claims'' checks' {
            $audit = Invoke-CallerCompile -Extra '' -Effect 'Audit' -Requirements "Require 'r' { Caller IpAddress | Must -BeInRange '203.0.113.0/24' }"
            $audit.Errors | Should -Contain 'BYL3054'
            $audit.Codes | Should -Not -Contain 'BYL3168'
            $audit.Codes | Should -Not -Contain 'BYL3170'
        }
    }

    Context 'Effects and compliance' {
        It 'allows the effect <Effect>, which Azure accepts with an identity condition' -ForEach @(
            @{ Effect = 'Deny' }
            @{ Effect = 'Audit' }
            @{ Effect = 'Disabled' }
        ) {
            $result = Invoke-CallerCompile -Extra '' -Effect $Effect -Requirements "Require 'r' { Caller AppId | Must -Be 'x' }"
            $result.Errors | Should -BeNullOrEmpty -Because ($result.Diagnostics -join '; ')
        }

        It 'allows DenyAction' {
            $script = (Format-BylawTestPolicy -Requirements "When { Caller AppId | Must -Not -Be 'x' }" -Effect 'Deny').Replace('Effect Deny', 'DenyAction Delete')
            $result = Invoke-BylawTestCompile -Script $script
            $result.Errors | Should -BeNullOrEmpty -Because ($result.Diagnostics -join '; ')
        }

        It 'rejects the effect <Effect>, which Azure rejects with an identity condition' -ForEach @(
            @{ Effect = 'Manual' }
        ) {
            $result = Invoke-CallerCompile -Extra '' -Effect $Effect -Requirements "Require 'r' { Caller AppId | Must -Be 'x' }"
            $result.Errors | Should -Contain 'BYL3168'
        }

        It 'rejects Modify, which Azure rejects with an identity condition' {
            $script = (Format-BylawTestPolicy -Requirements "Require 'r' { Caller AppId | Must -Be 'x' }" -Properties "DisplayName = 'Test policy'; Mode = 'Indexed'").Replace('Effect Deny', "Modify -Role 'Tag Contributor' { Tag Owner | AddOrReplace 'x' }")
            $result = Invoke-BylawTestCompile -Script $script
            $result.Errors | Should -Contain 'BYL3168'
        }

        It 'rejects an effect parameter that allows an effect Azure rejects' {
            $result = Invoke-CallerCompile -Extra 'Parameter Effect -AllowedValues Audit, Deny, Manual, Disabled -Default Deny' -Effect '(Param Effect)' -Requirements "Require 'r' { Caller AppId | Must -Be 'x' }"
            $result.Errors | Should -Contain 'BYL3169'
            ($result.Diagnostics | Where-Object Code -EQ 'BYL3169').Message | Should -BeLike '*allows Manual,*'
        }

        It 'takes an effect parameter that allows Audit, Deny and Disabled' {
            $result = Invoke-CallerCompile -Extra 'Parameter Effect -AllowedValues Audit, Deny, Disabled -Default Deny' -Effect '(Param Effect)' -Requirements "Require 'r' { Caller AppId | Must -Be 'x' }"
            $result.Errors | Should -BeNullOrEmpty -Because ($result.Diagnostics -join '; ')
        }

        It 'notes once per policy that its compliance state is NotApplicable' {
            $result = Invoke-CallerCompile -Extra '' -Requirements "When { Caller Type | Must -Be 'user' }; Require 'r' { Caller AppId | Must -Be 'x' }"
            $notes = @($result.Diagnostics | Where-Object Code -EQ 'BYL3170')
            $notes | Should -HaveCount 1
            $notes[0].Severity.ToString() | Should -Be 'Information'
        }

        It 'warns about a Caller Type no request has: <Test>' -ForEach @(
            @{ Test = "-Be 'service'" }
            @{ Test = "-BeIn 'user', 'Device'" }
        ) {
            $result = Invoke-CallerCompile -Extra '' -Requirements "Require 'r' { Caller Type | Must $Test }"
            $result.Codes | Should -Contain 'BYL3172'
        }

        It 'takes user and app for Caller Type' {
            $result = Invoke-CallerCompile -Extra '' -Requirements "Require 'r' { Caller Type | Must -BeIn 'user', 'app' }"
            $result.Codes | Should -Not -Contain 'BYL3172'
        }
    }
}
