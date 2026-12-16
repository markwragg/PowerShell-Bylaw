# Modify and Append applied by Test-BylawCompliance, and Should -BeRemediatedBy (ADR-0069): what a
# remediation leaves, checked against the same policy.

BeforeAll {
    Import-Module -Name (Join-Path $PSScriptRoot '../../../src/Bylaw.psd1') -Force

    # Alias paths of their own, beside a snapshot that needn't exist.
    $script:Cache = Join-Path $TestDrive 'aliases.json'
    @{
        schemaVersion = 1
        generatedAt   = '2026-12-16T00:00:00Z'
        types         = @{
            'Microsoft.Storage/storageAccounts' = @{
                'Microsoft.Storage/storageAccounts/minimumTlsVersion'                 = 'properties.minimumTlsVersion'
                'Microsoft.Storage/storageAccounts/networkAcls.defaultAction'         = 'properties.networkAcls.defaultAction'
                'Microsoft.Storage/storageAccounts/networkAcls.ipRules'               = 'properties.networkAcls.ipRules'
                'Microsoft.Storage/storageAccounts/networkAcls.ipRules[*]'            = 'properties.networkAcls.ipRules[*]'
                'Microsoft.Storage/storageAccounts/networkAcls.ipRules[*].action'     = 'properties.networkAcls.ipRules[*].action'
                'Microsoft.Storage/storageAccounts/networkAcls.ipRules[*].value'      = 'properties.networkAcls.ipRules[*].value'
            }
        }
    } | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $TestDrive 'aliases.paths.json') -Encoding utf8NoBOM

    $script:Storage = 'Microsoft.Storage/storageAccounts'

    function script:New-ModifyPolicy {
        # A Modify policy on storage accounts: its operations, and the condition it remediates.
        param(
            [Parameter(Mandatory)] [object[]] $Operations,
            [object] $Violation = @{ field = 'Microsoft.Storage/storageAccounts/minimumTlsVersion'; notEquals = 'TLS1_2' },
            [string] $Effect = 'Modify'
        )
        @{
            name       = 'storage-modify'
            properties = @{
                displayName = 'Storage accounts are remediated'
                mode        = 'Indexed'
                parameters  = @{
                    effect = @{ type = 'String'; allowedValues = @('Modify', 'Audit', 'Disabled'); defaultValue = $Effect }
                    tls    = @{ type = 'String'; defaultValue = 'TLS1_2' }
                }
                policyRule  = @{
                    if   = @{ allOf = @(@{ field = 'type'; equals = $Storage }, $Violation) }
                    then = @{ effect = "[parameters('effect')]"; details = @{ roleDefinitionIds = @('/providers/Microsoft.Authorization/roleDefinitions/17d1049b-9a84-46fb-8f53-869881c3d3ab'); operations = $Operations } }
                }
            }
        }
    }

    function script:New-AppendPolicy {
        param([Parameter(Mandatory)] [object[]] $Details, [object] $Violation = @{ field = 'Microsoft.Storage/storageAccounts/networkAcls.defaultAction'; notEquals = 'Deny' })
        @{
            name       = 'storage-append'
            properties = @{
                displayName = 'Storage accounts get network rules'
                mode        = 'Indexed'
                policyRule  = @{
                    if   = @{ allOf = @(@{ field = 'type'; equals = $Storage }, $Violation) }
                    then = @{ effect = 'Append'; details = $Details }
                }
            }
        }
    }

    function script:New-Account {
        param([string] $Tls = 'TLS1_0', [hashtable] $Tags = @{}, [object] $NetworkAcls = $null)
        $properties = @{ minimumTlsVersion = $Tls }
        if ($null -ne $NetworkAcls) { $properties.networkAcls = $NetworkAcls }
        @{ type = $Storage; name = 'st1'; location = 'westeurope'; tags = $Tags; properties = $properties }
    }

    $script:SetTls = @{ operation = 'addOrReplace'; field = 'Microsoft.Storage/storageAccounts/minimumTlsVersion'; value = 'TLS1_2' }
}

