# The evaluator's conditions (ADR-0038): a policy rule's if, against a resource's JSON, is True,
# False or Unknown, never a guess.

BeforeAll {
    Import-Module -Name (Join-Path $PSScriptRoot '../../../src/Bylaw.psd1') -Force

    $script:Storage = 'Microsoft.Storage/storageAccounts'
    # Alias paths by type, as Read-BylawAliasPathData gives them. Some are made up, for the shapes.
    $script:Paths = @{
        'Microsoft.Storage/storageAccounts'       = @{
            'Microsoft.Storage/storageAccounts/minimumTlsVersion'               = 'properties.minimumTlsVersion'
            'Microsoft.Storage/storageAccounts/supportsHttpsTrafficOnly'        = 'properties.supportsHttpsTrafficOnly'
            'Microsoft.Storage/storageAccounts/size'                            = 'properties.size'
            'Microsoft.Storage/storageAccounts/absent'                          = 'properties.absent'
            'Microsoft.Storage/storageAccounts/networkAcls.defaultAction'       = 'properties.networkAcls.defaultAction'
            'Microsoft.Storage/storageAccounts/networkAcls'                     = 'properties.networkAcls'
            'Microsoft.Storage/storageAccounts/networkAcls.ipRules[*]'          = 'properties.networkAcls.ipRules[*]'
            'Microsoft.Storage/storageAccounts/networkAcls.ipRules[*].value'    = 'properties.networkAcls.ipRules[*].value'
            'Microsoft.Storage/storageAccounts/networkAcls.ipRules[*].action'   = 'properties.networkAcls.ipRules[*].action'
            'Microsoft.Storage/storageAccounts/emptyList[*]'                    = 'properties.emptyList[*]'
            'Microsoft.Storage/storageAccounts/missingList[*]'                  = 'properties.missingList[*]'
            'Microsoft.Storage/storageAccounts/missingList[*].x'                = 'properties.missingList[*].x'
            'Microsoft.Storage/storageAccounts/notAList[*]'                     = 'properties.minimumTlsVersion[*]'
            'Microsoft.Compute/imagePublisher'                                  = 'properties.publisherHere'
        }
        'Microsoft.Compute/virtualMachines'       = @{
            'Microsoft.Compute/virtualMachines/licenseType' = 'properties.licenseType'
            'Microsoft.Compute/imagePublisher'              = 'properties.storageProfile.imageReference.publisher'
        }
    }
    $script:Resource = @{
        type       = 'Microsoft.Storage/storageAccounts'
        name       = 'st1'
        location   = 'westeurope'
        kind       = 'StorageV2'
        id         = '/subscriptions/0000/resourceGroups/rg/providers/Microsoft.Storage/storageAccounts/st1'
        tags       = @{ 'cost center' = '42'; env = 'prod' }
        properties = @{
            minimumTlsVersion        = 'TLS1_2'
            supportsHttpsTrafficOnly = $true
            size                     = 5
            publisherHere            = 'Contoso'
            emptyList                = @()
            networkAcls              = @{
                defaultAction = 'Deny'
                ipRules       = @(@{ value = '1.2.3.4'; action = 'Allow' }, @{ value = '5.6.7.8'; action = 'Allow' })
            }
        }
    }

    function script:Invoke-QuickCondition {
        # A condition in quick mode, as New-BylawTest's searches evaluate it: @{ State; Trace }.
        param([string] $Json, [object] $Resource = $Resource)
        InModuleScope Bylaw -Parameters @{ Json = $Json; Resource = $Resource; Paths = $Paths } {
            param($Json, $Resource, $Paths)
            $script:BylawEvaluatorQuick = $true
            try {
                $context = New-BylawEvaluatorContext -Resource $Resource -Parameters @{} -AliasPaths $Paths
            }
            finally {
                $script:BylawEvaluatorQuick = $false
            }
            $condition = ConvertTo-BylawEvaluatorValue -InputObject ($Json | ConvertFrom-Json)
            $state = Invoke-BylawEvaluatorCondition -Condition $condition -Context $context
            @{ State = $state; Trace = $context.Trace.ToArray() }
        }
    }

    function script:Invoke-TestCondition {
        # A condition, as JSON, against a resource: @{ State; Trace }.
        param([string] $Json, [object] $Resource = $Resource, [hashtable] $Parameters = @{}, [object] $ResourceGroup, [object] $RequestContext)
        InModuleScope Bylaw -Parameters @{ Json = $Json; Resource = $Resource; Parameters = $Parameters; ResourceGroup = $ResourceGroup; RequestContext = $RequestContext; Paths = $Paths } {
            param($Json, $Resource, $Parameters, $ResourceGroup, $RequestContext, $Paths)
            $context = New-BylawEvaluatorContext -Resource $Resource -Parameters $Parameters -AliasPaths $Paths -ResourceGroup $ResourceGroup -RequestContext $RequestContext
            $condition = ConvertTo-BylawEvaluatorValue -InputObject ($Json | ConvertFrom-Json)
            $state = Invoke-BylawEvaluatorCondition -Condition $condition -Context $context
            @{ State = $state; Trace = $context.Trace.ToArray() }
        }
    }

    function script:Get-TestState {
        param([string] $Json, [hashtable] $Parameters = @{}, [object] $ResourceGroup, [object] $RequestContext)
        (Invoke-TestCondition -Json $Json -Parameters $Parameters -ResourceGroup $ResourceGroup -RequestContext $RequestContext).State
    }
}

