# Behaviour tests for compute-linux-vm-standards.bylaw.ps1 (ADR-0038): example virtual machines
# against each of the policy's three requirements.

BeforeAll {
    # In your own project: Import-Module Bylaw -Force. The examples use this repository's source.
    Import-Module (Join-Path $PSScriptRoot '../../src/Bylaw.psd1') -Force

    $script:Policy = Build-Bylaw (Join-Path $PSScriptRoot 'compute-linux-vm-standards.bylaw.ps1') -PassThru

    function script:New-LinuxVm {
        # A Linux virtual machine that meets the standards, with the settings given changed.
        param([bool] $PasswordSignIn = $false, [string] $Publisher = 'Canonical', [string] $Size = 'Standard_D2s_v5')
        @{
            type       = 'Microsoft.Compute/virtualMachines'
            name       = 'vm-linux'
            location   = 'uksouth'
            properties = @{
                hardwareProfile = @{ vmSize = $Size }
                osProfile       = @{ linuxConfiguration = @{ disablePasswordAuthentication = -not $PasswordSignIn } }
                storageProfile  = @{ imageReference = @{ publisher = $Publisher; offer = 'ubuntu-24_04-lts'; sku = 'server' } }
            }
        }
    }
}

Describe 'A Linux virtual machine' {
    It 'complies with SSH keys, an approved image and a D-series size' {
        New-LinuxVm | Should -BeCompliantWith $Policy
    }

    It 'is audited when it allows password sign-in' {
        New-LinuxVm -PasswordSignIn $true | Should -ViolatePolicy $Policy
    }

    It 'is audited with an image from <Publisher>' -ForEach @(
        @{ Publisher = 'SomeVendor' }
        @{ Publisher = 'MicrosoftWindowsServer' }
    ) {
        New-LinuxVm -Publisher $Publisher | Should -ViolatePolicy $Policy
    }

    It 'is audited with the size <Size>' -ForEach @(
        @{ Size = 'Standard_B2s' }
        @{ Size = 'Standard_E4s_v5' }
    ) {
        New-LinuxVm -Size $Size | Should -ViolatePolicy $Policy
    }

    It 'complies with an image from a publisher the assignment adds' {
        New-LinuxVm -Publisher 'SomeVendor' | Should -BeCompliantWith $Policy -Parameters @{ ApprovedPublishers = @('Canonical', 'SomeVendor') }
    }
}

Describe 'A Windows virtual machine' {
    It 'complies, since it has no Linux configuration' {
        # Only type, name and kind conditions decide whether Azure applies a policy, so the When on
        # linuxConfiguration makes a Windows VM compliant rather than out of scope.
        $vm = New-LinuxVm -Size 'Standard_B2s'
        $vm.properties.osProfile = @{ windowsConfiguration = @{ provisionVMAgent = $true } }
        $vm | Should -BeCompliantWith $Policy
    }
}
