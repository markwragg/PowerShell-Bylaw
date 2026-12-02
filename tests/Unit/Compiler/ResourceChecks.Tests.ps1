BeforeAll {
    Import-Module -Name (Join-Path $PSScriptRoot '../../../src/Bylaw.psd1') -Force
    . (Join-Path $PSScriptRoot '../../Helpers/BylawTestHelpers.ps1')

    function Get-Message {
        param([Parameter(Mandatory)] $Result, [Parameter(Mandatory)] [string] $Code)
        @($Result.Diagnostics | Where-Object Code -EQ $Code | ForEach-Object Message)
    }

    function script:New-Project {
        # A project folder with the given policy files, and no settings file above it.
        param([hashtable] $Files)
        $root = Join-Path $TestDrive ([guid]::NewGuid().ToString('n').Substring(0, 8))
        $null = New-Item -ItemType Directory -Force -Path (Join-Path $root '.git')
        foreach ($name in $Files.Keys) {
            [System.IO.File]::WriteAllText((Join-Path $root $name), $Files[$name])
        }
        $root
    }

    function script:Format-Policy {
        param([string] $Name, [string] $Type, [string] $Body, [string] $Effect = 'Effect Deny', [string] $Mode = 'All')
        @"
Policy '$Name' {
    Properties @{ DisplayName = '$Name'; Mode = '$Mode' }
    Resource '$Type' {
        $Body
    }
    $Effect
}
"@
    }

    function script:Get-BuildWarning {
        # The codes of the warnings a build of the project gives, by policy.
        param([string] $Project)
        $results = @(Build-Bylaw -Path $Project -OutputPath (Join-Path $Project 'out') -PassThru -WarningAction SilentlyContinue)
        $byPolicy = @{}
        foreach ($result in $results) {
            # -PassThru gives each warning as text, with its code.
            $byPolicy[$result.Name] = @($result.Warnings | ForEach-Object { if ($_ -match 'BYL\d{4}') { $Matches[0] } })
        }
        $byPolicy
    }

    $script:Inbound = "Require 'No inbound from the internet' { Each 'securityRules[*]' { Field sourceAddressPrefix | Must -Not -Be 'Internet' } }"
    $script:RuleInbound = "Require 'Not from the internet' { Field sourceAddressPrefix | Must -Not -Be 'Internet' -IfPresent }"
}

AfterAll {
    Remove-Module -Name Bylaw -Force -ErrorAction SilentlyContinue
}