AfterAll {
    Remove-Module -Name Bylaw -Force -ErrorAction SilentlyContinue
}

Describe 'A field condition' {
    It 'evaluates and shows a number too large for a decimal' {
        $large = @{ type = $Storage; name = 'st1'; properties = @{ size = 1e30 } }
        (Invoke-TestCondition -Json '{ "field": "Microsoft.Storage/storageAccounts/size", "greater": 5 }' -Resource $large).State | Should -Be 'True'
        InModuleScope Bylaw { Format-BylawEvaluatorValue 1e30 } | Should -Be '1E+30'
        InModuleScope Bylaw { Format-BylawEvaluatorValue ([decimal] 1.5) } | Should -Be '1.5'
    }

    It '<Field> <Operator> <Value> is <Expected>' -ForEach @(
        @{ Field = 'minimumTlsVersion'; Operator = 'equals'; Value = 'tls1_2'; Expected = 'True' }
        @{ Field = 'minimumTlsVersion'; Operator = 'notEquals'; Value = 'TLS1_2'; Expected = 'False' }
        @{ Field = 'minimumTlsVersion'; Operator = 'in'; Value = @('TLS1_0', 'TLS1_2'); Expected = 'True' }
        @{ Field = 'minimumTlsVersion'; Operator = 'notIn'; Value = @('TLS1_0', 'TLS1_2'); Expected = 'False' }
        @{ Field = 'minimumTlsVersion'; Operator = 'like'; Value = 'tls1*'; Expected = 'True' }
        @{ Field = 'minimumTlsVersion'; Operator = 'match'; Value = 'TLS#_#'; Expected = 'True' }
        @{ Field = 'minimumTlsVersion'; Operator = 'match'; Value = 'tls#_#'; Expected = 'False' }
        @{ Field = 'minimumTlsVersion'; Operator = 'matchInsensitively'; Value = 'tls#_#'; Expected = 'True' }
        @{ Field = 'minimumTlsVersion'; Operator = 'match'; Value = '???#_#'; Expected = 'True' }
        @{ Field = 'minimumTlsVersion'; Operator = 'contains'; Value = 's1_'; Expected = 'True' }
        @{ Field = 'minimumTlsVersion'; Operator = 'notContains'; Value = 's1_'; Expected = 'False' }
        @{ Field = 'minimumTlsVersion'; Operator = 'less'; Value = 'TLS1_3'; Expected = 'True' }
        @{ Field = 'minimumTlsVersion'; Operator = 'greater'; Value = 'TLS1_3'; Expected = 'False' }
        @{ Field = 'supportsHttpsTrafficOnly'; Operator = 'equals'; Value = $true; Expected = 'True' }
        @{ Field = 'supportsHttpsTrafficOnly'; Operator = 'equals'; Value = 'true'; Expected = 'True' }
        @{ Field = 'supportsHttpsTrafficOnly'; Operator = 'equals'; Value = 'false'; Expected = 'False' }
        @{ Field = 'size'; Operator = 'equals'; Value = 5; Expected = 'True' }
        @{ Field = 'size'; Operator = 'greater'; Value = 4; Expected = 'True' }
        @{ Field = 'size'; Operator = 'greaterOrEquals'; Value = 5; Expected = 'True' }
        @{ Field = 'size'; Operator = 'lessOrEquals'; Value = 4; Expected = 'False' }
        @{ Field = 'size'; Operator = 'less'; Value = 5.5; Expected = 'True' }
        @{ Field = 'networkAcls'; Operator = 'containsKey'; Value = 'DEFAULTACTION'; Expected = 'True' }
        @{ Field = 'networkAcls'; Operator = 'notContainsKey'; Value = 'bypass'; Expected = 'True' }
        # Text has no names: measured in Azure (build/verify-missing-field).
        @{ Field = 'minimumTlsVersion'; Operator = 'containsKey'; Value = 'TLS1_2'; Expected = 'False' }
        @{ Field = 'minimumTlsVersion'; Operator = 'notContainsKey'; Value = 'TLS1_2'; Expected = 'True' }
    ) {
        $json = @{ field = "$Storage/$Field"; $Operator = $Value } | ConvertTo-Json -Compress
        Get-TestState -Json $json | Should -Be $Expected
    }

    It 'on a missing field, <Operator> <Value> is <Expected>, as measured in Azure (ADR-0004)' -ForEach @(
        @{ Operator = 'equals'; Value = 'x'; Expected = 'False' }
        @{ Operator = 'notEquals'; Value = 'x'; Expected = 'True' }
        @{ Operator = 'in'; Value = @('x'); Expected = 'False' }
        @{ Operator = 'notIn'; Value = @('x'); Expected = 'True' }
        @{ Operator = 'like'; Value = '*'; Expected = 'False' }
        @{ Operator = 'notLike'; Value = '*'; Expected = 'True' }
        @{ Operator = 'match'; Value = '#'; Expected = 'False' }
        @{ Operator = 'contains'; Value = 'x'; Expected = 'False' }
        @{ Operator = 'containsKey'; Value = 'x'; Expected = 'False' }
        @{ Operator = 'notContainsKey'; Value = 'x'; Expected = 'True' }
        @{ Operator = 'less'; Value = 1; Expected = 'False' }
        @{ Operator = 'greater'; Value = 1; Expected = 'False' }
        @{ Operator = 'greaterOrEquals'; Value = 1; Expected = 'True' }
        @{ Operator = 'lessOrEquals'; Value = 1; Expected = 'True' }
        @{ Operator = 'exists'; Value = $true; Expected = 'False' }
        @{ Operator = 'exists'; Value = 'false'; Expected = 'True' }
    ) {
        $json = @{ field = "$Storage/absent"; $Operator = $Value } | ConvertTo-Json -Compress
        Get-TestState -Json $json | Should -Be $Expected
    }

    It 'is Unknown, with the reason, for values Azure would compare with an error' {
        $result = Invoke-TestCondition -Json (@{ field = "$Storage/size"; less = 'five' } | ConvertTo-Json -Compress)
        $result.State | Should -Be 'Unknown'
        $result.Trace[0].Reason | Should -BeLike "*can't order a Number and a String*"
        Get-TestState -Json (@{ field = "$Storage/size"; exists = 'maybe' } | ConvertTo-Json -Compress) | Should -Be 'Unknown'
    }

    It 'reads the resource''s <Field> as <Value>' -ForEach @(
        @{ Field = 'name'; Value = 'st1' }
        @{ Field = 'fullName'; Value = 'st1' }
        @{ Field = 'type'; Value = 'Microsoft.Storage/storageAccounts' }
        @{ Field = 'location'; Value = 'westeurope' }
        @{ Field = 'kind'; Value = 'StorageV2' }
        @{ Field = 'id'; Value = '/subscriptions/0000/resourceGroups/rg/providers/Microsoft.Storage/storageAccounts/st1' }
        @{ Field = "tags['cost center']"; Value = '42' }
        @{ Field = 'tags[env]'; Value = 'prod' }
        @{ Field = 'tags.ENV'; Value = 'prod' }
    ) {
        Get-TestState -Json (@{ field = $Field; equals = $Value } | ConvertTo-Json -Compress) | Should -Be 'True'
    }

    It 'reads a child resource''s name as its own, and its full name with its parents''' {
        $child = @{ type = 'Microsoft.Sql/servers/databases'; name = 'srv/db'; id = '/subscriptions/0/resourceGroups/rg/providers/Microsoft.Sql/servers/srv/databases/db' }
        (Invoke-TestCondition -Resource $child -Json '{ "field": "name", "equals": "db" }').State | Should -Be 'True'
        (Invoke-TestCondition -Resource $child -Json '{ "field": "fullName", "equals": "srv/db" }').State | Should -Be 'True'
    }

    It 'reads an alias by the resource''s type, so one that doesn''t name its type has that type''s path' {
        Get-TestState -Json '{ "field": "Microsoft.Compute/imagePublisher", "equals": "Contoso" }' | Should -Be 'True'
    }

    It 'reads an alias of another type as a missing field, as Azure does' {
        Get-TestState -Json '{ "field": "Microsoft.Compute/virtualMachines/licenseType", "exists": false }' | Should -Be 'True'
        Get-TestState -Json '{ "field": "Microsoft.Compute/virtualMachines/licenseType", "notEquals": "Windows_Server" }' | Should -Be 'True'
    }

    It 'is Unknown for an alias it has no path for, saying so' {
        $result = Invoke-TestCondition -Json '{ "field": "Microsoft.Storage/storageAccounts/misspelt", "equals": "x" }'
        $result.State | Should -Be 'Unknown'
        $result.Trace[0].Reason | Should -BeLike '*misspelt*alias*Update-BylawAliasCache*'
    }

    It 'takes a field name from an expression' {
        Get-TestState -Json '{ "field": "[concat(''tags['', parameters(''tagName''), '']'')]", "exists": true }' -Parameters @{ tagName = 'cost center' } | Should -Be 'True'
    }
}

