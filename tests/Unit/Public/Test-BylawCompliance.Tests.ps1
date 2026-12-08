# Test-BylawCompliance and the Pester assertions (ADR-0038): a policy against an example resource,
# whether it applies, as Azure decides that, and whether the resource complies.

BeforeAll {
    Import-Module -Name (Join-Path $PSScriptRoot '../../../src/Bylaw.psd1') -Force

    # Alias paths of their own, beside a snapshot that needn't exist.
    $script:Cache = Join-Path $TestDrive 'aliases.json'
    @{
        schemaVersion = 1
        generatedAt   = '2026-12-08T00:00:00Z'
        types         = @{
            'Microsoft.Storage/storageAccounts' = @{
                'Microsoft.Storage/storageAccounts/minimumTlsVersion'        = 'properties.minimumTlsVersion'
                'Microsoft.Storage/storageAccounts/supportsHttpsTrafficOnly' = 'properties.supportsHttpsTrafficOnly'
            }
        }
    } | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $TestDrive 'aliases.paths.json') -Encoding utf8NoBOM

    function script:New-TestPolicy {
        # A policy definition, as Azure has it: TLS 1.2 or later on storage accounts.
        param([object] $If, [object] $Effect = "[parameters('effect')]", [string] $Mode = 'Indexed', [hashtable] $Then)
        if (-not $If) {
            $If = @{ allOf = @(
                    @{ field = 'type'; equals = 'Microsoft.Storage/storageAccounts' }
                    @{ field = 'Microsoft.Storage/storageAccounts/minimumTlsVersion'; notIn = "[parameters('versions')]" }
                )
            }
        }
        if (-not $Then) { $Then = @{ effect = $Effect } }
        @{
            name       = 'storage-tls'
            properties = @{
                displayName = 'Storage accounts should use TLS 1.2'
                mode        = $Mode
                parameters  = @{
                    effect   = @{ type = 'String'; allowedValues = @('Audit', 'Deny', 'Disabled'); defaultValue = 'Deny' }
                    versions = @{ type = 'Array'; defaultValue = @('TLS1_2', 'TLS1_3') }
                }
                policyRule  = @{ if = $If; then = $Then }
            }
        }
    }

    function script:New-TestAccount {
        param([string] $Tls = 'TLS1_2', [string] $Type = 'Microsoft.Storage/storageAccounts', [string] $Kind = 'StorageV2')
        @{ type = $Type; name = 'st1'; kind = $Kind; location = 'westeurope'; properties = @{ minimumTlsVersion = $Tls } }
    }
}

AfterAll {
    Remove-Module -Name Bylaw -Force -ErrorAction SilentlyContinue
}

