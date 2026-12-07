# ConvertTo-Bylaw (ADR-0039) writes Caller for the guarded claim tests the compiler writes (ADR-0044),
# and keeps anything else as it was, proven equivalent either way.

BeforeAll {
    Import-Module -Name (Join-Path $PSScriptRoot '../../../src/Bylaw.psd1') -Force
    $PSDefaultParameterValues['ConvertTo-Bylaw:InformationAction'] = 'Ignore'

    function Format-TestDefinition {
        # A plain JSON definition with the given conjuncts after the type condition.
        param(
            [Parameter(Mandatory)] [string] $Name,
            [Parameter(Mandatory)] [string] $Conjuncts,
            [string] $Effect = '"Deny"'
        )
        "{ ""name"": ""$Name"", ""properties"": { ""displayName"": ""$Name"", ""policyType"": ""Custom"", ""mode"": ""All"", ""parameters"": { ""apps"": { ""type"": ""Array"", ""defaultValue"": [] }, ""allowedIPAddressRange"": { ""type"": ""String"", ""defaultValue"": ""203.0.113.0/24"" } }, ""policyRule"": { ""if"": { ""allOf"": [ { ""field"": ""type"", ""equals"": ""Microsoft.Storage/storageAccounts"" }, $Conjuncts ] }, ""then"": { ""effect"": $Effect } } } }"
    }

    function Get-Guard([string] $Claim, [string] $Present) {
        "{ ""value"": ""[contains(requestContext().identity, '$Claim')]"", ""equals"": $Present }"
    }

    function Get-Read([string] $Claim, [string] $Test) {
        "{ ""value"": ""[tryGet(requestContext().identity, '$Claim')]"", $Test }"
    }

    $script:Cases = [ordered]@{
        'strict'            = Format-TestDefinition -Name 'strict' -Conjuncts "{ ""anyOf"": [ $(Get-Guard appid false), $(Get-Read appid '"notIn": "[parameters(''apps'')]"') ] }"
        'strict-twice'      = Format-TestDefinition -Name 'strict-twice' -Conjuncts "{ ""anyOf"": [ $(Get-Guard appid false), $(Get-Read appid '"equals": "x"'), $(Get-Read appid '"equals": "y"') ] }"
        'if-present'        = Format-TestDefinition -Name 'if-present' -Conjuncts "$(Get-Guard appid true), $(Get-Read appid '"notEquals": "x"')"
        'when'              = Format-TestDefinition -Name 'when' -Conjuncts "$(Get-Guard idtyp true), $(Get-Read idtyp '"equals": "user"'), { ""field"": ""Microsoft.Storage/storageAccounts/minimumTlsVersion"", ""notEquals"": ""TLS1_2"" }"
        'exist'             = Format-TestDefinition -Name 'exist' -Conjuncts (Get-Guard xms_mirid true)
        'list'              = Format-TestDefinition -Name 'list' -Conjuncts "{ ""anyOf"": [ $(Get-Guard acrs false), { ""value"": ""[contains(split(tryGet(requestContext().identity, 'acrs'), ','), 'p1')]"", ""equals"": false } ] }"
        'claim'             = Format-TestDefinition -Name 'claim' -Conjuncts "{ ""anyOf"": [ $(Get-Guard xms_idrel false), $(Get-Read xms_idrel '"notEquals": "1"') ] }"
        'function-case'     = Format-TestDefinition -Name 'function-case' -Conjuncts "{ ""anyOf"": [ { ""value"": ""[Contains(RequestContext().identity, 'appid')]"", ""equals"": false }, { ""value"": ""[TryGet(RequestContext().identity, 'appid')]"", ""notEquals"": ""x"" } ] }"
        # Learn's own example: no guard, so Azure fails closed on a missing claim, which a Caller
        # statement wouldn't do. It stays an Arm value condition.
        'unguarded'         = Format-TestDefinition -Name 'unguarded' -Conjuncts (Get-Read appid '"notIn": "[parameters(''apps'')]"')
        'other-spacing'     = Format-TestDefinition -Name 'other-spacing' -Conjuncts "{ ""anyOf"": [ { ""value"": ""[contains(requestContext().identity,'appid')]"", ""equals"": false }, { ""value"": ""[tryGet(requestContext().identity,'appid')]"", ""notEquals"": ""x"" } ] }"
        # Learn's IP filtering example, and the family checks Bylaw writes for a literal range.
        'ip-learn'          = Format-TestDefinition -Name 'ip-learn' -Effect '"denyAction", "details": { "actionNames": [ "delete" ] }' -Conjuncts "{ ""value"": ""[ipRangeContains(parameters('allowedIPAddressRange'), requestContext().clientIpAddress)]"", ""equals"": false }"
        'ip-literal'        = Format-TestDefinition -Name 'ip-literal' -Conjuncts "{ ""anyOf"": [ { ""value"": ""[contains(requestContext().clientIpAddress, ':')]"", ""equals"": true }, { ""value"": ""[ipRangeContains('203.0.113.0/24', requestContext().clientIpAddress)]"", ""equals"": false } ] }"
        'ip-when-literal'   = Format-TestDefinition -Name 'ip-when-literal' -Conjuncts "{ ""value"": ""[contains(requestContext().clientIpAddress, ':')]"", ""equals"": true }, { ""value"": ""[ipRangeContains('2001:db8::/32', requestContext().clientIpAddress)]"", ""equals"": true }, { ""field"": ""Microsoft.Storage/storageAccounts/minimumTlsVersion"", ""notEquals"": ""TLS1_2"" }"
        # A literal range without its family check fails evaluation for the other family.
        'ip-unguarded'      = Format-TestDefinition -Name 'ip-unguarded' -Conjuncts "{ ""value"": ""[ipRangeContains('203.0.113.0/24', requestContext().clientIpAddress)]"", ""equals"": false }"
        'list-other-operator' = Format-TestDefinition -Name 'list-other-operator' -Conjuncts "{ ""anyOf"": [ $(Get-Guard acrs false), { ""value"": ""[split(tryGet(requestContext().identity, 'acrs'), ',')]"", ""notEquals"": ""p1"" } ] }"
    }
    $script:Results = @{}
    foreach ($case in $Cases.Keys) {
        $script:Results[$case] = $Cases[$case] | ConvertTo-Bylaw -WarningAction SilentlyContinue -ErrorAction SilentlyContinue
    }
}

