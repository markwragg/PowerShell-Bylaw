# Hashtables with a key named keys, values or count. In PowerShell, $hashtable.Keys reads such a key
# in place of the hashtable's own Keys, so Bylaw reads a dictionary's keys with .PSBase.Keys.
# A Key Vault access policy's permissions have keys, and a policy may name a parameter Keys.

BeforeAll {
    Import-Module -Name (Join-Path $PSScriptRoot '../../src/Bylaw.psd1') -Force
}

AfterAll {
    Remove-Module -Name Bylaw -Force -ErrorAction SilentlyContinue
}

Describe 'A key named keys, values or count' {
    It 'builds in a parameter name and metadata' {
        $file = Join-Path $TestDrive 'named.bylaw.ps1'
        @'
Policy 'named' {
    Properties @{ DisplayName = 'named'; Mode = 'Indexed'; Metadata = @{ keys = 'a'; values = 'b'; count = 'c'; other = 'd' } }
    Parameter Keys -Type String -Default 'TLS1_2'
    Parameter Values -Type Array -Default uksouth, ukwest
    Resource 'Microsoft.Storage/storageAccounts' {
        Require 'x' {
            Field minimumTlsVersion | Must -Be (Param Keys)
            Field location | Must -BeIn (Param Values)
        }
    }
    Effect Audit
}
'@ | Set-Content -LiteralPath $file
        $result = Build-Bylaw $file -PassThru -Format PlainJson -InformationAction SilentlyContinue
        $json = $result.Json | ConvertFrom-Json -AsHashtable
        @($json.properties.metadata.PSBase.Keys | Sort-Object) | Should -Be @('count', 'keys', 'other', 'values')
        @($json.properties.parameters.PSBase.Keys | Sort-Object) | Should -Be @('keys', 'values')
    }

    It 'keeps metadata with a count of 0, in <Format>' -ForEach @(@{ Format = 'PlainJson' }, @{ Format = 'Epac' }) {
        # 0 rather than text, which PowerShell orders after 0: $metadata.Count -gt 0 was false, so
        # all of the metadata was left out.
        $file = Join-Path $TestDrive 'zero.bylaw.ps1'
        @'
Policy 'zero' {
    Properties @{ DisplayName = 'zero'; Category = 'Storage'; Version = '1.0.0'; Mode = 'Indexed'; Metadata = @{ count = 0; owner = 'me' } }
    Parameter Allowed @{ Type = 'Array'; Default = @('uksouth'); Metadata = @{ count = 0; note = 'x' } }
    Resource 'Microsoft.Storage/storageAccounts' {
        Require 'x' { Field location | Must -BeIn (Param Allowed) }
    }
    Effect Audit
}

Initiative 'zero-set' {
    Properties @{ DisplayName = 'zero set'; Category = 'Storage'; Version = '1.0.0'; Metadata = @{ count = 0; owner = 'me' } }
    PolicyDefinition 'zero' -ReferenceId 'zero'
}
'@ | Set-Content -LiteralPath $file
        $results = Build-Bylaw $file -PassThru -Format $Format -DefinitionScope '/subscriptions/00000000-0000-0000-0000-000000000000' -InformationAction Ignore
        foreach ($result in $results) {
            $properties = ($result.Json | ConvertFrom-Json -AsHashtable)['properties']
            $properties['metadata']['owner'] | Should -Be 'me' -Because $result.Name
            $properties['metadata']['count'] | Should -Be 0 -Because $result.Name
        }
        $policy = ($results | Where-Object Name -EQ 'zero').Json | ConvertFrom-Json -AsHashtable
        $policy['properties']['parameters']['allowed']['metadata']['note'] | Should -Be 'x'
    }

    It 'builds as the name of an initiative member''s parameter' {
        $file = Join-Path $TestDrive 'member.bylaw.ps1'
        @'
Policy 'member' {
    Properties @{ DisplayName = 'member'; Mode = 'Indexed' }
    Parameter Count -Type String -Default 'uksouth'
    Resource 'Microsoft.Storage/storageAccounts' {
        Require 'x' { Field location | Must -Be (Param Count) }
    }
    Effect Audit
}

Initiative 'member-set' {
    Properties @{ DisplayName = 'member set' }
    PolicyDefinition 'member' -ReferenceId 'member' -Parameters @{ count = 'ukwest' }
}
'@ | Set-Content -LiteralPath $file
        $result = Build-Bylaw $file -PassThru -Format PlainJson -DefinitionScope '/subscriptions/00000000-0000-0000-0000-000000000000' -InformationAction Ignore | Where-Object Kind -EQ 'Initiative'
        $member = ($result.Json | ConvertFrom-Json -AsHashtable)['properties']['policyDefinitions'][0]
        $member['parameters']['count']['value'] | Should -Be 'ukwest'
    }

    It 'keeps every one of Kubernetes -Values' {
        $file = Join-Path $TestDrive 'k8s.bylaw.ps1'
        @'
Policy 'k8s' {
    Properties @{ DisplayName = 'k8s'; Mode = 'Microsoft.Kubernetes.Data' }
    Resource 'Microsoft.ContainerService/managedClusters'
    Kubernetes -Effect Audit -TemplateUrl 'https://store.policy.core.windows.net/kubernetes/block-host-namespace/v4/template.yaml' -Kinds @('Pod') -ApiGroups @('') -Values @{ keys = @('a'); count = 0; other = 'b' }
}
'@ | Set-Content -LiteralPath $file
        $result = Build-Bylaw $file -PassThru -Format PlainJson -InformationAction Ignore -WarningAction SilentlyContinue
        $values = ($result.Json | ConvertFrom-Json -AsHashtable)['properties']['policyRule']['then']['details']['values']
        @($values.PSBase.Keys | Sort-Object) | Should -Be @('count', 'keys', 'other')
    }

    It 'doesn''t make a value with more keys the same as the field, for a Modify add' {
        $policy = @{
            properties = @{
                mode       = 'Indexed'
                policyRule = @{
                    if   = @{ field = 'type'; equals = 'Microsoft.Storage/storageAccounts' }
                    then = @{
                        effect  = 'modify'
                        details = @{
                            roleDefinitionIds = @('/providers/Microsoft.Authorization/roleDefinitions/17d1049b-9a84-46fb-8f53-869881c3d3ab')
                            operations        = @(@{ operation = 'add'; field = 'tags'; value = @{ count = '1'; b = '2'; extra = '3' } })
                        }
                    }
                }
            }
        }
        $result = Test-BylawCompliance -Policy $policy -Resource @{ type = 'Microsoft.Storage/storageAccounts'; name = 'st1'; tags = @{ count = '1'; b = '2' } }
        $result.Operations[0].State | Should -Be 'Denied'
    }

    It 'converts in parameter names and metadata' {
        $file = Join-Path $TestDrive 'named.json'
        @{
            name       = 'named'
            properties = @{
                displayName = 'named'
                mode        = 'Indexed'
                metadata    = @{ keys = 'a'; values = 'b'; count = 'c' }
                parameters  = @{
                    keys   = @{ type = 'String'; defaultValue = 'TLS1_2' }
                    values = @{ type = 'String'; allowedValues = @('Audit', 'Disabled'); defaultValue = 'Audit' }
                    count  = @{ type = 'Array'; defaultValue = @('uksouth') }
                }
                policyRule  = @{
                    if   = @{ allOf = @(
                            @{ field = 'type'; equals = 'Microsoft.Storage/storageAccounts' }
                            @{ field = 'Microsoft.Storage/storageAccounts/minimumTlsVersion'; notEquals = "[parameters('keys')]" }
                            @{ field = 'location'; notIn = "[parameters('count')]" }
                        )
                    }
                    then = @{ effect = "[parameters('values')]" }
                }
            }
        } | ConvertTo-Json -Depth 20 | Set-Content -LiteralPath $file
        $result = ConvertTo-Bylaw -Path $file
        $result.Status | Should -Be 'Converted'
        $result.Script | Should -Match 'Parameter Keys'
        $result.Script | Should -Match 'Parameter Count'
    }

    It 'is counted by length() and empty() in the evaluator as one of the object''s keys' {
        $policy = @{
            name       = 'named'
            properties = @{
                mode       = 'Indexed'
                policyRule = @{
                    if   = @{ allOf = @(
                            @{ field = 'type'; equals = 'Microsoft.Storage/storageAccounts' }
                            @{ value = "[length(field('Microsoft.Storage/storageAccounts/networkAcls'))]"; equals = 2 }
                            @{ value = "[empty(field('Microsoft.Storage/storageAccounts/networkAcls'))]"; equals = $false }
                        )
                    }
                    then = @{ effect = 'audit' }
                }
            }
        }
        $account = @{ type = 'Microsoft.Storage/storageAccounts'; name = 'st1'; properties = @{ networkAcls = @{ count = 7; keys = @() } } }
        (Test-BylawCompliance -Policy $policy -Resource $account).Result | Should -Be 'NonCompliant'
    }
}