Describe 'Test-BylawCompliance' {
    It 'finds a resource that matches the if non-compliant, and one that doesn''t compliant' {
        $policy = New-TestPolicy
        $bad = Test-BylawCompliance -Policy $policy -Resource (New-TestAccount -Tls 'TLS1_0') -AliasCachePath $Cache
        $bad.Result | Should -Be 'NonCompliant'
        $bad.Applies | Should -BeTrue
        $bad.Effect | Should -Be 'Deny'
        $bad.Policy | Should -Be 'Storage accounts should use TLS 1.2'
        $bad.Resource | Should -Be 'st1'
        $bad.PSObject.TypeNames | Should -Contain 'Bylaw.ComplianceResult'
        (Test-BylawCompliance -Policy $policy -Resource (New-TestAccount) -AliasCachePath $Cache).Result | Should -Be 'Compliant'
    }

    It 'returns a trace of each condition, with the value it read' {
        $result = Test-BylawCompliance -Policy (New-TestPolicy) -Resource (New-TestAccount -Tls 'TLS1_0') -AliasCachePath $Cache
        $result.Trace.Count | Should -Be 2
        $result.Trace[1].Path | Should -Be 'if.allOf[1]'
        $result.Trace[1].Value | Should -Be "'TLS1_0'"
        $result.Trace[1].State | Should -Be 'True'
        "$($result.Trace[1])" | Should -BeLike "True    if.allOf``[1``]: field 'Microsoft.Storage/storageAccounts/minimumTlsVersion' notIn *, read 'TLS1_0'"
        "$result" | Should -BeLike "NonCompliant: 'Storage accounts should use TLS 1.2' on 'st1'. *"
    }

    It 'uses the parameters given, over their defaults' {
        $policy = New-TestPolicy
        $result = Test-BylawCompliance -Policy $policy -Resource (New-TestAccount -Tls 'TLS1_0') -Parameters @{ Effect = 'Audit'; versions = @('TLS1_0') } -AliasCachePath $Cache
        $result.Effect | Should -Be 'Audit'
        $result.Result | Should -Be 'Compliant'
    }

    It 'fails for a parameter the policy doesn''t have, naming the ones it does' {
        { Test-BylawCompliance -Policy (New-TestPolicy) -Resource (New-TestAccount) -Parameters @{ efect = 'Audit' } -AliasCachePath $Cache } |
            Should -Throw "*no parameter 'efect'*effect, versions*"
    }

    It 'is Inconclusive, naming what it couldn''t evaluate, for an alias with no path' {
        $policy = New-TestPolicy -If @{ allOf = @(
                @{ field = 'type'; equals = 'Microsoft.Storage/storageAccounts' }
                @{ field = 'Microsoft.Storage/storageAccounts/allowBlobPublicAccess'; equals = $true }
            )
        }
        $result = Test-BylawCompliance -Policy $policy -Resource (New-TestAccount) -AliasCachePath $Cache
        $result.Result | Should -Be 'Inconclusive'
        $result.Applies | Should -BeTrue
        $result.Reason | Should -BeLike 'if.allOf`[1`]*allowBlobPublicAccess*'
    }

    It 'evaluates each resource piped to it, and the JSON of one' {
        $json = New-TestAccount -Tls 'TLS1_0' | ConvertTo-Json -Depth 5
        $results = (New-TestAccount), $json | Test-BylawCompliance -Policy (New-TestPolicy) -AliasCachePath $Cache
        $results.Result | Should -Be @('Compliant', 'NonCompliant')
    }

    It 'writes an error for a resource that isn''t one, and goes on' {
        $results = @('not json', 42, (New-TestAccount)) | Test-BylawCompliance -Policy (New-TestPolicy) -AliasCachePath $Cache -ErrorVariable problems -ErrorAction SilentlyContinue
        @($results).Count | Should -Be 1
        @($problems | Where-Object { $_ -is [System.Management.Automation.ErrorRecord] -and $_.FullyQualifiedErrorId -like 'BylawComplianceInvalidResource*' }).Count | Should -Be 2
    }

    It 'fails when there is no alias snapshot or paths file at -AliasCachePath' {
        { Test-BylawCompliance -Policy (New-TestPolicy) -Resource (New-TestAccount) -AliasCachePath (Join-Path $TestDrive 'nowhere/aliases.json') } | Should -Throw '*No alias snapshot or paths file*'
    }
}

Describe 'The policy Test-BylawCompliance takes' {
    It 'is read from <Form>' -ForEach @(
        @{ Form = 'JSON text' }
        @{ Form = 'a JSON file' }
        @{ Form = 'a Build-Bylaw -PassThru result' }
        @{ Form = 'a policy''s properties alone' }
    ) {
        $definition = New-TestPolicy
        $policy = switch ($Form) {
            'JSON text' { $definition | ConvertTo-Json -Depth 20 }
            'a JSON file' {
                $path = Join-Path $TestDrive 'storage-tls.json'
                $definition | ConvertTo-Json -Depth 20 | Set-Content -LiteralPath $path
                $path
            }
            'a Build-Bylaw -PassThru result' { [pscustomobject]@{ PSTypeName = 'Bylaw.BuildResult'; Kind = 'Policy'; Name = 'storage-tls'; Json = ($definition | ConvertTo-Json -Depth 20) } }
            'a policy''s properties alone' { $definition.properties }
        }
        (Test-BylawCompliance -Policy $policy -Resource (New-TestAccount -Tls 'TLS1_0') -AliasCachePath $Cache).Result | Should -Be 'NonCompliant'
    }

    It 'takes the one policy among a build''s results, and fails for several' {
        $json = New-TestPolicy | ConvertTo-Json -Depth 20
        $policy = [pscustomobject]@{ PSTypeName = 'Bylaw.BuildResult'; Kind = 'Policy'; Name = 'storage-tls'; Json = $json }
        $initiative = [pscustomobject]@{ PSTypeName = 'Bylaw.BuildResult'; Kind = 'Initiative'; Name = 'baseline'; Json = '{}' }
        (Test-BylawCompliance -Policy @($policy, $initiative) -Resource (New-TestAccount) -AliasCachePath $Cache).Result | Should -Be 'Compliant'
        { Test-BylawCompliance -Policy @($policy, $policy) -Resource (New-TestAccount) -AliasCachePath $Cache } | Should -Throw '*takes one policy, and 2 were given: storage-tls, storage-tls*'
    }

    It 'fails clearly for <Because>' -ForEach @(
        @{ Because = 'an initiative'; Policy = [pscustomobject]@{ PSTypeName = 'Bylaw.BuildResult'; Kind = 'Initiative'; Name = 'baseline'; Json = '{}' }; Message = '*baseline is an initiative*' }
        @{ Because = 'initiative JSON'; Policy = '{ "properties": { "policyDefinitions": [] } }'; Message = '*is an initiative*' }
        @{ Because = 'a Bylaw file'; Policy = './storage.bylaw.ps1'; Message = '*build it first*Build-Bylaw*-PassThru*' }
        @{ Because = 'a file that doesn''t exist'; Policy = './missing.json'; Message = '*neither policy JSON nor a file that exists*' }
        @{ Because = 'JSON that isn''t valid'; Policy = '{ "properties": '; Message = '*isn''t valid JSON*' }
        @{ Because = 'a definition with no rule'; Policy = @{ properties = @{ displayName = 'x' } }; Message = '*has no policyRule*' }
    ) {
        { Test-BylawCompliance -Policy $Policy -Resource (New-TestAccount) -AliasCachePath $Cache } | Should -Throw $Message
    }
}