Describe 'A [*] field outside a count (ADR-0041)' {
    It '<Field> <Operator> <Value> is <Expected>' -ForEach @(
        @{ Field = 'networkAcls.ipRules[*].action'; Operator = 'equals'; Value = 'allow'; Expected = 'True'; Because = 'every element passes' }
        @{ Field = 'networkAcls.ipRules[*].value'; Operator = 'equals'; Value = '1.2.3.4'; Expected = 'False'; Because = 'one element fails' }
        @{ Field = 'networkAcls.ipRules[*].value'; Operator = 'notEquals'; Value = '9.9.9.9'; Expected = 'True'; Because = 'every element passes' }
        @{ Field = 'emptyList[*]'; Operator = 'equals'; Value = 'x'; Expected = 'True'; Because = 'an empty array passes' }
        @{ Field = 'missingList[*].x'; Operator = 'equals'; Value = 'x'; Expected = 'False'; Because = 'a missing array is as a missing field' }
        @{ Field = 'missingList[*].x'; Operator = 'notEquals'; Value = 'x'; Expected = 'True'; Because = 'a missing array is as a missing field' }
        @{ Field = 'notAList[*]'; Operator = 'equals'; Value = 'x'; Expected = 'Unknown'; Because = 'a string isn''t a list' }
    ) {
        $json = @{ field = "$Storage/$Field"; $Operator = $Value } | ConvertTo-Json -Compress
        Get-TestState -Json $json | Should -Be $Expected -Because $Because
    }
}

