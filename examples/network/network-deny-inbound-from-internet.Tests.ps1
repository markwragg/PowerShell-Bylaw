# Behaviour tests for network-deny-inbound-from-internet.bylaw.ps1 (ADR-0038): example network
# security groups, in the shape Azure Resource Manager returns them, against the policies the file
# builds. Run them with Invoke-Pester; Pester 5 or later.

BeforeAll {
    # In your own project: Import-Module Bylaw -Force. The examples use this repository's source.
    Import-Module (Join-Path $PSScriptRoot '../../src/Bylaw.psd1') -Force

    $policies = Build-Bylaw (Join-Path $PSScriptRoot 'network-deny-inbound-from-internet.bylaw.ps1') -PassThru
    $script:GroupPolicy = $policies | Where-Object Name -EQ 'network-deny-inbound-from-internet'
    $script:RulePolicy = $policies | Where-Object Name -EQ 'network-deny-inbound-from-internet-rules'

    function script:New-Rule {
        # A security rule's properties, inbound and allowed unless said otherwise.
        param([string] $Source, [string[]] $Sources, [string] $Port = '22', [string] $Access = 'Allow', [string] $Direction = 'Inbound')
        $properties = @{ direction = $Direction; access = $Access; protocol = 'Tcp'; destinationPortRange = $Port; priority = 100 }
        if ($Source) { $properties.sourceAddressPrefix = $Source }
        if ($Sources) { $properties.sourceAddressPrefixes = $Sources }
        $properties
    }

    function script:New-SecurityGroup {
        param([hashtable[]] $Rules)
        @{
            type       = 'Microsoft.Network/networkSecurityGroups'
            name       = 'nsg-test'
            location   = 'westeurope'
            properties = @{ securityRules = @(foreach ($rule in $Rules) { @{ name = 'rule'; properties = $rule } }) }
        }
    }
}

Describe 'A network security group' {
    It 'is denied when a rule allows SSH from the internet' {
        New-SecurityGroup -Rules (New-Rule -Source 'Internet') | Should -ViolatePolicy $GroupPolicy
    }

    It 'is denied when a rule allows any source, among other addresses' {
        New-SecurityGroup -Rules (New-Rule -Sources '10.0.0.0/8', '*') | Should -ViolatePolicy $GroupPolicy
    }

    It 'is allowed when the rule allows only the corporate network' {
        New-SecurityGroup -Rules (New-Rule -Source '10.0.0.0/8') | Should -BeCompliantWith $GroupPolicy
    }

    It 'is allowed when the rule from the internet denies, rather than allows' {
        New-SecurityGroup -Rules (New-Rule -Source 'Internet' -Access 'Deny') | Should -BeCompliantWith $GroupPolicy
    }

    It 'is allowed when the rule from the internet is outbound' {
        New-SecurityGroup -Rules (New-Rule -Source 'Internet' -Direction 'Outbound') | Should -BeCompliantWith $GroupPolicy
    }

    It 'is allowed with no rules' {
        New-SecurityGroup -Rules @() | Should -BeCompliantWith $GroupPolicy
    }

    It 'is only audited when the assignment chooses Audit' {
        $result = Test-BylawCompliance -Policy $GroupPolicy -Resource (New-SecurityGroup -Rules (New-Rule -Source 'Internet')) -Parameters @{ Effect = 'Audit' }
        $result.Result | Should -Be 'NonCompliant'
        $result.Effect | Should -Be 'Audit'
    }

    It 'is not the rules policy''s concern' {
        New-SecurityGroup -Rules (New-Rule -Source 'Internet') | Should -NotApplyTo $RulePolicy
    }
}

Describe 'A security rule created on its own' {
    BeforeAll {
        function script:New-SecurityRule {
            param([hashtable] $Properties)
            @{ type = 'Microsoft.Network/networkSecurityGroups/securityRules'; name = 'nsg-test/allow-ssh'; properties = $Properties }
        }
    }

    It 'is denied when it allows inbound traffic from the internet' {
        New-SecurityRule -Properties (New-Rule -Source '*') | Should -ViolatePolicy $RulePolicy
    }

    It 'is allowed when it lists its sources in sourceAddressPrefixes, none of them the internet' {
        New-SecurityRule -Properties (New-Rule -Sources '10.0.0.0/8', '192.168.0.0/16') | Should -BeCompliantWith $RulePolicy
    }

    It 'isn''t checked when it denies traffic, since When selects the rules that allow it' {
        New-SecurityRule -Properties (New-Rule -Source 'Internet' -Access 'Deny') | Should -BeCompliantWith $RulePolicy
    }
}
