BeforeDiscovery {
    . (Join-Path $PSScriptRoot '../../Helpers/BylawTestHelpers.ps1')
}

BeforeAll {
    Import-Module -Name (Join-Path $PSScriptRoot '../../../src/Bylaw.psd1') -Force
    . (Join-Path $PSScriptRoot '../../Helpers/BylawTestHelpers.ps1')

    $script:Nsg = 'Microsoft.Network/networkSecurityGroups'
    $script:Rules = "$Nsg/securityRules[*]"

    function Invoke-NsgCompile {
        param([string] $Requirements = '', [string] $Effect = 'Deny')
        Invoke-BylawTestCompile -Script (Format-BylawTestPolicy -Type $Nsg -Requirements $Requirements -Effect $Effect)
    }

    function Get-Violation {
        # The violation of the policy's one Require block, after the type condition.
        param([Parameter(Mandatory)] $Result)
        $Result.Errors | Should -BeNullOrEmpty -Because ($Result.Diagnostics -join '; ')
        $Result.RuleObject['if']['allOf'][1]
    }
}

AfterAll {
    Remove-Module -Name Bylaw -Force -ErrorAction SilentlyContinue
}

Describe 'Each -Where (ADR-0049)' {
    Context 'what it emits' {
        It 'counts the elements that match the selection, as written, and break the requirement' {
            $requirements = "Require 'r' { Each securityRules[*] -Where { Field direction | Must -Be 'Inbound'; Field access | Must -Be 'Allow' } { Field sourceAddressPrefix | Must -Not -BeIn '*', 'Internet' } }"
            $violation = Get-Violation (Invoke-NsgCompile -Requirements $requirements)
            $violation['count']['field'] | Should -BeExactly $Rules
            $violation['greater'] | Should -Be 0
            Format-BylawTestCondition -Condition $violation['count']['where'] | Should -Be 'allOf[equals, equals, in]'
            $where = $violation['count']['where']['allOf']
            $where[0]['field'] | Should -BeExactly "$Rules.direction"
            $where[0]['equals'] | Should -BeExactly 'Inbound'
            $where[2]['field'] | Should -BeExactly "$Rules.sourceAddressPrefix"
        }

        It 'is the same rule as the AnyOf form, and as Count -Where | Must -Be 0' {
            $where = "Each securityRules[*] -Where { Field direction | Must -Be 'Inbound'; Field access | Must -Be 'Allow' } { Field sourceAddressPrefix | Must -Not -BeIn '*', 'Internet' }"
            $anyOf = "Each securityRules[*] { AnyOf { Field direction | Must -Not -Be 'Inbound'; Field access | Must -Not -Be 'Allow'; Field sourceAddressPrefix | Must -Not -BeIn '*', 'Internet' } }"
            $count = "Count securityRules[*] -Where { Field direction | Must -Be 'Inbound'; Field access | Must -Be 'Allow'; Field sourceAddressPrefix | Must -BeIn '*', 'Internet' } | Must -Be 0"
            $json = foreach ($statement in $where, $anyOf, $count) {
                $result = Invoke-NsgCompile -Requirements "Require 'r' { $statement }"
                $result.Errors | Should -BeNullOrEmpty -Because ($result.Diagnostics -join '; ')
                '{ "properties": { "mode": "All", "policyRule": ' + $result.RuleJson + ' } }'
            }
            foreach ($other in $json[1], $json[2]) {
                $comparison = InModuleScope Bylaw -Parameters @{ A = $json[0]; B = $other } { param($A, $B) Compare-BylawDefinition -Reference $A -Difference $B }
                $comparison.Result | Should -Be 'Equivalent' -Because (($comparison.Differences | ForEach-Object { "$($_.Path): $($_.Message)" }) -join '; ')
            }
        }

        It 'guards nothing in -Where, and applies Each''s missing-field rules to the requirement' {
            # The requirement is lenient by default inside Each: Must -Be on a missing field is compliant.
            $requirements = "Require 'r' { Each securityRules[*] -Where { Field direction | Must -Not -Be 'Outbound' } { Field description | Must -Be 'Reviewed' } }"
            $violation = Get-Violation (Invoke-NsgCompile -Requirements $requirements)
            Format-BylawTestCondition -Condition $violation['count']['where'] | Should -Be 'allOf[notEquals, exists:true, notEquals]'
        }

        It 'makes a missing element field a violation with -Strict in the requirement' {
            $requirements = "Require 'r' { Each securityRules[*] -Where { Field direction | Must -Be 'Inbound' } { Field description | Must -Be 'Reviewed' -Strict } }"
            $violation = Get-Violation (Invoke-NsgCompile -Requirements $requirements)
            Format-BylawTestCondition -Condition $violation['count']['where'] | Should -Be 'allOf[equals, notEquals]'
        }

        It 'keeps an AnyOf in -Where, and several statements in the requirement as alternatives to break' {
            $requirements = "Require 'r' { Each securityRules[*] -Where { AnyOf { Field direction | Must -Be 'Inbound'; Field priority | Must -BeLessThan 100 } } { Field access | Must -Be 'Deny' -Strict; Field protocol | Must -Not -Be '*' -Strict } }"
            $violation = Get-Violation (Invoke-NsgCompile -Requirements $requirements)
            Format-BylawTestCondition -Condition $violation['count']['where'] | Should -Be 'allOf[anyOf[equals, less], anyOf[notEquals, exists:false, equals]]'
        }

        It 'uses Element and Current in -Where for the element' {
            $requirements = "Require 'r' { Each securityRules[*] { Each destinationPortRanges[*] -Where { Element | Must -Not -Be '443' } { Element | Must -Not -Be '*' } } }"
            $inner = (Get-Violation (Invoke-NsgCompile -Requirements $requirements))['count']['where']
            $inner['count']['field'] | Should -BeExactly "$Rules.destinationPortRanges[*]"
            Format-BylawTestCondition -Condition $inner['count']['where'] | Should -Be 'allOf[notEquals, equals]'

            $current = Get-Violation (Invoke-NsgCompile -Requirements "Require 'r' { Each securityRules[*] -Where { Current | Must -Not -Be '' } { Field access | Must -Be 'Deny' -Strict } }")
            $current['count']['where']['allOf'][0]['value'] | Should -BeExactly "[current('$Rules')]"
        }

        It 'resolves a nested count in -Where relative to the element' {
            $requirements = "Require 'r' { Each securityRules[*] -Where { Count destinationPortRanges[*] | Must -BeGreaterThan 1 } { Field access | Must -Be 'Deny' -Strict } }"
            $where = (Get-Violation (Invoke-NsgCompile -Requirements $requirements))['count']['where']['allOf']
            $where[0]['count']['field'] | Should -BeExactly "$Rules.destinationPortRanges[*]"
            $where[0]['greater'] | Should -Be 1
        }

        It 'holds when no selected element breaks it, in an existence condition' {
            $effect = "AuditIfNotExists -Type 'Microsoft.Insights/diagnosticSettings' { Require 'r' { Each logs[*] -Where { Field category | Must -Be 'AuditEvent' } { Field enabled | Must -Be `$true -Strict } } }"
            $result = Invoke-BylawTestCompile -Script (Format-BylawTestPolicy -Type 'Microsoft.KeyVault/vaults' -Requirements '' -Effect 'Audit').Replace('Effect Audit', $effect)
            $result.Errors | Should -BeNullOrEmpty -Because ($result.Diagnostics -join '; ')
            $condition = $result.RuleObject['then']['details']['existenceCondition']
            $condition['count']['field'] | Should -BeExactly 'Microsoft.Insights/diagnosticSettings/logs[*]'
            Format-BylawTestCondition -Condition $condition['count']['where'] | Should -Be 'allOf[equals, notEquals]'
            $condition['equals'] | Should -Be 0
        }

        It 'counts once towards the 5 field counts per array (BYL3050)' {
            $each = { param($n) "Each securityRules[*] -Where { Field priority | Must -Be $n } { Field access | Must -Be 'Deny' -Strict }" }
            $five = Invoke-NsgCompile -Requirements "Require 'r' { $((1..5 | ForEach-Object { & $each $_ }) -join '; ') }"
            $five.Errors | Should -Not -Contain 'BYL3050'
            $six = Invoke-NsgCompile -Requirements "Require 'r' { $((1..6 | ForEach-Object { & $each $_ }) -join '; ') }"
            $six.Errors | Should -Contain 'BYL3050'
        }
    }

    Context 'what it reports' {
        It 'reports <Code> for <Case>' -ForEach @(
            @{ Code = 'BYL1010'; Case = '-IfPresent in -Where'; Statements = "Each securityRules[*] -Where { Field access | Must -Be 'Allow' -IfPresent } { Field direction | Must -Be 'Inbound' }" }
            @{ Code = 'BYL1010'; Case = '-Strict in -Where'; Statements = "Each securityRules[*] -Where { Field access | Must -Be 'Allow' -Strict } { Field direction | Must -Be 'Inbound' }" }
            @{ Code = 'BYL1013'; Case = 'an empty -Where'; Statements = "Each securityRules[*] -Where { } { Field direction | Must -Be 'Inbound' }" }
            @{ Code = 'BYL1013'; Case = 'an empty requirement'; Statements = "Each securityRules[*] -Where { Field access | Must -Be 'Allow' } { }" }
            @{ Code = 'BYL1002'; Case = 'Each in -Where'; Statements = "Each securityRules[*] -Where { Each destinationPortRanges[*] { Element | Must -Be '1' } } { Field access | Must -Be 'Deny' }" }
        ) {
            $result = Invoke-BylawTestScript -Script (Format-BylawTestPolicy -Type $Nsg -Requirements "Require 'r' { $Statements }")
            $result.Codes | Should -Contain $Code -Because ($result.Diagnostics -join ' || ')
        }

        It 'says what -Where is for when it is empty' {
            $result = Invoke-BylawTestScript -Script (Format-BylawTestPolicy -Type $Nsg -Requirements "Require 'r' { Each securityRules[*] -Where { } { Field access | Must -Be 'Deny' } }")
            (@($result.Diagnostics) -join "`n") | Should -BeLike '*Each -Where is empty*'
        }

        It 'resolves the fields in -Where, and reports a misspelt one (BYL2001)' {
            $result = Invoke-NsgCompile -Requirements "Require 'r' { Each securityRules[*] -Where { Field directoin | Must -Be 'Inbound' } { Field access | Must -Be 'Deny' } }"
            $result.Errors | Should -Contain 'BYL2001'
        }

        It 'checks the statements in -Where' {
            $result = Invoke-NsgCompile -Requirements "Require 'r' { Each securityRules[*] -Where { Field access | Must -BeLike '*a*' } { Field direction | Must -Be 'Inbound' } }"
            $result.Errors | Should -Contain 'BYL3011'
        }
    }
}