AfterAll {
    Remove-Module -Name Bylaw -Force -ErrorAction SilentlyContinue
}

Describe 'Test-BylawCompliance applies Modify' {
    It 'returns the resource with the operations applied, and traces each' {
        $result = Test-BylawCompliance -Policy (New-ModifyPolicy -Operations @($SetTls)) -Resource (New-Account) -AliasCachePath $Cache
        $result.Result | Should -Be 'NonCompliant'
        $result.Remediated.properties.minimumTlsVersion | Should -Be 'TLS1_2'
        $result.Operations.Count | Should -Be 1
        $result.Operations[0].State | Should -Be 'Applied'
        $result.Operations[0].Path | Should -Be 'then.details.operations[0]'
        "$($result.Operations[0])" | Should -Be "Applied then.details.operations[0]: addOrReplace Microsoft.Storage/storageAccounts/minimumTlsVersion, value 'TLS1_2'"
    }

    It 'leaves the resource it was given as it was' {
        $account = New-Account
        $null = Test-BylawCompliance -Policy (New-ModifyPolicy -Operations @($SetTls)) -Resource $account -AliasCachePath $Cache
        $account.properties.minimumTlsVersion | Should -Be 'TLS1_0'
    }

    It 'has no remediated copy for a compliant resource, or for <Case>' -ForEach @(
        @{ Case = 'an Audit effect'; Effect = 'Audit'; Outcome = 'NonCompliant' }
        @{ Case = 'a Disabled effect'; Effect = 'Disabled'; Outcome = 'NotApplicable' }
    ) {
        $policy = New-ModifyPolicy -Operations @($SetTls) -Effect $Effect
        $result = Test-BylawCompliance -Policy $policy -Resource (New-Account) -AliasCachePath $Cache
        $result.Result | Should -Be $Outcome
        $result.Remediated | Should -BeNullOrEmpty
        $result.Operations.Count | Should -Be 0
        (Test-BylawCompliance -Policy (New-ModifyPolicy -Operations @($SetTls)) -Resource (New-Account -Tls 'TLS1_2') -AliasCachePath $Cache).Remediated | Should -BeNullOrEmpty
    }

    It 'resolves a value from a parameter and a resource group tag' {
        $operations = @(
            @{ operation = 'addOrReplace'; field = 'Microsoft.Storage/storageAccounts/minimumTlsVersion'; value = "[parameters('tls')]" }
            @{ operation = 'addOrReplace'; field = "tags['owner']"; value = "[resourceGroup().tags['owner']]" }
        )
        $result = Test-BylawCompliance -Policy (New-ModifyPolicy -Operations $operations) -Resource (New-Account) -Parameters @{ tls = 'TLS1_3' } -ResourceGroup @{ name = 'rg'; tags = @{ owner = 'platform' } } -AliasCachePath $Cache
        $result.Remediated.properties.minimumTlsVersion | Should -Be 'TLS1_3'
        $result.Remediated.tags.owner | Should -Be 'platform'
    }

    It 'works out a field given by an expression, as the tag inheritance policies write it' {
        $operation = @{ operation = 'add'; field = "[concat('tags[', 'own', 'er', ']')]"; value = "[resourceGroup().tags['owner']]" }
        $result = Test-BylawCompliance -Policy (New-ModifyPolicy -Operations @($SetTls, $operation)) -Resource (New-Account) -ResourceGroup @{ name = 'rg'; tags = @{ owner = 'platform' } } -AliasCachePath $Cache
        $result.Remediated.tags.owner | Should -Be 'platform'
        $result.Operations[1].Operation | Should -Be 'add tags[owner]'
        $result.Operations[1].State | Should -Be 'Applied'
    }

    It 'creates the objects missing on the way to a field' {
        $operation = @{ operation = 'addOrReplace'; field = 'Microsoft.Storage/storageAccounts/networkAcls.defaultAction'; value = 'Deny' }
        $result = Test-BylawCompliance -Policy (New-ModifyPolicy -Operations @($operation)) -Resource (New-Account) -AliasCachePath $Cache
        $result.Remediated.properties.networkAcls.defaultAction | Should -Be 'Deny'
    }

    Context 'add' {
        It 'sets a missing field' {
            $result = Test-BylawCompliance -Policy (New-ModifyPolicy -Operations @(@{ operation = 'add'; field = "tags['env']"; value = 'prod' })) -Resource (New-Account) -AliasCachePath $Cache
            $result.Operations[0].State | Should -Be 'Applied'
            $result.Remediated.tags.env | Should -Be 'prod'
        }

        It 'skips a field that already has the value, ignoring case' {
            $result = Test-BylawCompliance -Policy (New-ModifyPolicy -Operations @(@{ operation = 'add'; field = "tags['env']"; value = 'prod' })) -Resource (New-Account -Tags @{ env = 'PROD' }) -AliasCachePath $Cache
            $result.Operations[0].State | Should -Be 'Skipped'
            $result.Remediated.tags.env | Should -Be 'PROD'
        }

        It 'is Unknown on a field with another value, which Learn doesn''t document, so there is no copy' {
            $result = Test-BylawCompliance -Policy (New-ModifyPolicy -Operations @($SetTls, @{ operation = 'add'; field = "tags['env']"; value = 'prod' })) -Resource (New-Account -Tags @{ env = 'dev' }) -AliasCachePath $Cache
            $result.Operations[1].State | Should -Be 'Unknown'
            $result.Operations[1].Reason | Should -BeLike "*another value, 'dev'*ADR-0069*"
            $result.Remediated | Should -BeNullOrEmpty
        }
    }

    Context 'remove' {
        It 'removes a tag' {
            $result = Test-BylawCompliance -Policy (New-ModifyPolicy -Operations @($SetTls, @{ operation = 'remove'; field = "tags['temp']" })) -Resource (New-Account -Tags @{ temp = 'x'; env = 'prod' }) -AliasCachePath $Cache
            $result.Operations[1].State | Should -Be 'Applied'
            $result.Remediated.tags.ContainsKey('temp') | Should -BeFalse
            $result.Remediated.tags.env | Should -Be 'prod'
        }

        It 'skips a tag that isn''t there' {
            $result = Test-BylawCompliance -Policy (New-ModifyPolicy -Operations @($SetTls, @{ operation = 'remove'; field = "tags['temp']" })) -Resource (New-Account) -AliasCachePath $Cache
            $result.Operations[1].State | Should -Be 'Skipped'
            $result.Remediated | Should -Not -BeNullOrEmpty
        }
    }

    Context 'an operation condition' {
        It 'skips the operation when it is <Expected>' -ForEach @(
            @{ Expected = 'false'; Location = 'eastus'; State = 'Skipped'; Tag = $null }
            @{ Expected = 'true'; Location = 'westeurope'; State = 'Applied'; Tag = 'eu' }
        ) {
            $operation = @{ operation = 'addOrReplace'; field = "tags['region']"; value = 'eu'; condition = "[equals(field('location'), '$Location')]" }
            $result = Test-BylawCompliance -Policy (New-ModifyPolicy -Operations @($SetTls, $operation)) -Resource (New-Account) -AliasCachePath $Cache
            $result.Operations[1].State | Should -Be $State
            $result.Remediated.tags['region'] | Should -Be $Tag
        }
    }

    It 'is Unknown for a value that reads a field an earlier operation changed' {
        $operations = @($SetTls, @{ operation = 'addOrReplace'; field = "tags['tls']"; value = "[field('Microsoft.Storage/storageAccounts/minimumTlsVersion')]" })
        $result = Test-BylawCompliance -Policy (New-ModifyPolicy -Operations $operations) -Resource (New-Account) -AliasCachePath $Cache
        $result.Operations[1].State | Should -Be 'Unknown'
        $result.Operations[1].Reason | Should -BeLike '*earlier operation changed*'
        $result.Remediated | Should -BeNullOrEmpty
    }

    Context 'arrays' {
        BeforeAll {
            $script:Rules = @{ ipRules = @(@{ value = '10.0.0.0/8'; action = 'Allow' }, @{ value = '192.168.0.0/16'; action = 'Deny' }) }
            $script:Rule = @{ value = '172.16.0.0/12'; action = 'Allow' }
        }

        It 'appends a member with add on x[*]' {
            $operation = @{ operation = 'add'; field = 'Microsoft.Storage/storageAccounts/networkAcls.ipRules[*]'; value = $Rule }
            $result = Test-BylawCompliance -Policy (New-ModifyPolicy -Operations @($SetTls, $operation)) -Resource (New-Account -NetworkAcls $Rules) -AliasCachePath $Cache
            @($result.Remediated.properties.networkAcls.ipRules).Count | Should -Be 3
            $result.Remediated.properties.networkAcls.ipRules[2].value | Should -Be '172.16.0.0/12'
        }

        It 'replaces every member with addOrReplace on x[*]' {
            $operation = @{ operation = 'addOrReplace'; field = 'Microsoft.Storage/storageAccounts/networkAcls.ipRules[*]'; value = $Rule }
            $result = Test-BylawCompliance -Policy (New-ModifyPolicy -Operations @($SetTls, $operation)) -Resource (New-Account -NetworkAcls $Rules) -AliasCachePath $Cache
            @($result.Remediated.properties.networkAcls.ipRules | ForEach-Object { $_.value }) | Should -Be @('172.16.0.0/12', '172.16.0.0/12')
        }

        It 'sets a property on every member with addOrReplace on x[*].property' {
            $operation = @{ operation = 'addOrReplace'; field = 'Microsoft.Storage/storageAccounts/networkAcls.ipRules[*].action'; value = 'Allow' }
            $result = Test-BylawCompliance -Policy (New-ModifyPolicy -Operations @($SetTls, $operation)) -Resource (New-Account -NetworkAcls $Rules) -AliasCachePath $Cache
            @($result.Remediated.properties.networkAcls.ipRules | ForEach-Object { $_.action }) | Should -Be @('Allow', 'Allow')
            $result.Operations[1].Reason | Should -Be "Written in 2 of the array's 2 member(s)."
        }

        It 'is Unknown for <Operation> on x[*] when the array is <Case>' -ForEach @(
            @{ Operation = 'add'; Case = 'missing'; NetworkAcls = $null }
            @{ Operation = 'addOrReplace'; Case = 'empty'; NetworkAcls = @{ ipRules = @() } }
        ) {
            $operation = @{ operation = $Operation; field = 'Microsoft.Storage/storageAccounts/networkAcls.ipRules[*]'; value = @{ value = '172.16.0.0/12' } }
            $result = Test-BylawCompliance -Policy (New-ModifyPolicy -Operations @($SetTls, $operation)) -Resource (New-Account -NetworkAcls $NetworkAcls) -AliasCachePath $Cache
            $result.Operations[1].State | Should -Be 'Unknown'
            $result.Operations[1].Reason | Should -BeLike "The array is $Case*"
        }
    }
}