Describe 'Resource-model traps (#77)' {
    Context 'BYL3143: the VM OS type alias' {
        It 'warns for a Deny policy that tests osType' {
            $script = Format-BylawTestPolicy -Type 'Microsoft.Compute/virtualMachines' -Requirements "When { Field storageProfile.osDisk.osType | Must -Be 'Linux' }; Require 'r' { Field osProfile.linuxConfiguration.disablePasswordAuthentication | Must -Be `$true }"
            $result = Invoke-BylawTestCompile -Script $script
            $result.Errors | Should -BeNullOrEmpty
            @(Get-Message $result 'BYL3143').Count | Should -Be 1
            @(Get-Message $result 'BYL3143')[0] | Should -BeLike '*sets only after the VM is created*osProfile.linuxConfiguration or osProfile.windowsConfiguration exists*'
        }

        It 'stays quiet for AuditIfNotExists, which evaluates after the VM is created' {
            $script = @'
Policy 'test-policy' {
    Properties @{ DisplayName = 'Test policy' }
    Resource 'Microsoft.Compute/virtualMachines' {
        When { Field storageProfile.osDisk.osType | Must -Be 'Windows' }
    }
    AuditIfNotExists 'Microsoft.Compute/virtualMachines/extensions' {
        Require 'r' { Field publisher | Must -Be 'Microsoft.Azure.Security' }
    }
}
'@
            (Invoke-BylawTestCompile -Script $script).Codes | Should -Not -Contain 'BYL3143'
        }
    }

    Context 'BYL3144: a siteConfig setting required without -IfPresent' {
        It 'warns for a required siteConfig setting' {
            $script = Format-BylawTestPolicy -Type 'Microsoft.Web/sites' -Requirements "Require 'FTPS only' { Field siteConfig.ftpsState | Must -BeIn 'FtpsOnly', 'Disabled' }"
            $result = Invoke-BylawTestCompile -Script $script
            @(Get-Message $result 'BYL3144').Count | Should -Be 1
            @(Get-Message $result 'BYL3144')[0] | Should -BeLike 'Field siteConfig.ftpsState is required here*Add -IfPresent*Microsoft.Web/sites/config*'
        }

        It 'stays quiet for <Case>' -ForEach @(
            @{ Case = '-IfPresent'; Requirements = "Require 'r' { Field siteConfig.ftpsState | Must -BeIn 'FtpsOnly', 'Disabled' -IfPresent }" }
            @{ Case = '-Exist'; Requirements = "Require 'r' { Field siteConfig.ftpsState | Must -Exist }" }
            @{ Case = 'When'; Requirements = "When { Field siteConfig.ftpsState | Must -Be 'AllAllowed' }; Require 'r' { Field httpsOnly | Must -Be `$true }" }
            @{ Case = 'a field that isn''t siteConfig'; Requirements = "Require 'r' { Field httpsOnly | Must -Be `$true }" }
        ) {
            $script = Format-BylawTestPolicy -Type 'Microsoft.Web/sites' -Requirements $Requirements
            (Invoke-BylawTestCompile -Script $script).Codes | Should -Not -Contain 'BYL3144'
        }
    }

    Context 'BYL3145: NSG security rules checked one way only, across the build' {
        It 'warns for a policy on the security group when no policy checks a rule on its own' {
            $project = New-Project @{ 'nsg.bylaw.ps1' = (Format-Policy -Name 'nsg' -Type 'Microsoft.Network/networkSecurityGroups' -Body $Inbound) }
            (Get-BuildWarning $project)['nsg'] | Should -Contain 'BYL3145'
        }

        It 'warns for a policy on a rule on its own when no policy checks the security group' {
            $project = New-Project @{ 'rule.bylaw.ps1' = (Format-Policy -Name 'rule' -Type 'Microsoft.Network/networkSecurityGroups/securityRules' -Body $RuleInbound) }
            (Get-BuildWarning $project)['rule'] | Should -Contain 'BYL3145'
        }

        It 'stays quiet when the build checks both, in different files' {
            $project = New-Project @{
                'nsg.bylaw.ps1'  = (Format-Policy -Name 'nsg' -Type 'Microsoft.Network/networkSecurityGroups' -Body $Inbound)
                'rule.bylaw.ps1' = (Format-Policy -Name 'rule' -Type 'Microsoft.Network/networkSecurityGroups/securityRules' -Body $RuleInbound)
            }
            $warnings = Get-BuildWarning $project
            $warnings['nsg'] | Should -Not -Contain 'BYL3145'
            $warnings['rule'] | Should -Not -Contain 'BYL3145'
        }

        It 'stays quiet for a count of the rules alone, which is about the group' {
            $project = New-Project @{ 'nsg.bylaw.ps1' = (Format-Policy -Name 'nsg' -Type 'Microsoft.Network/networkSecurityGroups' -Body "Require 'Has rules' { Count 'securityRules[*]' | Must -BeGreaterThan 0 }") }
            (Get-BuildWarning $project)['nsg'] | Should -Not -Contain 'BYL3145'
        }
    }

    Context 'BYL3146: an App Service setting checked one way only, across the build' {
        It 'warns for a siteConfig check with no sites/config policy for the setting, keeping its spelling' {
            $project = New-Project @{ 'site.bylaw.ps1' = (Format-Policy -Name 'site' -Type 'Microsoft.Web/sites' -Body "Require 'TLS' { Field siteConfig.minTlsVersion | Must -Be '1.2' -IfPresent }") }
            $results = @(Build-Bylaw -Path $project -OutputPath (Join-Path $project 'out') -PassThru -WarningAction SilentlyContinue)
            $warning = @($results[0].Warnings | Where-Object { $_ -match 'BYL3146' })
            $warning.Count | Should -Be 1
            $warning[0] | Should -BeLike "*setting 'minTlsVersion' through Microsoft.Web/sites siteConfig*Add a policy for Microsoft.Web/sites/config*"
        }

        It 'stays quiet when another policy checks the same setting through sites/config' {
            $project = New-Project @{
                'site.bylaw.ps1'   = (Format-Policy -Name 'site' -Type 'Microsoft.Web/sites' -Body "Require 'TLS' { Field siteConfig.minTlsVersion | Must -Be '1.2' -IfPresent }")
                'config.bylaw.ps1' = (Format-Policy -Name 'config' -Type 'Microsoft.Web/sites/config' -Body "Require 'TLS' { Field minTlsVersion | Must -Be '1.2' }")
            }
            $warnings = Get-BuildWarning $project
            $warnings['site'] | Should -Not -Contain 'BYL3146'
            $warnings['config'] | Should -Not -Contain 'BYL3146'
        }

        It 'still warns when the other policy checks a different setting' {
            $project = New-Project @{
                'site.bylaw.ps1'   = (Format-Policy -Name 'site' -Type 'Microsoft.Web/sites' -Body "Require 'TLS' { Field siteConfig.minTlsVersion | Must -Be '1.2' -IfPresent }")
                'config.bylaw.ps1' = (Format-Policy -Name 'config' -Type 'Microsoft.Web/sites/config' -Body "Require 'FTPS' { Field ftpsState | Must -Be 'Disabled' }")
            }
            $warnings = Get-BuildWarning $project
            $warnings['site'] | Should -Contain 'BYL3146'
            $warnings['config'] | Should -Contain 'BYL3146'
        }
    }
}