Describe 'Whether a policy applies (Azure Policy applicability logic)' {
    It 'doesn''t apply to a resource of another type' {
        $result = Test-BylawCompliance -Policy (New-TestPolicy) -Resource (New-TestAccount -Type 'Microsoft.KeyVault/vaults') -AliasCachePath $Cache
        $result.Result | Should -Be 'NotApplicable'
        $result.Applies | Should -BeFalse
        $result.Trace.Count | Should -Be 1 -Because 'only the type condition decides it'
    }

    It 'takes conditions other than type, name and kind as true, or false when negated' {
        $if = @{ allOf = @(
                @{ field = 'type'; equals = 'Microsoft.Storage/storageAccounts' }
                @{ not = @{ field = 'Microsoft.Storage/storageAccounts/minimumTlsVersion'; equals = 'TLS1_2' } }
            )
        }
        $result = Test-BylawCompliance -Policy (New-TestPolicy -If $if) -Resource (New-TestAccount) -AliasCachePath $Cache
        $result.Applies | Should -BeTrue
        $result.Result | Should -Be 'Compliant'
    }

    It 'considers <Considered> when the if has <Kinds> conditions' -ForEach @(
        @{ Kinds = @('kind'); Considered = @() }
        @{ Kinds = @('name'); Considered = @() }
        @{ Kinds = @('type', 'kind'); Considered = @('type') }
        @{ Kinds = @('type', 'name'); Considered = @('type') }
        @{ Kinds = @('type', 'kind', 'other'); Considered = @('type', 'name', 'kind') }
        @{ Kinds = @('type'); Considered = @('type', 'name', 'kind') }
        @{ Kinds = @('other'); Considered = @('type', 'name', 'kind') }
    ) {
        $result = InModuleScope Bylaw -Parameters @{ Kinds = $Kinds } {
            param($Kinds)
            Get-BylawEvaluatorConsideredField -Kinds ([System.Collections.Generic.HashSet[string]]::new([string[]] $Kinds, [System.StringComparer]::OrdinalIgnoreCase))
        }
        @($result) | Should -Be $Considered
    }

    It 'applies a policy with only type and kind conditions to every kind of that type, as only type is considered' {
        $if = @{ allOf = @(
                @{ field = 'type'; equals = 'Microsoft.Storage/storageAccounts' }
                @{ field = 'kind'; equals = 'BlobStorage' }
            )
        }
        $result = Test-BylawCompliance -Policy (New-TestPolicy -If $if) -Resource (New-TestAccount -Kind 'StorageV2') -AliasCachePath $Cache
        $result.Applies | Should -BeTrue
        $result.Result | Should -Be 'Compliant'
    }

    It 'considers kind beside type and other conditions' {
        $if = @{ allOf = @(
                @{ field = 'type'; equals = 'Microsoft.Storage/storageAccounts' }
                @{ field = 'kind'; equals = 'BlobStorage' }
                @{ field = 'Microsoft.Storage/storageAccounts/minimumTlsVersion'; equals = 'TLS1_2' }
            )
        }
        (Test-BylawCompliance -Policy (New-TestPolicy -If $if) -Resource (New-TestAccount -Kind 'StorageV2') -AliasCachePath $Cache).Result | Should -Be 'NotApplicable'
    }
}

