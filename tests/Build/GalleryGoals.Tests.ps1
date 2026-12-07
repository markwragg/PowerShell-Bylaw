# The conversion gallery's protection goals (#203): build/gallery/goals.psd1 on a sample of real
# definitions' display names and descriptions, chosen while tuning it on the built-ins and
# Community Policy, including the ones it once tagged wrongly.

BeforeAll {
    Set-StrictMode -Version Latest
    $script:RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
    . (Join-Path $RepoRoot 'build/gallery/Gallery.ps1')
    $script:GoalsPath = Join-Path $RepoRoot 'build/gallery/goals.psd1'
    $script:List = Get-GalleryGoalList -Path $GoalsPath
}

Describe 'build/gallery/goals.psd1' {
    It 'has goals with unique ids, labels and patterns' {
        $ids = @($List.Goals.Id)
        $ids.Count | Should -Be @($ids | Sort-Object -Unique).Count
        foreach ($goal in $List.Goals) {
            $goal.Label | Should -Not -BeNullOrEmpty -Because $goal.Id
            $goal.Match.Count | Should -BeGreaterThan 0 -Because $goal.Id
        }
    }

    It 'has presets with unique ids, each naming a goal it has' {
        $ids = @($List.Presets.Id)
        $ids.Count | Should -Be @($ids | Sort-Object -Unique).Count
        foreach ($preset in $List.Presets) {
            $List.Goals.Id | Should -Contain $preset.Goal -Because $preset.Id
        }
    }
}

Describe 'Get-GalleryGoalList' {
    It 'refuses a preset that names a goal it doesn''t have' {
        $path = Join-Path $TestDrive 'goals.psd1'
        Set-Content -LiteralPath $path -Encoding utf8NoBOM -Value "@{ Goals = @(@{ Id = 'tls'; Label = 'TLS'; Match = @('TLS'); NotMatch = @(); Description = `$true }); Presets = @(@{ Id = 'p'; Label = 'P'; Goal = 'nope'; Effects = @('Deny') }) }"
        { Get-GalleryGoalList -Path $path } | Should -Throw "*names goal 'nope'*"
    }

    It 'refuses a preset with an effect Azure doesn''t have' {
        $path = Join-Path $TestDrive 'effects.psd1'
        Set-Content -LiteralPath $path -Encoding utf8NoBOM -Value "@{ Goals = @(@{ Id = 'tls'; Label = 'TLS'; Match = @('TLS'); NotMatch = @(); Description = `$true }); Presets = @(@{ Id = 'p'; Label = 'P'; Goal = 'tls'; Effects = @('deny') }) }"
        { Get-GalleryGoalList -Path $path } | Should -Throw "*effect 'deny'*"
    }
}