Describe 'Test-BylawCompliance applies Append' {
    It 'sets a missing field, and creates a missing array for x[*]' {
        $details = @(
            @{ field = 'Microsoft.Storage/storageAccounts/networkAcls.defaultAction'; value = 'Deny' }
            @{ field = 'Microsoft.Storage/storageAccounts/networkAcls.ipRules[*]'; value = @{ value = '10.0.0.0/8'; action = 'Allow' } }
        )
        $result = Test-BylawCompliance -Policy (New-AppendPolicy -Details $details) -Resource (New-Account) -AliasCachePath $Cache
        $result.Remediated.properties.networkAcls.defaultAction | Should -Be 'Deny'
        @($result.Remediated.properties.networkAcls.ipRules).Count | Should -Be 1
        $result.Operations.Operation | Should -Be @('append Microsoft.Storage/storageAccounts/networkAcls.defaultAction', 'append Microsoft.Storage/storageAccounts/networkAcls.ipRules[*]')
    }

    It 'is Denied on a field with another value, as Azure rejects the request' {
        $details = @(@{ field = 'Microsoft.Storage/storageAccounts/networkAcls.defaultAction'; value = 'Deny' })
        $violation = @{ field = 'Microsoft.Storage/storageAccounts/minimumTlsVersion'; notEquals = 'TLS1_2' }
        $result = Test-BylawCompliance -Policy (New-AppendPolicy -Details $details -Violation $violation) -Resource (New-Account -NetworkAcls @{ defaultAction = 'Allow' }) -AliasCachePath $Cache
        $result.Operations[0].State | Should -Be 'Denied'
        $result.Operations[0].Reason | Should -BeLike "*another value, 'Allow'*denies the request*"
        $result.Remediated | Should -BeNullOrEmpty
    }
}

