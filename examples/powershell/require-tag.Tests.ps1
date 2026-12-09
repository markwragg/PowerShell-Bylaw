# Behaviour tests for require-tag.bylaw.ps1 (ADR-0038): one policy for each tag, built from a list
# and a helper function, so each test names the policy it checks.

BeforeAll {
    # In your own project: Import-Module Bylaw -Force. The examples use this repository's source.
    Import-Module (Join-Path $PSScriptRoot '../../src/Bylaw.psd1') -Force

    $script:Results = Build-Bylaw (Join-Path $PSScriptRoot 'require-tag.bylaw.ps1') -PassThru
    $script:CostCenter = $Results | Where-Object Name -EQ 'require-tag-costcenter'
    $script:Environment = $Results | Where-Object Name -EQ 'require-tag-environment'
    $script:Owner = $Results | Where-Object Name -EQ 'require-tag-owner'

    function script:New-Resource {
        param([hashtable] $Tags = @{}, [string] $Type = 'Microsoft.Storage/storageAccounts')
        @{ type = $Type; name = 'res1'; location = 'uksouth'; tags = $Tags; properties = @{} }
    }
}

Describe 'The CostCenter tag' {
    It 'is required' {
        New-Resource -Tags @{ CostCenter = 'cc-1001' } | Should -BeCompliantWith $CostCenter
        New-Resource | Should -ViolatePolicy $CostCenter
    }

    It 'isn''t required on a network watcher' {
        New-Resource -Type 'Microsoft.Network/networkWatchers' | Should -NotApplyTo $CostCenter
    }
}

Describe 'The Environment tag' {
    It 'complies with <Value>' -ForEach @(
        @{ Value = 'Production' }
        @{ Value = 'Test' }
        @{ Value = 'Development' }
    ) {
        New-Resource -Tags @{ Environment = $Value } | Should -BeCompliantWith $Environment
    }

    It 'is denied with a value that isn''t allowed' {
        New-Resource -Tags @{ Environment = 'Staging' } | Should -ViolatePolicy $Environment
    }

    It 'is denied when it is missing' {
        New-Resource | Should -ViolatePolicy $Environment
    }
}

Describe 'The Owner tag' {
    It 'is required, with any value' {
        New-Resource -Tags @{ Owner = 'team-a' } | Should -BeCompliantWith $Owner
        New-Resource -Tags @{ CostCenter = 'cc-1001' } | Should -ViolatePolicy $Owner
    }
}
