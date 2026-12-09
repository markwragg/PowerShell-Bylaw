# Behaviour tests for general-require-tag.bylaw.ps1 (ADR-0038): resources with and without the
# required tag, by default costCenter, and another named by the assignment.

BeforeAll {
    # In your own project: Import-Module Bylaw -Force. The examples use this repository's source.
    Import-Module (Join-Path $PSScriptRoot '../../src/Bylaw.psd1') -Force

    $script:Policy = Build-Bylaw (Join-Path $PSScriptRoot 'general-require-tag.bylaw.ps1') -PassThru

    function script:New-Resource {
        param([hashtable] $Tags)
        $resource = @{ type = 'Microsoft.Storage/storageAccounts'; name = 'res1'; location = 'uksouth'; properties = @{} }
        if ($null -ne $Tags) { $resource.tags = $Tags }
        $resource
    }
}

Describe 'A resource' {
    It 'complies with a costCenter tag' {
        New-Resource -Tags @{ costCenter = 'cc-1001' } | Should -BeCompliantWith $Policy
    }

    It 'is audited without the tag' {
        New-Resource -Tags @{ owner = 'team-a' } | Should -ViolatePolicy $Policy
    }

    It 'is audited with no tags at all' {
        New-Resource | Should -ViolatePolicy $Policy
    }

    It 'is checked for the tag the assignment names' {
        New-Resource -Tags @{ costCenter = 'cc-1001' } | Should -ViolatePolicy $Policy -Parameters @{ TagName = 'owner' }
        New-Resource -Tags @{ owner = 'team-a' } | Should -BeCompliantWith $Policy -Parameters @{ TagName = 'owner' }
    }
}