AfterAll {
    Remove-Module -Name Bylaw -Force -ErrorAction SilentlyContinue
}

Describe 'ConvertTo-Bylaw with Caller (ADR-0044)' {
    It 'converts <Case> to Caller, proven equivalent' -ForEach @(
        @{ Case = 'strict'; Expected = "Caller AppId | Must -BeIn (Param Apps)" }
        @{ Case = 'if-present'; Expected = "Caller AppId | Must -Be 'x' -IfPresent" }
        @{ Case = 'when'; Expected = "When {*Caller Type | Must -Be 'user'*}" }
        @{ Case = 'exist'; Expected = 'Caller ManagedIdentity | Must -Not -Exist' }
        @{ Case = 'list'; Expected = "Caller AuthContext | Must -ContainText 'p1'" }
        @{ Case = 'claim'; Expected = "Caller -Claim 'xms_idrel' | Must -Be '1'" }
        @{ Case = 'function-case'; Expected = "Caller AppId | Must -Be 'x'" }
        @{ Case = 'ip-learn'; Expected = "Require *Caller IpAddress | Must -BeInRange (Param AllowedIPAddressRange)*DenyAction Delete" }
        @{ Case = 'ip-literal'; Expected = "Caller IpAddress | Must -BeInRange '203.0.113.0/24'" }
        @{ Case = 'ip-when-literal'; Expected = "When {*Caller IpAddress | Must -BeInRange '2001:db8::/32'*}" }
    ) {
        $result = $Results[$Case]
        $result.Status | Should -Be 'Converted' -Because (($result.Diagnostics | ForEach-Object { "$_" }) -join '; ')
        $result.Script | Should -BeLike "*$Expected*"
    }

    It 'writes each test of a claim after its guard as Caller' {
        $result = $Results['strict-twice']
        $result.Status | Should -Be 'Converted' -Because (($result.Diagnostics | ForEach-Object { "$_" }) -join '; ')
        $result.Script | Should -BeLike "*Caller AppId | Must -Not -Be 'x'*"
        $result.Script | Should -BeLike "*Caller AppId | Must -Not -Be 'y'*"
        $result.Script | Should -Not -BeLike '*Arm*'
    }

    It 'keeps <Case> as it was, proven equivalent' -ForEach @(
        @{ Case = 'unguarded' }
        @{ Case = 'other-spacing' }
        @{ Case = 'ip-unguarded' }
    ) {
        $result = $Results[$Case]
        $result.Status | Should -BeIn 'Converted', 'EscapeHatch' -Because (($result.Diagnostics | ForEach-Object { "$_" }) -join '; ')
        $result.Script | Should -Not -BeLike '*Caller *'
    }

    It 'keeps a test of a list claim that Caller cannot write, after the guard as Must -Exist' {
        $result = $Results['list-other-operator']
        $result.Status | Should -Be 'Converted' -Because (($result.Diagnostics | ForEach-Object { "$_" }) -join '; ')
        $result.Script | Should -BeLike '*Caller AuthContext | Must -Exist*'
        $result.Script | Should -BeLike "*Arm '``[split(tryGet(requestContext().identity, ''acrs''), '','')``]' | Must -Be 'p1'*"
    }
}