Describe 'The result for each effect' {
    It 'is NotApplicable for Disabled' {
        $result = Test-BylawCompliance -Policy (New-TestPolicy) -Resource (New-TestAccount -Tls 'TLS1_0') -Parameters @{ effect = 'Disabled' } -AliasCachePath $Cache
        $result.Result | Should -Be 'NotApplicable'
        $result.Applies | Should -BeFalse
    }

    It 'is NonCompliant for <Effect>, whose remediation would be triggered' -ForEach @(
        @{ Effect = 'Modify' }
        @{ Effect = 'Append' }
        @{ Effect = 'audit' }
    ) {
        $result = Test-BylawCompliance -Policy (New-TestPolicy -Effect $Effect) -Resource (New-TestAccount -Tls 'TLS1_0') -AliasCachePath $Cache
        $result.Result | Should -Be 'NonCompliant'
        $result.Effect | Should -BeIn 'Modify', 'Append', 'Audit'
    }

    It 'for AuditIfNotExists, is NotApplicable when the whole if is false, and Inconclusive when it is true' {
        $policy = New-TestPolicy -Then @{ effect = 'AuditIfNotExists'; details = @{ type = 'Microsoft.Insights/diagnosticSettings' } }
        (Test-BylawCompliance -Policy $policy -Resource (New-TestAccount) -AliasCachePath $Cache).Result | Should -Be 'NotApplicable'
        $result = Test-BylawCompliance -Policy $policy -Resource (New-TestAccount -Tls 'TLS1_0') -AliasCachePath $Cache
        $result.Result | Should -Be 'Inconclusive'
        $result.Applies | Should -BeTrue
        $result.Reason | Should -BeLike '*related resources*'
    }

    It 'is Inconclusive for <Effect>, with the reason' -ForEach @(
        @{ Effect = 'Manual'; Reason = '*attestation*' }
        @{ Effect = 'DenyAction'; Reason = '*delete requests*' }
        @{ Effect = 'Block'; Reason = "*'Block' isn't one Azure has*" }
        @{ Effect = "[parameters('missing')]"; Reason = "*effect couldn't be read*" }
    ) {
        $result = Test-BylawCompliance -Policy (New-TestPolicy -Effect $Effect) -Resource (New-TestAccount -Tls 'TLS1_0') -AliasCachePath $Cache
        $result.Result | Should -Be 'Inconclusive'
        $result.Reason | Should -BeLike $Reason
    }

    It 'is Inconclusive for a resource provider mode' {
        $result = Test-BylawCompliance -Policy (New-TestPolicy -Mode 'Microsoft.KeyVault.Data') -Resource (New-TestAccount) -AliasCachePath $Cache
        $result.Result | Should -Be 'Inconclusive'
        $result.Reason | Should -BeLike '*Microsoft.KeyVault.Data*'
    }
}

Describe 'The Pester assertions' {
    It 'are added to Pester when Bylaw is imported with Pester loaded' {
        $operators = @(Get-ShouldOperator | ForEach-Object Name)
        $operators | Should -Contain 'BeCompliantWith'
        $operators | Should -Contain 'ViolatePolicy'
        $operators | Should -Contain 'NotApplyTo'
    }

    It 'pass for the result each expects' {
        $policy = New-TestPolicy
        New-TestAccount | Should -BeCompliantWith $policy -AliasCachePath $Cache
        New-TestAccount -Tls 'TLS1_0' | Should -ViolatePolicy $policy -AliasCachePath $Cache
        New-TestAccount -Type 'Microsoft.KeyVault/vaults' | Should -NotApplyTo $policy -AliasCachePath $Cache
        New-TestAccount -Tls 'TLS1_0' | Should -Not -BeCompliantWith $policy -AliasCachePath $Cache
        New-TestAccount | Should -Not -NotApplyTo $policy -AliasCachePath $Cache
        New-TestAccount -Tls 'TLS1_0' | Should -BeCompliantWith $policy -Parameters @{ versions = @('TLS1_0') } -AliasCachePath $Cache
    }

    It 'fail with the result, the reason and the trace' {
        $policy = New-TestPolicy
        { New-TestAccount -Tls 'TLS1_0' | Should -BeCompliantWith $policy -AliasCachePath $Cache -Because 'it is a test' } |
            Should -Throw "*Expected 'st1' to comply with 'Storage accounts should use TLS 1.2', because it is a test, but it is NonCompliant.*Trace:*if.allOf``[1``]*read 'TLS1_0'*"
    }

    It 'fail for an Inconclusive result, with or without -Not, saying what couldn''t be evaluated' {
        $policy = New-TestPolicy -Effect 'Manual'
        { New-TestAccount -Tls 'TLS1_0' | Should -ViolatePolicy $policy -AliasCachePath $Cache } | Should -Throw "*couldn't decide*attestation*"
        { New-TestAccount -Tls 'TLS1_0' | Should -Not -ViolatePolicy $policy -AliasCachePath $Cache } | Should -Throw "*couldn't decide*"
    }
}
