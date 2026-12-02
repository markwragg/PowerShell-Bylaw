BeforeAll {
    Import-Module -Name (Join-Path $PSScriptRoot '../../../src/Bylaw.psd1') -Force
    . (Join-Path $PSScriptRoot '../../Helpers/BylawTestHelpers.ps1')

    # IP filtering (#121): a requirement that the request comes from an allowed range.
    $script:Ip = 'Require ''from the office'' { Arm "[ipRangeContains(''203.0.113.0/24'', requestContext().clientIpAddress)]" | Must -Be $true }'

    # EPAC needs a version and a category.
    $script:Epac = "DisplayName = 'Test policy'; Version = '1.0.0'; Category = 'Network'"

    function Get-Message {
        param([Parameter(Mandatory)] $Result, [Parameter(Mandatory)] [string] $Code)
        @($Result.Diagnostics | Where-Object Code -EQ $Code | ForEach-Object Message) -join "`n"
    }
}

AfterAll {
    Remove-Module -Name Bylaw -Force -ErrorAction SilentlyContinue
}

Describe 'requestContext().clientIpAddress (IP filtering, #121)' {
    It 'compiles with Effect Deny' {
        $result = Invoke-BylawTestCompile -Script (Format-BylawTestPolicy -Requirements $Ip)
        $result.Codes | Should -Not -Contain 'BYL3054'
        $result.Errors | Should -BeNullOrEmpty
        $result.RuleJson | Should -BeLike '*requestContext().clientIpAddress*'
    }

    It 'reports BYL3054 for Effect <Effect>, which Azure rejects with IP filtering' -ForEach @(
        @{ Effect = 'Audit' }, @{ Effect = 'Disabled' }
    ) {
        $result = Invoke-BylawTestCompile -Script (Format-BylawTestPolicy -Requirements $Ip -Effect $Effect)
        $result.Errors | Should -Contain 'BYL3054'
        Get-Message $result 'BYL3054' | Should -Be "The rule uses requestContext().clientIpAddress (IP filtering), which Azure allows only with the Deny, DenyAction or AuditAction effect, and the effect is '$Effect'. Use Deny."
    }

    It 'reports BYL3054 for an effect parameter that allows Audit' {
        $result = Invoke-BylawTestCompile -Script (Format-BylawTestPolicy -Requirements $Ip -Effect '(Param Effect)' -Extra 'Parameter Effect -AllowedValues Audit, Deny, Disabled -Default Deny')
        $result.Errors | Should -Contain 'BYL3054'
        Get-Message $result 'BYL3054' | Should -Be "The rule uses requestContext().clientIpAddress (IP filtering), which Azure allows only with the Deny, DenyAction or AuditAction effect, or a parameter that allows only those and Disabled. Effect parameter 'Effect' allows 'Audit'. Allow only Deny, Disabled."
    }

    It 'compiles an effect parameter that allows only Deny and Disabled' {
        $result = Invoke-BylawTestCompile -Script (Format-BylawTestPolicy -Requirements $Ip -Effect '(Param Effect)' -Extra 'Parameter Effect -AllowedValues Deny, Disabled -Default Deny')
        $result.Codes | Should -Not -Contain 'BYL3054'
        $result.Errors | Should -BeNullOrEmpty
    }

    It 'matches the expression ignoring case, as Azure does' {
        $requirements = 'Require ''r'' { Arm "[ipRangeContains(''203.0.113.0/24'', requestcontext().CLIENTIPADDRESS)]" | Must -Be $true }'
        $result = Invoke-BylawTestCompile -Script (Format-BylawTestPolicy -Requirements $requirements -Effect 'Audit')
        $result.Errors | Should -Contain 'BYL3054'
    }

    It 'finds it in a Condition statement too' {
        $requirements = 'Require ''r'' { Condition -Compliant @{ value = "[ipRangeContains(''203.0.113.0/24'', requestContext().clientIpAddress)]"; equals = $true } }'
        $result = Invoke-BylawTestCompile -Script (Format-BylawTestPolicy -Requirements $requirements -Effect 'Audit')
        $result.Errors | Should -Contain 'BYL3054'
    }

    It 'leaves tryGet(requestContext(), ''clientIpAddress'') alone, which Azure accepts with any effect' {
        $requirements = 'Require ''r'' { Arm "[tryGet(requestContext(), ''clientIpAddress'')]" | Must -Be ''203.0.113.10'' }'
        $result = Invoke-BylawTestCompile -Script (Format-BylawTestPolicy -Requirements $requirements -Effect 'Audit')
        $result.Codes | Should -Not -Contain 'BYL3054'
    }

    It 'compiles DenyAction with an effect parameter that allows AuditAction' {
        $script = Format-BylawTestPolicy -Requirements ($Ip -replace '^Require ''from the office''', 'When') -Effect 'Deny' -Extra 'Parameter Effect -AllowedValues DenyAction, AuditAction, Disabled -Default DenyAction'
        $script = $script.Replace('Effect Deny', 'DenyAction Delete -Effect (Param Effect)')
        $result = Invoke-BylawTestCompile -Script $script
        $result.Codes | Should -Not -Contain 'BYL3054'
        $result.Errors | Should -BeNullOrEmpty
    }

    It 'reports BYL3054 for a Modify policy, which can''t use IP filtering' {
        $script = Format-BylawTestPolicy -Requirements $Ip
        $script = $script.Replace('Effect Deny', "Modify -Role 'Tag Contributor' { Tag Environment | AddOrReplace 'x' }")
        $result = Invoke-BylawTestCompile -Script $script
        $result.Errors | Should -Contain 'BYL3054'
        Get-Message $result 'BYL3054' | Should -BeLike "*and the effect is 'Modify'. A Modify policy can't use it."
    }

    It 'generates an EPAC effect parameter for a literal Deny without Audit, which Azure would reject' {
        $result = Invoke-BylawTestCompile -Script (Format-BylawTestPolicy -Requirements $Ip -Properties $Epac)
        $emitted = $result.Emitted.Text | ConvertFrom-Json
        @($emitted.properties.parameters.effect.allowedValues) | Should -Be @('Deny', 'Disabled')
        $emitted.properties.parameters.effect.defaultValue | Should -Be 'Deny'
    }

    It 'still generates Audit, Deny, Disabled for a literal Deny without IP filtering' {
        $result = Invoke-BylawTestCompile -Script (Format-BylawTestPolicy -Properties $Epac)
        $emitted = $result.Emitted.Text | ConvertFrom-Json
        @($emitted.properties.parameters.effect.allowedValues) | Should -Be @('Audit', 'Deny', 'Disabled')
    }
}