Describe 'allOf, anyOf and not' {
    It '<Json> is <Expected>' -ForEach @(
        @{ Json = '{ "allOf": [ { "field": "kind", "equals": "StorageV2" }, { "field": "location", "equals": "westeurope" } ] }'; Expected = 'True' }
        @{ Json = '{ "allOf": [ { "field": "kind", "equals": "x" }, { "field": "Microsoft.Storage/storageAccounts/misspelt", "equals": "x" } ] }'; Expected = 'False' }
        @{ Json = '{ "allOf": [ { "field": "kind", "equals": "StorageV2" }, { "field": "Microsoft.Storage/storageAccounts/misspelt", "equals": "x" } ] }'; Expected = 'Unknown' }
        @{ Json = '{ "anyOf": [ { "field": "kind", "equals": "StorageV2" }, { "field": "Microsoft.Storage/storageAccounts/misspelt", "equals": "x" } ] }'; Expected = 'True' }
        @{ Json = '{ "anyOf": [ { "field": "kind", "equals": "x" }, { "field": "Microsoft.Storage/storageAccounts/misspelt", "equals": "x" } ] }'; Expected = 'Unknown' }
        @{ Json = '{ "anyOf": [ { "field": "kind", "equals": "x" }, { "field": "kind", "equals": "y" } ] }'; Expected = 'False' }
        @{ Json = '{ "not": { "field": "kind", "equals": "x" } }'; Expected = 'True' }
        @{ Json = '{ "not": { "field": "Microsoft.Storage/storageAccounts/misspelt", "equals": "x" } }'; Expected = 'Unknown' }
    ) {
        Get-TestState -Json $Json | Should -Be $Expected
    }

    It 'traces every condition, with where it is, the value read and its state' {
        $result = Invoke-TestCondition -Json '{ "allOf": [ { "field": "kind", "equals": "x" }, { "not": { "field": "Microsoft.Storage/storageAccounts/absent", "exists": true } } ] }'
        $result.Trace.Count | Should -Be 2
        $result.Trace[0].Path | Should -Be 'if.allOf[0]'
        $result.Trace[0].Value | Should -Be "'StorageV2'"
        $result.Trace[0].State | Should -Be 'False'
        $result.Trace[1].Path | Should -Be 'if.allOf[1].not'
        $result.Trace[1].Value | Should -Be 'missing'
    }
}

