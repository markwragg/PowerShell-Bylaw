# Behaviour tests for network-limit-inbound-allow-rules.bylaw.ps1 (ADR-0038): Count of the rules
# that are both inbound and allow, against the limit.

BeforeAll {
    # In your own project: Import-Module Bylaw -Force. The examples use this repository's source.
    Import-Module (Join-Path $PSScriptRoot '../../src/Bylaw.psd1') -Force

    $script:Policy = Build-Bylaw (Join-Path $PSScriptRoot 'network-limit-inbound-allow-rules.bylaw.ps1') -PassThru

    function script:New-Rule {
        param([int] $Priority, [string] $Direction = 'Inbound', [string] $Access = 'Allow')
        @{
            name       = "rule-$Priority"
            properties = @{
                priority = $Priority; direction = $Direction; access = $Access; protocol = 'Tcp'
                sourceAddressPrefix = 'VirtualNetwork'; sourcePortRange = '*'
                destinationAddressPrefix = '*'; destinationPortRange = "$Priority"
            }
        }
    }

    function script:New-SecurityGroup {
        param([object[]] $Rules)
        @{ type = 'Microsoft.Network/networkSecurityGroups'; name = 'nsg-app'; location = 'uksouth'; properties = @{ securityRules = $Rules } }
    }
}

Describe 'A network security group' {
    It 'complies with five inbound allow rules' {
        New-SecurityGroup -Rules @(foreach ($priority in 100..104) { New-Rule -Priority $priority }) | Should -BeCompliantWith $Policy
    }

    It 'is audited with six' {
        New-SecurityGroup -Rules @(foreach ($priority in 100..105) { New-Rule -Priority $priority }) | Should -ViolatePolicy $Policy
    }

    It 'doesn''t count deny rules or outbound rules' {
        $rules = @(foreach ($priority in 100..104) { New-Rule -Priority $priority })
        $rules += New-Rule -Priority 200 -Access 'Deny'
        $rules += New-Rule -Priority 300 -Direction 'Outbound'
        New-SecurityGroup -Rules $rules | Should -BeCompliantWith $Policy
    }

    It 'complies with no rules' {
        New-SecurityGroup -Rules @() | Should -BeCompliantWith $Policy
    }

    It 'is audited with three when the assignment allows two' {
        New-SecurityGroup -Rules @(foreach ($priority in 100..102) { New-Rule -Priority $priority }) | Should -ViolatePolicy $Policy -Parameters @{ MaxInboundAllowRules = 2 }
    }
}