Describe 'Get-GalleryGoal' {
    It 'tags <Name> with <Expected>' -ForEach @(
        @{ Name = 'Storage accounts should disable public network access'; Expected = @('public-access') }
        @{ Name = 'Network interfaces should not have public IPs'; Expected = @('public-access') }
        @{ Name = 'Azure Arc Private Link Scopes should disable public network access'; Expected = @('public-access', 'private-link') }
        @{ Name = 'Configure Azure Synapse workspaces to use private DNS zones'; Expected = @('private-link') }
        @{ Name = 'Storage accounts should prevent shared key access'; Expected = @('local-auth') }
        @{ Name = 'Azure Service Bus namespaces should have local authentication methods disabled'; Expected = @('local-auth') }
        @{ Name = 'Azure SQL Database should have Microsoft Entra-only authentication enabled'; Expected = @('identity') }
        @{ Name = 'Azure Key Vault should use RBAC permission model'; Expected = @('identity') }
        @{ Name = 'OS and data disks should be encrypted with a customer-managed key'; Expected = @('encryption') }
        @{ Name = 'App Service apps should only be accessible over HTTPS'; Expected = @('tls') }
        @{ Name = 'File Services with insecure SMB channel encryption should be denied'; Expected = @('tls') }
        @{ Name = 'Configure diagnostic settings for Azure Network Security Groups to Log Analytics workspace'; Expected = @('logging') }
        @{ Name = 'Log connections should be enabled for PostgreSQL database servers'; Expected = @('logging') }
        @{ Name = 'Configure Azure Defender to be enabled on SQL managed instances'; Expected = @('defender') }
        @{ Name = 'Key vaults should have deletion protection enabled'; Expected = @('resilience') }
        @{ Name = '[Preview]: Event Hubs should be Zone Redundant'; Expected = @('resilience') }
        @{ Name = 'Allowed locations'; Expected = @('allowed-values') }
        @{ Name = 'Do not allow creation of resource types outside of the allowlist'; Expected = @('allowed-values') }
        @{ Name = 'Communication service resource should use allow listed data location'; Expected = @('allowed-values') }
        @{ Name = 'Require a tag and its value on resources'; Expected = @('tags') }
        @{ Name = 'Inherit a tag from the resource group if missing'; Expected = @('tags') }
    ) {
        Get-GalleryGoal -Goal $List.Goals -DisplayName $Name -Description '' | Should -Be $Expected
    }

    It 'doesn''t tag <Name> with <Wrong>' -ForEach @(
        # A resource type named in a diagnostic settings policy.
        @{ Name = 'Enable logging by category group for Public IP addresses (microsoft.network/publicipaddresses) to Storage'; Wrong = 'public-access' }
        @{ Name = 'Enable logging by category group for Azure AD Domain Services (microsoft.aad/domainservices) to Storage'; Wrong = 'identity' }
        # A cost policy about public IPs.
        @{ Name = 'Unused Public IP addresses driving cost should be avoided'; Wrong = 'public-access' }
        # A tag that chooses the resources, or isn't a resource tag at all.
        @{ Name = '[Preview]: Configure backup for blobs on storage accounts with a given tag to an existing backup vault in the same region'; Wrong = 'tags' }
        @{ Name = 'Disable Storage ATP Based on Tag'; Wrong = 'tags' }
        @{ Name = 'Kubernetes cluster container images should not include latest image tag'; Wrong = 'tags' }
        # An IP allow list is network access, not allowed values.
        @{ Name = 'Durable Task schedulers should not allow open IP allowlists'; Wrong = 'allowed-values' }
    ) {
        Get-GalleryGoal -Goal $List.Goals -DisplayName $Name -Description '' | Should -Not -Contain $Wrong
    }

    It 'reads the description when the name says nothing' {
        $goals = Get-GalleryGoal -Goal $List.Goals -DisplayName 'Container registries should not allow unrestricted network access' -Description 'Azure container registries by default accept connections over the internet from hosts on any network. To protect your registries from potential threats, allow access from only specific private endpoints, public IP addresses or address ranges.'
        $goals | Should -Contain 'public-access'
        $goals | Should -Contain 'private-link'
    }

    It 'doesn''t read the description when the name has a goal' {
        Get-GalleryGoal -Goal $List.Goals -DisplayName 'Storage accounts should disable public network access' -Description 'Use private endpoints instead.' | Should -Be @('public-access')
    }

    It 'doesn''t read the description for a goal that mentions it in passing' {
        # The Guest Configuration prerequisites deploy a managed identity, which isn't what they're about.
        Get-GalleryGoal -Goal $List.Goals -DisplayName '[Deprecated]: Deploy prerequisites to audit Windows VMs configurations in ''Windows Components''' -Description 'This policy adds a system-assigned managed identity and deploys the VM extension for Guest Configuration.' | Should -Not -Contain 'identity'
    }

    It 'leaves links out of a description' {
        Get-GalleryGoal -Goal $List.Goals -DisplayName 'Container registries should have exports disabled' -Description 'Learn more at https://aka.ms/acr/public-network-access.' | Should -BeNullOrEmpty
    }

    It 'tags nothing when nothing matches' {
        Get-GalleryGoal -Goal $List.Goals -DisplayName 'Deploy Virtual Network with peering to the hub' -Description 'Peers a virtual network with the hub.' | Should -BeNullOrEmpty
    }
}
