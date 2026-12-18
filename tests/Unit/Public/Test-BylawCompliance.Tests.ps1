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
            'Microsoft.Storage/storageAccounts/blobServices' = @{
                'Microsoft.Storage/storageAccounts/blobServices/deleteRetentionPolicy.enabled' = 'properties.deleteRetentionPolicy.enabled'
            }
            'Microsoft.Insights/diagnosticSettings'          = @{
                'Microsoft.Insights/diagnosticSettings/workspaceId' = 'properties.workspaceId'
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

    function script:New-ExpiryPolicy {
        # A policy that audits a storage account whose expires tag is the literal.
        param([string] $Literal)
        @{
            name       = 'expiry'
            properties = @{
                mode       = 'Indexed'
                policyRule = @{
                    if   = @{ allOf = @(
                            @{ field = 'type'; equals = 'Microsoft.Storage/storageAccounts' }
                            @{ field = "tags['expires']"; equals = $Literal }
                        )
                    }
                    then = @{ effect = 'audit' }
                }
            }
        }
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

    It 'evaluates each resource of a list given to -Resource' {
        $bad = New-TestAccount -Tls 'TLS1_0'
        $bad.name = 'st2'
        $results = Test-BylawCompliance -Policy (New-TestPolicy) -Resource (New-TestAccount), $bad -AliasCachePath $Cache
        $results.Result | Should -Be @('Compliant', 'NonCompliant')
        $results.Resource | Should -Be @('st1', 'st2')
    }

    It 'refuses $null as a resource' {
        { Test-BylawCompliance -Policy (New-TestPolicy) -Resource $null -AliasCachePath $Cache -ErrorAction Stop } | Should -Throw
    }

    It 'writes an error for a resource that isn''t one, and goes on' {
        $results = @('not json', 42, (New-TestAccount)) | Test-BylawCompliance -Policy (New-TestPolicy) -AliasCachePath $Cache -ErrorVariable problems -ErrorAction SilentlyContinue
        @($results).Count | Should -Be 1
        @($problems | Where-Object { $_ -is [System.Management.Automation.ErrorRecord] -and $_.FullyQualifiedErrorId -like 'BylawComplianceInvalidResource*' }).Count | Should -Be 2
    }

    It 'reads a hashtable with a key named <Name>, which PowerShell would read in place of its .<Name>' -ForEach @(
        @{ Name = 'keys' }
        @{ Name = 'values' }
        @{ Name = 'count' }
    ) {
        # A Key Vault access policy's permissions have keys, secrets and certificates.
        $permissions = @{ $Name = @('get'); secrets = @('get', 'purge') }
        $if = @{ allOf = @(
                @{ field = 'type'; equals = 'Microsoft.Storage/storageAccounts' }
                @{ value = "[field('Microsoft.Storage/storageAccounts/minimumTlsVersion').secrets[1]]"; equals = 'purge' }
            )
        }
        $account = New-TestAccount
        $account.properties.minimumTlsVersion = $permissions
        (Test-BylawCompliance -Policy (New-TestPolicy -If $if) -Resource $account -AliasCachePath $Cache).Result | Should -Be 'NonCompliant'
        $parameters = @{ effect = 'Audit'; $Name = 'x' }
        $policy = New-TestPolicy
        $policy.properties.parameters[$Name] = @{ type = 'String'; defaultValue = 'y' }
        (Test-BylawCompliance -Policy $policy -Resource (New-TestAccount -Tls 'TLS1_0') -Parameters $parameters -AliasCachePath $Cache).Result | Should -Be 'NonCompliant'
    }

    It 'fails when there is no alias snapshot or paths file at -AliasCachePath' {
        { Test-BylawCompliance -Policy (New-TestPolicy) -Resource (New-TestAccount) -AliasCachePath (Join-Path $TestDrive 'nowhere/aliases.json') } | Should -Throw '*No alias snapshot or paths file*'
    }
}

Describe 'The alias snapshot Test-BylawCompliance reads, without -AliasCachePath' {
    BeforeAll {
        function script:New-TestSnapshot {
            # A snapshot, and paths beside it that put minimumTlsVersion where only they would look,
            # so a result shows which paths were read.
            param([string] $Path, [string] $TlsPath)
            $null = New-Item -ItemType Directory -Path (Split-Path $Path) -Force
            @{ schemaVersion = 1; generatedAt = '2026-12-08T00:00:00Z'; types = @{} } | ConvertTo-Json | Set-Content -LiteralPath $Path -Encoding utf8NoBOM
            @{
                schemaVersion = 1
                generatedAt   = '2026-12-08T00:00:00Z'
                types         = @{ 'Microsoft.Storage/storageAccounts' = @{ 'Microsoft.Storage/storageAccounts/minimumTlsVersion' = $TlsPath } }
            } | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath ($Path -replace '\.json$', '.paths.json') -Encoding utf8NoBOM
        }

        $script:Project = Join-Path $TestDrive 'project'
        $null = New-Item -ItemType Directory -Path (Join-Path $Project '.git'), (Join-Path $Project 'policies/out'), (Join-Path $Project 'tests') -Force
        New-TestSnapshot -Path (Join-Path $Project 'data/aliases.json') -TlsPath 'properties.projectTls'
        '{ "aliasCache": "./data/aliases.json" }' | Set-Content -LiteralPath (Join-Path $Project 'bylaw.json')
        $script:PolicyFile = Join-Path $Project 'policies/out/storage-tls.json'
        New-TestPolicy | ConvertTo-Json -Depth 20 | Set-Content -LiteralPath $PolicyFile

        # Read from properties.projectTls only with the project's paths.
        $script:Account = @{ type = 'Microsoft.Storage/storageAccounts'; name = 'st1'; properties = @{ projectTls = 'TLS1_0'; userTls = 'TLS1_0' } }
        $script:NoUserCache = Join-Path $TestDrive 'nobody/.bylaw/aliases.json'
    }

    BeforeEach {
        Mock Get-BylawUserAliasCachePath -ModuleName Bylaw { $NoUserCache }
    }

    It 'is aliasCache in the bylaw.json above a policy file' {
        (Test-BylawCompliance -Policy $PolicyFile -Resource $Account).Result | Should -Be 'NonCompliant'
        (Test-BylawCompliance -Policy (Get-Item -LiteralPath $PolicyFile) -Resource $Account).Result | Should -Be 'NonCompliant'
    }

    It 'is aliasCache in the bylaw.json above the .bylaw.ps1 file a build result came from' {
        $built = [pscustomobject]@{
            PSTypeName = 'Bylaw.BuildResult'; Kind = 'Policy'; Name = 'storage-tls'
            SourceFile = Join-Path $Project 'policies/storage-tls.bylaw.ps1'; Json = Get-Content -LiteralPath $PolicyFile -Raw
        }
        (Test-BylawCompliance -Policy $built -Resource $Account).Result | Should -Be 'NonCompliant'
        $Account | Should -ViolatePolicy $built
    }

    It 'is aliasCache in the bylaw.json above the current folder, for a policy given as a hashtable' {
        Push-Location -LiteralPath (Join-Path $Project 'tests')
        try {
            (Test-BylawCompliance -Policy (New-TestPolicy) -Resource $Account).Result | Should -Be 'NonCompliant'
        }
        finally {
            Pop-Location
        }
    }

    It 'is the user cache, when there is no bylaw.json' {
        $user = Join-Path $TestDrive 'user/.bylaw/aliases.json'
        New-TestSnapshot -Path $user -TlsPath 'properties.userTls'
        Mock Get-BylawUserAliasCachePath -ModuleName Bylaw { $user }
        Push-Location -LiteralPath $TestDrive
        try {
            (Test-BylawCompliance -Policy (New-TestPolicy) -Resource $Account).Result | Should -Be 'NonCompliant'
        }
        finally {
            Pop-Location
        }
    }

    It 'is -AliasCachePath when it is given, over bylaw.json' {
        # The paths beside $Cache read properties.minimumTlsVersion, which $Account hasn't got.
        (Test-BylawCompliance -Policy $PolicyFile -Resource $Account -AliasCachePath $Cache).Trace[1].Value | Should -Be 'missing'
    }

    It 'fails, naming bylaw.json, when its aliasCache isn''t there' {
        $broken = Join-Path $TestDrive 'broken'
        $null = New-Item -ItemType Directory -Path (Join-Path $broken '.git') -Force
        '{ "aliasCache": "./missing.json" }' | Set-Content -LiteralPath (Join-Path $broken 'bylaw.json')
        $file = Join-Path $broken 'policy.json'
        New-TestPolicy | ConvertTo-Json -Depth 20 | Set-Content -LiteralPath $file
        { Test-BylawCompliance -Policy $file -Resource $Account } | Should -Throw "*BYL2010*missing.json*aliasCache*$([WildcardPattern]::Escape((Join-Path $broken 'bylaw.json')))*"
    }

    It 'fails when bylaw.json has an error' {
        $broken = Join-Path $TestDrive 'typo'
        $null = New-Item -ItemType Directory -Path (Join-Path $broken '.git') -Force
        '{ "aliasCach": "./aliases.json" }' | Set-Content -LiteralPath (Join-Path $broken 'bylaw.json')
        $file = Join-Path $broken 'policy.json'
        New-TestPolicy | ConvertTo-Json -Depth 20 | Set-Content -LiteralPath $file
        { Test-BylawCompliance -Policy $file -Resource $Account } | Should -Throw "*BYL5002*aliasCach*"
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

Describe 'JSON text that looks like a date' {
    # ConvertFrom-Json reads a string such as '2026-01-01T00:00:00.000Z' as a DateTime, until
    # PowerShell 7.5 lets it be told not to, and the evaluator then wrote that as another string,
    # '2026-01-01T00:00:00Z'. A policy or resource given as JSON text compared a value other than
    # the one written in it: an equal pair of tags was told apart, and two spellings of one instant
    # were taken to be the same.
    It 'reads <Literal> in a policy from <Form> as written, so a tag of <Tag> is <Expected>' -ForEach @(
        foreach ($form in 'JSON text', 'a JSON file', 'a Build-Bylaw -PassThru result') {
            @{ Form = $form; Literal = '2026-01-01T00:00:00.000Z'; Tag = '2026-01-01T00:00:00.000Z'; Expected = 'NonCompliant' }
            @{ Form = $form; Literal = '2026-01-01T00:00:00.000Z'; Tag = '2026-01-01T00:00:00Z'; Expected = 'Compliant' }
            @{ Form = $form; Literal = '2026-01-01T00:00:00Z'; Tag = '2026-01-01T00:00:00.000Z'; Expected = 'Compliant' }
            @{ Form = $form; Literal = '2026-06-01T10:30:00+01:00'; Tag = '2026-06-01T10:30:00+01:00'; Expected = 'NonCompliant' }
            @{ Form = $form; Literal = '2026-06-01T10:30:00+01:00'; Tag = '2026-06-01T09:30:00Z'; Expected = 'Compliant' }
            @{ Form = $form; Literal = '2026-06-01T10:30:00'; Tag = '2026-06-01T10:30:00'; Expected = 'NonCompliant' }
            @{ Form = $form; Literal = '2026-06-01T10:30:00.1234567Z'; Tag = '2026-06-01T10:30:00.1234567Z'; Expected = 'NonCompliant' }
        }
    ) {
        $definition = New-ExpiryPolicy -Literal $Literal
        $json = $definition | ConvertTo-Json -Depth 20
        $policy = switch ($Form) {
            'JSON text' { $json }
            'a JSON file' {
                $path = Join-Path $TestDrive "expiry-$([guid]::NewGuid().ToString('n')).json"
                Set-Content -LiteralPath $path -Value $json -Encoding utf8NoBOM
                $path
            }
            'a Build-Bylaw -PassThru result' { [pscustomobject]@{ PSTypeName = 'Bylaw.BuildResult'; Kind = 'Policy'; Name = 'expiry'; Json = $json; SourceFile = (Join-Path $TestDrive 'expiry.bylaw.ps1') } }
        }
        $account = @{ type = 'Microsoft.Storage/storageAccounts'; name = 'st1'; tags = @{ expires = $Tag } }

        $asHashtable = Test-BylawCompliance -Policy $definition -Resource $account -AliasCachePath $Cache
        $asHashtable.Result | Should -Be $Expected -Because 'a hashtable is the policy as it was written'
        (Test-BylawCompliance -Policy $policy -Resource $account -AliasCachePath $Cache).Result | Should -Be $asHashtable.Result
    }

    It 'reads a tag of <Tag> in a resource from JSON text as written, so it is <Expected> against <Literal>' -ForEach @(
        @{ Literal = '2026-01-01T00:00:00.000Z'; Tag = '2026-01-01T00:00:00.000Z'; Expected = 'NonCompliant' }
        @{ Literal = '2026-01-01T00:00:00.000Z'; Tag = '2026-01-01T00:00:00Z'; Expected = 'Compliant' }
        @{ Literal = '2026-06-01T10:30:00+01:00'; Tag = '2026-06-01T10:30:00+01:00'; Expected = 'NonCompliant' }
        @{ Literal = '2026-06-01T10:30:00+01:00'; Tag = '2026-06-01T09:30:00Z'; Expected = 'Compliant' }
    ) {
        $account = @{ type = 'Microsoft.Storage/storageAccounts'; name = 'st1'; tags = @{ expires = $Tag } }
        $policy = New-ExpiryPolicy -Literal $Literal
        (Test-BylawCompliance -Policy $policy -Resource $account -AliasCachePath $Cache).Result | Should -Be $Expected
        (Test-BylawCompliance -Policy $policy -Resource ($account | ConvertTo-Json -Depth 20) -AliasCachePath $Cache).Result | Should -Be $Expected
    }

    It 'still reads policy JSON with comments, as ConvertFrom-Json did' {
        $json = (New-TestPolicy | ConvertTo-Json -Depth 20).Insert(1, " /* a comment */ // and another`n")
        (Test-BylawCompliance -Policy $json -Resource (New-TestAccount -Tls 'TLS1_0') -AliasCachePath $Cache).Result | Should -Be 'NonCompliant'
    }

    It 'says what is wrong with JSON that isn''t valid, as the parser does, in a <Parameter>' -ForEach @(
        @{ Parameter = 'policy'; Message = "-Policy isn't valid JSON: *" }
        @{ Parameter = 'resource'; Message = "-Resource isn't valid JSON: *" }
    ) {
        $thrown = try {
            if ($Parameter -eq 'policy') { Test-BylawCompliance -Policy '{ "properties": ' -Resource (New-TestAccount) -AliasCachePath $Cache -ErrorAction Stop }
            else { Test-BylawCompliance -Policy (New-TestPolicy) -Resource '{ "type": ' -AliasCachePath $Cache -ErrorAction Stop }
        }
        catch { $_ }
        $thrown.Exception.Message | Should -BeLike $Message
        $thrown.Exception.Message | Should -Not -BeLike '*Exception calling*' -Because 'it is the parser''s message, not the wrapper PowerShell puts around it'
    }

    It 'says blank text isn''t a resource or a policy, as it did' {
        { Test-BylawCompliance -Policy (New-TestPolicy) -Resource '  ' -AliasCachePath $Cache -ErrorAction Stop } | Should -Throw '*must be a resource*'
        $path = Join-Path $TestDrive 'blank.json'
        Set-Content -LiteralPath $path -Value '   '
        { Test-BylawCompliance -Policy $path -Resource (New-TestAccount) -AliasCachePath $Cache -ErrorAction Stop } | Should -Throw '*must be a policy definition*'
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

    It 'for DenyAction, is NonCompliant when the if is true, as Azure would deny deleting it, and Compliant when it is false' {
        $policy = New-TestPolicy -Then @{ effect = 'DenyAction'; details = @{ actionNames = @('delete') } }
        $result = Test-BylawCompliance -Policy $policy -Resource (New-TestAccount -Tls 'TLS1_0') -AliasCachePath $Cache
        $result.Result | Should -Be 'NonCompliant'
        $result.Effect | Should -Be 'DenyAction'
        $result.Reason | Should -BeLike '*denies a request to delete it*'
        (Test-BylawCompliance -Policy $policy -Resource (New-TestAccount) -AliasCachePath $Cache).Result | Should -Be 'Compliant'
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

    It 'fail with the result, the reason, the rule and the trace' {
        $policy = New-TestPolicy
        { New-TestAccount -Tls 'TLS1_0' | Should -BeCompliantWith $policy -AliasCachePath $Cache -Because 'it is a test' } |
            Should -Throw "*Expected 'st1' to comply with 'Storage accounts should use TLS 1.2', because it is a test, but it is NonCompliant.*Rule:*  If all of these are true:*then Deny (the effect parameter).*Trace:*if.allOf``[1``]*read 'TLS1_0'*"
    }

    It 'check every resource piped to them, and report the first that fails' {
        $policy = New-TestPolicy
        $bad = New-TestAccount -Tls 'TLS1_0'
        $bad.name = 'st2'
        (New-TestAccount), (New-TestAccount) | Should -BeCompliantWith $policy -AliasCachePath $Cache
        $bad, $bad | Should -Not -BeCompliantWith $policy -AliasCachePath $Cache
        { (New-TestAccount), $bad | Should -BeCompliantWith $policy -AliasCachePath $Cache } | Should -Throw "*Expected 'st2' to comply*"
    }

    It 'fail for an Inconclusive result, with or without -Not, saying what couldn''t be evaluated' {
        $policy = New-TestPolicy -Effect 'Manual'
        { New-TestAccount -Tls 'TLS1_0' | Should -ViolatePolicy $policy -AliasCachePath $Cache } | Should -Throw "*couldn't decide*attestation*"
        { New-TestAccount -Tls 'TLS1_0' | Should -Not -ViolatePolicy $policy -AliasCachePath $Cache } | Should -Throw "*couldn't decide*"
    }
}

Describe 'The request a resource is made in (-RequestContext, ADR-0044)' {
    BeforeAll {
        # Only approved apps: the shape Caller AppId compiles to.
        $script:AppPolicy = New-TestPolicy -If @{ allOf = @(
                @{ value = "[contains(requestContext().identity, 'idtyp')]"; equals = $true }
                @{ value = "[tryGet(requestContext().identity, 'idtyp')]"; equals = 'app' }
                @{ value = "[tryGet(requestContext().identity, 'appid')]"; notIn = @('good') }
            )
        }
    }

    It 'reads the identity and address it is given' {
        $result = Test-BylawCompliance -Policy $AppPolicy -Resource (New-TestAccount) -RequestContext @{ identity = @{ idtyp = 'app'; appid = 'bad' } } -AliasCachePath $Cache
        $result.Result | Should -Be 'NonCompliant'
        (Test-BylawCompliance -Policy $AppPolicy -Resource (New-TestAccount) -RequestContext @{ identity = @{ idtyp = 'app'; appid = 'good' } } -AliasCachePath $Cache).Result | Should -Be 'Compliant'
        (Test-BylawCompliance -Policy $AppPolicy -Resource (New-TestAccount) -RequestContext @{ identity = @{ idtyp = 'user' } } -AliasCachePath $Cache).Result | Should -Be 'Compliant'
    }

    It 'takes the request as an object, such as JSON read with ConvertFrom-Json' {
        $request = '{ "identity": { "idtyp": "app", "appid": "bad" } }' | ConvertFrom-Json
        (Test-BylawCompliance -Policy $AppPolicy -Resource (New-TestAccount) -RequestContext $request -AliasCachePath $Cache).Result | Should -Be 'NonCompliant'
    }

    It 'is Inconclusive without -RequestContext, naming the parameter' {
        $result = Test-BylawCompliance -Policy $AppPolicy -Resource (New-TestAccount) -AliasCachePath $Cache
        $result.Result | Should -Be 'Inconclusive'
        $result.Reason | Should -BeLike '*-RequestContext*'
    }

    It 'is Inconclusive for a claim read with tryGet that the identity lacks, as Azure fails the evaluation' {
        $result = Test-BylawCompliance -Policy $AppPolicy -Resource (New-TestAccount) -RequestContext @{ identity = @{ idtyp = 'app' } } -AliasCachePath $Cache
        $result.Result | Should -Be 'Inconclusive'
        $result.Reason | Should -BeLike "*'appid'*Guard it with contains(*"
    }

    It 'is passed on by the Pester assertions' {
        $app = @{ identity = @{ idtyp = 'app'; appid = 'bad' } }
        New-TestAccount | Should -ViolatePolicy $AppPolicy -RequestContext $app -AliasCachePath $Cache
        New-TestAccount | Should -BeCompliantWith $AppPolicy -RequestContext @{ identity = @{ idtyp = 'user' } } -AliasCachePath $Cache
        { New-TestAccount | Should -BeCompliantWith $AppPolicy -AliasCachePath $Cache } | Should -Throw '*-RequestContext*'
    }
}

Describe 'Existence conditions (-Related)' {
    BeforeAll {
        $script:Account = @{
            type = 'Microsoft.Storage/storageAccounts'; name = 'st1'; location = 'westeurope'
            id = '/subscriptions/0000/resourceGroups/rg/providers/Microsoft.Storage/storageAccounts/st1'; properties = @{ minimumTlsVersion = 'TLS1_2' }
        }
        $script:Law = '/subscriptions/0000/resourceGroups/rg/providers/Microsoft.OperationalInsights/workspaces/law'

        function script:New-TestExistencePolicy {
            # A storage account's related resources: diagnostic settings to a workspace, by default.
            param([string] $Effect = 'AuditIfNotExists', [hashtable] $Details)
            if (-not $Details) {
                $Details = @{
                    type               = 'Microsoft.Insights/diagnosticSettings'
                    existenceCondition = @{ field = 'Microsoft.Insights/diagnosticSettings/workspaceId'; equals = $Law }
                }
            }
            New-TestPolicy -If @{ field = 'type'; equals = 'Microsoft.Storage/storageAccounts' } -Then @{ effect = $Effect; details = $Details }
        }

        function script:New-TestSetting {
            param([string] $On = $Account.id, [string] $Workspace = $Law, [string] $Location = 'westeurope')
            @{ type = 'Microsoft.Insights/diagnosticSettings'; name = 'to-law'; location = $Location; id = "$On/providers/Microsoft.Insights/diagnosticSettings/to-law"; properties = @{ workspaceId = $Workspace } }
        }

        function script:Get-TestExistence {
            param([hashtable] $Policy, [object[]] $Related)
            Test-BylawCompliance -Policy $Policy -Resource $Account -Related $Related -AliasCachePath $Cache
        }
    }

    It 'is Inconclusive without -Related, saying to give it' {
        $result = Test-BylawCompliance -Policy (New-TestExistencePolicy) -Resource $Account -AliasCachePath $Cache
        $result.Result | Should -Be 'Inconclusive'
        $result.Reason | Should -BeLike '*-Related*-Related @()*'
    }

    It 'is NonCompliant for -Related @(), as no related resource exists' {
        $result = Get-TestExistence -Policy (New-TestExistencePolicy) -Related @()
        $result.Result | Should -Be 'NonCompliant'
        $result.Reason | Should -BeLike 'No related Microsoft.Insights/diagnosticSettings was given.*reports the resource as non-compliant*'
    }

    It 'is Compliant when a related resource satisfies the existence condition, and says what DeployIfNotExists would do when none does' {
        (Get-TestExistence -Policy (New-TestExistencePolicy) -Related (New-TestSetting)).Result | Should -Be 'Compliant'
        $result = Get-TestExistence -Policy (New-TestExistencePolicy -Effect 'DeployIfNotExists') -Related (New-TestSetting -Workspace 'elsewhere')
        $result.Result | Should -Be 'NonCompliant'
        $result.Reason | Should -BeLike '*satisfies the existence condition*deploy*'
    }

    It 'needs only one related resource to satisfy it' {
        (Get-TestExistence -Policy (New-TestExistencePolicy) -Related (New-TestSetting -Workspace 'elsewhere'), (New-TestSetting)).Result | Should -Be 'Compliant'
    }

    It 'is satisfied by any related resource of the type, without an existence condition' {
        $policy = New-TestExistencePolicy -Details @{ type = 'Microsoft.Insights/diagnosticSettings' }
        (Get-TestExistence -Policy $policy -Related (New-TestSetting -Workspace 'elsewhere')).Result | Should -Be 'Compliant'
        (Get-TestExistence -Policy $policy -Related @{ type = 'Microsoft.Network/privateEndpoints'; name = 'pe' }).Result | Should -Be 'NonCompliant'
    }

    It 'reads the related resource in field conditions, and the resource the if matched with field()' {
        $policy = New-TestExistencePolicy -Details @{ type = 'Microsoft.Insights/diagnosticSettings'; existenceCondition = @{ field = 'location'; equals = "[field('location')]" } }
        (Get-TestExistence -Policy $policy -Related (New-TestSetting)).Result | Should -Be 'Compliant'
        (Get-TestExistence -Policy $policy -Related (New-TestSetting -Location 'northeurope')).Result | Should -Be 'NonCompliant'
    }

    It 'leaves out an extension resource of another resource, saying why in the trace' {
        $result = Get-TestExistence -Policy (New-TestExistencePolicy) -Related (New-TestSetting -On '/subscriptions/0000/resourceGroups/rg/providers/Microsoft.Storage/storageAccounts/st2')
        $result.Result | Should -Be 'NonCompliant'
        $entry = @($result.Trace | Where-Object Path -EQ 'then.details.related[0]')[0]
        $entry.State | Should -Be 'False'
        $entry.Reason | Should -Be 'It belongs to another resource.'
    }

    It 'looks in the resource group, resourceGroupName''s or the subscription: <Because>' -ForEach @(
        @{ Because = 'the same group'; Group = 'rg'; Extra = @{}; Expected = 'Compliant' }
        @{ Because = 'another group'; Group = 'rg2'; Extra = @{}; Expected = 'NonCompliant' }
        @{ Because = 'resourceGroupName''s group'; Group = 'rg2'; Extra = @{ resourceGroupName = 'rg2' }; Expected = 'Compliant' }
        @{ Because = 'the subscription, with an existenceScope of Subscription'; Group = 'rg2'; Extra = @{ existenceScope = 'Subscription' }; Expected = 'Compliant' }
        @{ Because = 'never another subscription'; Group = 'rg'; Subscription = '1111'; Extra = @{ existenceScope = 'Subscription' }; Expected = 'NonCompliant' }
    ) {
        $details = @{ type = 'Microsoft.Network/privateEndpoints' } + $Extra
        $subscription = if ($_.ContainsKey('Subscription')) { $_.Subscription } else { '0000' }
        $endpoint = @{ type = 'Microsoft.Network/privateEndpoints'; name = 'pe'; id = "/subscriptions/$subscription/resourceGroups/$Group/providers/Microsoft.Network/privateEndpoints/pe" }
        (Get-TestExistence -Policy (New-TestExistencePolicy -Details $details) -Related $endpoint).Result | Should -Be $Expected
    }

    It 'takes a related resource without an id to be where Azure would look' {
        (Get-TestExistence -Policy (New-TestExistencePolicy -Details @{ type = 'Microsoft.Network/privateEndpoints' }) -Related @{ type = 'Microsoft.Network/privateEndpoints'; name = 'pe' }).Result | Should -Be 'Compliant'
    }

    It 'looks for a child type under the resource, by name: <Because>' -ForEach @(
        @{ Because = 'its own'; Parent = 'st1'; Name = 'default'; Pattern = 'default'; Expected = 'Compliant' }
        @{ Because = 'another account''s'; Parent = 'st2'; Name = 'default'; Pattern = 'default'; Expected = 'NonCompliant' }
        @{ Because = 'another name'; Parent = 'st1'; Name = 'other'; Pattern = 'default'; Expected = 'NonCompliant' }
        @{ Because = 'a name with its parent''s'; Parent = 'st1'; Name = 'default'; Pattern = 'st1/default'; Expected = 'Compliant' }
        @{ Because = 'any name, for ?'; Parent = 'st1'; Name = 'other'; Pattern = '?'; Expected = 'Compliant' }
    ) {
        $details = @{
            type               = 'Microsoft.Storage/storageAccounts/blobServices'
            name               = $Pattern
            existenceCondition = @{ field = 'Microsoft.Storage/storageAccounts/blobServices/deleteRetentionPolicy.enabled'; equals = $true }
        }
        $service = @{
            type = 'Microsoft.Storage/storageAccounts/blobServices'; name = $Name
            id = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.Storage/storageAccounts/$Parent/blobServices/$Name"
            properties = @{ deleteRetentionPolicy = @{ enabled = $true } }
        }
        (Get-TestExistence -Policy (New-TestExistencePolicy -Details $details) -Related $service).Result | Should -Be $Expected
    }

    It 'is Inconclusive when a related resource can''t be evaluated and none satisfies it, and Compliant when another does' {
        $policy = New-TestExistencePolicy -Details @{ type = 'Microsoft.Insights/diagnosticSettings'; existenceCondition = @{ field = 'Microsoft.Insights/diagnosticSettings/misspelt'; equals = 'x' } }
        $result = Get-TestExistence -Policy $policy -Related (New-TestSetting)
        $result.Result | Should -Be 'Inconclusive'
        $result.Reason | Should -BeLike '*existenceCondition*misspelt*'
        $either = New-TestExistencePolicy -Details @{ type = 'Microsoft.Insights/diagnosticSettings'; existenceCondition = @{ anyOf = @(
                    @{ field = 'Microsoft.Insights/diagnosticSettings/workspaceId'; equals = $Law }
                    @{ field = 'Microsoft.Insights/diagnosticSettings/misspelt'; equals = 'x' }
                )
            }
        }
        (Get-TestExistence -Policy $either -Related (New-TestSetting -Workspace 'elsewhere'), (New-TestSetting)).Result | Should -Be 'Compliant'
    }

    It 'is taken by the Pester assertions' {
        $Account | Should -ViolatePolicy (New-TestExistencePolicy) -Related @() -AliasCachePath $Cache
        $Account | Should -BeCompliantWith (New-TestExistencePolicy) -Related (New-TestSetting) -AliasCachePath $Cache
    }
}

Describe 'Resources as Az commands return them' {
    BeforeAll {
        # Stand-ins for Az's typed objects: Get-AzResource's PSResource has ARM's names, as Type, Id
        # and Properties; older versions' has ResourceType and ResourceId; Get-AzStorageAccount's
        # PSStorageAccount has names of its own, and a Context with the account's credentials.
        if (-not ('BylawTest.PSResource' -as [type])) {
            Add-Type -TypeDefinition @"
namespace BylawTest {
    public class Identity { public string Type { get; set; } }
    public class PSResource {
        public string Id { get; set; }
        public string Name { get; set; }
        public string Type { get; set; }
        public string Location { get; set; }
        public System.Collections.Generic.IDictionary<string, string> Tags { get; set; }
        public Identity Identity { get; set; }
        public object Properties { get; set; }
    }
    public class OldPSResource {
        public string ResourceId { get; set; }
        public string Name { get; set; }
        public string ResourceType { get; set; }
        public System.Collections.IDictionary Properties { get; set; }
    }
    public class Context { public Context Self { get { return this; } } public string Key { get { throw new System.InvalidOperationException("read"); } } }
    public class PSStorageAccount {
        public string Id { get; set; }
        public string StorageAccountName { get; set; }
        public string MinimumTlsVersion { get; set; }
        public Context Context { get { throw new System.InvalidOperationException("Context was read"); } }
    }
}
"@
        }
        $script:Id = '/subscriptions/0000/resourceGroups/rg/providers/Microsoft.Storage/storageAccounts/st1'
    }

    It 'evaluates Get-AzResource -ExpandProperties''s objects, with their tags and identity' {
        $resource = [BylawTest.PSResource]@{ Id = $Id; Name = 'st1'; Type = 'Microsoft.Storage/storageAccounts'; Location = 'westeurope' }
        $resource.Tags = [System.Collections.Generic.Dictionary[string, string]]::new()
        $resource.Tags['env'] = 'prod'
        $resource.Identity = [BylawTest.Identity]@{ Type = 'SystemAssigned' }
        $resource.Properties = [pscustomobject]@{ minimumTlsVersion = 'TLS1_0' }
        $policy = New-TestPolicy -If @{ allOf = @(
                @{ field = 'type'; equals = 'Microsoft.Storage/storageAccounts' }
                @{ field = 'Microsoft.Storage/storageAccounts/minimumTlsVersion'; equals = 'TLS1_0' }
                @{ field = 'tags.env'; equals = 'prod' }
                @{ field = 'identity.type'; equals = 'SystemAssigned' }
            )
        }
        (Test-BylawCompliance -Policy $policy -Resource $resource -AliasCachePath $Cache).Result | Should -Be 'NonCompliant'
    }

    It 'reads ResourceType and ResourceId as type and id' {
        $resource = [BylawTest.OldPSResource]@{ ResourceId = $Id; Name = 'st1'; ResourceType = 'Microsoft.Storage/storageAccounts'; Properties = @{ minimumTlsVersion = 'TLS1_0' } }
        $result = Test-BylawCompliance -Policy (New-TestPolicy) -Resource $resource -AliasCachePath $Cache
        $result.Result | Should -Be 'NonCompliant'
    }

    It 'warns when Get-AzResource''s object has no properties, without -ExpandProperties' {
        $resource = [BylawTest.PSResource]@{ Id = $Id; Name = 'st1'; Type = 'Microsoft.Storage/storageAccounts' }
        $null = Test-BylawCompliance -Policy (New-TestPolicy) -Resource $resource -AliasCachePath $Cache -WarningVariable warnings -WarningAction SilentlyContinue
        "$warnings" | Should -BeLike "*'st1', has no properties*-ExpandProperties*"
    }

    It 'refuses an object with names of its own, such as Get-AzStorageAccount''s, without reading its properties' {
        $account = [BylawTest.PSStorageAccount]@{ Id = $Id; StorageAccountName = 'st1'; MinimumTlsVersion = 'TLS1_0' }
        $results = Test-BylawCompliance -Policy (New-TestPolicy) -Resource $account -AliasCachePath $Cache -ErrorVariable problems -ErrorAction SilentlyContinue
        $results | Should -BeNullOrEmpty
        "$($problems[0])" | Should -BeLike '-Resource is a PSStorageAccount, which isn''t in the shape Azure Resource Manager returns*Get-AzResource -ResourceId <its Id> -ExpandProperties*'
        { Test-BylawCompliance -Policy (New-TestPolicy) -Resource (New-TestAccount) -Related $account -AliasCachePath $Cache } | Should -Throw '-Related is a PSStorageAccount*'
    }

    It 'reads an object whose properties lead back to it no deeper than 64 levels' {
        $value = InModuleScope Bylaw { ConvertTo-BylawEvaluatorValue -InputObject @{ context = [BylawTest.Context]::new() } }
        $level = $value['context']
        for ($depth = 0; $level -is [System.Collections.IDictionary] -and $level.ContainsKey('Self'); $depth++) { $level = $level['Self'] }
        $depth | Should -BeLessOrEqual 64
    }

    It 'fails for a resource without a type' {
        $results = Test-BylawCompliance -Policy (New-TestPolicy) -Resource @{ name = 'st1' } -AliasCachePath $Cache -ErrorVariable problems -ErrorAction SilentlyContinue
        $results | Should -BeNullOrEmpty
        "$($problems[0])" | Should -BeLike '-Resource has no type*'
    }
}
Describe 'The rule in plain English (Summary)' {
    BeforeAll {
        function script:Get-TestSummary {
            # The Summary of a policy with this if and then, on any resource.
            param([object] $If, [hashtable] $Then = @{ effect = 'Audit' }, [hashtable] $Parameters)
            $splat = @{ Policy = (New-TestPolicy -If $If -Then $Then); Resource = (New-TestAccount); AliasCachePath = $Cache }
            if ($Parameters) { $splat.Parameters = $Parameters }
            (Test-BylawCompliance @splat).Summary -split '\r?\n'
        }
    }

    It 'outlines the if, with the values used for its parameters, then the effect' {
        Get-TestSummary -Then @{ effect = "[parameters('effect')]" } | Should -Be @(
            'If all of these are true:'
            "  - type is 'Microsoft.Storage/storageAccounts'"
            '  - Microsoft.Storage/storageAccounts/minimumTlsVersion is none of the versions parameter (["TLS1_2","TLS1_3"])'
            'then Deny (the effect parameter).'
        )
    }

    It 'uses the parameter values given, over their defaults' {
        $summary = Get-TestSummary -Then @{ effect = "[parameters('effect')]" } -Parameters @{ effect = 'Audit'; versions = @('TLS1_3') }
        $summary[2] | Should -BeLike '*the versions parameter (`["TLS1_3"`])'
        $summary[3] | Should -Be 'then Audit (the effect parameter).'
    }

    It 'reads a single condition on one line, and an effect written out by its name' {
        Get-TestSummary -If @{ field = 'location'; notLike = 'uk*' } -Then @{ effect = 'deny' } | Should -Be @(
            "If location isn't like 'uk*'"
            'then Deny.'
        )
    }

    It 'nests anyOf in allOf, and reads not around one condition as its complement' {
        $if = @{ allOf = @(
                @{ not = @{ field = 'tags[env]'; exists = 'true' } }
                @{ anyOf = @(
                        @{ not = @{ field = 'Microsoft.Storage/storageAccounts/minimumTlsVersion'; greaterOrEquals = 'TLS1_2' } }
                        @{ value = '[resourceGroup().name]'; matchInsensitively = 'rg-##' }
                    )
                }
            )
        }
        Get-TestSummary -If $if | Should -Be @(
            'If all of these are true:'
            "  - tags[env] doesn't exist"
            '  - any of these are true:'
            "    - Microsoft.Storage/storageAccounts/minimumTlsVersion is less than 'TLS1_2'"
            "    - the value [resourceGroup().name] matches, in any case, 'rg-##'"
            'then Audit.'
        )
    }

    It 'reads not around a group as none of, or not all of' {
        $none = Get-TestSummary -If @{ not = @{ anyOf = @(@{ field = 'location'; equals = 'uksouth' }, @{ field = 'location'; equals = 'ukwest' }) } }
        $none[0] | Should -Be 'If none of these are true:'
        $notAll = Get-TestSummary -If @{ not = @{ allOf = @(@{ field = 'location'; equals = 'uksouth' }, @{ field = 'kind'; equals = 'BlobStorage' }) } }
        $notAll[0] | Should -Be 'If not all of these are true:'
    }

    It 'reads a count, with its where' {
        $if = @{ count = @{
                field = 'Microsoft.Network/networkSecurityGroups/securityRules[*]'
                where = @{ allOf = @(
                        @{ field = 'Microsoft.Network/networkSecurityGroups/securityRules[*].access'; equals = 'Allow' }
                        @{ field = 'Microsoft.Network/networkSecurityGroups/securityRules[*].direction'; equals = 'Inbound' }
                    )
                }
            }
            greater = 0
        }
        Get-TestSummary -If $if | Should -Be @(
            'If the count of Microsoft.Network/networkSecurityGroups/securityRules[*] is greater than 0, counting the items where all of these are true:'
            "  - Microsoft.Network/networkSecurityGroups/securityRules[*].access is 'Allow'"
            "  - Microsoft.Network/networkSecurityGroups/securityRules[*].direction is 'Inbound'"
            'then Audit.'
        )
    }

    It 'names a parameter that has no value' {
        $policy = New-TestPolicy -If @{ field = 'location'; in = "[parameters('regions')]" }
        $policy.properties.parameters.regions = @{ type = 'Array' }
        $summary = (Test-BylawCompliance -Policy $policy -Resource (New-TestAccount) -AliasCachePath $Cache).Summary
        $summary | Should -BeLike 'If location is one of the regions parameter, which has no value*'
    }

    It 'says what an IfNotExists effect looks for' {
        $then = @{ effect = 'AuditIfNotExists'; details = @{
                type               = 'Microsoft.Insights/diagnosticSettings'
                existenceCondition = @{ field = 'Microsoft.Insights/diagnosticSettings/workspaceId'; exists = $true }
            }
        }
        (Get-TestSummary -If @{ field = 'type'; equals = 'Microsoft.Storage/storageAccounts' } -Then $then)[1] |
            Should -Be 'then AuditIfNotExists, unless a related Microsoft.Insights/diagnosticSettings exists where Microsoft.Insights/diagnosticSettings/workspaceId exists.'
    }

    It 'says what Modify and Append would change' {
        $modify = @{ effect = 'Modify'; details = @{ roleDefinitionIds = @('/x'); operations = @(
                    @{ operation = 'addOrReplace'; field = 'tags[env]'; value = 'dev' }
                    @{ operation = 'remove'; field = 'tags[old]' }
                )
            }
        }
        Get-TestSummary -If @{ field = 'tags[env]'; exists = $false } -Then $modify | Should -Be @(
            "If tags[env] doesn't exist"
            'then Modify, which would:'
            "  - set tags[env] to 'dev'"
            '  - remove tags[old]'
        )
        $append = @{ effect = 'Append'; details = @(@{ field = 'Microsoft.Storage/storageAccounts/supportsHttpsTrafficOnly'; value = $true }) }
        (Get-TestSummary -If @{ field = 'location'; equals = 'uksouth' } -Then $append)[2] |
            Should -Be '  - add true to Microsoft.Storage/storageAccounts/supportsHttpsTrafficOnly'
    }

    It 'is the same for every resource of one call' {
        $results = Test-BylawCompliance -Policy (New-TestPolicy) -Resource (New-TestAccount), (New-TestAccount -Tls 'TLS1_0') -AliasCachePath $Cache
        $results[0].Summary | Should -Not -BeNullOrEmpty
        $results[1].Summary | Should -Be $results[0].Summary
    }
}