Describe 'A value condition' {
    It '<Json> is <Expected>' -ForEach @(
        @{ Json = '{ "value": "[parameters(''effect'')]", "equals": "audit" }'; Expected = 'True' }
        @{ Json = '{ "value": "[toLower(parameters(''effect''))]", "equals": "audit" }'; Expected = 'True' }
        @{ Json = '{ "value": "[if(equals(parameters(''effect''), ''Audit''), ''yes'', ''no'')]", "equals": "yes" }'; Expected = 'True' }
        @{ Json = '{ "value": "[equals(parameters(''effect''), ''audit'')]", "equals": false }'; Expected = 'True' }
        @{ Json = '{ "value": "[length(parameters(''list''))]", "equals": 3 }'; Expected = 'True' }
        @{ Json = '{ "value": "[empty(parameters(''list''))]", "equals": false }'; Expected = 'True' }
        @{ Json = '{ "value": "[and(true(), not(false()), or(false(), true()))]", "equals": true }'; Expected = 'True' }
        @{ Json = '{ "value": "[concat(''a'', ''b'', ''''''c'')]", "equals": "ab''c" }'; Expected = 'True' }
        @{ Json = '{ "value": "[parameters(''list'')[1]]", "equals": "b" }'; Expected = 'True' }
        @{ Json = '{ "value": "[[not an expression]", "equals": "[[not an expression]" }'; Expected = 'True' }
        @{ Json = '{ "value": "[field(''Microsoft.Storage/storageAccounts/minimumTlsVersion'')]", "equals": "TLS1_2" }'; Expected = 'True' }
        @{ Json = '{ "value": "[field(''Microsoft.Storage/storageAccounts/absent'')]", "exists": false }'; Expected = 'True' }
        @{ Json = '{ "field": "location", "in": "[parameters(''list'')]" }'; Expected = 'False' }
        @{ Json = '{ "field": "location", "in": "[parameters(''one'')]" }'; Expected = 'True' }
        @{ Json = '{ "value": "[field(''Microsoft.Storage/storageAccounts/networkAcls.ipRules[*]'')]", "exists": true }'; Expected = 'True' }
        @{ Json = '{ "value": "[length(field(''Microsoft.Storage/storageAccounts/networkAcls.ipRules[*].value''))]", "equals": 2 }'; Expected = 'True' }
        @{ Json = '{ "value": "[field(''Microsoft.Storage/storageAccounts/missingList[*].x'')]", "exists": false }'; Expected = 'True' }
        @{ Json = '{ "field": "location", "notIn": [ "[parameters(''effect'')]", "eastus" ] }'; Expected = 'True' }
    ) {
        Get-TestState -Json $Json -Parameters @{ effect = 'Audit'; list = @('a', 'b', 'c'); one = @('westeurope') } | Should -Be $Expected
    }

    It 'reads a tag of a resource group without tags as an empty string, as measured in Azure' {
        Get-TestState -Json '{ "value": "[resourceGroup().tags[''owner'']]", "equals": "" }' -ResourceGroup @{ name = 'rg'; location = 'westeurope' } | Should -Be 'True'
    }

    It 'reads resourceGroup() when it is given, and is Unknown, naming the parameter, when it isn''t' {
        $json = '{ "value": "[resourceGroup().tags[''env'']]", "equals": "prod" }'
        Get-TestState -Json $json -ResourceGroup @{ name = 'rg'; location = 'westeurope'; tags = @{ env = 'prod' } } | Should -Be 'True'
        $result = Invoke-TestCondition -Json $json
        $result.State | Should -Be 'Unknown'
        $result.Trace[0].Reason | Should -BeLike '*-ResourceGroup*'
    }

    It 'reads a tag the resource group doesn''t have as an empty string, as measured in Azure (ADR-0025)' {
        $group = @{ name = 'rg'; location = 'westeurope'; tags = @{ env = 'prod' } }
        Get-TestState -Json '{ "value": "[resourceGroup().tags[''owner'']]", "equals": "" }' -ResourceGroup $group | Should -Be 'True'
        Get-TestState -Json '{ "value": "[resourceGroup().tags[''owner'']]", "exists": true }' -ResourceGroup $group | Should -Be 'True'
        Get-TestState -Json '{ "value": "[resourceGroup().nope]", "equals": "" }' -ResourceGroup $group | Should -Be 'Unknown' -Because 'only a tag reads as empty'
    }

    It 'reads a [*] field with an element that lacks it as Unknown in field()' {
        $resource = $Resource.Clone()
        $resource.properties = @{ networkAcls = @{ ipRules = @(@{ value = '1.2.3.4' }, @{ action = 'Allow' }) } }
        (Invoke-TestCondition -Resource $resource -Json '{ "value": "[field(''Microsoft.Storage/storageAccounts/networkAcls.ipRules[*].value'')]", "exists": true }').State | Should -Be 'Unknown'
    }

    It 'is Unknown, with the reason, for <Because>' -ForEach @(
        @{ Json = '{ "value": "[utcNow()]", "equals": "x" }'; Reason = "*utcNow()*doesn't cover yet*"; Because = 'a function the evaluator doesn''t cover' }
        @{ Json = '{ "value": "[parameters(''nope'')]", "equals": "x" }'; Reason = "*'nope'*no value*-Parameters*"; Because = 'a parameter with no value' }
        @{ Json = '{ "value": "[concat(''a'']", "equals": "x" }'; Reason = '*'; Because = 'an expression it can''t read' }
        @{ Json = '{ "value": "[parameters(''effect'').nope]", "equals": "x" }'; Reason = '*'; Because = 'a property of a string' }
        @{ Json = '{ "value": "[current()]", "equals": "x" }'; Reason = '*outside any count*'; Because = 'current() outside a count' }
    ) {
        $result = Invoke-TestCondition -Json $Json -Parameters @{ effect = 'Audit' }
        $result.State | Should -Be 'Unknown' -Because $Because
        $result.Trace[-1].Reason | Should -BeLike $Reason
    }
}

Describe 'A count' {
    It '<Because>: <Json> is <Expected>' -ForEach @(
        @{ Because = 'every element, without a where'; Json = '{ "count": { "field": "Microsoft.Storage/storageAccounts/networkAcls.ipRules[*]" }, "equals": 2 }'; Expected = 'True' }
        @{ Because = 'the elements its where passes'; Json = '{ "count": { "field": "Microsoft.Storage/storageAccounts/networkAcls.ipRules[*]", "where": { "field": "Microsoft.Storage/storageAccounts/networkAcls.ipRules[*].value", "like": "1.*" } }, "equals": 1 }'; Expected = 'True' }
        @{ Because = 'none, of a missing array'; Json = '{ "count": { "field": "Microsoft.Storage/storageAccounts/missingList[*]" }, "equals": 0 }'; Expected = 'True' }
        @{ Because = 'none, of an empty array'; Json = '{ "count": { "field": "Microsoft.Storage/storageAccounts/emptyList[*]" }, "less": 1 }'; Expected = 'True' }
        @{ Because = 'Unknown, of an alias it has no path for'; Json = '{ "count": { "field": "Microsoft.Storage/storageAccounts/misspelt[*]" }, "equals": 0 }'; Expected = 'Unknown' }
        @{ Because = 'the element by current()'; Json = '{ "count": { "field": "Microsoft.Storage/storageAccounts/networkAcls.ipRules[*]", "where": { "value": "[current(''Microsoft.Storage/storageAccounts/networkAcls.ipRules[*]'')]", "exists": true } }, "equals": 2 }'; Expected = 'True' }
        @{ Because = 'Unknown, for a property of current() in a field count, which Azure refuses'; Json = '{ "count": { "field": "Microsoft.Storage/storageAccounts/networkAcls.ipRules[*]", "where": { "value": "[current(''Microsoft.Storage/storageAccounts/networkAcls.ipRules[*]'').value]", "equals": "5.6.7.8" } }, "equals": 1 }'; Expected = 'Unknown' }
        @{ Because = 'a property of current() in a value count'; Json = '{ "count": { "value": [ { "v": "a" }, { "v": "b" } ], "name": "item", "where": { "value": "[current(''item'').v]", "equals": "b" } }, "equals": 1 }'; Expected = 'True' }
        @{ Because = 'Unknown, for field() of the counted array in its where, which Azure reports as an error'; Json = '{ "count": { "field": "Microsoft.Storage/storageAccounts/networkAcls.ipRules[*]", "where": { "value": "[field(''Microsoft.Storage/storageAccounts/networkAcls.ipRules[*].action'')]", "equals": "Allow" } }, "equals": 2 }'; Expected = 'Unknown' }
        @{ Because = 'a value''s list, by name'; Json = '{ "count": { "value": "[parameters(''list'')]", "name": "item", "where": { "value": "[current(''item'')]", "in": [ "a", "c" ] } }, "equals": 2 }'; Expected = 'True' }
        @{ Because = 'a literal list, by current()'; Json = '{ "count": { "value": [ "westeurope", "northeurope" ], "where": { "field": "location", "equals": "[current()]" } }, "greater": 0 }'; Expected = 'True' }
        @{ Because = 'nested, with each where reading its own element'; Json = '{ "count": { "value": [ "Allow", "Deny" ], "name": "action", "where": { "count": { "field": "Microsoft.Storage/storageAccounts/networkAcls.ipRules[*]", "where": { "field": "Microsoft.Storage/storageAccounts/networkAcls.ipRules[*].action", "equals": "[current(''action'')]" } }, "greater": 0 } }, "equals": 1 }'; Expected = 'True' }
        @{ Because = 'a value that isn''t a list'; Json = '{ "count": { "value": "[parameters(''effect'')]" }, "equals": 1 }'; Expected = 'Unknown' }
    ) {
        Get-TestState -Json $Json -Parameters @{ effect = 'Audit'; list = @('a', 'b', 'c') } | Should -Be $Expected -Because $Because
    }

    It 'is a range when its where is Unknown for some elements, and decides when the range does' {
        $where = '"where": { "field": "Microsoft.Storage/storageAccounts/misspelt", "equals": "x" }'
        $count = '{ "count": { "field": "Microsoft.Storage/storageAccounts/networkAcls.ipRules[*]", ' + $where + ' }, '
        Get-TestState -Json ($count + '"less": 3 }') | Should -Be 'True' -Because '0, 1 and 2 are all less than 3'
        Get-TestState -Json ($count + '"greater": 2 }') | Should -Be 'False' -Because 'none of 0, 1 and 2 is greater than 2'
        $result = Invoke-TestCondition -Json ($count + '"equals": 1 }')
        $result.State | Should -Be 'Unknown'
        $result.Trace[-1].Value | Should -Be 'between 0 and 2'
    }
}

Describe 'An ARM expression' {
    It '<Expression> is <Expected>' -ForEach @(
        @{ Expression = "[contains(parameters('object'), 'KEY')]"; Expected = $true }
        @{ Expression = "[contains(parameters('object'), 'nope')]"; Expected = $false }
        @{ Expression = "[contains(parameters('list'), 'b')]"; Expected = $true }
        @{ Expression = "[contains(parameters('list'), 'B')]"; Expected = $false }
        @{ Expression = "[contains('2001:db8::1', ':')]"; Expected = $true }
        @{ Expression = "[contains('abc', 'B')]"; Expected = $false }
        @{ Expression = "[tryGet(parameters('object'), 'key')]"; Expected = 'value' }
        @{ Expression = "[tryGet(parameters('object'), 'nope')]"; Expected = $null }
        @{ Expression = "[tryGet(parameters('nested'), 'a', 'b')]"; Expected = 'c' }
        @{ Expression = "[tryGet(parameters('nested'), 'a', 'nope')]"; Expected = $null }
        @{ Expression = "[length(split('a,b;c', parameters('delimiters')))]"; Expected = 3 }
        @{ Expression = "[split('a,b', ',')[1]]"; Expected = 'b' }
        @{ Expression = "[coalesce(tryGet(parameters('object'), 'nope'), 'fallback')]"; Expected = 'fallback' }
        @{ Expression = "[ipRangeContains('10.0.0.0/8', '10.255.255.255')]"; Expected = $true }
        @{ Expression = "[ipRangeContains('10.0.0.0/8', '11.0.0.0')]"; Expected = $false }
        @{ Expression = "[ipRangeContains('10.0.0.5-10.0.0.9', '10.0.0.9')]"; Expected = $true }
        @{ Expression = "[ipRangeContains('10.0.0.5-10.0.0.9', '10.0.0.10')]"; Expected = $false }
        @{ Expression = "[ipRangeContains('10.0.0.5', '10.0.0.5')]"; Expected = $true }
        @{ Expression = "[ipRangeContains('2001:db8::/32', '2001:db8:ffff::1')]"; Expected = $true }
        @{ Expression = "[ipRangeContains('2001:db8::/32', '2001:db9::1')]"; Expected = $false }
        @{ Expression = "[ipRangeContains('::/0', '10.0.0.1')]"; Expected = $false }
        @{ Expression = "[indexOf('abcDEF', 'cd')]"; Expected = 2 }
        @{ Expression = "[lastIndexOf('abcabc', 'B')]"; Expected = 4 }
        @{ Expression = "[indexOf('abc', 'z')]"; Expected = -1 }
        @{ Expression = "[string(parameters('nested'))]"; Expected = '{"a":{"b":"c"}}' }
        @{ Expression = "[string(parameters('list'))]"; Expected = '["a","b","c"]' }
        @{ Expression = "[string(parameters('keyed'))]"; Expected = '{"keys":"x"}' }
        @{ Expression = "[string(length(parameters('list')))]"; Expected = '3' }
        @{ Expression = "[string('it''s')]"; Expected = "it's" }
        @{ Expression = "[concat('a', 'b')]"; Expected = 'ab' }
        @{ Expression = "[toUpper('a')]"; Expected = 'A' }
        @{ Expression = "[ concat( 'a' , 'b' ) ]"; Expected = 'ab' }
        @{ Expression = "[length(concat(parameters('list'), parameters('list')))]"; Expected = 6 }
        @{ Expression = "[if(true(), 'yes', parameters('missing'))]"; Expected = 'yes' }
        @{ Expression = "[equals('A', 'a')]"; Expected = $false }
        @{ Expression = "[greaterOrEquals('2023-05-01', '2019-04-01')]"; Expected = $true }
        @{ Expression = "[greaterOrEquals('2019-04-01', '2019-04-01')]"; Expected = $true }
        @{ Expression = "[greaterOrEquals('2018-11-01', '2019-04-01')]"; Expected = $false }
        @{ Expression = "[greater(2, 1)]"; Expected = $true }
        @{ Expression = "[greater(1, 1)]"; Expected = $false }
        @{ Expression = "[less(length(parameters('list')), 4)]"; Expected = $true }
        @{ Expression = "[lessOrEquals(3, length(parameters('list')))]"; Expected = $true }
        @{ Expression = "[less('A', 'a')]"; Expected = $true }
        @{ Expression = "[greaterOrEquals('A', 'a')]"; Expected = $false }
    ) {
        $result = InModuleScope Bylaw -Parameters @{ Expression = $Expression } {
            param($Expression)
            $parameters = @{ list = @('a', 'b', 'c'); object = @{ key = 'value' }; nested = @{ a = @{ b = 'c' } }; delimiters = @(',', ';'); keyed = @{ keys = 'x' } }
            $context = New-BylawEvaluatorContext -Resource @{} -Parameters $parameters
            Invoke-BylawEvaluatorExpression -Expression $Expression -Context $context
        }
        $result | Should -Be $Expected
    }

    It 'can''t decide <Expression>, as <Because>' -ForEach @(
        @{ Expression = "[ipRangeContains('10.0.0.0/8', '2001:db8::1')]"; Because = 'Azure fails the evaluation of an IPv4 range with an IPv6 address' }
        @{ Expression = "[ipRangeContains('10.0.0.0/33', '10.0.0.1')]"; Because = 'the prefix is too long' }
        @{ Expression = "[ipRangeContains('not an address', '10.0.0.1')]"; Because = 'it isn''t an address' }
        @{ Expression = "[tryGet(requestContext().identity, 'appid')]"; Because = 'Azure fails the evaluation of a claim the identity lacks' }
        @{ Expression = "[requestContext().clientIpAddress]"; Because = 'there''s no -RequestContext' }
        @{ Expression = "[string(true())]"; Because = 'how Azure writes a boolean isn''t measured' }
        @{ Expression = "[indexOf(parameters('list'), 'a')]"; Because = 'it covers indexOf() of text only' }
        @{ Expression = "[indexOf('abc', '')]"; Because = 'it doesn''t decide a search for empty text' }
        @{ Expression = "[concat('a', -)]"; Because = 'a minus sign with no digits isn''t a number' }
        @{ Expression = "[less('1', 2)]"; Because = 'ARM doesn''t compare text with a number' }
        @{ Expression = "[greater(true(), false())]"; Because = 'ARM doesn''t compare booleans' }
        @{ Expression = "[greaterOrEquals(requestContext().apiVersion, '2019-04-01')]"; Because = 'there''s no -RequestContext' }
    ) {
        $request = if ($Expression -like '*tryGet*') { @{ identity = @{ idtyp = 'app' } } }
        {
            InModuleScope Bylaw -Parameters @{ Expression = $Expression; Request = $request } {
                param($Expression, $Request)
                $context = New-BylawEvaluatorContext -Resource @{} -Parameters @{} -RequestContext $Request
                Invoke-BylawEvaluatorExpression -Expression $Expression -Context $context
            }
        } | Should -Throw -ExceptionType ([System.NotSupportedException])
    }
}

Describe 'A request context (ADR-0044)' {
    It 'reads the identity''s claims and the client''s address, ignoring the case of their names' {
        $request = @{ identity = @{ idtyp = 'app'; AppId = 'abc' }; clientIpAddress = '203.0.113.5' }
        Get-TestState -RequestContext $request -Json '{ "value": "[tryGet(requestContext().identity, ''appid'')]", "equals": "abc" }' | Should -Be 'True'
        Get-TestState -RequestContext $request -Json '{ "value": "[contains(requestContext().identity, ''oid'')]", "equals": false }' | Should -Be 'True'
        Get-TestState -RequestContext $request -Json '{ "value": "[ipRangeContains(''203.0.113.0/24'', requestContext().clientIpAddress)]", "equals": true }' | Should -Be 'True'
    }

    It 'is Unknown, naming the parameter, when there''s no request context' {
        $result = Invoke-TestCondition -Json '{ "value": "[requestContext().clientIpAddress]", "equals": "x" }'
        $result.State | Should -Be 'Unknown'
        $result.Trace[-1].Reason | Should -BeLike '*-RequestContext*'
    }
}

Describe 'Quick mode, for New-BylawTest''s searches' {
    It 'gives the same state as a full evaluation: <Json>' -ForEach @(
        @{ Json = '{ "anyOf": [ { "field": "location", "equals": "westeurope" }, { "field": "Microsoft.Storage/storageAccounts/minimumTlsVersion", "equals": "TLS1_0" } ] }' }
        @{ Json = '{ "allOf": [ { "field": "location", "equals": "uksouth" }, { "field": "Microsoft.Storage/storageAccounts/minimumTlsVersion", "equals": "TLS1_2" } ] }' }
        @{ Json = '{ "anyOf": [ { "value": "[unknownFunction()]", "equals": "x" }, { "field": "location", "equals": "westeurope" } ] }' }
        @{ Json = '{ "allOf": [ { "value": "[unknownFunction()]", "equals": "x" }, { "field": "location", "equals": "westeurope" } ] }' }
        @{ Json = '{ "not": { "anyOf": [ { "field": "kind", "equals": "BlobStorage" }, { "field": "tags[''cost center'']", "exists": true } ] } }' }
    ) {
        (Invoke-QuickCondition -Json $Json).State | Should -Be (Invoke-TestCondition -Json $Json).State
    }

    It 'stops an anyOf at its first true condition, and traces only what is Unknown' {
        $json = '{ "anyOf": [ { "field": "location", "equals": "westeurope" }, { "field": "Microsoft.Storage/storageAccounts/minimumTlsVersion", "equals": "TLS1_0" } ] }'
        $quick = Invoke-QuickCondition -Json $json
        $quick.State | Should -Be 'True'
        $quick.Trace | Should -BeNullOrEmpty
        (Invoke-TestCondition -Json $json).Trace.Count | Should -Be 2 -Because 'a full evaluation traces every condition'
    }

    It 'still traces an Unknown condition, for the reason an Inconclusive result gives' {
        $quick = Invoke-QuickCondition -Json '{ "allOf": [ { "value": "[unknownFunction()]", "equals": "x" }, { "field": "location", "equals": "westeurope" } ] }'
        $quick.State | Should -Be 'Unknown'
        @($quick.Trace).Count | Should -Be 1
        $quick.Trace[0].State | Should -Be 'Unknown'
        $quick.Trace[0].Condition | Should -BeLike "value '``[unknownFunction()``]' equals 'x'"
    }

    It 'is off unless New-BylawTest turns it on' {
        InModuleScope Bylaw { (New-BylawEvaluatorContext -Resource @{ type = 'x' } -Parameters @{} -AliasPaths @{}).Quick } | Should -BeFalse
    }
}
