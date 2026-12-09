# Behaviour tests for tags-inherit-if-missing.bylaw.ps1 (ADR-0038): unlike
# tags-inherit-from-resource-group, a resource that has the tag keeps its own value.

BeforeAll {
    # In your own project: Import-Module Bylaw -Force. The examples use this repository's source.
    Import-Module (Join-Path $PSScriptRoot '../../src/Bylaw.psd1') -Force

    $script:Policy = Build-Bylaw (Join-Path $PSScriptRoot 'tags-inherit-if-missing.bylaw.ps1') -PassThru

    # TagName has no default, so every assignment names the tag.
    $script:Assignment = @{ TagName = 'CostCenter' }
    $script:Group = @{ name = 'rg-app'; location = 'uksouth'; tags = @{ CostCenter = 'cc-1001' } }

    function script:New-Resource {
        param([hashtable] $Tags = @{})
        @{ type = 'Microsoft.Storage/storageAccounts'; name = 'sttest'; location = 'uksouth'; tags = $Tags; properties = @{} }
    }
}

Describe 'A resource in a resource group with the tag' {
    It 'is left alone when it has the tag, even with another value' {
        New-Resource -Tags @{ CostCenter = 'cc-9999' } | Should -BeCompliantWith $Policy -Parameters $Assignment -ResourceGroup $Group
    }

    It 'gets the tag when it hasn''t got it' {
        New-Resource -Tags @{ Owner = 'team-a' } | Should -ViolatePolicy $Policy -Parameters $Assignment -ResourceGroup $Group
    }
}

Describe 'A resource in a resource group without the tag' {
    It 'is left alone' {
        # Only type, name and kind conditions decide whether Azure applies a policy, so the When on
        # the resource group's tag makes the resource compliant rather than out of scope.
        New-Resource | Should -BeCompliantWith $Policy -Parameters $Assignment -ResourceGroup @{ name = 'rg-app'; location = 'uksouth' }
    }
}