Describe 'Should -BeRemediatedBy' {
    It 'is registered with Pester' {
        New-Account | Should -BeRemediatedBy (New-ModifyPolicy -Operations @($SetTls)) -AliasCachePath $Cache
    }

    It 'fails when the operations leave the resource non-compliant, showing them and both traces' {
        $wrong = @{ operation = 'addOrReplace'; field = 'Microsoft.Storage/storageAccounts/minimumTlsVersion'; value = '1.2' }
        $policy = New-ModifyPolicy -Operations @($wrong)
        $thrown = { New-Account | Should -BeRemediatedBy $policy -AliasCachePath $Cache } | Should -Throw -PassThru
        $message = $thrown.Exception.Message
        $message | Should -BeLike "*Expected 'st1' to be fixed by remediating it with 'Storage accounts are remediated', but the remediated copy is NonCompliant*"
        $message | Should -BeLike "*Operations:*Applied then.details.operations[[]0]: addOrReplace*value '1.2'*"
        $message | Should -BeLike '*Trace of the remediated copy:*Trace of the resource:*'
        New-Account | Should -Not -BeRemediatedBy $policy -AliasCachePath $Cache
    }

    It 'fails for <Case>' -ForEach @(
        @{ Case = 'a compliant resource'; Tls = 'TLS1_2'; Effect = 'Modify'; Message = '*it is Compliant, so there is nothing to remediate*' }
        @{ Case = 'an effect that doesn''t change the resource'; Tls = 'TLS1_0'; Effect = 'Audit'; Message = '*its effect is Audit, which doesn''t change the resource*' }
    ) {
        { New-Account -Tls $Tls | Should -BeRemediatedBy (New-ModifyPolicy -Operations @($SetTls) -Effect $Effect) -AliasCachePath $Cache } | Should -Throw $Message
    }

    It 'fails, with the reason, when an operation is Unknown or Denied, with or without -Not' {
        $policy = New-ModifyPolicy -Operations @($SetTls, @{ operation = 'add'; field = "tags['env']"; value = 'prod' })
        { New-Account -Tags @{ env = 'dev' } | Should -BeRemediatedBy $policy -AliasCachePath $Cache } | Should -Throw "*couldn't apply then.details.operations[[]1], add tags[[]'env']*"
        { New-Account -Tags @{ env = 'dev' } | Should -Not -BeRemediatedBy $policy -AliasCachePath $Cache } | Should -Throw "*couldn't apply*"
        $append = New-AppendPolicy -Details @(@{ field = 'Microsoft.Storage/storageAccounts/networkAcls.defaultAction'; value = 'Deny' }) -Violation @{ field = 'Microsoft.Storage/storageAccounts/minimumTlsVersion'; notEquals = 'TLS1_2' }
        { New-Account -NetworkAcls @{ defaultAction = 'Allow' } | Should -BeRemediatedBy $append -AliasCachePath $Cache } | Should -Throw '*Azure would deny the request*'
    }

    It 'passes the same parameters to the remediated copy''s evaluation' {
        $policy = New-ModifyPolicy -Operations @(@{ operation = 'addOrReplace'; field = 'Microsoft.Storage/storageAccounts/minimumTlsVersion'; value = "[parameters('tls')]" }) -Violation @{ field = 'Microsoft.Storage/storageAccounts/minimumTlsVersion'; notEquals = "[parameters('tls')]" }
        New-Account | Should -BeRemediatedBy $policy -Parameters @{ tls = 'TLS1_3' } -AliasCachePath $Cache
    }
}
