# ConvertTo-Bylaw (ADR-0039): each pattern the decompiler recognises, and what it reports.

BeforeAll {
    Import-Module -Name (Join-Path $PSScriptRoot '../../../src/Bylaw.psd1') -Force
    # Bylaw's console report (errors as blocks, and the summary) isn't what these tests read (ADR-0037).
    $PSDefaultParameterValues['Build-Bylaw:InformationAction'] = 'Ignore'
    $PSDefaultParameterValues['ConvertTo-Bylaw:InformationAction'] = 'Ignore'

    function Format-TestDefinition {
        # A plain JSON definition with the given if condition, parameters and effect.
        param(
            [Parameter(Mandatory)] [string] $Name,
            [Parameter(Mandatory)] [string] $If,
            [string] $Parameters = '',
            [string] $Effect = '"Deny"',
            [string] $Type = 'Microsoft.Storage/storageAccounts'
        )
        $condition = if ($Type) { "{ ""allOf"": [ { ""field"": ""type"", ""equals"": ""$Type"" }, $If ] }" } else { $If }
        $parameterJson = if ($Parameters) { """parameters"": { $Parameters }," } else { '' }
        "{ ""name"": ""$Name"", ""properties"": { ""displayName"": ""$Name"", ""policyType"": ""Custom"", ""mode"": ""Indexed"", $parameterJson ""policyRule"": { ""if"": $condition, ""then"": { ""effect"": $Effect } } } }"
    }

    $storage = 'Microsoft.Storage/storageAccounts'
    $nsg = 'Microsoft.Network/networkSecurityGroups'
    $script:Cases = [ordered]@{
        'strict-not-be'          = Format-TestDefinition -Name 'strict-not-be' -If "{ ""anyOf"": [ { ""field"": ""$storage/allowSharedKeyAccess"", ""exists"": false }, { ""field"": ""$storage/allowSharedKeyAccess"", ""equals"": true } ] }"
        'if-present-be'          = Format-TestDefinition -Name 'if-present-be' -If "{ ""allOf"": [ { ""field"": ""$storage/minimumTlsVersion"", ""exists"": true }, { ""field"": ""$storage/minimumTlsVersion"", ""notEquals"": ""TLS1_2"" } ] }"
        'if-present-not-be'      = Format-TestDefinition -Name 'if-present-not-be' -If "{ ""field"": ""$storage/allowBlobPublicAccess"", ""equals"": true }"
        'each-strict'            = Format-TestDefinition -Name 'each-strict' -Type $nsg -If "{ ""count"": { ""field"": ""$nsg/securityRules[*]"", ""where"": { ""anyOf"": [ { ""field"": ""$nsg/securityRules[*].description"", ""exists"": false }, { ""field"": ""$nsg/securityRules[*].description"", ""equals"": """" } ] } }, ""greater"": 0 }"
        'count-where'            = Format-TestDefinition -Name 'count-where' -Type $nsg -If "{ ""count"": { ""field"": ""$nsg/securityRules[*]"", ""where"": { ""field"": ""$nsg/securityRules[*].direction"", ""equals"": ""Inbound"" } }, ""greater"": 5 }"
        'value-condition'        = Format-TestDefinition -Name 'value-condition' -Parameters '"mode": { "type": "String", "defaultValue": "strict" }' -If "{ ""allOf"": [ { ""value"": ""[parameters('mode')]"", ""equals"": ""strict"" }, { ""field"": ""$storage/supportsHttpsTrafficOnly"", ""notEquals"": true } ] }"
        'tag'                    = Format-TestDefinition -Name 'tag' -If "{ ""field"": ""tags['CostCenter']"", ""exists"": false }"
        'resource-group-tag'     = Format-TestDefinition -Name 'resource-group-tag' -If "{ ""field"": ""tags['CostCenter']"", ""notEquals"": ""[resourceGroup().tags['CostCenter']]"" }"
        'json-name'              = Format-TestDefinition -Name 'json-name' -Parameters '"VMSku": { "type": "String", "defaultValue": "Standard_D2s_v5" }' -If "{ ""field"": ""$storage/minimumTlsVersion"", ""notEquals"": ""[parameters('VMSku')]"" }"
        'effect-parameter'       = Format-TestDefinition -Name 'effect-parameter' -Parameters '"effect": { "type": "String", "allowedValues": [ "Audit", "Disabled" ], "defaultValue": "Audit" }' -Effect '"[parameters(''effect'')]"' -If "{ ""field"": ""$storage/minimumTlsVersion"", ""notEquals"": ""TLS1_2"" }"
        'raw'                    = Format-TestDefinition -Name 'raw' -If "{ ""not"": { ""field"": ""$storage/minimumTlsVersion"", ""greater"": ""TLS1_0"" } }"
        'single-child-any-of'    = Format-TestDefinition -Name 'single-child-any-of' -Type '' -If "{ ""anyOf"": [ { ""allOf"": [ { ""field"": ""type"", ""equals"": ""$storage"" }, { ""field"": ""$storage/minimumTlsVersion"", ""notEquals"": ""TLS1_2"" } ] } ] }"
        'type-always-present'    = Format-TestDefinition -Name 'type-always-present' -Type '' -If '{ "field": "type", "notIn": [ "Microsoft.Automation/automationAccounts/runbooks", "Microsoft.Automation/automationAccounts/variables" ] }'
        'name-always-present'    = Format-TestDefinition -Name 'name-always-present' -If '{ "field": "name", "like": "tmp*" }'
        'not-field'              = Format-TestDefinition -Name 'not-field' -If "{ ""not"": { ""field"": ""$storage/minimumTlsVersion"", ""equals"": ""TLS1_2"" } }"
        'not-value-like'         = Format-TestDefinition -Name 'not-value-like' -If '{ "not": { "value": "[resourceGroup().name]", "like": "FL_*" } }'
        'not-value-contains'     = Format-TestDefinition -Name 'not-value-contains' -If "{ ""not"": { ""value"": ""[replace(field('$storage/minimumTlsVersion'), ' ', '')]"", ""contains"": ""TLS"" } }"
        'not-value-current'      = Format-TestDefinition -Name 'not-value-current' -Type $nsg -If "{ ""count"": { ""field"": ""$nsg/securityRules[*]"", ""where"": { ""not"": { ""value"": ""[current('$nsg/securityRules[*].access')]"", ""equals"": ""Deny"" } } }, ""greater"": 0 }"
        'not-value-ordering'     = Format-TestDefinition -Name 'not-value-ordering' -If '{ "not": { "value": "[requestContext().apiVersion]", "greaterOrEquals": "2020-09-01" } }'
        'each-where'             = Format-TestDefinition -Name 'each-where' -Type $nsg -If "{ ""count"": { ""field"": ""$nsg/securityRules[*]"", ""where"": { ""allOf"": [ { ""field"": ""$nsg/securityRules[*].direction"", ""equals"": ""Inbound"" }, { ""field"": ""$nsg/securityRules[*].access"", ""equals"": ""Allow"" }, { ""field"": ""$nsg/securityRules[*].sourceAddressPrefix"", ""notIn"": [ ""10.0.0.0/8"", ""VirtualNetwork"" ] } ] } }, ""greater"": 0 }"
        'count-none'             = Format-TestDefinition -Name 'count-none' -Type $nsg -If "{ ""count"": { ""field"": ""$nsg/securityRules[*]"", ""where"": { ""allOf"": [ { ""field"": ""$nsg/securityRules[*].direction"", ""equals"": ""Inbound"" }, { ""field"": ""$nsg/securityRules[*].access"", ""equals"": ""Allow"" } ] } }, ""greater"": 0 }"
        'each-where-same-field'  = Format-TestDefinition -Name 'each-where-same-field' -Type $nsg -If "{ ""count"": { ""field"": ""$nsg/securityRules[*]"", ""where"": { ""allOf"": [ { ""field"": ""$nsg/securityRules[*].access"", ""equals"": ""Allow"" }, { ""field"": ""$nsg/securityRules[*].priority"", ""exists"": true }, { ""field"": ""$nsg/securityRules[*].priority"", ""less"": 100 } ] } }, ""greater"": 0 }"
        'not-negated'            = Format-TestDefinition -Name 'not-negated' -If "{ ""not"": { ""field"": ""$storage/minimumTlsVersion"", ""notLike"": ""TLS1_*"" } }"
        'not-exists'             = Format-TestDefinition -Name 'not-exists' -If "{ ""not"": { ""field"": ""$storage/minimumTlsVersion"", ""exists"": true } }"
        'not-element'            = Format-TestDefinition -Name 'not-element' -Type $nsg -If "{ ""count"": { ""field"": ""$nsg/securityRules[*]"", ""where"": { ""not"": { ""field"": ""$nsg/securityRules[*].direction"", ""equals"": ""Inbound"" } } }, ""greater"": 0 }"
        'not-array'              = Format-TestDefinition -Name 'not-array' -Type $nsg -If "{ ""not"": { ""field"": ""$nsg/securityRules[*].direction"", ""equals"": ""Inbound"" } }"
        'not-array-element'      = Format-TestDefinition -Name 'not-array-element' -Type "$nsg/securityRules" -If "{ ""not"": { ""field"": ""$nsg/securityRules/destinationPortRanges[*]"", ""notEquals"": ""*"" } }"
        'not-array-nested'       = Format-TestDefinition -Name 'not-array-nested' -Type $nsg -If "{ ""not"": { ""field"": ""$nsg/securityRules[*].destinationPortRanges[*]"", ""notEquals"": ""*"" } }"
        'not-any-group'          = Format-TestDefinition -Name 'not-any-group' -If "{ ""not"": { ""anyOf"": [ { ""field"": ""$storage/minimumTlsVersion"", ""equals"": ""TLS1_2"" }, { ""field"": ""$storage/supportsHttpsTrafficOnly"", ""equals"": true } ] } }"
        'not-all-group'          = Format-TestDefinition -Name 'not-all-group' -If "{ ""not"": { ""allOf"": [ { ""field"": ""$storage/minimumTlsVersion"", ""equals"": ""TLS1_2"" }, { ""field"": ""$storage/supportsHttpsTrafficOnly"", ""equals"": true } ] } }"
        'current-element'        = Format-TestDefinition -Name 'current-element' -Type $nsg -Parameters '"allowed": { "type": "Array", "defaultValue": [] }' -If "{ ""count"": { ""field"": ""$nsg/securityRules[*]"", ""where"": { ""value"": ""[current('$nsg/securityRules[*]')]"", ""notIn"": ""[parameters('allowed')]"" } }, ""greater"": 0 }"
        'current-in-value-count' = Format-TestDefinition -Name 'current-in-value-count' -Type $nsg -Parameters '"allowed": { "type": "Array", "defaultValue": [] }' -If "{ ""count"": { ""field"": ""$nsg/securityRules[*]"", ""where"": { ""count"": { ""value"": ""[parameters('allowed')]"", ""name"": ""item"", ""where"": { ""value"": ""[current('$nsg/securityRules[*]')]"", ""equals"": ""[current('item')]"" } }, ""greater"": 0 } }, ""greater"": 0 }"
        'current-other-spelling' = Format-TestDefinition -Name 'current-other-spelling' -Type $nsg -Parameters '"allowed": { "type": "Array", "defaultValue": [] }' -If "{ ""count"": { ""field"": ""$nsg/SecurityRules[*]"", ""where"": { ""value"": ""[current('$nsg/SecurityRules[*]')]"", ""notIn"": ""[parameters('allowed')]"" } }, ""greater"": 0 }"
        'not-value-count'        = Format-TestDefinition -Name 'not-value-count' -Type '' -Parameters '"mandatoryTags": { "type": "Array", "defaultValue": [] }' -If '{ "not": { "count": { "name": "tagcount", "value": "[parameters(''mandatoryTags'')]", "where": { "field": "tags", "containsKey": "[current(''tagcount'')]" } }, "equals": "[length(parameters(''mandatoryTags''))]" } }'
        'not-rg-tag-count'       = Format-TestDefinition -Name 'not-rg-tag-count' -Type '' -Parameters '"mandatoryTags": { "type": "Array", "defaultValue": [] }' -If '{ "not": { "count": { "name": "tagnullcount", "value": "[parameters(''mandatoryTags'')]", "where": { "value": "[resourceGroup().tags[current(''tagnullcount'')]]", "notMatch": "" } }, "equals": "[length(parameters(''mandatoryTags''))]" } }'
        'not-field-count'        = Format-TestDefinition -Name 'not-field-count' -Type $nsg -If "{ ""not"": { ""count"": { ""field"": ""$nsg/securityRules[*]"" }, ""greater"": 3 } }"
        'not-count-expression'   = Format-TestDefinition -Name 'not-count-expression' -Type '' -Parameters '"mandatoryTags": { "type": "Array", "defaultValue": [] }' -If '{ "not": { "count": { "value": "[parameters(''mandatoryTags'')]" }, "greater": "[length(parameters(''mandatoryTags''))]" } }'
        'unused-guard-or'        = Format-TestDefinition -Name 'unused-guard-or' -If "{ ""anyOf"": [ { ""field"": ""$storage/supportsHttpsTrafficOnly"", ""exists"": false }, { ""field"": ""$storage/supportsHttpsTrafficOnly"", ""notEquals"": true } ] }"
        'unused-guard-and'       = Format-TestDefinition -Name 'unused-guard-and' -If "{ ""allOf"": [ { ""field"": ""$storage/minimumTlsVersion"", ""exists"": true }, { ""field"": ""$storage/minimumTlsVersion"", ""less"": ""TLS1_2"" } ] }"
        'guard-second-or'        = Format-TestDefinition -Name 'guard-second-or' -If "{ ""anyOf"": [ { ""field"": ""$storage/allowBlobPublicAccess"", ""equals"": ""true"" }, { ""field"": ""$storage/allowBlobPublicAccess"", ""exists"": ""false"" } ] }"
        'guard-second-and'       = Format-TestDefinition -Name 'guard-second-and' -If "{ ""allOf"": [ { ""field"": ""$storage/minimumTlsVersion"", ""notEquals"": ""TLS1_2"" }, { ""field"": ""$storage/minimumTlsVersion"", ""exists"": ""true"" } ] }"
        'array-equals'           = Format-TestDefinition -Name 'array-equals' -Type $nsg -If "{ ""field"": ""$nsg/securityRules[*].direction"", ""equals"": ""Inbound"" }"
        'array-not-equals'       = Format-TestDefinition -Name 'array-not-equals' -Type $nsg -If "{ ""field"": ""$nsg/securityRules[*].direction"", ""notEquals"": ""Inbound"" }"
        'array-in-count'         = Format-TestDefinition -Name 'array-in-count' -Type $nsg -If "{ ""count"": { ""field"": ""$nsg/securityRules[*]"", ""where"": { ""field"": ""$nsg/securityRules[*].destinationPortRanges[*]"", ""equals"": ""*"" } }, ""greater"": 0 }"
        'array-greater'          = Format-TestDefinition -Name 'array-greater' -Type $nsg -If "{ ""field"": ""$nsg/securityRules[*].priority"", ""greater"": 100 }"
        'not-array-in-count'     = Format-TestDefinition -Name 'not-array-in-count' -Type $nsg -If "{ ""count"": { ""field"": ""$nsg/securityRules[*]"", ""where"": { ""not"": { ""field"": ""$nsg/securityRules[*].destinationPortRanges[*]"", ""notEquals"": ""*"" } } }, ""greater"": 0 }"
        'any-type'               = Format-TestDefinition -Name 'any-type' -Type '' -If '{ "field": "location", "notIn": [ "westeurope", "northeurope" ] }'
        'when'                   = Format-TestDefinition -Name 'when' -If "{ ""allOf"": [ { ""field"": ""kind"", ""equals"": ""StorageV2"" }, { ""field"": ""$storage/minimumTlsVersion"", ""notEquals"": ""TLS1_2"" } ] }"
        'initiative'             = '{ "name": "initiative", "properties": { "displayName": "I", "parameters": { "tagName": { "type": "String", "defaultValue": "CostCenter" } }, "policyDefinitions": [ { "policyDefinitionReferenceId": "inherit", "policyDefinitionId": "/providers/Microsoft.Authorization/policyDefinitions/cd3aa116-8754-49c9-a813-ad46512ece54", "parameters": { "tagName": { "value": "[parameters(''tagName'')]" } }, "groupNames": [ "Tags" ] }, { "policyDefinitionReferenceId": "custom", "policyDefinitionId": "/providers/Microsoft.Management/managementGroups/contoso/providers/Microsoft.Authorization/policyDefinitions/custom-policy-with-a-long-name", "definitionVersion": "1.*.*" } ], "policyDefinitionGroups": [ { "name": "Tags", "displayName": "Tagging" } ] } }'
        'initiative-name-plain'  = '{ "name": "initiative-name-plain", "properties": { "displayName": "I", "policyDefinitions": [ { "policyDefinitionReferenceId": "x", "policyDefinitionName": "x" } ] } }'
        'initiative-raw-value'   = '{ "name": "initiative-raw-value", "properties": { "displayName": "I", "policyDefinitions": [ { "policyDefinitionReferenceId": "x", "policyDefinitionId": "/providers/Microsoft.Authorization/policyDefinitions/cd3aa116-8754-49c9-a813-ad46512ece54", "parameters": { "tagName": "CostCenter" } } ] } }'
        'exists-string'          = Format-TestDefinition -Name 'exists-string' -If "{ ""field"": ""$storage/minimumTlsVersion"", ""exists"": ""false"" }"
        'type-parameter'         = Format-TestDefinition -Name 'type-parameter' -Type '' -Parameters '"resourceType": { "type": "String", "defaultValue": "Microsoft.Storage/storageAccounts" }' -If '{ "allOf": [ { "field": "type", "equals": "[parameters(''resourceType'')]" }, { "field": "location", "notEquals": "global" } ] }'
        'parameter-casing'       = Format-TestDefinition -Name 'parameter-casing' -Parameters '"tlsVersion": { "type": "String", "defaultValue": "TLS1_2" }' -If "{ ""field"": ""$storage/minimumTlsVersion"", ""notEquals"": ""[parameters('TLSVersion')]"" }"
        'unknown-in-condition'   = Format-TestDefinition -Name 'unknown-in-condition' -Type '' -If '{ "not": { "field": "Microsoft.Contoso/widgets/parts[*].name", "like": "snet-*" } }'
        'top-level-version'      = (Format-TestDefinition -Name 'top-level-version' -If '{ "field": "location", "notEquals": "global" }').Replace('"mode": "Indexed",', '"mode": "Indexed", "version": "1.0.0",')
        'same-type-name'         = Format-TestDefinition -Name 'same-type-name' -Effect '"DeployIfNotExists", "details": { "type": "Microsoft.Storage/storageAccounts", "name": "current", "roleDefinitionIds": [ "/providers/Microsoft.Authorization/roleDefinitions/17d1049b-9a84-46fb-8f53-869881c3d3ab" ], "deployment": { "properties": { "mode": "incremental", "template": { "resources": [] } } } }' -If '{ "field": "location", "notEquals": "global" }'
        'deployment-reference'   = Format-TestDefinition -Name 'deployment-reference' -Type 'Microsoft.Compute/virtualMachines' -Effect '"DeployIfNotExists", "details": { "type": "Microsoft.Compute/virtualMachines/extensions", "roleDefinitionIds": [ "/providers/Microsoft.Authorization/roleDefinitions/9980e02c-c2be-4d73-94e8-173b1dc7cf3c" ], "deployment": { "properties": { "mode": "incremental", "template": { "parameters": { "password": { "type": "securestring" } }, "resources": [] }, "parameters": { "password": { "reference": { "keyVault": { "id": "x" }, "secretName": "s" } } } } } }' -If '{ "field": "location", "notEquals": "global" }'
        'deployment-raw-value'   = Format-TestDefinition -Name 'deployment-raw-value' -Type 'Microsoft.Compute/virtualMachines' -Effect '"DeployIfNotExists", "details": { "type": "Microsoft.Compute/virtualMachines/extensions", "roleDefinitionIds": [ "/providers/Microsoft.Authorization/roleDefinitions/9980e02c-c2be-4d73-94e8-173b1dc7cf3c" ], "deployment": { "properties": { "mode": "incremental", "template": { "parameters": { "password": { "type": "string" } }, "resources": [] }, "parameters": { "password": "x" } } } }' -If '{ "field": "location", "notEquals": "global" }'
        'deny-action-write'      = Format-TestDefinition -Name 'deny-action-write' -Effect '"DenyAction", "details": { "actionNames": [ "write" ] }' -If "{ ""field"": ""tags['x']"", ""exists"": false }"
        'modify-no-role'         = Format-TestDefinition -Name 'modify-no-role' -Effect '"Modify", "details": { "roleDefinitionIds": [], "operations": [] }' -If "{ ""field"": ""tags['x']"", ""exists"": false }"
        # Community Policy's protect-resources-with-deny-action and the DSC and private DNS zone
        # policies (#156).
        'deny-action-parameter'  = Format-TestDefinition -Name 'deny-action-parameter' -Parameters '"cascadeBehavior": { "type": "String", "defaultValue": "deny" }' -Effect '"DenyAction", "details": { "actionNames": [ "delete" ], "cascadeBehaviors": { "resourceGroup": "[parameters(''cascadeBehavior'')]" } }' -If "{ ""field"": ""tags['x']"", ""exists"": false }"
        'related-type-expression' = Format-TestDefinition -Name 'related-type-expression' -Type 'Microsoft.Compute/virtualMachines' -Effect '"AuditIfNotExists", "details": { "type": "[if(equals(field(''type''), ''x''), ''Microsoft.Compute/virtualMachines/extensions'', ''Microsoft.HybridCompute/machines/extensions'')]" }' -If '{ "field": "location", "notEquals": "global" }'
        'deployment-name'        = Format-TestDefinition -Name 'deployment-name' -Type 'Microsoft.Compute/virtualMachines' -Effect '"DeployIfNotExists", "details": { "type": "Microsoft.Compute/virtualMachines/extensions", "roleDefinitionIds": [ "/providers/Microsoft.Authorization/roleDefinitions/9980e02c-c2be-4d73-94e8-173b1dc7cf3c" ], "deployment": { "properties": { "mode": "incremental", "name": "x", "template": { "resources": [] } } } }' -If '{ "field": "location", "notEquals": "global" }'
        'unknown-details'        = Format-TestDefinition -Name 'unknown-details' -Effect '"Audit", "details": { "something": true }' -If "{ ""field"": ""tags['x']"", ""exists"": false }"
        'modify'                 = Format-TestDefinition -Name 'modify' -Effect '"Modify", "details": { "roleDefinitionIds": [ "/providers/Microsoft.Authorization/roleDefinitions/4a9ae827-6dc8-4573-8ac7-8239d42aa03f" ], "conflictEffect": "audit", "operations": [ { "operation": "addOrReplace", "field": "tags[''Environment'']", "value": "Production" }, { "operation": "Remove", "field": "tags[''Temp'']" } ] }' -If "{ ""field"": ""tags['Environment']"", ""notEquals"": ""Production"" }"
        'append'                 = Format-TestDefinition -Name 'append' -Effect '"Append", "details": [ { "field": "Microsoft.Storage/storageAccounts/networkAcls.ipRules[*]", "value": { "value": "40.40.40.0/24", "action": "Allow" } } ]' -If "{ ""field"": ""$storage/networkAcls.defaultAction"", ""notEquals"": ""Deny"" }"
        'append-element'         = Format-TestDefinition -Name 'append-element' -Effect '"Append", "details": [ { "field": "Microsoft.Storage/storageAccounts/networkAcls.ipRules[*].action", "value": "Allow" } ]' -If "{ ""field"": ""$storage/networkAcls.ipRules[*].action"", ""notEquals"": ""Allow"" }"
        'deny-action'            = Format-TestDefinition -Name 'deny-action' -Effect '"DenyAction", "details": { "actionNames": [ "delete" ], "cascadeBehaviors": { "resourceGroup": "allow" } }' -If "{ ""field"": ""tags['Protected']"", ""equals"": ""true"" }"
        'manual'                 = Format-TestDefinition -Name 'manual' -Effect '"Manual", "details": { "defaultState": "Non-compliant" }' -If "{ ""field"": ""tags['x']"", ""exists"": false }"
        'manual-parameter'       = Format-TestDefinition -Name 'manual-parameter' -Parameters '"effect": { "type": "String", "allowedValues": [ "Manual", "Disabled" ], "defaultValue": "Manual" }' -Effect '"[parameters(''effect'')]"' -If "{ ""field"": ""tags['x']"", ""exists"": false }"
        'audit-if-not-exists'    = Format-TestDefinition -Name 'audit-if-not-exists' -Type 'Microsoft.Compute/virtualMachines' -Effect '"AuditIfNotExists", "details": { "type": "Microsoft.Compute/virtualMachines/extensions", "existenceScope": "subscription", "evaluationDelay": "AfterProvisioning", "existenceCondition": { "allOf": [ { "field": "Microsoft.Compute/virtualMachines/extensions/publisher", "equals": "Microsoft.Azure.Security" }, { "field": "Microsoft.Compute/virtualMachines/extensions/type", "equals": "IaaSAntimalware" } ] } }' -If '{ "field": "location", "notEquals": "global" }'
        'deploy-if-not-exists'   = Format-TestDefinition -Name 'deploy-if-not-exists' -Type 'Microsoft.Compute/virtualMachines' -Effect '"DeployIfNotExists", "details": { "type": "Microsoft.Compute/virtualMachines/extensions", "roleDefinitionIds": [ "/providers/Microsoft.Authorization/roleDefinitions/9980e02c-c2be-4d73-94e8-173b1dc7cf3c" ], "existenceCondition": { "field": "Microsoft.Compute/virtualMachines/extensions/publisher", "equals": "Microsoft.Azure.Security" }, "deployment": { "properties": { "mode": "incremental", "template": { "$schema": "https://schema.management.azure.com/schemas/2019-04-01/deploymentTemplate.json#", "contentVersion": "1.0.0.0", "parameters": { "vmName": { "type": "string" } }, "resources": [] }, "parameters": { "vmName": { "value": "[field(''name'')]" } } } } }' -If '{ "field": "location", "notEquals": "global" }'
        'deploy-subscription'    = Format-TestDefinition -Name 'deploy-subscription' -Type 'Microsoft.Compute/virtualMachines' -Effect '"DeployIfNotExists", "details": { "type": "Microsoft.Compute/virtualMachines/extensions", "roleDefinitionIds": [ "/providers/Microsoft.Authorization/roleDefinitions/9980e02c-c2be-4d73-94e8-173b1dc7cf3c" ], "existenceCondition": { "field": "Microsoft.Compute/virtualMachines/extensions/publisher", "equals": "Microsoft.Azure.Security" }, "deploymentScope": "subscription", "deployment": { "location": "northeurope", "properties": { "mode": "incremental", "template": { "$schema": "https://schema.management.azure.com/schemas/2019-04-01/deploymentTemplate.json#", "contentVersion": "1.0.0.0", "parameters": { "vmName": { "type": "string" } }, "resources": [] }, "parameters": { "vmName": { "value": "[field(''name'')]" } } } } }' -If '{ "field": "location", "notEquals": "global" }'
        'not-json'               = '{ "name": '
    }
    $script:Results = @{}
    # Some cases fail on purpose, and are reported as errors.
    foreach ($result in @($Cases.Values | ConvertTo-Bylaw -WarningAction SilentlyContinue -ErrorAction SilentlyContinue)) {
        if ($result.Name) {
            $script:Results[$result.Name] = $result
        }
        else {
            $script:Results['not-json'] = $result
        }
    }

    # An EPAC definition with the effect parameter Bylaw generates for a literal effect.
    $epacJson = @"
{ "`$schema": "https://raw.githubusercontent.com/Azure/enterprise-azure-policy-as-code/main/Schemas/policy-definition-schema.json",
  "name": "epac-literal", "properties": { "displayName": "E", "policyType": "Custom", "mode": "All", "metadata": { "version": "1.0.0", "category": "Storage" },
  "parameters": { "effect": { "type": "String", "metadata": { "displayName": "Effect", "description": "Enable or disable the execution of the policy" }, "allowedValues": [ "Audit", "Deny", "Disabled" ], "defaultValue": "Deny" } },
  "policyRule": { "if": { "allOf": [ { "field": "type", "equals": "$storage" }, { "field": "$storage/minimumTlsVersion", "notEquals": "TLS1_2" } ] }, "then": { "effect": "[parameters('effect')]" } } } }
"@
    $script:Epac = $epacJson | ConvertTo-Bylaw -WarningAction SilentlyContinue
}

AfterAll {
    Remove-Module -Name Bylaw -Force -ErrorAction SilentlyContinue
}

Describe 'ConvertTo-Bylaw' {
    Context 'statements' {
        It 'converts <Case>, proven equivalent' -ForEach @(
            @{ Case = 'strict-not-be'; Expected = 'Field allowSharedKeyAccess | Must -Not -Be $true' }
            @{ Case = 'if-present-be'; Expected = "Field minimumTlsVersion | Must -Be 'TLS1_2' -IfPresent" }
            @{ Case = 'if-present-not-be'; Expected = 'Field allowBlobPublicAccess | Must -Not -Be $true -IfPresent' }
            @{ Case = 'each-strict'; Expected = "Field description | Must -Not -Be '' -Strict" }
            @{ Case = 'count-where'; Expected = "Field direction | Must -Be 'Inbound'" }
            @{ Case = 'value-condition'; Expected = "Param Mode | Must -Be 'strict'" }
            @{ Case = 'tag'; Expected = 'Tag CostCenter | Must -Exist' }
            @{ Case = 'resource-group-tag'; Expected = 'Tag CostCenter | Must -Be (ResourceGroupTag CostCenter)' }
            @{ Case = 'json-name'; Expected = "JsonName = 'VMSku'" }
            @{ Case = 'effect-parameter'; Expected = 'Effect (Param Effect)' }
            @{ Case = 'any-type'; Expected = "Field location | Must -BeIn @('westeurope', 'northeurope')" }
            @{ Case = 'when'; Expected = "Field kind | Must -Be 'StorageV2'" }
            @{ Case = 'modify'; Expected = "Modify -Role 'Tag Contributor' -ConflictEffect Audit {*Tag Environment | AddOrReplace 'Production'*Tag Temp | Remove*}" }
            @{ Case = 'append'; Expected = "Append {*Field 'networkAcls.ipRules[*]' | Add ([ordered]@{ value = '40.40.40.0/24'; action = 'Allow' })*}" }
            @{ Case = 'append-element'; Expected = "Append {*Field 'networkAcls.ipRules[*].action' | Add 'Allow'*}" }
            @{ Case = 'deny-action'; Expected = 'DenyAction Delete -CascadeBehavior Allow' }
            @{ Case = 'manual'; Expected = 'Manual -DefaultState NonCompliant' }
            @{ Case = 'manual-parameter'; Expected = 'Manual -Effect (Param Effect)' }
            @{ Case = 'audit-if-not-exists'; Expected = "AuditIfNotExists 'Microsoft.Compute/virtualMachines/extensions' -ExistenceScope Subscription -EvaluationDelay AfterProvisioning {*Field publisher | Must -Be 'Microsoft.Azure.Security'*Field 'Microsoft.Compute/virtualMachines/extensions/type' | Must -Be 'IaaSAntimalware'*}" }
            @{ Case = 'exists-string'; Expected = 'Field minimumTlsVersion | Must -Exist' }
            # A one-child anyOf is its child, so the type inside it is still the Resource.
            @{ Case = 'single-child-any-of'; Expected = "Resource 'Microsoft.Storage/storageAccounts' {*Require 'minimumTlsVersion is TLS1_2' {*Field minimumTlsVersion | Must -Be 'TLS1_2'`n*" }
            # Every resource has a type and a name, so they take no -IfPresent.
            @{ Case = 'type-always-present'; Expected = "Field type | Must -BeIn @('Microsoft.Automation/automationAccounts/runbooks', 'Microsoft.Automation/automationAccounts/variables')`n" }
            @{ Case = 'name-always-present'; Expected = "Field name | Must -Not -BeLike 'tmp*'`n" }
            @{ Case = 'not-field'; Expected = "Field minimumTlsVersion | Must -Be 'TLS1_2'`n" }
            @{ Case = 'not-negated'; Expected = "Field minimumTlsVersion | Must -Not -BeLike 'TLS1_*' -IfPresent" }
            @{ Case = 'not-value-like'; Expected = "Arm '[resourceGroup().name]' | Must -BeLike 'FL_*'" }
            # ADR-0049: the conditions that select elements go in -Where, the rest in the requirement.
            @{ Case = 'each-where'; Expected = "Each 'securityRules[*]' -Where {`n                Field direction | Must -Be 'Inbound'`n                Field access | Must -Be 'Allow'`n            } {`n                Field sourceAddressPrefix | Must -BeIn @('10.0.0.0/8', 'VirtualNetwork') -Strict`n            }" }
            # Every condition selects: no element may match them all.
            @{ Case = 'count-none'; Expected = "Count 'securityRules[*]' -Where {`n                Field direction | Must -Be 'Inbound'`n                Field access | Must -Be 'Allow'`n            } | Must -Be 0" }
            # A field the requirement tests stays with it, guard and all, rather than in -Where.
            @{ Case = 'each-where-same-field'; Expected = "Each 'securityRules[*]' -Where {`n                Field access | Must -Be 'Allow'`n            } {`n                Field priority | Must -BeGreaterOrEqual 100`n            }" }
            @{ Case = 'not-value-contains'; Expected = "| Must -ContainText 'TLS'" }
            @{ Case = 'not-value-current'; Expected = "Arm '[current(''Microsoft.Network/networkSecurityGroups/securityRules[*].access'')]' | Must -Not -Be 'Deny'" }
            @{ Case = 'not-exists'; Expected = "Field minimumTlsVersion | Must -Exist`n" }
            @{ Case = 'not-element'; Expected = "Each 'securityRules[*]' {*Field direction | Must -Be 'Inbound' -Strict*}" }
            @{ Case = 'not-array'; Expected = "Require 'securityRules exists' {*Field securityRules | Must -Exist*}*Each 'securityRules[*]' {*Field direction | Must -Be 'Inbound' -Strict*}" }
            @{ Case = 'not-array-element'; Expected = "Each 'destinationPortRanges[*]' {*Element | Must -Not -Be '*'*}" }
            @{ Case = 'type-parameter'; Expected = "Resource * {*When {*Field type | Must -Be (Param ResourceType)*}*" }
            @{ Case = 'parameter-casing'; Expected = "Field minimumTlsVersion | Must -Be (Arm '[parameters(''TLSVersion'')]')" }
            @{ Case = 'initiative'; Expected = "PolicyDefinition -Id 'cd3aa116-8754-49c9-a813-ad46512ece54' -ReferenceId 'inherit' -Group 'Tags' -Parameters @{*tagName = (Param TagName)*}" }
            @{ Case = 'initiative'; Expected = "DefinitionGroup 'Tags' -DisplayName 'Tagging'" }
            @{ Case = 'initiative'; Expected = "    PolicyDefinition @{`n        Id          = '/providers/Microsoft.Management/managementGroups/contoso/providers/Microsoft.Authorization/policyDefinitions/custom-policy-with-a-long-name'`n        ReferenceId = 'custom'`n        Version     = '1.*.*'`n    }`n}*" }
            @{ Case = 'deploy-subscription'; Expected = "DeployIfNotExists 'Microsoft.Compute/virtualMachines/extensions' -Role 'Virtual Machine Contributor' {*        Deployment @{`n            TemplateFile = './templates/deploy-subscription.json'`n            Scope        = 'Subscription'`n            Location     = 'northeurope'`n            Parameters   = [ordered]@{`n                vmName = (Arm '[field(''name'')]')`n            }`n        }`n    }*" }
            @{ Case = 'deploy-if-not-exists'; Expected = "DeployIfNotExists 'Microsoft.Compute/virtualMachines/extensions' -Role 'Virtual Machine Contributor' {*Deployment -TemplateFile './templates/deploy-if-not-exists.json' -Parameters ([ordered]@{*vmName = (Arm '[field(''name'')]')*})*}" }
        ) {
            $result = $Results[$Case]
            $result.Status | Should -Be 'Converted' -Because (($result.Diagnostics | ForEach-Object { "$_" }) -join '; ')
            # Expected uses * for "anything between", so escape only the brackets.
            $result.Script | Should -BeLike "*$($Expected.Replace('[', '`[').Replace(']', '`]'))*"
        }

        It 'returns a DeployIfNotExists template, to be written beside the file' {
            $templates = $Results['deploy-if-not-exists'].Templates
            @($templates.Keys) | Should -Be @('templates/deploy-if-not-exists.json')
            $templates['templates/deploy-if-not-exists.json'] | Should -BeLike '*"contentVersion": "1.0.0.0"*'
        }

        It 'writes an EPAC member from the build by name, and reports a group the EPAC schema doesn''t allow' {
            $schema = '"$schema": "https://raw.githubusercontent.com/Azure/enterprise-azure-policy-as-code/main/Schemas/policy-set-definition-schema.json", '
            $members = '"policyDefinitions": [ { "policyDefinitionReferenceId": "require-tag", "policyDefinitionName": "require-tag" }, { "policyDefinitionReferenceId": "require-owner", "policyDefinitionName": "require-tag" } ]'
            $result = "{ $schema""name"": ""epac-initiative"", ""properties"": { ""displayName"": ""I"", ""metadata"": { ""version"": ""1.0.0"", ""category"": ""Tags"" }, $members } }" | ConvertTo-Bylaw -WarningAction SilentlyContinue
            $result.Status | Should -Be 'Converted' -Because (($result.Diagnostics | ForEach-Object { "$_" }) -join '; ')
            $result.Script | Should -BeLike "*Initiative 'epac-initiative' {*PolicyDefinition 'require-tag'`n*PolicyDefinition 'require-tag' -ReferenceId 'require-owner'*"

            $groups = '"policyDefinitionGroups": [ { "name": "Tags", "category": "General" } ]'
            $failed = "{ $schema""name"": ""epac-groups"", ""properties"": { ""displayName"": ""I"", ""metadata"": { ""version"": ""1.0.0"", ""category"": ""Tags"" }, $members, $groups } }" | ConvertTo-Bylaw -WarningAction SilentlyContinue -ErrorAction SilentlyContinue
            $failed.Status | Should -Be 'Failed'
            "$($failed.Diagnostics)" | Should -BeLike "*definition group 'Tags' has category, which the EPAC schema doesn't allow*"
        }

        It 'writes a member or group too long for one line with its options in a hashtable, one per line' {
            $long = 'A group whose description is long enough to take the line past the 120 characters a line has'
            $groups = "[ { ""name"": ""Compute"", ""category"": ""Compute"", ""description"": ""$long"" }, { ""name"": ""Short"", ""category"": ""S"" } ]"
            $members = '[ { "policyDefinitionReferenceId": "AuditDisksOsTrustedLaunch", "policyDefinitionId": "/providers/Microsoft.Authorization/policyDefinitions/b03bb370-5249-4ea4-9fce-2552e87e45fa", "definitionVersion": "1.*.*", "groupNames": [ "Compute", "Short" ], "parameters": { "effect": { "value": "Audit" } } } ]'
            $result = "{ ""name"": ""long-lines"", ""properties"": { ""displayName"": ""I"", ""policyDefinitions"": $members, ""policyDefinitionGroups"": $groups } }" | ConvertTo-Bylaw -WarningAction SilentlyContinue
            $result.Status | Should -Be 'Converted' -Because (($result.Diagnostics | ForEach-Object { "$_" }) -join '; ')
            $result.Script | Should -BeLike "*    DefinitionGroup 'Compute' @{`n        Category    = 'Compute'`n        Description = '$long'`n    }`n    DefinitionGroup 'Short' -Category 'S'`n*"
            $result.Script | Should -BeLike "*    PolicyDefinition @{`n        Id          = 'b03bb370-5249-4ea4-9fce-2552e87e45fa'`n        ReferenceId = 'AuditDisksOsTrustedLaunch'`n        Version     = '1.*.*'`n        Group       = @('Compute', 'Short')`n        Parameters  = @{`n            effect = 'Audit'`n        }`n    }`n*"
            $result.Script | Should -Not -BeLike '*$*= @{*'
        }

        It 'converts an initiative read from Azure, ignoring its members'' effectiveDefinitionVersion and latestDefinitionVersion' {
            $member = '{ "policyDefinitionReferenceId": "soft-delete", "policyDefinitionId": "/providers/Microsoft.Authorization/policyDefinitions/cd3aa116-8754-49c9-a813-ad46512ece54", "definitionVersion": "1.*.*", "effectiveDefinitionVersion": "1.0.0", "latestDefinitionVersion": "1.0.0" }'
            $result = "{ ""name"": ""from-azure"", ""properties"": { ""displayName"": ""I"", ""policyDefinitions"": [ $member ] } }" | ConvertTo-Bylaw -WarningAction SilentlyContinue
            $result.Status | Should -Be 'Converted' -Because (($result.Diagnostics | ForEach-Object { "$_" }) -join '; ')
            $result.Script | Should -BeLike "*-Version '1.*.*'*"
            $result.Script | Should -Not -BeLike '*effective*'
            $result.Script | Should -Not -BeLike '*latest*'
        }

        It 'names a member without a policyDefinitionReferenceId after its policy, with a warning (BYL6010)' {
            # Two members of the same built-in policy, and a custom one whose name another member already uses as its reference ID.
            $builtIn = '/providers/Microsoft.Authorization/policyDefinitions/cccc23c7-8427-4f53-ad12-b6a63eb452b3'
            $custom = '/providers/Microsoft.Management/managementGroups/contoso/providers/Microsoft.Authorization/policyDefinitions/allowed-skus'
            $members = "[ { ""policyDefinitionId"": ""$builtIn"", ""parameters"": { ""listOfAllowedSKUs"": { ""value"": [ ""Standard_D2s_v3"" ] } } }, { ""policyDefinitionId"": ""$builtIn"" }, { ""policyDefinitionReferenceId"": ""allowed-skus"", ""policyDefinitionId"": ""$builtIn"" }, { ""policyDefinitionId"": ""$custom"" } ]"
            $definition = "{ ""name"": ""no-reference-ids"", ""properties"": { ""displayName"": ""I"", ""policyDefinitions"": $members } }"
            $result = $definition | ConvertTo-Bylaw -WarningAction SilentlyContinue
            $result.Status | Should -Be 'Converted' -Because (($result.Diagnostics | ForEach-Object { "$_" }) -join '; ')
            $result.Script | Should -BeLike "*PolicyDefinition @{*ReferenceId = 'cccc23c7-8427-4f53-ad12-b6a63eb452b3'*Parameters  = @{*PolicyDefinition -Id 'cccc23c7-8427-4f53-ad12-b6a63eb452b3' -ReferenceId 'cccc23c7-8427-4f53-ad12-b6a63eb452b3-2'`n*-ReferenceId 'allowed-skus'`n*ReferenceId = 'allowed-skus-2'*"
            $warning = @($result.Diagnostics | Where-Object Code -EQ 'BYL6010')
            $warning.Count | Should -Be 1
            $warning[0].Message | Should -BeLike "3 member(s) have no policyDefinitionReferenceId, so they are named after their policies: 'cccc23c7-8427-4f53-ad12-b6a63eb452b3', 'cccc23c7-8427-4f53-ad12-b6a63eb452b3-2', 'allowed-skus-2'.*set -ReferenceId to the ID Azure gave each member*"

            # The input is left as it is: the proof fills the names into a copy.
            $parsed = $definition | ConvertFrom-Json -AsHashtable
            $null = $parsed | ConvertTo-Bylaw -WarningAction SilentlyContinue
            @($parsed.properties.policyDefinitions | Where-Object { $_.ContainsKey('policyDefinitionReferenceId') }).Count | Should -Be 1
        }

        It 'converts text with curly quotes, which PowerShell also reads as single quotes' {
            # U+2018 to U+201B, as Word types them: each ended the string it was written in.
            $quotes = -join ([char[]] (0x2018..0x201B))
            $text = "Storage accounts shouldn$([char] 0x2019)t allow $quotes public access"
            $definition = @{
                name       = 'curly-quotes'
                properties = @{
                    displayName = $text
                    description = $text
                    mode        = 'Indexed'
                    parameters  = @{ tier = @{ type = 'String'; allowedValues = @($text, 'Hot'); defaultValue = 'Hot'; metadata = @{ displayName = $text } } }
                    policyRule  = @{
                        if   = @{ allOf = @(
                                @{ field = 'type'; equals = 'Microsoft.Storage/storageAccounts' }
                                @{ field = 'Microsoft.Storage/storageAccounts/accessTier'; notEquals = "[parameters('tier')]" }
                            )
                        }
                        then = @{ effect = 'Audit' }
                    }
                }
            } | ConvertTo-Json -Depth 20
            $result = $definition | ConvertTo-Bylaw -WarningAction SilentlyContinue
            $result.Status | Should -Be 'Converted' -Because (($result.Diagnostics | ForEach-Object { "$_" }) -join '; ')
        }

        It 'names an EPAC member without a policyDefinitionReferenceId by its policy name alone' {
            $schema = '"$schema": "https://raw.githubusercontent.com/Azure/enterprise-azure-policy-as-code/main/Schemas/policy-set-definition-schema.json", '
            $result = "{ $schema""name"": ""epac-no-reference-ids"", ""properties"": { ""displayName"": ""I"", ""metadata"": { ""version"": ""1.0.0"", ""category"": ""Tags"" }, ""policyDefinitions"": [ { ""policyDefinitionName"": ""require-tag"" } ] } }" | ConvertTo-Bylaw -WarningAction SilentlyContinue
            $result.Status | Should -Be 'Converted' -Because (($result.Diagnostics | ForEach-Object { "$_" }) -join '; ')
            $result.Script | Should -BeLike "*PolicyDefinition 'require-tag'`n*"
            $result.Diagnostics.Code | Should -Contain 'BYL6010'
        }

        It 'turns the effect parameter EPAC output generates for a keyword back into the keyword alone' {
            $json = (Format-TestDefinition -Name 'epac-modify' -Parameters '"effect": { "type": "String", "metadata": { "displayName": "Effect", "description": "Enable or disable the execution of the policy" }, "allowedValues": [ "Modify", "Disabled" ], "defaultValue": "Modify" }' -Effect '"[parameters(''effect'')]", "details": { "roleDefinitionIds": [ "/providers/Microsoft.Authorization/roleDefinitions/4a9ae827-6dc8-4573-8ac7-8239d42aa03f" ], "operations": [ { "operation": "addOrReplace", "field": "tags[''Environment'']", "value": "Production" } ] }' -If "{ ""field"": ""tags['Environment']"", ""notEquals"": ""Production"" }").Replace('{ "name"', '{ "$schema": "https://raw.githubusercontent.com/Azure/enterprise-azure-policy-as-code/main/Schemas/policy-definition-schema.json", "name"').Replace('"mode": "Indexed",', '"mode": "Indexed", "metadata": { "version": "1.0.0", "category": "Tags" },')
            $result = $json | ConvertTo-Bylaw -WarningAction SilentlyContinue
            $result.Status | Should -Be 'Converted' -Because (($result.Diagnostics | ForEach-Object { "$_" }) -join '; ')
            $result.Script | Should -BeLike "*Modify -Role 'Tag Contributor' {*"
            $result.Script | Should -Not -BeLike '*Parameter Effect*'
        }

        It 'converts EPAC without <Case>, which the EPAC build writes, and says so (BYL6019)' -ForEach @(
            @{ Case = 'an effect parameter''s metadata'; Effect = '"[parameters(''effect'')]"'; Parameters = '"tls": { "type": "String", "metadata": { "displayName": "TLS version" }, "defaultValue": "TLS1_2" }, "effect": { "type": "String", "allowedValues": [ "Audit", "Deny" ], "defaultValue": "Audit" }'; Added = @("parameter effect's displayName, 'Effect'", "parameter effect's description, 'Enable or disable the execution of the policy'") }
            @{ Case = 'an effect parameter''s description'; Effect = '"[parameters(''effect'')]"'; Parameters = '"tls": { "type": "String", "metadata": { "displayName": "TLS version" }, "defaultValue": "TLS1_2" }, "effect": { "type": "String", "metadata": { "displayName": "Effect" }, "allowedValues": [ "Audit", "Deny" ], "defaultValue": "Audit" }'; Added = @("parameter effect's description, 'Enable or disable the execution of the policy'") }
            @{ Case = 'a parameter''s display name'; Effect = '"[parameters(''effect'')]"'; Parameters = '"tls": { "type": "String", "defaultValue": "TLS1_2" }, "effect": { "type": "String", "metadata": { "displayName": "Effect", "description": "Enable or disable the execution of the policy" }, "allowedValues": [ "Audit", "Deny", "Disabled" ], "defaultValue": "Deny" }'; Added = @("parameter tls's displayName, 'Tls'") }
            @{ Case = 'an effect parameter for a literal effect'; Effect = '"Deny"'; Parameters = '"tls": { "type": "String", "metadata": { "displayName": "TLS version" }, "defaultValue": "TLS1_2" }'; Added = @('an effect parameter for its effect, Deny, which is its default') }
        ) {
            $json = (Format-TestDefinition -Name 'epac-incomplete' -Parameters $Parameters -Effect $Effect -If '{ "field": "Microsoft.Storage/storageAccounts/minimumTlsVersion", "notEquals": "[parameters(''tls'')]" }').Replace('{ "name"', '{ "$schema": "https://raw.githubusercontent.com/Azure/enterprise-azure-policy-as-code/main/Schemas/policy-definition-schema.json", "name"').Replace('"mode": "Indexed",', '"mode": "Indexed", "metadata": { "version": "1.0.0", "category": "Storage" },')
            $result = $json | ConvertTo-Bylaw -WarningAction SilentlyContinue
            $result.Status | Should -Be 'Converted' -Because (($result.Diagnostics | ForEach-Object { "$_" }) -join '; ')
            $information = @($result.Diagnostics | Where-Object Code -EQ 'BYL6019')
            $information.Count | Should -Be 1
            "$($information[0].Severity)" | Should -Be 'Information'
            foreach ($text in $Added) {
                $information[0].Message | Should -Match ([regex]::Escape($text))
            }
        }

        It 'reports nothing added for EPAC that has everything the EPAC build writes' {
            $json = (Format-TestDefinition -Name 'epac-complete' -Parameters '"effect": { "type": "String", "metadata": { "displayName": "Effect", "description": "Mine" }, "allowedValues": [ "Audit", "Deny" ], "defaultValue": "Audit" }' -Effect '"[parameters(''effect'')]"' -If '{ "field": "Microsoft.Storage/storageAccounts/minimumTlsVersion", "notEquals": "TLS1_2" }').Replace('{ "name"', '{ "$schema": "https://raw.githubusercontent.com/Azure/enterprise-azure-policy-as-code/main/Schemas/policy-definition-schema.json", "name"').Replace('"mode": "Indexed",', '"mode": "Indexed", "metadata": { "version": "1.0.0", "category": "Storage" },')
            $result = $json | ConvertTo-Bylaw -WarningAction SilentlyContinue
            $result.Status | Should -Be 'Converted' -Because (($result.Diagnostics | ForEach-Object { "$_" }) -join '; ')
            @($result.Diagnostics | Where-Object Code -EQ 'BYL6019') | Should -BeNullOrEmpty
        }

        It 'still fails EPAC whose effect parameter has another display name, which the EPAC build doesn''t replace' {
            $json = (Format-TestDefinition -Name 'epac-other-name' -Parameters '"effect": { "type": "String", "metadata": { "displayName": "Mode" }, "allowedValues": [ "Audit", "Deny" ], "defaultValue": "Audit" }' -Effect '"[parameters(''effect'')]"' -If '{ "field": "Microsoft.Storage/storageAccounts/minimumTlsVersion", "notEquals": "TLS1_2" }').Replace('{ "name"', '{ "$schema": "https://raw.githubusercontent.com/Azure/enterprise-azure-policy-as-code/main/Schemas/policy-definition-schema.json", "name"').Replace('"mode": "Indexed",', '"mode": "Indexed", "metadata": { "version": "1.0.0", "category": "Storage" },')
            $result = $json | ConvertTo-Bylaw -WarningAction SilentlyContinue -ErrorAction SilentlyContinue
            $result.Status | Should -Be 'Failed'
            @($result.Diagnostics | Where-Object Code -EQ 'BYL6019') | Should -BeNullOrEmpty
        }

        It 'writes a count with -Where as written, and its comparison inverted' {
            $Results['count-where'].Script | Should -BeLike "*Count 'securityRules``[``*``]' -Where {*} | Must -BeLessOrEqual 5*"
        }

        It 'writes Field -Resource for a field of the resource in a count''s -Where (#90)' {
            # The existence condition of Batch/AuditDiagnosticLog_Audit.json, shortened. logs.enabled is
            # a legacy alias with no [*], so it is the diagnostic setting's, like storageAccountId.
            $condition = '{ "count": { "field": "Microsoft.Insights/diagnosticSettings/logs[*]", "where": { "allOf": [ { "field": "Microsoft.Insights/diagnosticSettings/logs.enabled", "equals": "true" }, { "anyOf": [ { "field": "Microsoft.Insights/diagnosticSettings/logs[*].retentionPolicy.enabled", "notEquals": "true" }, { "field": "Microsoft.Insights/diagnosticSettings/storageAccountId", "exists": false }, { "field": "tags[''env'']", "exists": false } ] } ] } }, "greaterOrEquals": 1 }'
            $json = Format-TestDefinition -Name 'count-resource-field' -Type 'Microsoft.Batch/batchAccounts' -If '{ "field": "location", "notEquals": "global" }' -Effect """AuditIfNotExists"", ""details"": { ""type"": ""Microsoft.Insights/diagnosticSettings"", ""existenceCondition"": $condition }"
            $result = $json | ConvertTo-Bylaw -WarningAction SilentlyContinue
            $result.Status | Should -Be 'Converted' -Because (($result.Diagnostics | ForEach-Object { "$_" }) -join '; ')
            $result.Script | Should -Not -BeLike '*Condition *'
            $result.Script | Should -BeLike "*Field logs.enabled -Resource | Must -Be 'true'*Field retentionPolicy.enabled | Must -Not -Be 'true'*Field storageAccountId -Resource | Must -Not -Exist*Tag env | Must -Not -Exist*"
        }
        It 'writes When for the conditions before the violation' {
            $Results['when'].Script | Should -BeLike '*When {*Field kind*}*Require*'
        }

        It 'writes Resource without a block when the rule has no other conditions' {
            $json = Format-TestDefinition -Name 'resource-only' -Type '' -If '{ "field": "type", "equals": "Microsoft.Compute/virtualMachines" }' -Effect '"AuditIfNotExists", "details": { "type": "Microsoft.Compute/virtualMachines/extensions" }'
            $result = $json | ConvertTo-Bylaw -WarningAction SilentlyContinue
            $result.Status | Should -Be 'Converted' -Because (($result.Diagnostics | ForEach-Object { "$_" }) -join '; ')
            $result.Script | Should -BeLike "*    Resource 'Microsoft.Compute/virtualMachines'`n`n    AuditIfNotExists 'Microsoft.Compute/virtualMachines/extensions'`n}*"
        }

        It 'writes every condition of an IfNotExists policy as When, since its if only picks resources (<Effect>)' -ForEach @(
            @{ Effect = 'AuditIfNotExists'; Details = '"type": "Microsoft.Compute/virtualMachines/extensions"' }
            @{ Effect = 'DeployIfNotExists'; Details = '"type": "Microsoft.Compute/virtualMachines/extensions", "roleDefinitionIds": [ "/providers/Microsoft.Authorization/roleDefinitions/9980e02c-c2be-4d73-94e8-173b1dc7cf3c" ], "deployment": { "properties": { "mode": "incremental", "template": { "resources": [] } } }' }
        ) {
            $json = Format-TestDefinition -Name 'select-only' -Type 'Microsoft.Compute/virtualMachines' -Parameters '"region": { "type": "String" }' -Effect """$Effect"", ""details"": { $Details }" -If '{ "allOf": [ { "field": "Microsoft.Compute/imagePublisher", "equals": "MicrosoftWindowsServer" }, { "field": "location", "equals": "[parameters(''region'')]" } ] }'
            $result = $json | ConvertTo-Bylaw -WarningAction SilentlyContinue
            $result.Status | Should -Be 'Converted' -Because (($result.Diagnostics | ForEach-Object { "$_" }) -join '; ')
            $result.Script | Should -BeLike "*When {`n            Field 'Microsoft.Compute/imagePublisher' | Must -Be 'MicrosoftWindowsServer'`n            Field location | Must -Be (Param Region)`n        }*"
            $result.Script | Should -Not -BeLike "*Resource 'Microsoft.Compute/virtualMachines' {*Require*$Effect*"
        }

        It 'leaves out the effect parameter''s display name and description when EPAC output gives it them' {
            $result = ConvertTo-Bylaw -Path (Join-Path $PSScriptRoot '../../../examples/key-vault/key-vault-deploy-diagnostics.json') -WarningAction SilentlyContinue
            $result.Status | Should -Be 'Converted' -Because (($result.Diagnostics | ForEach-Object { "$_" }) -join '; ')
            $result.Script | Should -BeLike "*Parameter Effect @{`n        AllowedValues = @('DeployIfNotExists', 'AuditIfNotExists', 'Disabled')`n        Default       = 'DeployIfNotExists'`n    }*"
        }

        It 'keeps the input''s spelling of types and full aliases, which the snapshot spells differently' {
            # The snapshot spells this type 'microsoft.insights/diagnosticSettings'.
            $json = Format-TestDefinition -Name 'casing' -Type 'Microsoft.Compute/virtualMachines' -If '{ "field": "location", "notEquals": "global" }' -Effect '"AuditIfNotExists", "details": { "type": "Microsoft.Insights/diagnosticSettings", "existenceCondition": { "field": "Microsoft.Insights/diagnosticSettings/workspaceId", "exists": true } }'
            $result = $json | ConvertTo-Bylaw -WarningAction SilentlyContinue
            $result.Status | Should -Be 'Converted' -Because (($result.Diagnostics | ForEach-Object { "$_" }) -join '; ')
            $result.Script | Should -BeLikeExactly "*AuditIfNotExists 'Microsoft.Insights/diagnosticSettings' {*Field workspaceId | Must -Exist*"

            # The snapshot spells this alias 'Microsoft.Insights/diagnosticSettings/workspaceId'.
            $json = Format-TestDefinition -Name 'casing-any' -Type '' -If '{ "field": "microsoft.insights/diagnosticSettings/workspaceId", "exists": false }'
            $result = $json | ConvertTo-Bylaw -WarningAction SilentlyContinue
            $result.Status | Should -Be 'Converted' -Because (($result.Diagnostics | ForEach-Object { "$_" }) -join '; ')
            $result.Script | Should -BeLikeExactly "*Field 'microsoft.insights/diagnosticSettings/workspaceId' | Must -Exist*"
        }

        It 'writes a deployment parameter passed as a Key Vault reference with KeyVaultSecret' {
            $result = $Results['deployment-reference']
            $result.Status | Should -Be 'Converted' -Because (($result.Diagnostics | ForEach-Object { "$_" }) -join '; ')
            $result.Script | Should -BeLike "*password = (KeyVaultSecret -VaultId 'x' -SecretName 's')*"
        }

        It 'writes an evaluation delay from a parameter as -EvaluationDelay (Param ...)' {
            $json = Format-TestDefinition -Name 'delay-parameter' -Type 'Microsoft.Compute/virtualMachines' -Parameters '"evaluationDelay": { "type": "String", "defaultValue": "PT10M" }' -Effect '"AuditIfNotExists", "details": { "type": "Microsoft.Compute/virtualMachines/extensions", "evaluationDelay": "[parameters(''evaluationDelay'')]" }' -If '{ "field": "location", "notEquals": "global" }'
            $result = $json | ConvertTo-Bylaw -WarningAction SilentlyContinue
            $result.Status | Should -Be 'Converted' -Because (($result.Diagnostics | ForEach-Object { "$_" }) -join '; ')
            $result.Script | Should -BeLike '*-EvaluationDelay (Param EvaluationDelay)*'
        }

        It 'writes a plain JSON top-level version as PolicyVersion' {
            $result = $Results['top-level-version']
            $result.Status | Should -Be 'Converted' -Because (($result.Diagnostics | ForEach-Object { "$_" }) -join '; ')
            $result.Script | Should -BeLike "*PolicyVersion = '1.0.0'*"
        }

        It 'reports an EPAC top-level version as BYL6002, since EPAC''s schemas don''t have it' {
            $result = $epacJson.Replace('"mode": "All",', '"mode": "All", "version": "1.0.0",') | ConvertTo-Bylaw -WarningAction SilentlyContinue -ErrorAction SilentlyContinue
            $result.Status | Should -Be 'Failed'
            ($result.Diagnostics | Where-Object Code -EQ 'BYL6002').Message | Should -BeLike '*top-level version*EPAC*PolicyVersion*'
        }

        It 'converts an IfNotExists effect on the evaluated type with another name, which compiles with a warning (BYL3090)' {
            $result = $Results['same-type-name']
            $result.Status | Should -Be 'Converted' -Because (($result.Diagnostics | ForEach-Object { "$_" }) -join '; ')
            $result.Script | Should -BeLike "*DeployIfNotExists 'Microsoft.Storage/storageAccounts' -Role * -Name *current*"
        }

        It 'writes Resource * when there is no type condition' {
            $Results['any-type'].Script | Should -BeLike '*Resource `* {*'
        }

        It 'names a Require from its statement' {
            $Results['if-present-be'].Script | Should -BeLike "*Require 'minimumTlsVersion is TLS1_2' {*"
        }

        It 'names a Require from <Case>' -ForEach @(
            # -ForEach data is built at discovery, before BeforeAll sets $storage and $nsg.
            @{ Case = 'a list, counted'; If = '{ "field": "location", "notIn": [ "westeurope", "northeurope", "uksouth" ] }'; Name = 'location is one of 3 values'; Type = 'Microsoft.Storage/storageAccounts' }
            @{ Case = 'the fields it tests, when its statements are not plain field tests'; If = '{ "count": { "field": "Microsoft.Network/networkSecurityGroups/securityRules[*]", "where": { "field": "Microsoft.Network/networkSecurityGroups/securityRules[*].access", "equals": "Allow" } }, "greater": 0 }'; Name = 'securityRules and access are as required'; Type = 'Microsoft.Network/networkSecurityGroups' }
        ) {
            $result = Format-TestDefinition -Name 'require-name' -Type $Type -If $If | ConvertTo-Bylaw -WarningAction SilentlyContinue
            $result.Status | Should -Not -Be 'Failed' -Because (($result.Diagnostics | ForEach-Object { "$_" }) -join '; ')
            $result.Script | Should -BeLike "*Require '$Name' {*"
        }

        It 'names a Require from a field in Condition JSON with its quotes as written, quoted once' {
            # The JSON is in a single-quoted string, so its quotes are doubled there; the description
            # takes them undoubled, so they are doubled once more, not twice, when it is written.
            $if = '{ "count": { "value": [ "env", "owner" ], "name": "tag", "where": { "field": "[concat(''tags['', current(''tag''), '']'')]", "exists": false } }, "greater": 0 }'
            $result = Format-TestDefinition -Name 'require-quotes' -Type 'Microsoft.Storage/storageAccounts' -If $if | ConvertTo-Bylaw -WarningAction SilentlyContinue
            $result.Status | Should -Not -Be 'Failed' -Because (($result.Diagnostics | ForEach-Object { "$_" }) -join '; ')
            $result.Script.Contains("Require '[concat(''tags['', current(''tag''), '']'')] is as required' {") | Should -BeTrue -Because $result.Script
        }

        It 'names a Require from each of its statements, joined' {
            # An existence condition's allOf is one Require with several statements.
            $existence = '{ "allOf": [ { "field": "Microsoft.Compute/virtualMachines/extensions/publisher", "equals": "Microsoft.Azure.Security" }, { "field": "Microsoft.Compute/virtualMachines/extensions/type", "equals": "IaaSAntimalware" } ] }'
            $json = Format-TestDefinition -Name 'require-joined' -Type 'Microsoft.Compute/virtualMachines' -Effect "`"AuditIfNotExists`", `"details`": { `"type`": `"Microsoft.Compute/virtualMachines/extensions`", `"existenceCondition`": $existence }" -If '{ "field": "location", "notEquals": "global" }'
            $result = $json | ConvertTo-Bylaw -WarningAction SilentlyContinue
            $result.Status | Should -Be 'Converted' -Because (($result.Diagnostics | ForEach-Object { "$_" }) -join '; ')
            $result.Script | Should -BeLike "*Require 'publisher is Microsoft.Azure.Security and type is IaaSAntimalware' {*"
        }

        It 'names the field once when every statement of a Require tests it' {
            $existence = '{ "allOf": [ { "field": "Microsoft.Compute/virtualMachines/extensions/publisher", "like": "Microsoft.*" }, { "field": "Microsoft.Compute/virtualMachines/extensions/publisher", "notEquals": "Microsoft.Azure.Security" } ] }'
            $json = Format-TestDefinition -Name 'require-same-field' -Type 'Microsoft.Compute/virtualMachines' -Effect "`"AuditIfNotExists`", `"details`": { `"type`": `"Microsoft.Compute/virtualMachines/extensions`", `"existenceCondition`": $existence }" -If '{ "field": "location", "notEquals": "global" }'
            $result = $json | ConvertTo-Bylaw -WarningAction SilentlyContinue
            $result.Status | Should -Be 'Converted' -Because (($result.Diagnostics | ForEach-Object { "$_" }) -join '; ')
            $result.Script | Should -BeLike "*Require 'publisher is like Microsoft.`* and is not Microsoft.Azure.Security' {*"
        }

        It 'reports a warning the converted file compiles with, with its code and line (BYL6009)' {
            # A location check under Mode All: Build-Bylaw warns (BYL3040).
            $json = (Format-TestDefinition -Name 'compile-warning' -If '{ "field": "location", "notIn": [ "westeurope", "northeurope" ] }').Replace('"mode": "Indexed"', '"mode": "All"')
            $result = $json | ConvertTo-Bylaw -WarningAction SilentlyContinue
            $result.Status | Should -Be 'Converted' -Because (($result.Diagnostics | ForEach-Object { "$_" }) -join '; ')
            $warning = @($result.Diagnostics | Where-Object Code -EQ 'BYL6009')
            $warning.Count | Should -Be 1
            $warning[0].Severity.ToString() | Should -Be 'Warning'
            $warning[0].Message | Should -Match '^The converted file compiles with a warning at line \d+, BYL3040: Mode is All'
        }

        It 'names a Require that tests no field after its number' {
            $result = Format-TestDefinition -Name 'require-number' -If '{ "value": "[requestContext().apiVersion]", "less": "2018-10-01" }' | ConvertTo-Bylaw -WarningAction SilentlyContinue
            $result.Script | Should -BeLike "*Require 'Requirement 1' {*"
        }

        It 'proves a Condition with an alias the snapshot lacks, and warns that it needs -AllowUnknownAlias (BYL6007)' {
            $result = $Results['unknown-in-condition']
            $result.Status | Should -Be 'EscapeHatch' -Because (($result.Diagnostics | ForEach-Object { "$_" }) -join '; ')
            $result.Diagnostics.Code | Should -Contain 'BYL6007'
        }

        It 'writes what the language can''t express with Condition, and says so' {
            $result = $Results['raw']
            $result.Status | Should -Be 'EscapeHatch'
            $result.Script | Should -BeLike '*Condition -Violation ''{ "not": *'
            $result.Diagnostics.Code | Should -Contain 'BYL6005'
        }

        It 'keeps a not around a value condition with an ordering operator, whose complement isn''t folded' {
            $result = $Results['not-value-ordering']
            $result.Status | Should -Be 'EscapeHatch' -Because (($result.Diagnostics | ForEach-Object { "$_" }) -join '; ')
            $result.Script | Should -BeLike '*Condition -Violation ''{ "not": { "value": "`[requestContext().apiVersion`]"*'
        }

        It 'requires the array to exist only when the condition''s operator is false on a missing field, as a missing array is' {
            # not(a[*] equals v) holds for a missing array; not(a[*] notEquals v) doesn't (ADR-0041).
            $Results['not-array'].Script | Should -BeLike '*Field securityRules | Must -Exist*'
            $Results['not-array-element'].Script | Should -Not -BeLike '*Must -Exist*'
        }

        It 'writes a [*] field condition as a count, one per array level (ADR-0045 step 4): <Case>' -ForEach @(
            # not(a[*].b[*] notEquals '*'), some range is '*': every range of every rule is not '*'.
            @{ Case = 'not-array-nested'; Expected = "Each 'securityRules[*]' {*Each 'destinationPortRanges[*]' {*Element | Must -Not -Be '*'*}*}" }
            @{ Case = 'not-array-in-count'; Expected = "Each 'securityRules[*]' {*Each 'destinationPortRanges[*]' {*Element | Must -Not -Be '*'*}*}" }
            # a[*] equals is false on a missing array, so the array must exist (ADR-0041 step 6).
            @{ Case = 'array-equals'; Expected = "Require *AnyOf {*Field securityRules | Must -Not -Exist*Count 'securityRules[*]' -Where {*Field direction | Must -Not -Be 'Inbound'*} | Must -Not -Be 0*}*" }
            @{ Case = 'array-not-equals'; Expected = "Count 'securityRules[*]' -Where {*Field direction | Must -Be 'Inbound'*} | Must -Not -Be 0" }
            @{ Case = 'array-in-count'; Expected = "Each 'securityRules[*]' {*AnyOf {*Field destinationPortRanges | Must -Not -Exist*Count 'destinationPortRanges[*]' -Where {*Element | Must -Not -Be '*'*} | Must -Not -Be 0*}*}" }
        ) {
            $result = $Results[$Case]
            $result.Status | Should -Be 'Converted' -Because (($result.Diagnostics | ForEach-Object { "$_" }) -join '; ')
            $result.Script | Should -BeLike "*$($Expected.Replace('[', '`[').Replace(']', '`]'))*"
            $result.Script | Should -Not -BeLike '*Condition *'
        }

        It 'writes a not around a count as its comparison inverted, since a count is never missing: <Case>' -ForEach @(
            @{ Case = 'not-value-count'; Expected = "Require 'tags are as required' {*Count -Value (Param MandatoryTags) -Name tagcount -Where {*Field tags | Must -ContainKey (Current tagcount)*} | Must -Be (Param MandatoryTags -Length)*" }
            @{ Case = 'not-rg-tag-count'; Expected = "Require 'resource group tags are as required' {*ResourceGroupTag (Current tagnullcount) | Must -Not -MatchCase ''*} | Must -Be (Param MandatoryTags -Length)*" }
            # not(greater 3) is lessOrEquals 3, the violation; Require writes the compliant greater 3.
            @{ Case = 'not-field-count'; Expected = "Count 'securityRules[*]' | Must -BeGreaterThan 3" }
        ) {
            $result = $Results[$Case]
            $result.Status | Should -Be 'Converted' -Because (($result.Diagnostics | ForEach-Object { "$_" }) -join '; ')
            $result.Script | Should -BeLike "*$($Expected.Replace('[', '`[').Replace(']', '`]'))*"
        }

        It 'leaves a not around a count compared with an expression by order to Condition, as written' {
            # The comparison folds greater and lessOrEquals into ranges only for a whole number.
            $result = $Results['not-count-expression']
            $result.Status | Should -Be 'EscapeHatch' -Because (($result.Diagnostics | ForEach-Object { "$_" }) -join '; ')
            $result.Script | Should -BeLike '*Condition -Violation ''{ "not": { "count": *'
        }

        It 'writes a not around a group by De Morgan''s laws, keeping it one Require: <Case>' -ForEach @(
            # not(anyOf[ a, b ]), the violation, is allOf[ not a, not b ]: compliant when either holds.
            @{ Case = 'not-any-group'; Expected = "Require *AnyOf {*Field minimumTlsVersion | Must -Be 'TLS1_2'*Field supportsHttpsTrafficOnly | Must -Be `$true*}" }
            # not(allOf[ a, b ]) is anyOf[ not a, not b ]: at the top, a Require for each.
            @{ Case = 'not-all-group'; Expected = "Require 'minimumTlsVersion is TLS1_2' {*}*Require 'supportsHttpsTrafficOnly is true' {*}" }
        ) {
            $result = $Results[$Case]
            $result.Status | Should -Be 'Converted' -Because (($result.Diagnostics | ForEach-Object { "$_" }) -join '; ')
            $result.Script | Should -BeLike "*$Expected*"
        }
        It 'writes current() of a field count''s own array as Current, and other uses with Arm: <Case>' -ForEach @(
            @{ Case = 'current-element'; Expected = 'Current | Must -Not -BeIn (Param Allowed)' }
            # Inside a value count, Current with no name is the member, so the field count's element is Arm.
            @{ Case = 'current-in-value-count'; Expected = "Arm '[current(''Microsoft.Network/networkSecurityGroups/securityRules[*]'')]' | Must -Be (Current item)" }
            # Spelled otherwise than the snapshot spells the alias, Current would compile to other text.
            @{ Case = 'current-other-spelling'; Expected = "Arm '[current(''Microsoft.Network/networkSecurityGroups/SecurityRules[*]'')]' | Must -Not -BeIn (Param Allowed)" }
        ) {
            $result = $Results[$Case]
            $result.Status | Should -Be 'Converted' -Because (($result.Diagnostics | ForEach-Object { "$_" }) -join '; ')
            $result.Script.Contains($Expected) | Should -BeTrue -Because $result.Script
        }

        It 'drops a guard that changes nothing, as ALZ writes them: <Case>' -ForEach @(
            # notEquals is already true on a missing field, so the exists: false changes nothing.
            @{ Case = 'unused-guard-or'; Expected = "Field supportsHttpsTrafficOnly | Must -Be `$true" }
            # less is already false on a missing field, so the exists: true changes nothing.
            @{ Case = 'unused-guard-and'; Expected = "Field minimumTlsVersion | Must -BeGreaterOrEqual 'TLS1_2' -IfPresent" }
        ) {
            $result = $Results[$Case]
            $result.Status | Should -Be 'Converted' -Because (($result.Diagnostics | ForEach-Object { "$_" }) -join '; ')
            $result.Script | Should -BeLike "*$Expected*"
            $result.Script | Should -Not -BeLike '*-Exist*'
            $result.Script | Should -Not -BeLike '*AnyOf*'
        }

        It 'reads a guard written after its condition as one statement, as built-ins often write it: <Case>' -ForEach @(
            # anyOf[ equals, exists: false ] is the strict Must -Not -Be, as with the guard first.
            @{ Case = 'guard-second-or'; Expected = "Field allowBlobPublicAccess | Must -Not -Be 'true'"; Unexpected = '*-IfPresent*' }
            # allOf[ notEquals, exists: true ] is Must -Be -IfPresent.
            @{ Case = 'guard-second-and'; Expected = "Field minimumTlsVersion | Must -Be 'TLS1_2' -IfPresent"; Unexpected = '*Must -Exist*' }
        ) {
            $result = $Results[$Case]
            $result.Status | Should -Be 'Converted' -Because (($result.Diagnostics | ForEach-Object { "$_" }) -join '; ')
            $result.Script.Contains($Expected) | Should -BeTrue -Because $result.Script
            $result.Script | Should -Not -BeLike $Unexpected
            @([regex]::Matches($result.Script, '(?m)^\s*Require ')).Count | Should -Be 1 -Because $result.Script
        }

        It 'guards the array only for an operator that is false on a missing field' {
            $Results['array-not-equals'].Script | Should -Not -BeLike '*Must -Exist*'
        }

        It 'leaves a [*] field condition with an ordering operator to Condition, as written' {
            $result = $Results['array-greater']
            $result.Status | Should -Be 'EscapeHatch' -Because (($result.Diagnostics | ForEach-Object { "$_" }) -join '; ')
            $result.Script | Should -BeLike '*Condition -Violation ''{ "field": "Microsoft.Network/networkSecurityGroups/securityRules`[`*`].priority", "greater": 100 }''*'
        }

        It 'leaves not around a [*] field to Condition, as written, when the snapshot lacks the array' {
            $Results['unknown-in-condition'].Script | Should -BeLike '*Condition -Violation ''{ "not": { "field": "Microsoft.Contoso/widgets/parts`[`*`].name", "like": "snet-`*" } }''*'
        }

        It 'turns the effect parameter EPAC output generates back into a literal effect' {
            $Epac.Status | Should -Be 'Converted' -Because (($Epac.Diagnostics | ForEach-Object { "$_" }) -join '; ')
            $Epac.Script | Should -BeLike '*Effect Deny*'
            $Epac.Script | Should -Not -BeLike '*Parameter Effect*'
        }
    }

    Context 'what it reports' {
        It 'reports <Case> as BYL6002' -ForEach @(
            @{ Case = 'deployment-raw-value'; Message = '*template parameter password as something other than { value } or a Key Vault reference*' }
            @{ Case = 'initiative-name-plain'; Message = 'Its member x uses policyDefinitionName, which only EPAC output writes*' }
            @{ Case = 'initiative-raw-value'; Message = 'Its member x passes parameter tagName as something other than { value }*' }
            @{ Case = 'deny-action-write'; Message = 'Its DenyAction blocks write*' }
            @{ Case = 'modify-no-role'; Message = 'Its Modify details have no roleDefinitionIds*' }
            @{ Case = 'unknown-details'; Message = '*details aren''t a shape*' }
            @{ Case = 'deny-action-parameter'; Message = "Its DenyAction's cascadeBehaviors.resourceGroup is '*', not Deny or Allow*" }
            @{ Case = 'related-type-expression'; Message = 'Its AuditIfNotExists related resource type is an expression, `[if(*; AuditIfNotExists takes the type written out*' }
            @{ Case = 'deployment-name'; Message = "Its deployment's properties have 'name', which Deployment doesn't write*" }
        ) {
            $result = $Results[$Case]
            $result.Status | Should -Be 'Failed'
            ($result.Diagnostics | Where-Object Code -EQ 'BYL6002').Message | Should -BeLike $Message
            $result.Script | Should -BeNullOrEmpty
        }

        It 'converts a policy without a mode as Indexed, with a warning (BYL6012)' {
            $result = (Format-TestDefinition -Name 'no-mode' -If '{ "field": "Microsoft.Storage/storageAccounts/minimumTlsVersion", "notEquals": "TLS1_2" }').Replace('"mode": "Indexed", ', '') | ConvertTo-Bylaw -WarningAction SilentlyContinue
            $result.Status | Should -Be 'Converted' -Because (($result.Diagnostics | ForEach-Object { "$_" }) -join '; ')
            $result.Script | Should -Match "\n\s+Mode\s+= 'Indexed'\n"
            ($result.Diagnostics | Where-Object Code -EQ 'BYL6012').Message | Should -BeLike '*no mode*Indexed*New-AzPolicyDefinition*All*'
        }

        It 'doesn''t warn about the mode of a policy that has one, or of an initiative' {
            @($Results['strict-not-be'].Diagnostics | ForEach-Object Code) | Should -Not -Contain 'BYL6012'
            $initiative = '{ "name": "no-mode-set", "properties": { "displayName": "I", "policyDefinitions": [ { "policyDefinitionReferenceId": "a", "policyDefinitionId": "/providers/Microsoft.Authorization/policyDefinitions/cccc23c7-8427-4f53-ad12-b6a63eb452b3" } ] } }' | ConvertTo-Bylaw -WarningAction SilentlyContinue
            $initiative.Status | Should -Be 'Converted' -Because (($initiative.Diagnostics | ForEach-Object { "$_" }) -join '; ')
            @($initiative.Diagnostics | ForEach-Object Code) | Should -Not -Contain 'BYL6012'
            $initiative.Script | Should -Not -Match '\n\s+Mode\s+='
        }

        It 'converts a built-in definition, ignoring the versions Azure sets' {
            $result = (Format-TestDefinition -Name 'built-in' -If '{ "field": "Microsoft.Storage/storageAccounts/minimumTlsVersion", "notEquals": "TLS1_2" }').Replace('"policyType": "Custom"', '"policyType": "BuiltIn", "versions": [ "2.0.0", "1.0.0" ]') | ConvertTo-Bylaw -WarningAction SilentlyContinue
            $result.Status | Should -Be 'Converted' -Because (($result.Diagnostics | ForEach-Object { "$_" }) -join '; ')
            $result.Script | Should -Not -BeLike '*versions*'
        }

        It 'keeps [*] conditions as written when rewriting them would put more than 5 field counts on one array (BYL3050)' {
            $conditions = (1..6 | ForEach-Object { "{ ""field"": ""Microsoft.Storage/storageAccounts/networkAcls.ipRules[*].value"", ""notEquals"": ""10.0.0.$_"" }" }) -join ', '
            $result = Format-TestDefinition -Name 'six-counts' -Effect '"Audit"' -If "{ ""anyOf"": [ $conditions ] }" | ConvertTo-Bylaw -WarningAction SilentlyContinue
            $result.Status | Should -Be 'EscapeHatch' -Because (($result.Diagnostics | ForEach-Object { "$_" }) -join '; ')
            $result.Diagnostics.Code | Should -Not -Contain 'BYL6003'
            $result.Script | Should -BeLike '*Condition*ipRules`[`*`].value*'
            $result.Script | Should -Not -BeLike '*Each*'

            # Five still fit, so they are rewritten as counts.
            $five = (1..5 | ForEach-Object { "{ ""field"": ""Microsoft.Storage/storageAccounts/networkAcls.ipRules[*].value"", ""notEquals"": ""10.0.0.$_"" }" }) -join ', '
            $fits = Format-TestDefinition -Name 'five-counts' -Effect '"Audit"' -If "{ ""anyOf"": [ $five ] }" | ConvertTo-Bylaw -WarningAction SilentlyContinue
            $fits.Status | Should -Be 'Converted' -Because (($fits.Diagnostics | ForEach-Object { "$_" }) -join '; ')
        }

        It 'keeps a preview, deprecated, version or category of a type Properties can''t take in Metadata, as written' {
            $result = (Format-TestDefinition -Name 'string-preview' -If "{ ""field"": ""$storage/minimumTlsVersion"", ""notEquals"": ""TLS1_2"" }").Replace('"mode": "Indexed",', '"mode": "Indexed", "metadata": { "category": "Storage", "preview": "true", "deprecated": false },') | ConvertTo-Bylaw -WarningAction SilentlyContinue
            $result.Status | Should -Be 'Converted' -Because (($result.Diagnostics | ForEach-Object { "$_" }) -join '; ')
            $result.Script | Should -BeLike "*Category*= 'Storage'*Deprecated*= `$false*Metadata*preview = 'true'*"
            $result.Script | Should -Not -BeLikeExactly '*Preview *=*'
        }

        It 'converts a parameter with an empty allowedValues, which restricts nothing, without it' {
            $result = Format-TestDefinition -Name 'empty-allowed' -Parameters '"members": { "type": "String", "allowedValues": [] }' -Effect '"Audit"' -If "{ ""field"": ""Microsoft.Storage/storageAccounts/minimumTlsVersion"", ""notEquals"": ""[parameters('members')]"" }" | ConvertTo-Bylaw -WarningAction SilentlyContinue
            $result.Status | Should -Be 'Converted' -Because (($result.Diagnostics | ForEach-Object { "$_" }) -join '; ')
            $result.Script | Should -Not -BeLike '*AllowedValues*'
        }

        It 'converts a parameter''s schema, written one key per line when it is long' {
            $schema = '{ "type": "object", "required": [ "properties" ], "properties": { "properties": { "type": "object", "properties": { "days": { "type": "integer", "minimum": 1, "maximum": 7, "description": "Days between each set of occurrences." } } } } }'
            $result = Format-TestDefinition -Name 'parameter-schema' -Parameters """window"": { ""type"": ""Object"", ""defaultValue"": { }, ""schema"": $schema }" -Effect '"Audit"' -If "{ ""value"": ""[string(parameters('window'))]"", ""equals"": ""{}"" }" | ConvertTo-Bylaw -WarningAction SilentlyContinue
            $result.Status | Should -Be 'Converted' -Because (($result.Diagnostics | ForEach-Object { "$_" }) -join '; ')
            $expected = @(
                "        Schema  = [ordered]@{"
                "            type = 'object'"
                "            required = @('properties')"
                "            properties = [ordered]@{"
                "                properties = [ordered]@{"
                "                    type = 'object'"
                "                    properties = [ordered]@{"
                "                        days = [ordered]@{"
                "                            type = 'integer'"
                "                            minimum = 1"
                "                            maximum = 7"
                "                            description = 'Days between each set of occurrences.'"
                "                        }"
                "                    }"
                "                }"
                "            }"
                "        }"
            ) -join "`n"
            $result.Script.Replace("`r`n", "`n").Contains($expected) | Should -BeTrue -Because $result.Script
        }

        It 'keeps a multi-line <Case> as it is, without indenting the lines after the first' -ForEach @(
            # Four Community Policy definitions failed BYL6004 when #109's layout indented them.
            @{ Case = 'description'; Parameters = ''; Description = 'First line.\n\nAfter a blank line.\nLast line.' }
            @{ Case = 'string in a parameter''s schema'; Parameters = '"window": { "type": "Object", "defaultValue": { }, "schema": { "type": "object", "properties": { "days": { "type": "integer", "description": "First line of a long description, long enough to lay out.\nSecond line." } } } }'; Description = 'One line.' }
        ) {
            $json = (Format-TestDefinition -Name 'multi-line' -Parameters $Parameters -Effect '"Audit"' -If '{ "field": "Microsoft.Storage/storageAccounts/minimumTlsVersion", "notEquals": "TLS1_2" }').Replace('"displayName": "multi-line",', """displayName"": ""multi-line"", ""description"": ""$Description"",")
            $result = $json | ConvertTo-Bylaw -WarningAction SilentlyContinue
            $result.Status | Should -Be 'Converted' -Because (($result.Diagnostics | ForEach-Object { "$_" }) -join '; ')
            $result.Script.Replace("`r`n", "`n") | Should -Not -Match "`n +(After a blank line|Last line|Second line)\."
        }

        It 'converts AuditIfNotExists with roleDefinitionIds as -Role, without repeating BYL3096, which is Information' {
            $result = Format-TestDefinition -Name 'aine-roles' -Type 'Microsoft.Compute/virtualMachines' -Effect '"AuditIfNotExists", "details": { "type": "Microsoft.Compute/virtualMachines/extensions", "roleDefinitionIds": [ "/providers/microsoft.authorization/roleDefinitions/9980e02c-c2be-4d73-94e8-173b1dc7cf3c" ], "existenceCondition": { "field": "Microsoft.Compute/virtualMachines/extensions/publisher", "equals": "Microsoft.Azure.Security" } }' -If '{ "field": "location", "notEquals": "global" }' | ConvertTo-Bylaw -WarningAction SilentlyContinue
            $result.Status | Should -Be 'Converted' -Because (($result.Diagnostics | ForEach-Object { "$_" }) -join '; ')
            $result.Script | Should -BeLike "*AuditIfNotExists 'Microsoft.Compute/virtualMachines/extensions' -Role 'Virtual Machine Contributor' {*"
            # BYL6009 repeats a converted file's warnings only; BYL3096 is Information since #144.
            @($result.Diagnostics | Where-Object { $_.Code -eq 'BYL6009' -and $_.Message -like '*BYL3096*' }) | Should -BeNullOrEmpty
        }

        It 'converts a deployment with an empty parameters object' {
            $result = Format-TestDefinition -Name 'empty-deployment-parameters' -Type 'Microsoft.Compute/virtualMachines' -Effect '"DeployIfNotExists", "details": { "type": "Microsoft.Compute/virtualMachines/extensions", "roleDefinitionIds": [ "/providers/Microsoft.Authorization/roleDefinitions/9980e02c-c2be-4d73-94e8-173b1dc7cf3c" ], "deployment": { "properties": { "mode": "incremental", "template": { "resources": [] }, "parameters": {} } } }' -If '{ "field": "location", "notEquals": "global" }' | ConvertTo-Bylaw -WarningAction SilentlyContinue
            $result.Status | Should -Be 'Converted' -Because (($result.Diagnostics | ForEach-Object { "$_" }) -join '; ')
            $result.Script | Should -BeLike "*Deployment -TemplateFile './templates/empty-deployment-parameters.json'*"
            $result.Script | Should -Not -BeLike '*-Parameters *'
        }

        It 'reports JSON it can''t read as BYL6001' {
            $Results['not-json'].Status | Should -Be 'Failed'
            $Results['not-json'].Diagnostics.Code | Should -Contain 'BYL6001'
        }
    }

    Context 'files' {
        BeforeAll {
            $script:In = Join-Path $TestDrive 'in'
            $null = New-Item -ItemType Directory -Path (Join-Path $In 'storage') -Force
            $definition = Format-TestDefinition -Name 'file-policy' -If '{ "field": "Microsoft.Storage/storageAccounts/minimumTlsVersion", "notEquals": "TLS1_2" }'
            Set-Content -Path (Join-Path $In 'storage/file-policy.jsonc') -Value "// A comment, as EPAC allows`n$definition" -Encoding utf8NoBOM
            $script:Out = Join-Path $TestDrive 'out'
        }

        It 'reads .jsonc files and writes the converted file, mirroring the folders' {
            $results = @(ConvertTo-Bylaw -Path $In -OutputPath $Out -PassThru -WarningAction SilentlyContinue)
            $results.Status | Should -Be 'Converted'
            $file = Join-Path $Out 'storage/file-policy.bylaw.ps1'
            $results.OutputFile | Should -Be $file
            Get-Content -Raw $file | Should -BeLike "*Policy 'file-policy' {*"
        }

        It 'shows progress while converting, then while proving, and closes it' {
            Mock -ModuleName Bylaw Write-Progress { }
            $null = ConvertTo-Bylaw -Path $In -PassThru -WarningAction SilentlyContinue
            Should -Invoke -ModuleName Bylaw Write-Progress -ParameterFilter { $Activity -eq 'Converting' -and $Status -eq '0 of 1 definitions' }
            Should -Invoke -ModuleName Bylaw Write-Progress -ParameterFilter { $Activity -eq 'Converting' -and $Completed }
            Should -Invoke -ModuleName Bylaw Write-Progress -ParameterFilter { $Activity -eq 'Proving conversions' -and $Completed }
        }

        It 'ends with a one-line summary on the host' {
            $output = @(ConvertTo-Bylaw -Path $In -PassThru -WarningAction SilentlyContinue -InformationAction Continue 6>&1)
            $summary = @($output | Where-Object { $_ -is [System.Management.Automation.InformationRecord] })
            $summary.Count | Should -Be 1
            "$($summary[0].MessageData)" | Should -BeLike 'Converted 1 of 1 definition from *, in *s.'
            @($output | Where-Object { $_ -isnot [System.Management.Automation.InformationRecord] }).Status | Should -Be 'Converted'
        }

        It 'converts the files and folders Get-ChildItem pipes in, as -Path would' {
            $piped = Join-Path $TestDrive 'piped'
            # The same file name in two folders, and a name with brackets, which -Path would read as a wildcard.
            foreach ($folder in 'a', 'b[1]') {
                $null = New-Item -ItemType Directory -Path (Join-Path $piped $folder) -Force
                $definition = Format-TestDefinition -Name "piped-$($folder -replace '\W', '')" -If '{ "field": "Microsoft.Storage/storageAccounts/minimumTlsVersion", "notEquals": "TLS1_2" }'
                [System.IO.File]::WriteAllText((Join-Path $piped "$folder/azurepolicy.json"), $definition)
            }
            $files = @(Get-ChildItem -LiteralPath $piped -Filter azurepolicy.json -Recurse)
            $files.Count | Should -Be 2
            $results = @($files | ConvertTo-Bylaw -PassThru -WarningAction SilentlyContinue)
            @($results.Status) | Should -Be @('Converted', 'Converted')
            @($results.Name | Sort-Object) | Should -Be @('piped-a', 'piped-b1')

            # A piped folder converts its files, mirroring its folders, as -Path does.
            $folderOut = Join-Path $TestDrive 'piped-out'
            $null = Get-Item -LiteralPath $piped | ConvertTo-Bylaw -OutputPath $folderOut -WarningAction SilentlyContinue
            Test-Path -LiteralPath (Join-Path $folderOut 'a/piped-a.bylaw.ps1') | Should -BeTrue
            Test-Path -LiteralPath (Join-Path $folderOut 'b[1]/piped-b1.bylaw.ps1') | Should -BeTrue
        }

        It 'skips the rule and parameters files beside a definition in a folder, as Community-Policy has' {
            $folder = Join-Path $TestDrive 'community/storage-tls'
            $null = New-Item -ItemType Directory -Path $folder -Force
            $rule = '{ "if": { "allOf": [ { "field": "type", "equals": "Microsoft.Storage/storageAccounts" }, { "field": "Microsoft.Storage/storageAccounts/minimumTlsVersion", "notEquals": "TLS1_2" } ] }, "then": { "effect": "[parameters(''effect'')]" } }'
            $parameters = '{ "effect": { "type": "String", "allowedValues": [ "Audit", "Deny", "Disabled" ], "defaultValue": "Audit" } }'
            [System.IO.File]::WriteAllText((Join-Path $folder 'azurepolicy.rules.json'), $rule)
            [System.IO.File]::WriteAllText((Join-Path $folder 'azurepolicy.parameters.json'), $parameters)
            [System.IO.File]::WriteAllText((Join-Path $folder 'azurepolicy.json'), "{ ""name"": ""community-tls"", ""properties"": { ""displayName"": ""TLS"", ""mode"": ""Indexed"", ""parameters"": $parameters, ""policyRule"": $rule } }")

            $errors = $null
            $verbose = ConvertTo-Bylaw -Path (Split-Path $folder) -PassThru -ErrorVariable errors -ErrorAction SilentlyContinue -WarningAction SilentlyContinue -Verbose 4>&1
            $results = @($verbose | Where-Object { $_ -isnot [System.Management.Automation.VerboseRecord] })
            $errors | Should -BeNullOrEmpty
            $results.Count | Should -Be 1
            $results[0].Name | Should -Be 'community-tls'
            $results[0].Status | Should -Be 'Converted'
            $skipped = @($verbose | Where-Object { $_ -is [System.Management.Automation.VerboseRecord] -and $_.Message -like 'Skipped:*' })
            $skipped.Count | Should -Be 2
            ($skipped.Message -join "`n") | Should -BeLike "*azurepolicy.parameters.json, which is only a definition's parameters*azurepolicy.rules.json, which is only a policy's rule*"
        }

        It 'skips them when piped from Get-ChildItem, which is a search too' {
            $folder = Join-Path $TestDrive 'community/storage-tls'
            $errors = $null
            $results = @(Get-ChildItem -LiteralPath $folder -Filter *.json | ConvertTo-Bylaw -PassThru -ErrorVariable errors -ErrorAction SilentlyContinue -WarningAction SilentlyContinue)
            $errors | Should -BeNullOrEmpty
            $results.Name | Should -Be @('community-tls')
        }

        It 'reports a parameters file named with -Path as BYL6001, saying to convert the definition' {
            $folder = Join-Path $TestDrive 'community/storage-tls'
            $result = ConvertTo-Bylaw -Path (Join-Path $folder 'azurepolicy.parameters.json') -PassThru -ErrorAction SilentlyContinue
            $result.Status | Should -Be 'Failed'
            $result.Diagnostics.Code | Should -Be 'BYL6001'
            $result.Diagnostics.Message | Should -BeLike "*only a definition's parameters*Convert the full definition*azurepolicy.json*"
        }

        It 'converts a rules file named with -Path as a rule on its own (ADR-0039)' {
            $folder = Join-Path $TestDrive 'community/storage-tls'
            $result = ConvertTo-Bylaw -Path (Join-Path $folder 'azurepolicy.rules.json') -WarningAction SilentlyContinue
            $result.Status | Should -Be 'Converted' -Because (($result.Diagnostics | ForEach-Object { "$_" }) -join '; ')
            $result.Partial | Should -BeTrue
            $result.Script | Should -BeLike "Resource 'Microsoft.Storage/storageAccounts' {*Effect (Param Effect)*"
        }

        It 'skips the members, groups and parameters files beside an initiative in a folder, as Community-Policy has' {
            $folder = Join-Path $TestDrive 'community-sets/billing-tags'
            $null = New-Item -ItemType Directory -Path $folder -Force
            $members = '[ { "policyDefinitionId": "/providers/Microsoft.Authorization/policyDefinitions/1e30110a-5ceb-460c-a204-c1c3969c6d62", "parameters": { "tagName": { "value": "costCenter" } }, "groupNames": [ "Tags" ] }, { "policyDefinitionReferenceId": "owner", "policyDefinitionId": "/providers/Microsoft.Authorization/policyDefinitions/1e30110a-5ceb-460c-a204-c1c3969c6d62", "parameters": { "tagName": { "value": "owner" } } } ]'
            $groups = '[ { "name": "Tags", "category": "Tagging", "displayName": "Tags" } ]'
            $parameters = '{ "costCenterValue": { "type": "String", "metadata": { "displayName": "Cost center" } } }'
            [System.IO.File]::WriteAllText((Join-Path $folder 'azurepolicyset.definitions.json'), $members)
            [System.IO.File]::WriteAllText((Join-Path $folder 'azurepolicyset.groups.json'), $groups)
            [System.IO.File]::WriteAllText((Join-Path $folder 'azurepolicyset.parameters.json'), $parameters)
            # A list of one member is a fragment too.
            [System.IO.File]::WriteAllText((Join-Path $folder 'one.definitions.json'), "[ $($members.Substring(1, $members.IndexOf(' }, {') + 3)) ]")
            [System.IO.File]::WriteAllText((Join-Path $folder 'azurepolicyset.json'), "{ ""name"": ""billing-tags"", ""properties"": { ""displayName"": ""Billing tags"", ""parameters"": $parameters, ""policyDefinitions"": $members, ""policyDefinitionGroups"": $groups } }")

            $errors = $null
            $verbose = ConvertTo-Bylaw -Path (Split-Path $folder) -PassThru -ErrorVariable errors -ErrorAction SilentlyContinue -WarningAction SilentlyContinue -Verbose 4>&1
            $results = @($verbose | Where-Object { $_ -isnot [System.Management.Automation.VerboseRecord] })
            $errors | Should -BeNullOrEmpty
            $results.Name | Should -Be @('billing-tags')
            $results[0].Status | Should -Be 'Converted' -Because (($results[0].Diagnostics | ForEach-Object { "$_" }) -join '; ')
            $skipped = @($verbose | Where-Object { $_ -is [System.Management.Automation.VerboseRecord] -and $_.Message -like 'Skipped:*' } | ForEach-Object Message)
            $skipped.Count | Should -Be 4
            ($skipped -join "`n") | Should -BeLike "*azurepolicyset.definitions.json, which is only an initiative's members (policyDefinitions)*azurepolicyset.groups.json, which is only an initiative's groups (policyDefinitionGroups)*azurepolicyset.parameters.json, which is only a definition's parameters*one.definitions.json, which is only an initiative's members*"

            $result = ConvertTo-Bylaw -Path (Join-Path $folder 'azurepolicyset.groups.json') -PassThru -ErrorAction SilentlyContinue
            $result.Diagnostics.Code | Should -Be 'BYL6001'
            $result.Diagnostics.Message | Should -BeLike "*only an initiative's groups*azurepolicyset.groups.json*Convert the full definition*azurepolicyset.json beside it*"
        }

        It 'reports a list of members read from Azure as BYL6001, an initiative''s members' {
            $result = '[ { "policyDefinitionReferenceId": "a", "policyDefinitionId": "/providers/x", "effectiveDefinitionVersion": "1.0.0", "latestDefinitionVersion": "1.0.0" } ]' | ConvertTo-Bylaw -ErrorAction SilentlyContinue
            $result.Diagnostics.Code | Should -Be 'BYL6001'
            $result.Diagnostics.Message | Should -BeLike "*only an initiative's members*"
        }

        It 'still reports a list that isn''t members or groups as BYL6001, not an object' -ForEach @(
            @{ Json = '[ 1, 2 ]' }
            @{ Json = '[ { "policyDefinitionId": "/providers/x" }, { "name": "Tags", "displayName": "Tags" } ]' }
            @{ Json = '[ { "policyDefinitionId": "/providers/x", "unknown": true } ]' }
        ) {
            $result = $Json | ConvertTo-Bylaw -ErrorAction SilentlyContinue
            $result.Diagnostics.Message | Should -BeLike '*it must be a JSON object*'
        }

        It 'skips deployment templates found in a search, and reports one named with -Path as BYL6001' {
            $folder = Join-Path $TestDrive 'with-templates'
            $null = New-Item -ItemType Directory -Path (Join-Path $folder 'templates') -Force
            Copy-Item -Path (Join-Path $In 'storage/file-policy.jsonc') -Destination (Join-Path $folder 'policy.jsonc')
            # One by its schema, and one by its shape, as a template whose $schema key is misspelt.
            [System.IO.File]::WriteAllText((Join-Path $folder 'templates/by-schema.json'), '{ "$schema": "https://schema.management.azure.com/schemas/2019-04-01/deploymentTemplate.json#", "contentVersion": "1.0.0.0", "resources": [] }')
            [System.IO.File]::WriteAllText((Join-Path $folder 'templates/by-shape.json'), '{ "`$schema": "x", "contentVersion": "1.0.0.0", "parameters": {}, "resources": [] }')
            $errors = $null
            $results = @(ConvertTo-Bylaw -Path $folder -PassThru -ErrorVariable errors -ErrorAction SilentlyContinue -WarningAction SilentlyContinue)
            $errors | Should -BeNullOrEmpty
            $results.Name | Should -Be @('file-policy')

            $result = ConvertTo-Bylaw -Path (Join-Path $folder 'templates/by-schema.json') -PassThru -ErrorAction SilentlyContinue
            $result.Diagnostics.Code | Should -Be 'BYL6001'
            $result.Diagnostics.Message | Should -BeLike '*ARM deployment template*Convert the policy instead*'
        }

        It 'writes to a relative -OutputPath under the current location, not the process''s folder' {
            $folder = Join-Path $TestDrive 'relative'
            $null = New-Item -ItemType Directory -Path $folder -Force
            $processFolder = [System.Environment]::CurrentDirectory
            Push-Location -LiteralPath $folder
            try {
                [System.Environment]::CurrentDirectory = [System.IO.Path]::GetTempPath()
                $result = ConvertTo-Bylaw -Path $In -OutputPath 'converted' -PassThru -WarningAction SilentlyContinue
            }
            finally {
                Pop-Location
                [System.Environment]::CurrentDirectory = $processFolder
            }
            $file = Join-Path $folder 'converted/storage/file-policy.bylaw.ps1'
            $result.OutputFile | Should -Be $file
            Test-Path -LiteralPath $file | Should -BeTrue
        }

        It 'leaves the output folder out of the search when it is inside the input' {
            $folder = Join-Path $TestDrive 'output-inside'
            $null = New-Item -ItemType Directory -Path (Join-Path $folder 'Bylaw') -Force
            Copy-Item -Path (Join-Path $In 'storage/file-policy.jsonc') -Destination (Join-Path $folder 'policy.jsonc')
            # As an earlier run, or anything else, might leave there.
            [System.IO.File]::WriteAllText((Join-Path $folder 'Bylaw/left-over.json'), 'not JSON')
            $errors = $null
            $results = @(ConvertTo-Bylaw -Path $folder -OutputPath (Join-Path $folder 'Bylaw') -PassThru -ErrorVariable errors -ErrorAction SilentlyContinue -WarningAction SilentlyContinue)
            $errors | Should -BeNullOrEmpty
            $results.Name | Should -Be @('file-policy')
        }

        It 'reports two definitions that would write the same file (BYL6011), and writes the first' {
            $folder = Join-Path $TestDrive 'same-name'
            $null = New-Item -ItemType Directory -Path $folder -Force
            Copy-Item -Path (Join-Path $In 'storage/file-policy.jsonc') -Destination (Join-Path $folder 'a.jsonc')
            Copy-Item -Path (Join-Path $In 'storage/file-policy.jsonc') -Destination (Join-Path $folder 'b.jsonc')
            $out = Join-Path $TestDrive 'same-name-out'
            $errors = $null
            $results = @(ConvertTo-Bylaw -Path $folder -OutputPath $out -PassThru -ErrorVariable errors -ErrorAction SilentlyContinue -WarningAction SilentlyContinue)
            @($results.Status) | Should -Be @('Converted', 'Failed')
            $results[0].OutputFile | Should -Be (Join-Path $out 'file-policy.bylaw.ps1')
            $results[1].OutputFile | Should -BeNullOrEmpty
            $results[1].Diagnostics.Code | Should -Be 'BYL6011'
            $results[1].Diagnostics.Message | Should -BeLike '*file-policy would be written to *file-policy.bylaw.ps1, as *a.jsonc is*'
            @($errors).Count | Should -Be 1
        }

        It 'reports a definition that breaks a Bylaw check as BYL6013, not a ConvertTo-Bylaw bug: <Case>' -ForEach @(
            # Community Policy's App Configuration soft delete policy declares an ARM template type.
            @{ Case = 'a parameter type Azure doesn''t have'; Parameters = '"days": { "type": "int" }'; If = '{ "field": "Microsoft.Storage/storageAccounts/minimumTlsVersion", "notEquals": "[parameters(''days'')]" }'; Code = 'BYL1015'; Path = 'properties.parameters.days.type' }
            @{ Case = 'a default not of its type'; Parameters = '"tiers": { "type": "Array", "defaultValue": "None" }'; If = '{ "field": "Microsoft.Storage/storageAccounts/minimumTlsVersion", "notIn": "[parameters(''tiers'')]" }'; Code = 'BYL3027'; Path = 'properties.parameters.tiers.defaultValue' }
            # Community Policy's regional Event Hub diagnostic settings policies (#156).
            @{ Case = 'an Array parameter compared with equals'; Parameters = '"locations": { "type": "Array" }'; If = '{ "field": "location", "equals": "[parameters(''locations'')]" }'; Code = 'BYL3023'; Path = 'properties.policyRule.if.allOf[1].equals' }
            # Community Policy's audit-changes-to-route-tables-udrs (#156).
            @{ Case = 'a condition Azure''s language doesn''t have'; Parameters = ''; If = '{ "anyOf": [ { "source": "action", "like": "Microsoft.Network/routeTables/*" } ] }'; Code = 'BYL1060'; Path = 'properties.policyRule.if.allOf[1].anyOf[0]' }
        ) {
            $result = Format-TestDefinition -Name 'breaks-check' -Parameters $Parameters -If $If | ConvertTo-Bylaw -ErrorAction SilentlyContinue -WarningAction SilentlyContinue
            $result.Status | Should -Be 'Failed'
            $result.Diagnostics.Code | Should -Contain 'BYL6013'
            $result.Diagnostics.Code | Should -Not -Contain 'BYL6003'
            ($result.Diagnostics | Where-Object Code -EQ 'BYL6013').Message | Should -BeLike "The definition breaks a Bylaw check, so ConvertTo-Bylaw can't convert it as it is: $Code at $([WildcardPattern]::Escape($Path))*"
        }

        It 'reports a Modify definition Azure refuses as BYL6013, not a ConvertTo-Bylaw bug: <Case>' -ForEach @(
            @{ Case = 'conflictEffect disabled'; Details = '"conflictEffect": "disabled", "operations": [ { "operation": "addOrReplace", "field": "tags[''env'']", "value": "prod" } ]'; Code = 'BYL1029' }
            @{ Case = 'a condition that reads the resource'; Details = '"operations": [ { "operation": "addOrReplace", "field": "tags[''env'']", "value": "prod", "condition": "[equals(field(''location''), ''uksouth'')]" } ]'; Code = 'BYL3068' }
            @{ Case = 'a condition that is the same for every request'; Details = '"operations": [ { "operation": "addOrReplace", "field": "tags[''env'']", "value": "prod", "condition": "[equals(1, 2)]" } ]'; Code = 'BYL3177' }
        ) {
            $json = "{ ""name"": ""refused-modify"", ""properties"": { ""displayName"": ""refused-modify"", ""policyType"": ""Custom"", ""mode"": ""Indexed"", ""policyRule"": { ""if"": { ""field"": ""type"", ""equals"": ""Microsoft.Storage/storageAccounts"" }, ""then"": { ""effect"": ""Modify"", ""details"": { ""roleDefinitionIds"": [ ""/providers/Microsoft.Authorization/roleDefinitions/b24988ac-6180-42a0-ab88-20f7382dd24c"" ], $Details } } } } }"
            $result = $json | ConvertTo-Bylaw -ErrorAction SilentlyContinue -WarningAction SilentlyContinue
            $result.Status | Should -Be 'Failed'
            $result.Diagnostics.Code | Should -Contain 'BYL6013'
            $result.Diagnostics.Code | Should -Not -Contain 'BYL6003'
            ($result.Diagnostics | Where-Object Code -EQ 'BYL6013').Message | Should -BeLike "*can't convert it as it is: $Code*"
        }

        It 'converts members scoped by a token as members from the build, and proves them with the token as the definition scope (BYL6017)' {
            # AzPolicyFactory's initiatives, whose pipeline replaces {policyLocationResourceId}.
            $scoped = '{policyLocationResourceId}/providers/Microsoft.Authorization/policyDefinitions'
            $set = "{ ""name"": ""tokens"", ""properties"": { ""displayName"": ""x"", ""metadata"": { ""category"": ""x"", ""version"": ""1.0.0"" }, ""policyDefinitions"": [ { ""policyDefinitionId"": ""/providers/Microsoft.Authorization/policyDefinitions/0a914e76-4921-4c19-b460-a2d36003525a"", ""policyDefinitionReferenceId"": ""builtin"" }, { ""policyDefinitionId"": ""$scoped/pol-audit-acr"", ""policyDefinitionReferenceId"": ""ACR-001"" }, { ""policyDefinitionId"": ""$scoped/pol-deny-acr"", ""policyDefinitionReferenceId"": ""pol-deny-acr"" } ] } }"
            $result = $set | ConvertTo-Bylaw -ErrorAction SilentlyContinue -WarningAction SilentlyContinue
            $result.Status | Should -Be 'Converted' -Because (($result.Diagnostics | ForEach-Object { "$($_.Code): $($_.Message)" }) -join '; ')
            $result.Script | Should -BeLike "*PolicyDefinition 'pol-audit-acr' -ReferenceId 'ACR-001'*"
            $result.Script | Should -Match "(?m)^\s*PolicyDefinition 'pol-deny-acr'\s*$"
            $result.Script | Should -BeLike "*PolicyDefinition -Id '0a914e76-4921-4c19-b460-a2d36003525a' -ReferenceId 'builtin'*"
            $warning = $result.Diagnostics | Where-Object Code -EQ 'BYL6017'
            $warning.Message | Should -BeLike "2 member(s) are policies deployed at {policyLocationResourceId}, *""definitionScope"": ""{policyLocationResourceId}"" in bylaw.json or -DefinitionScope '{policyLocationResourceId}'*"
        }

        It 'keeps the IDs of members scoped by a second token, and of members of an EPAC initiative' {
            InModuleScope Bylaw {
                $context = [pscustomobject]@{ Parameters = @{} }
                $properties = ConvertFrom-BylawJson -Json '{ "policyDefinitions": [ { "policyDefinitionId": "{first}/providers/Microsoft.Authorization/policyDefinitions/a", "policyDefinitionReferenceId": "a" }, { "policyDefinitionId": "{second}/providers/Microsoft.Authorization/policyDefinitions/b", "policyDefinitionReferenceId": "b" } ] }'
                $body = Get-BylawInitiativeBodySource -Properties $properties -Context $context -Format 'PlainJson'
                $body.DefinitionScope | Should -BeExactly '{first}'
                $body.ScopedMembers | Should -Be 1
                ($body.Lines -join "`n") | Should -BeLike "*PolicyDefinition 'a'*Id*'{second}/providers/Microsoft.Authorization/policyDefinitions/b'*"
                $epac = Get-BylawInitiativeBodySource -Properties $properties -Context $context -Format 'Epac'
                $epac.DefinitionScope | Should -BeNullOrEmpty
            }
        }

        It 'reports a role definition ID that doesn''t end in a GUID as BYL6013, with the whole ID' {
            # AzPolicyFactory's pol-deploy-defender-export-law has Contributor's GUID with its last character missing.
            $effect = '"Modify", "details": { "roleDefinitionIds": [ "/providers/Microsoft.Authorization/roleDefinitions/4a9ae827-6dc8-4573-8ac7-8239d42aa03f", "/providers/Microsoft.Authorization/roleDefinitions/b24988ac-6180-42a0-ab88-20f7382dd24" ], "operations": [ { "operation": "addOrReplace", "field": "tags[''env'']", "value": "x" } ] }'
            $result = Format-TestDefinition -Name 'role-typo' -Effect $effect -If '{ "field": "tags[''env'']", "notEquals": "x" }' | ConvertTo-Bylaw -ErrorAction SilentlyContinue -WarningAction SilentlyContinue
            $result.Status | Should -Be 'Failed'
            @($result.Diagnostics | ForEach-Object Code) | Should -Not -Contain 'BYL6003'
            ($result.Diagnostics | Where-Object Code -EQ 'BYL6013').Message | Should -BeExactly "The definition breaks a Bylaw check, so ConvertTo-Bylaw can't convert it as it is: BYL3060 at properties.policyRule.then.details.roleDefinitionIds[1]: Role definition ID '/providers/Microsoft.Authorization/roleDefinitions/b24988ac-6180-42a0-ab88-20f7382dd24' doesn't end in a role's GUID, so it isn't one Azure can assign."
        }

        It 'reports an initiative member whose policyDefinitionId has a token in another form than {name} as BYL6013, and says to replace it' {
            # A {name} token is read as the definition scope (BYL6017); a name with a dash isn't one.
            $set = '{ "name": "tokens", "properties": { "displayName": "x", "policyDefinitions": [ { "policyDefinitionId": "/providers/Microsoft.Authorization/policyDefinitions/0a914e76-4921-4c19-b460-a2d36003525a", "policyDefinitionReferenceId": "a" }, { "policyDefinitionId": "{policy-location}/providers/Microsoft.Authorization/policyDefinitions/pol-audit-acr", "policyDefinitionReferenceId": "b" } ] } }'
            $result = $set | ConvertTo-Bylaw -ErrorAction SilentlyContinue -WarningAction SilentlyContinue
            $result.Status | Should -Be 'Failed'
            @($result.Diagnostics | ForEach-Object Code) | Should -Not -Contain 'BYL6003'
            ($result.Diagnostics | Where-Object Code -EQ 'BYL6013').Message | Should -BeExactly "The definition breaks a Bylaw check, so ConvertTo-Bylaw can't convert it as it is: BYL3111 at properties.policyDefinitions[1].policyDefinitionId: policyDefinitionId '{policy-location}/providers/Microsoft.Authorization/policyDefinitions/pol-audit-acr' is not a policy definition ID. Azure needs /providers/Microsoft.Authorization/policyDefinitions/<name>, optionally after a management group or subscription scope. If {policy-location} is a token your deployment replaces, replace it before converting."
        }

        It 'converts a definition that Azure accepts and Bylaw used to reject: <Case>' -ForEach @(
            # Built-ins such as RaiPolicyEgressRestrictions_Audit look for a literal * (#116).
            @{ Case = 'a * in contains'; Parameters = ''; Effect = '"Audit"'; If = '{ "field": "Microsoft.Storage/storageAccounts/minimumTlsVersion", "contains": "*" }'; Code = 'BYL3012' }
            # Built-ins such as Mission/CosmosDBRestricNetWithIPRules allow Deny on a Modify policy (#116).
            # The built-in General/MFA_DenyAction defaults to AuditAction, which Learn doesn't document but Azure accepts.
            @{ Case = 'AuditAction in a DenyAction policy''s effect parameter'; Parameters = '"effect": { "type": "String", "allowedValues": [ "AuditAction", "DenyAction", "Disabled" ], "defaultValue": "AuditAction" }'; Effect = '"[parameters(''effect'')]", "details": { "actionNames": [ "delete" ] }'; If = '{ "field": "Microsoft.Storage/storageAccounts/minimumTlsVersion", "exists": true }'; Code = $null }
            @{ Case = 'Deny in a Modify policy''s effect parameter'; Parameters = '"effect": { "type": "String", "allowedValues": [ "Modify", "Deny", "Disabled" ], "defaultValue": "Modify" }'; Effect = '"[parameters(''effect'')]", "details": { "roleDefinitionIds": [ "/providers/Microsoft.Authorization/roleDefinitions/4a9ae827-6dc8-4573-8ac7-8239d42aa03f" ], "operations": [ { "operation": "addOrReplace", "field": "tags[''env'']", "value": "x" } ] }'; If = '{ "field": "tags[''env'']", "exists": false }'; Code = 'BYL3076' }
        ) {
            $result = Format-TestDefinition -Name 'azure-accepts' -Parameters $Parameters -Effect $Effect -If $If | ConvertTo-Bylaw -ErrorAction SilentlyContinue -WarningAction SilentlyContinue
            $result.Status | Should -Not -Be 'Failed' -Because (($result.Diagnostics | ForEach-Object { "$($_.Code): $($_.Message)" }) -join '; ')
            @($result.Diagnostics | ForEach-Object Code) | Should -Not -Contain 'BYL6013'
        }

        It 'converts <Case> (#156)' -ForEach @(
            # Community Policy's deploy-advanced-data-security-managed-instances tests a child type's
            # alias, which stays in full: the compiler reads a name with a '/' as a full alias.
            @{ Case = 'a child type''s alias'; Type = 'Microsoft.Sql/managedInstances'; Parameters = ''; If = '{ "field": "Microsoft.Sql/managedInstances/securityAlertPolicies/state", "equals": "Disabled" }'; Expected = "*Field 'Microsoft.Sql/managedInstances/securityAlertPolicies/state'*" }
            # Community Policy's resource-lock-should-be-enabled spaces its concat() differently.
            @{ Case = 'a tag named by a parameter, unspaced'; Type = 'Microsoft.Storage/storageAccounts'; Parameters = '"tagName": { "type": "String" }'; If = '{ "field": "[concat(''tags['',parameters(''tagName''), '']'')]", "equals": "x" }'; Expected = '*Tag (Param TagName)*' }
            # Community Policy's use-match-condition-on-tag-value writes tags.date.
            @{ Case = 'a tag written tags.name'; Type = 'Microsoft.Storage/storageAccounts'; Parameters = ''; If = '{ "field": "tags.date", "match": "##-???-####" }'; Expected = '*Tag date*' }
        ) {
            $result = Format-TestDefinition -Name 'converts' -Type $Type -Parameters $Parameters -If $If | ConvertTo-Bylaw -ErrorAction SilentlyContinue -WarningAction SilentlyContinue
            $result.Status | Should -Be 'Converted' -Because (($result.Diagnostics | ForEach-Object { "$($_.Code): $($_.Message)" }) -join '; ')
            $result.Script | Should -BeLike $Expected
        }

        It 'converts a flat definition with its name beside its properties, and a null allowedValues (#156)' {
            # As Community Policy's storage-account-upgrade-gpv1-storage-account-to-gpv2 and the
            # built-in CIS_Azure_Foundations_v3.0.0 initiative have them.
            $json = '{ "name": "flat", "displayName": "flat", "mode": "Indexed", "parameters": { "tls": { "type": "String", "defaultValue": "TLS1_2", "allowedValues": null } }, "policyRule": { "if": { "allOf": [ { "field": "type", "equals": "Microsoft.Storage/storageAccounts" }, { "field": "Microsoft.Storage/storageAccounts/minimumTlsVersion", "notEquals": "[parameters(''tls'')]" } ] }, "then": { "effect": "Deny" } } }'
            $result = $json | ConvertTo-Bylaw -ErrorAction SilentlyContinue -WarningAction SilentlyContinue
            $result.Status | Should -Be 'Converted' -Because (($result.Diagnostics | ForEach-Object { "$($_.Code): $($_.Message)" }) -join '; ')
            $result.Name | Should -Be 'flat'
        }

        It 'reports a parameter key Azure doesn''t have as BYL6014, and writes nothing (#103)' {
            # Community Policy's soft delete policies, such as audit-azure-files-should-have-soft-delete-enabled.
            $result = Format-TestDefinition -Name 'min-max' -Parameters '"retentionInDays": { "type": "String", "minValue": 1, "maxValue": 365 }' -If '{ "field": "Microsoft.Storage/storageAccounts/minimumTlsVersion", "notEquals": "[parameters(''retentionInDays'')]" }' | ConvertTo-Bylaw -ErrorAction SilentlyContinue -WarningAction SilentlyContinue
            $result.Status | Should -Be 'Failed'
            $result.Script | Should -BeNullOrEmpty
            @($result.Diagnostics | ForEach-Object Code) | Should -Be @('BYL6014')
            $result.Diagnostics[0].Message | Should -Be "Parameter 'retentionInDays' has minValue and maxValue, which a policy parameter doesn't have, so Azure rejects the definition. A parameter takes type, metadata, defaultValue, allowedValues, schema. Remove the others; nothing was written."
        }

        It 'reports each parameter with keys Azure doesn''t have, in an initiative too' {
            $set = '{ "name": "set-keys", "properties": { "displayName": "x", "parameters": { "a": { "type": "Integer", "minLength": 1 }, "b": { "type": "String" }, "c": { "type": "String", "x": 1, "y": 2, "z": 3 } }, "policyDefinitions": [ { "policyDefinitionId": "/providers/Microsoft.Authorization/policyDefinitions/0a914e76-4921-4c19-b460-a2d36003525a", "policyDefinitionReferenceId": "m" } ] } }'
            $result = $set | ConvertTo-Bylaw -ErrorAction SilentlyContinue -WarningAction SilentlyContinue
            $result.Status | Should -Be 'Failed'
            @($result.Diagnostics | ForEach-Object Code) | Should -Be @('BYL6014', 'BYL6014')
            $result.Diagnostics[0].Message | Should -BeLike "Parameter 'a' has minLength, *"
            $result.Diagnostics[1].Message | Should -BeLike "Parameter 'c' has x, y and z, *"
        }

        It 'converts a count across two array levels to Count, not Condition (#89)' {
            # The private DNS zone DeployIfNotExists built-ins, such as Storage/StoragePrivateDnsZoneGroup_Blob.
            $pe = 'Microsoft.Network/privateEndpoints'
            $if = "{ ""count"": { ""field"": ""$pe/privateLinkServiceConnections[*].groupIds[*]"", ""where"": { ""field"": ""$pe/privateLinkServiceConnections[*].groupIds[*]"", ""in"": ""[parameters('groupIds')]"" } }, ""greaterOrEquals"": 1 }"
            $result = Format-TestDefinition -Name 'two-level' -Type $pe -Parameters '"groupIds": { "type": "Array", "defaultValue": [ "blob" ] }' -If $if | ConvertTo-Bylaw -WarningAction SilentlyContinue
            $result.Status | Should -Not -Be 'Failed' -Because (($result.Diagnostics | ForEach-Object { "$($_.Code): $($_.Message)" }) -join '; ')
            $result.Script | Should -BeLike '*Count ''privateLinkServiceConnections`[`*`].groupIds`[`*`]'' -Where {*Element | Must -BeIn (Param GroupIds)*'
            $result.Script | Should -Not -Match '(?m)^\s*Condition'
        }

        It 'names a parameter in a definition that breaks a check as the source spells it, and suggests the type meant' {
            $result = Format-TestDefinition -Name 'breaks-check' -Parameters '"softDeleteValue": { "type": "int" }' -If '{ "field": "Microsoft.Storage/storageAccounts/minimumTlsVersion", "notEquals": "[parameters(''softDeleteValue'')]" }' | ConvertTo-Bylaw -ErrorAction SilentlyContinue -WarningAction SilentlyContinue
            $result.Script | Should -BeLike '*Parameter SoftDeleteValue*' -Because 'the converted file spells it in PascalCase'
            ($result.Diagnostics | Where-Object Code -EQ 'BYL6013').Message | Should -BeLikeExactly "*BYL1015 at properties.parameters.softDeleteValue.type: Parameter 'softDeleteValue' has unknown type 'int'. Did you mean Integer?*"
        }

        It 'gives the line in the file of the place a BYL6013 names (#129)' {
            $file = Join-Path $TestDrive 'soft-delete.jsonc'
            $json = @(
                '{'
                '  // Community Policy''s App Configuration soft delete policy.'
                '  "name": "soft-delete",'
                '  "properties": {'
                '    "displayName": "soft-delete",'
                '    "mode": "Indexed",'
                '    "parameters": {'
                '      "softDeleteValue": {'
                '        "type": "int",'
                '      },'
                '    },'
                '    "policyRule": {'
                '      "if": { "field": "Microsoft.Storage/storageAccounts/minimumTlsVersion", "notEquals": "[parameters(''softDeleteValue'')]" },'
                '      "then": { "effect": "Deny" }'
                '    }'
                '  }'
                '}'
            ) -join "`n"
            [System.IO.File]::WriteAllText($file, $json)
            $result = ConvertTo-Bylaw -Path $file -PassThru -ErrorAction SilentlyContinue -WarningAction SilentlyContinue
            $diagnostic = $result.Diagnostics | Where-Object Code -EQ 'BYL6013'
            $diagnostic.Location.File | Should -Be $file
            $diagnostic.Location.Line | Should -Be 9
            $diagnostic.Message | Should -BeLike '*BYL1015 at properties.parameters.softDeleteValue.type: *'
        }

        It 'finds where in the JSON a source check''s error is: <Code> <Case>' -ForEach @(
            @{ Code = 'BYL1015'; Case = ''; Message = "Parameter 'SoftDeleteValue' has unknown type 'int'."; Path = 'properties.parameters.softDeleteValue.type' }
            @{ Code = 'BYL3002'; Case = ''; Message = 'DisplayName is 130 characters; Azure allows at most 128.'; Path = 'properties.displayName' }
            @{ Code = 'BYL3003'; Case = ''; Message = 'Description is 600 characters; Azure allows at most 512.'; Path = 'properties.description' }
            @{ Code = 'BYL3007'; Case = ''; Message = 'Metadata is 40000 characters as JSON.'; Path = 'properties.metadata' }
            @{ Code = 'BYL3024'; Case = ''; Message = "-BeIn needs a list, but parameter 'Tier' is of type String."; Path = 'properties.policyRule.if.allOf[1].notIn' }
            @{ Code = 'BYL3027'; Case = ''; Message = "Parameter 'SoftDeleteValue' is of type Integer, but its default ""x"" is not."; Path = 'properties.parameters.softDeleteValue.defaultValue' }
            @{ Code = 'BYL3062'; Case = ''; Message = "Effect parameter 'Effect' of a Modify policy allows 'Append'. Allowed values: Modify, Disabled."; Path = 'properties.parameters.effect.allowedValues[1]' }
            @{ Code = 'BYL3064'; Case = 'by alias'; Message = "Alias 'Microsoft.Storage/storageAccounts/sku.name' isn't marked Modifiable in the alias snapshot (x), so Modify can't change it."; Path = 'properties.policyRule.then.details.operations[1].field' }
            @{ Code = 'BYL3064'; Case = 'by short name'; Message = "Modify can't change 'sku.name'. It can change tags, identity.type and aliases marked Modifiable."; Path = 'properties.policyRule.then.details.operations[1].field' }
            @{ Code = 'BYL3093'; Case = ''; Message = "Deployment passes 'Location', which is not a parameter of the template file 'x.json'. It has no parameters."; Path = 'properties.policyRule.then.details.deployment.properties.parameters.location' }
            @{ Code = 'BYL3094'; Case = ''; Message = "The template file 'x.json' requires parameter 'vmName', which has no defaultValue. Pass it: Deployment ... -Parameters @{ vmName = ... }."; Path = 'properties.policyRule.then.details.deployment.properties.template.parameters.vmName' }
            @{ Code = 'BYL3023'; Case = ''; Message = "-Be compares with a single value, but parameter 'Locations' is an Array. Use -BeIn to match any value in the list."; Path = 'properties.policyRule.if.allOf[2].equals' }
            @{ Code = 'BYL1060'; Case = ''; Message = "Condition isn't a valid policy condition: condition needs exactly one of allOf, anyOf, not, field, value or count (found none)."; Path = 'properties.policyRule.if.allOf[3].not' }
        ) {
            InModuleScope Bylaw -Parameters @{ Code = $Code; Message = $Message; Path = $Path } {
                $definition = ConvertFrom-BylawJson -Json '{
                    "name": "x",
                    "properties": {
                        "displayName": "x", "description": "x", "metadata": { "category": "x" },
                        "parameters": {
                            "softDeleteValue": { "type": "int", "defaultValue": "x" },
                            "tier": { "type": "String" },
                            "locations": { "type": "Array" },
                            "effect": { "type": "String", "allowedValues": [ "Modify", "Append", "Disabled" ] }
                        },
                        "policyRule": {
                            "if": { "allOf": [ { "field": "type", "equals": "x" }, { "field": "x", "notIn": "[parameters(''tier'')]" }, { "field": "location", "equals": "[parameters(''locations'')]" }, { "not": { "source": "action", "like": "x" } } ] },
                            "then": { "effect": "Modify", "details": {
                                "operations": [ { "operation": "addOrReplace", "field": "tags[''a'']", "value": "x" }, { "operation": "addOrReplace", "field": "Microsoft.Storage/storageAccounts/sku.name", "value": "x" } ],
                                "deployment": { "properties": { "template": { "parameters": { "vmName": { "type": "String" } } }, "parameters": { "location": { "value": "x" } } } }
                            } }
                        }
                    }
                }'
                $diagnostic = [BylawDiagnostic]::new([BylawSeverity]::Error, $Code, $Message, $null)
                Format-BylawJsonPath -Path @(Get-BylawSourceCheckPath -Definition $definition -Diagnostic $diagnostic) | Should -Be $Path
            }
        }

        It 'finds the path in a definition that is only its properties, and none when the JSON has nothing of it' {
            InModuleScope Bylaw {
                $definition = ConvertFrom-BylawJson -Json '{ "parameters": { "days": { "type": "int" } } }'
                $found = [BylawDiagnostic]::new([BylawSeverity]::Error, 'BYL1015', "Parameter 'Days' has unknown type 'int'.", $null)
                Format-BylawJsonPath -Path @(Get-BylawSourceCheckPath -Definition $definition -Diagnostic $found) | Should -Be 'parameters.days.type'
                $missing = [BylawDiagnostic]::new([BylawSeverity]::Error, 'BYL3002', 'DisplayName is 130 characters; Azure allows at most 128.', $null)
                @(Get-BylawSourceCheckPath -Definition $definition -Diagnostic $missing).Count | Should -Be 0
            }
        }

        It 'names a deployment''s template as the JSON''s, not the file ConvertTo-Bylaw writes (#129)' {
            InModuleScope Bylaw {
                $diagnostic = [BylawDiagnostic]::new([BylawSeverity]::Error, 'BYL3093', "Deployment passes 'location', which is not a parameter of the template file 'deploy-x.json'. It has no parameters.", $null)
                Restore-BylawSourceMessage -Definition $null -Diagnostic $diagnostic | Should -Be "Deployment passes 'location', which is not a parameter of its template. It has no parameters."
                $required = [BylawDiagnostic]::new([BylawSeverity]::Error, 'BYL3094', "The template file 'deploy-x.json' requires parameter 'vmName', which has no defaultValue.", $null)
                Restore-BylawSourceMessage -Definition $null -Diagnostic $required | Should -Be "Its template requires parameter 'vmName', which has no defaultValue."
            }
        }

        It 'finds a path''s line in JSON with comments and trailing commas, and 0 for one it doesn''t have' {
            InModuleScope Bylaw {
                $json = "{`n  // a comment`n  ""a"": {`n    ""b"": [ 1,`n      2, ],`n  },`n  /* x */ ""c"": 3,`n}"
                Find-BylawJsonLine -Json $json -Path @('a') | Should -Be 3
                Find-BylawJsonLine -Json $json -Path @('a', 'b', 1) | Should -Be 5
                Find-BylawJsonLine -Json $json -Path @('c') | Should -Be 7
                Find-BylawJsonLine -Json $json -Path @('a', 'c') | Should -Be 0
                Find-BylawJsonLine -Json $json -Path @('A') | Should -Be 0 -Because 'the path has each key as the JSON spells it'
            }
        }

        It 'formats a key that isn''t a plain name in brackets' {
            InModuleScope Bylaw {
                Format-BylawJsonPath -Path @('properties', 'metadata', 'a.b', 'c', 0) | Should -Be "properties.metadata['a.b'].c[0]"
            }
        }

        It 'keeps BYL6003 for a compile error that isn''t from a check on the source' {
            InModuleScope Bylaw {
                $result = [pscustomobject]@{ Source = 'x.json'; Status = $null; Diagnostics = [System.Collections.Generic.List[object]]::new() }
                $location = [BylawSourceLocation]::new('x.bylaw.ps1', 1, 1, $null)
                $compiled = [pscustomobject]@{
                    Diagnostics = @(
                        [BylawDiagnostic]::new([BylawSeverity]::Error, 'BYL3027', 'Parameter ''a'' is of type Array, but its default "x" is not.', $location)
                        [BylawDiagnostic]::new([BylawSeverity]::Error, 'BYL1015', 'Parameter needs a name, e.g. Parameter Effect -AllowedValues Audit, Deny.', $location)
                    )
                    Policies    = @()
                    Initiatives = @()
                }
                Complete-BylawConversionProof -Result $result -Compiled $compiled
                $result.Diagnostics.Code | Should -Be 'BYL6003'
            }
        }

        It 'writes nothing it hasn''t proved when the proof <Case>, even with -ErrorAction SilentlyContinue (BYL6003)' -ForEach @(
            @{ Case = 'throws'; Function = 'Confirm-BylawConversion'; Mock = { throw 'proof broke' }; Reason = '*proof broke' }
            # A non-terminating error inside the module, such as a parameter that won't bind, which
            # -ErrorAction SilentlyContinue would otherwise hide.
            @{ Case = 'hits a non-terminating error'; Function = 'Get-BylawDefaultThrottleLimit'; Mock = { 0 }; Reason = '*ThrottleLimit*' }
            @{ Case = 'returns without deciding'; Function = 'Confirm-BylawConversion'; Mock = { }; Reason = '*the proof returned no result for it' }
        ) {
            Mock -ModuleName Bylaw $Function $Mock
            $out = Join-Path $TestDrive "unproved-$($Case -replace ' ', '-')"
            $errors = $null
            $results = @(ConvertTo-Bylaw -Path $In -OutputPath $out -PassThru -ErrorVariable errors -ErrorAction SilentlyContinue -WarningAction SilentlyContinue)
            $results.Count | Should -BeGreaterThan 0
            $results.Status | Sort-Object -Unique | Should -Be 'Failed'
            $results.OutputFile | Where-Object { $_ } | Should -BeNullOrEmpty
            @(Get-ChildItem -Path $out -Recurse -File -ErrorAction SilentlyContinue) | Should -BeNullOrEmpty
            $results[0].Diagnostics.Code | Should -Contain 'BYL6003'
            ($results[0].Diagnostics | Where-Object Code -EQ 'BYL6003').Message | Should -BeLike "The converted file couldn't be proved, which is a ConvertTo-Bylaw bug, so it wasn't kept: $Reason"
            @($errors | Where-Object { "$_" -like '*BYL6003*' }).Count | Should -Be $results.Count
        }

        It 'fails before converting when -OutputPath is a file (BYL5041)' {
            Mock -ModuleName Bylaw ConvertTo-BylawConversion { }
            $file = Join-Path $In 'storage/file-policy.jsonc'
            { ConvertTo-Bylaw -Path $In -OutputPath $file } | Should -Throw "*BYL5041*-OutputPath '$file' is a file*"
            Should -Invoke -ModuleName Bylaw ConvertTo-BylawConversion -Times 0 -Exactly
        }

        It 'leaves an existing file unless -Force is given (BYL6006)' {
            $file = Join-Path $Out 'storage/file-policy.bylaw.ps1'
            Set-Content -Path $file -Value 'edited' -Encoding utf8NoBOM
            $warnings = $null
            $null = ConvertTo-Bylaw -Path $In -OutputPath $Out -WarningVariable warnings -WarningAction SilentlyContinue
            (Get-Content -Raw $file).Trim() | Should -Be 'edited'
            @($warnings | Where-Object { "$_" -like '*BYL6006*' }) | Should -Not -BeNullOrEmpty
            $null = ConvertTo-Bylaw -Path $In -OutputPath $Out -Force -WarningAction SilentlyContinue
            Get-Content -Raw $file | Should -BeLike "*Policy 'file-policy' {*"
        }

        It 'names a definition without a name after its file, with a warning (BYL6008)' {
            $folder = Join-Path $TestDrive 'nameless'
            $null = New-Item -ItemType Directory -Path $folder -Force
            $properties = '{ "displayName": "Nameless", "mode": "Indexed", "policyRule": { "if": { "allOf": [ { "field": "type", "equals": "Microsoft.Storage/storageAccounts" }, { "field": "Microsoft.Storage/storageAccounts/minimumTlsVersion", "notEquals": "TLS1_2" } ] }, "then": { "effect": "Deny" } } }'
            Set-Content -Path (Join-Path $folder 'storage-tls.alz_policy_definition.json') -Value $properties -Encoding utf8NoBOM
            $warnings = $null
            $result = ConvertTo-Bylaw -Path $folder -WarningVariable warnings -WarningAction SilentlyContinue
            $result.Status | Should -Be 'Converted'
            $result.Name | Should -Be 'storage-tls'
            $result.Script | Should -BeLike "*Policy 'storage-tls' {*"
            @($warnings | Where-Object { "$_" -like '*BYL6008*named ''storage-tls'' after its file*' }) | Should -Not -BeNullOrEmpty
        }

        It 'reports a file name that isn''t a valid definition name, when it would be the name' {
            $folder = Join-Path $TestDrive 'badname'
            $null = New-Item -ItemType Directory -Path $folder -Force
            $properties = '{ "displayName": "N", "mode": "Indexed", "policyRule": { "if": { "field": "location", "notIn": [ "westeurope" ] }, "then": { "effect": "Deny" } } }'
            Set-Content -LiteralPath (Join-Path $folder 'storage&tls.json') -Value $properties -Encoding utf8NoBOM
            $errors = $null
            $result = ConvertTo-Bylaw -Path $folder -ErrorVariable errors -ErrorAction SilentlyContinue -WarningAction SilentlyContinue
            $result.Status | Should -Be 'Failed'
            $errors[0].Exception.Message | Should -BeLike "*BYL6002: It has no name, and its file name, 'storage&tls', contains '&'*Add a name, or rename the file.*"
        }

        It 'reports a failed definition as an error, and still converts the others' {
            $folder = Join-Path $TestDrive 'mixed'
            $null = New-Item -ItemType Directory -Path $folder -Force
            Copy-Item -Path (Join-Path $In 'storage/file-policy.jsonc') -Destination (Join-Path $folder 'good.jsonc')
            Set-Content -Path (Join-Path $folder 'bad.json') -Value (Format-TestDefinition -Name 'bad' -Effect '"DenyAction", "details": { "actionNames": [ "write" ] }' -If '{ "field": "tags[''x'']", "exists": false }') -Encoding utf8NoBOM
            $errors = $null
            $written = Join-Path $TestDrive 'mixed-out'
            ConvertTo-Bylaw -Path $folder -OutputPath $written -ErrorVariable errors -ErrorAction SilentlyContinue -WarningAction SilentlyContinue
            @($errors).Count | Should -Be 1
            $errors[0].Exception.Message | Should -BeLike '*BYL6002: Its DenyAction blocks write*'
            $errors[0].FullyQualifiedErrorId | Should -BeLike 'BylawBYL6002*'
            Test-Path (Join-Path $written 'file-policy.bylaw.ps1') | Should -BeTrue
        }

        It 'stops at a failed definition with -ErrorAction Stop' {
            $folder = Join-Path $TestDrive 'mixed'
            { ConvertTo-Bylaw -Path $folder -ErrorAction Stop -WarningAction SilentlyContinue } | Should -Throw '*BYL6002*'
        }

        It 'writes a DeployIfNotExists template beside the file, and keeps both unless -Force is given' {
            $folder = Join-Path $TestDrive 'dine'
            $null = New-Item -ItemType Directory -Path $folder -Force
            Set-Content -Path (Join-Path $folder 'dine.json') -Value $Cases['deploy-if-not-exists'] -Encoding utf8NoBOM
            $written = Join-Path $TestDrive 'dine-out'
            $null = ConvertTo-Bylaw -Path $folder -OutputPath $written -WarningAction SilentlyContinue
            $template = Join-Path $written 'templates/deploy-if-not-exists.json'
            Get-Content -Raw $template | Should -BeLike '*"resources": `[`]*'
            # The written file builds, finding its template.
            @(Build-Bylaw -Path $written -Format PlainJson -OutputPath (Join-Path $TestDrive 'dine-build') -PassThru -WarningAction SilentlyContinue).Count | Should -Be 1

            Set-Content -Path $template -Value 'edited' -Encoding utf8NoBOM
            $warnings = $null
            $null = ConvertTo-Bylaw -Path $folder -OutputPath $written -WarningVariable warnings -WarningAction SilentlyContinue
            (Get-Content -Raw $template).Trim() | Should -Be 'edited'
            @($warnings | Where-Object { "$_" -like '*BYL6006*deploy-if-not-exists wasn''t written*' }) | Should -Not -BeNullOrEmpty
            $null = ConvertTo-Bylaw -Path $folder -OutputPath $written -Force -WarningAction SilentlyContinue
            Get-Content -Raw $template | Should -BeLike '*"contentVersion"*'
        }

        It 'lists the files it writes with -Verbose' {
            $verbose = Join-Path $TestDrive 'verbose'
            $messages = ConvertTo-Bylaw -Path $In -OutputPath $verbose -Verbose -WarningAction SilentlyContinue 4>&1
            @($messages | Where-Object { "$_" -like 'Converted: *file-policy.bylaw.ps1' }) | Should -Not -BeNullOrEmpty
        }

        It 'writes nothing with -WhatIf' {
            $other = Join-Path $TestDrive 'whatif'
            $null = ConvertTo-Bylaw -Path $In -OutputPath $other -WhatIf -WarningAction SilentlyContinue
            Test-Path $other | Should -BeFalse
        }
    }

    Context 'a rule on its own (ADR-0039)' {
        It 'converts a piped rule to its Resource block and effect, with nothing that was not in the input' {
            $rule = '{ "if": { "allOf": [ { "value": "[resourceGroup().name]", "like": "*netrg" }, { "field": "type", "notLike": "Microsoft.Network/*" } ] }, "then": { "effect": "deny" } }'
            $result = $rule | ConvertTo-Bylaw
            $result.Name | Should -Be 'rule'
            $result.Status | Should -Be 'Converted' -Because (($result.Diagnostics | ForEach-Object { "$_" }) -join '; ')
            $result.Partial | Should -BeTrue
            $result.Script | Should -BeExactly (@(
                    'Resource * {'
                    ''
                    '    When {'
                    "        Arm '[resourceGroup().name]' | Must -BeLike '*netrg'"
                    '    }'
                    ''
                    "    Require 'type is like Microsoft.Network/*' {"
                    "        Field type | Must -BeLike 'Microsoft.Network/*'"
                    '    }'
                    '}'
                    ''
                    'Effect Deny'
                    ''
                ) -join "`n")
        }

        It 'declares the parameters a rule uses only for the proof, typed from their use' {
            $rule = @'
{
  "if": {
    "allOf": [
      { "field": "type", "equals": "Microsoft.Storage/storageAccounts" },
      { "field": "location", "in": "[parameters('allowedLocations')]" },
      { "count": { "value": "[parameters('requiredTags')]", "name": "tag", "where": { "value": "[current('tag')]", "equals": "[parameters('special')]" } }, "greater": 0 }
    ]
  },
  "then": { "effect": "[parameters('effect')]" }
}
'@
            $result = $rule | ConvertTo-Bylaw -WarningAction SilentlyContinue
            $result.Status | Should -BeIn 'Converted', 'EscapeHatch' -Because (($result.Diagnostics | ForEach-Object { "$_" }) -join '; ')
            $result.Script | Should -BeLike '*Must -BeIn (Param AllowedLocations)*'
            $result.Script | Should -BeLike '*Count -Value (Param RequiredTags)*'
            $result.Script | Should -BeLike '*Effect (Param Effect)*'
            $result.Script | Should -Not -BeLike '*Parameter *'
            $result.Script | Should -Not -BeLike '*Properties*'
            # Mode All is a stand-in, so its warning about a location test isn't the caller's.
            @($result.Diagnostics | ForEach-Object { $_.Code }) | Should -Not -Contain 'BYL6009'
        }

        It 'gives the line of a warning in the part the caller sees' {
            $result = '{ "if": { "field": "type", "equals": "Microsoft.Storage/storageAccounts" }, "then": { "effect": "deny" } }' | ConvertTo-Bylaw -WarningAction SilentlyContinue
            $warning = @($result.Diagnostics | Where-Object Code -EQ 'BYL6009')
            $warning.Count | Should -Be 1
            $warning[0].Message | Should -BeLike '*at line 1, BYL3041:*'
        }

        It 'converts a DeployIfNotExists rule, returning its template' {
            $rule = @'
{ "if": { "field": "type", "equals": "Microsoft.Storage/storageAccounts" },
  "then": { "effect": "[parameters('effect')]", "details": {
    "type": "Microsoft.Insights/diagnosticSettings", "roleDefinitionIds": [ "/providers/Microsoft.Authorization/roleDefinitions/749f88d5-cbae-40b8-bcfc-e573ddc772fa" ],
    "existenceCondition": { "field": "Microsoft.Insights/diagnosticSettings/workspaceId", "equals": "[parameters('workspaceId')]" },
    "deployment": { "properties": { "mode": "incremental", "template": { "$schema": "https://schema.management.azure.com/schemas/2019-04-01/deploymentTemplate.json#", "contentVersion": "1.0.0.0", "parameters": { "workspaceId": { "type": "string" } }, "resources": [] },
      "parameters": { "workspaceId": { "value": "[parameters('workspaceId')]" } } } } } } }
'@
            $result = $rule | ConvertTo-Bylaw -WarningAction SilentlyContinue
            $result.Status | Should -Be 'Converted' -Because (($result.Diagnostics | ForEach-Object { "$_" }) -join '; ')
            $result.Script | Should -BeLike "Resource 'Microsoft.Storage/storageAccounts'*DeployIfNotExists 'Microsoft.Insights/diagnosticSettings'*-Effect (Param Effect)*"
            @($result.Templates.Keys) | Should -Be @('templates/rule.json')
        }

        It 'converts a Kubernetes rule, proved under the Kubernetes mode' {
            $rule = '{ "if": { "field": "type", "in": [ "Microsoft.ContainerService/managedClusters", "Microsoft.Kubernetes/connectedClusters" ] }, "then": { "effect": "[parameters(''effect'')]", "details": { "templateInfo": { "sourceType": "PublicURL", "url": "https://store.policy.core.windows.net/kubernetes/block-host-namespace/v4/template.yaml" }, "apiGroups": [ "" ], "kinds": [ "Pod" ] } } }'
            $result = $rule | ConvertTo-Bylaw -WarningAction SilentlyContinue
            $result.Status | Should -Be 'Converted' -Because (($result.Diagnostics | ForEach-Object { "$_" }) -join '; ')
            $result.Script | Should -BeLike "Resource 'Microsoft.ContainerService/managedClusters', 'Microsoft.Kubernetes/connectedClusters'*Kubernetes*"
        }

        It 'returns it, rather than writing it, with -OutputPath (BYL6015)' {
            $folder = Join-Path $TestDrive 'partial-out'
            $file = Join-Path $TestDrive 'deny-rule.json'
            [System.IO.File]::WriteAllText($file, '{ "if": { "field": "type", "notLike": "Microsoft.Network/*" }, "then": { "effect": "deny" } }')
            $result = ConvertTo-Bylaw -Path $file -OutputPath $folder -WarningAction SilentlyContinue
            $result.Name | Should -Be 'deny-rule'
            $result.Partial | Should -BeTrue
            $result.Diagnostics.Code | Should -Contain 'BYL6015'
            @(Get-ChildItem -LiteralPath $folder -Recurse -File -ErrorAction SilentlyContinue).Count | Should -Be 0
        }

        It 'sets Partial to false for a whole definition' {
            $definition = '{ "name": "whole", "properties": { "displayName": "Whole", "mode": "All", "policyRule": { "if": { "field": "type", "notLike": "Microsoft.Network/*" }, "then": { "effect": "deny" } } } }'
            $result = $definition | ConvertTo-Bylaw -WarningAction SilentlyContinue
            $result.Status | Should -Be 'Converted'
            $result.PSObject.TypeNames | Should -Contain 'Bylaw.ConversionResult'
            $result.Partial | Should -BeFalse
            $result.Script | Should -BeLike "*Policy 'whole' {*"
        }
    }

    Context 'a definition without a name (ADR-0039)' {
        BeforeAll {
            # As Microsoft Learn's examples are: a rule wrapped in policyRule, with no name.
            $script:learnRule = '{ "if": { "value": "[substring(field(''name''), 0, 3)]", "equals": "abc" }, "then": { "effect": "audit" } }'
            $script:wrapped = "{ ""policyRule"": $learnRule }"
            $script:unnamed = '{ "properties": { "displayName": "Allowed locations", "mode": "Indexed", "policyRule": { "if": { "field": "location", "notIn": [ "uksouth" ] }, "then": { "effect": "deny" } } } }'
        }

        It 'converts a piped rule wrapped in <Case> as a rule on its own' -ForEach @(
            @{ Case = 'policyRule'; Wrap = '{0}' }
            @{ Case = 'properties and policyRule'; Wrap = '{{ "properties": {0} }}' }
        ) {
            $result = ($Wrap -f $wrapped) | ConvertTo-Bylaw -WarningAction SilentlyContinue
            $result.Status | Should -Be 'Converted' -Because (($result.Diagnostics | ForEach-Object { "$_" }) -join '; ')
            $result.Partial | Should -BeTrue
            $result.Name | Should -Be 'rule'
            $result.Script | Should -BeExactly ($learnRule | ConvertTo-Bylaw -WarningAction SilentlyContinue).Script
        }

        It 'reports a piped definition with no name as BYL6002, suggesting -Name, when it has more than its rule' {
            $errors = $null
            $result = '{ "mode": "All", "policyRule": { "if": { "field": "location", "equals": "uksouth" }, "then": { "effect": "deny" } } }' | ConvertTo-Bylaw -ErrorVariable errors -ErrorAction SilentlyContinue
            $result.Status | Should -Be 'Failed'
            $result.Partial | Should -BeFalse
            $errors[0].Exception.Message | Should -BeLike '*BYL6002: It has no name. Add one, give one with -Name, or convert it from a file*'
        }

        It 'still converts a wrapped rule in a file as a whole definition, named after the file' {
            $file = Join-Path $TestDrive 'wrapped-rule.json'
            [System.IO.File]::WriteAllText($file, $wrapped)
            $result = ConvertTo-Bylaw -Path $file -ErrorAction SilentlyContinue -WarningAction SilentlyContinue
            $result.Name | Should -Be 'wrapped-rule'
            $result.Partial | Should -BeFalse
        }

        It 'names a definition without a name with -Name, without BYL6008' {
            $result = $unnamed | ConvertTo-Bylaw -Name 'allowed-locations' -WarningAction SilentlyContinue
            $result.Status | Should -Be 'Converted' -Because (($result.Diagnostics | ForEach-Object { "$_" }) -join '; ')
            $result.Partial | Should -BeFalse
            $result.Name | Should -Be 'allowed-locations'
            $result.Script | Should -BeLike "*Policy 'allowed-locations' {*DisplayName = 'Allowed locations'*"
            @($result.Diagnostics | ForEach-Object { $_.Code }) | Should -Not -Contain 'BYL6008'
            @($result.Diagnostics | ForEach-Object { $_.Code }) | Should -Not -Contain 'BYL6016'
        }

        It 'converts a wrapped rule with -Name to a whole file, with -Name as its display name (BYL6016)' {
            $result = $wrapped | ConvertTo-Bylaw -Name 'abc-names' -WarningAction SilentlyContinue
            $result.Status | Should -Be 'Converted' -Because (($result.Diagnostics | ForEach-Object { "$_" }) -join '; ')
            $result.Partial | Should -BeFalse
            $result.Script | Should -BeLike "*Policy 'abc-names' {*DisplayName = 'abc-names'*Mode *= 'Indexed'*"
            $codes = @($result.Diagnostics | ForEach-Object { $_.Code })
            $codes | Should -Contain 'BYL6016'
            $codes | Should -Contain 'BYL6012'
            $codes | Should -Not -Contain 'BYL6008'
        }

        It 'writes the file named with -Name, with -OutputPath' {
            $folder = Join-Path $TestDrive 'named-out'
            $null = $unnamed | ConvertTo-Bylaw -Name 'allowed-locations' -OutputPath $folder -WarningAction SilentlyContinue
            Test-Path -LiteralPath (Join-Path $folder 'allowed-locations.bylaw.ps1') | Should -BeTrue
        }

        It 'uses -Name as the stand-in name of a bare rule, which is still a rule on its own' {
            $result = $learnRule | ConvertTo-Bylaw -Name 'abc-names' -WarningAction SilentlyContinue -ErrorAction Stop
            $result.Status | Should -Be 'Converted' -Because (($result.Diagnostics | ForEach-Object { "$_" }) -join '; ')
            $result.Partial | Should -BeTrue
            $result.Name | Should -Be 'abc-names'
            $result.Script | Should -Not -BeLike '*abc-names*'
        }

        It 'reports a definition with a name of its own given with -Name as BYL6002' {
            $errors = $null
            $result = '{ "name": "mine", "properties": { "displayName": "Mine", "mode": "All", "policyRule": { "if": { "field": "type", "notLike": "Microsoft.Network/*" }, "then": { "effect": "deny" } } } }' |
                ConvertTo-Bylaw -Name 'other' -ErrorVariable errors -ErrorAction SilentlyContinue
            $result.Status | Should -Be 'Failed'
            $result.Name | Should -Be 'mine'
            $errors[0].Exception.Message | Should -BeLike "*BYL6002: It has a name, 'mine', so -Name 'other' wasn't used*"
        }

        It 'stops before converting anything for <Case>' -ForEach @(
            @{ Case = 'a name Bylaw doesn''t allow'; Name = 'a/b'; Count = 1; Id = 'BylawInvalidName'; Message = "*-Name 'a/b' contains '/'*" }
            @{ Case = 'more than one input'; Name = 'one'; Count = 2; Id = 'BylawNameForManyInputs'; Message = '*-Name names one definition, but there are 2 inputs*' }
        ) {
            $inputs = @(1..$Count | ForEach-Object { $unnamed })
            $thrown = { $inputs | ConvertTo-Bylaw -Name $Name -InformationAction Ignore } | Should -Throw -PassThru
            $thrown.FullyQualifiedErrorId | Should -BeLike "$Id,*"
            $thrown.Exception.Message | Should -BeLike $Message
        }
    }

    Context 'a related type picked by the resource''s type (ADR-0068)' {
        BeforeAll {
            # The shape of Community Policy's DSC policies: a branch for each type, and the
            # related type picked with if() over field('type').
            function Format-SplitDefinition {
                param(
                    [string] $Name = 'dsc',
                    [string] $If = '',
                    [string] $Type = "[if(equals(tolower(field('Type')),'microsoft.compute/virtualmachines'),'Microsoft.Compute/virtualMachines/extensions','Microsoft.HybridCompute/machines/extensions')]",
                    [switch] $Epac
                )
                if (-not $If) {
                    $If = '{ "anyOf": [ { "allOf": [ { "field": "type", "equals": "Microsoft.Compute/virtualMachines" }, { "field": "Microsoft.Compute/virtualMachines/storageProfile.osDisk.osType", "like": "Windows*" } ] }, { "allOf": [ { "field": "type", "equals": "Microsoft.HybridCompute/machines" }, { "field": "Microsoft.HybridCompute/imageOffer", "like": "windows*" } ] } ] }'
                }
                $schema = if ($Epac) { '"$schema": "https://raw.githubusercontent.com/Azure/enterprise-azure-policy-as-code/main/Schemas/policy-definition-schema.json", ' } else { '' }
                @"
{ $schema"name": "$Name", "properties": { "displayName": "Onboard machines to DSC", "mode": "Indexed", "metadata": { "category": "Automation", "version": "1.0.0" },
  "parameters": { "effect": { "type": "String", "metadata": { "displayName": "Effect", "description": "The effect" }, "allowedValues": [ "AuditIfNotExists", "Disabled" ], "defaultValue": "AuditIfNotExists" } },
  "policyRule": { "if": $If,
    "then": { "effect": "[parameters('effect')]", "details": { "type": "$Type", "name": "DSC" } } } } }
"@
            }
        }

        It 'splits it into a policy for each type and an initiative that assigns them' {
            $result = Format-SplitDefinition | ConvertTo-Bylaw -WarningAction SilentlyContinue
            $result.Status | Should -Be 'Converted' -Because (($result.Diagnostics | ForEach-Object { "$_" }) -join '; ')
            $result.Name | Should -Be 'dsc'
            $result.Script | Should -Match "(?m)^Policy 'dsc-virtualmachines' \{"
            $result.Script | Should -Match "(?m)^Policy 'dsc-machines' \{"
            $result.Script | Should -Match "(?m)^Initiative 'dsc' \{"
            $result.Script | Should -Match "AuditIfNotExists 'Microsoft\.Compute/virtualMachines/extensions'"
            $result.Script | Should -Match "AuditIfNotExists 'Microsoft\.HybridCompute/machines/extensions'"
            $result.Script | Should -Match "DisplayName = 'Onboard machines to DSC \(Microsoft\.Compute/virtualMachines\)'"
            # The comment naming the source once.
            ([regex]::Matches($result.Script, '# Converted from')).Count | Should -Be 1
            $warning = $result.Diagnostics | Where-Object Code -EQ 'BYL6018'
            $warning.Message | Should -BeLike "*'dsc-virtualmachines' for Microsoft.Compute/virtualMachines, 'dsc-machines' for Microsoft.HybridCompute/machines, and an initiative named 'dsc'*definitionScope*"
            $result.Diagnostics | Where-Object Code -EQ 'BYL6017' | Should -BeNullOrEmpty
        }

        It 'keeps conditions beside the branches in each policy' {
            $if = '{ "allOf": [ { "field": "tags[''dsc'']", "equals": "true" }, { "anyOf": [ { "allOf": [ { "field": "type", "equals": "Microsoft.Compute/virtualMachines" }, { "field": "Microsoft.Compute/virtualMachines/storageProfile.osDisk.osType", "like": "Windows*" } ] }, { "allOf": [ { "field": "type", "equals": "Microsoft.HybridCompute/machines" }, { "field": "Microsoft.HybridCompute/imageOffer", "like": "windows*" } ] } ] } ] }'
            $result = Format-SplitDefinition -If $if | ConvertTo-Bylaw -WarningAction SilentlyContinue
            $result.Status | Should -Be 'Converted' -Because (($result.Diagnostics | ForEach-Object { "$_" }) -join '; ')
            ([regex]::Matches($result.Script, "Tag dsc \| Must -Be 'true'")).Count | Should -Be 2
        }

        It 'names the members by policyDefinitionName in EPAC, which needs no definition scope' {
            $result = Format-SplitDefinition -Epac | ConvertTo-Bylaw -WarningAction SilentlyContinue
            $result.Status | Should -Be 'Converted' -Because (($result.Diagnostics | ForEach-Object { "$_" }) -join '; ')
            $result.Script | Should -Match "PolicyDefinition 'dsc-virtualmachines'"
            ($result.Diagnostics | Where-Object Code -EQ 'BYL6018').Message | Should -Not -BeLike '*definitionScope*'
        }

        It 'writes one file that builds to both policies and the initiative' {
            $folder = Join-Path $TestDrive 'split'
            Format-SplitDefinition | Set-Content -LiteralPath (Join-Path $TestDrive 'dsc.json')
            $null = ConvertTo-Bylaw -Path (Join-Path $TestDrive 'dsc.json') -OutputPath $folder -WarningAction SilentlyContinue
            @(Get-ChildItem -LiteralPath $folder -File).Name | Should -Be 'dsc.bylaw.ps1'
            $built = Build-Bylaw -Path (Join-Path $folder 'dsc.bylaw.ps1') -DefinitionScope '/providers/Microsoft.Management/managementGroups/contoso' -PassThru -WarningAction SilentlyContinue
            @($built.Name) | Should -Be @('dsc-virtualmachines', 'dsc-machines', 'dsc')
        }

        It 'reports one it can''t split as BYL6002, saying why: <Case>' -ForEach @(
            @{ Case = 'a parameter in the expression'; Type = "[if(equals(field('type'), parameters('effect')), 'Microsoft.Compute/virtualMachines/extensions', 'Microsoft.HybridCompute/machines/extensions')]"; If = ''; Message = 'uses parameters(), so the type alone doesn''t decide it.' }
            @{ Case = 'another field in the expression'; Type = "[if(equals(field('location'), 'x'), 'Microsoft.Compute/virtualMachines/extensions', 'Microsoft.HybridCompute/machines/extensions')]"; If = ''; Message = 'reads a field other than the type.' }
            @{ Case = 'a type tested with like'; Type = ''; If = '{ "anyOf": [ { "field": "type", "like": "Microsoft.Compute/*" }, { "field": "type", "equals": "Microsoft.HybridCompute/machines" } ] }'; Message = 'only equals or in with types written out can be split by.' }
            @{ Case = 'an if without the types'; Type = ''; If = '{ "field": "location", "notEquals": "global" }'; Message = 'doesn''t limit the resource to the types it names, none.' }
            @{ Case = 'one type'; Type = ''; If = '{ "field": "type", "equals": "Microsoft.Compute/virtualMachines" }'; Message = 'admits only one type, Microsoft.Compute/virtualMachines,' }
        ) {
            $arguments = @{}
            if ($Type) { $arguments.Type = $Type }
            if ($If) { $arguments.If = $If }
            $result = Format-SplitDefinition @arguments | ConvertTo-Bylaw -ErrorAction SilentlyContinue
            $result.Status | Should -Be 'Failed'
            # The messages quote expressions, whose [ ] -BeLike would read as wildcards.
            $message = ($result.Diagnostics | Where-Object Code -EQ 'BYL6002').Message
            $message | Should -Match ([regex]::Escape("It can't be split into a policy for each type either (ADR-0068), because its"))
            $message | Should -Match ([regex]::Escape($Message))
        }
    }
}

Describe 'Split-BylawSourceLine' {
    It 'splits source at line breaks outside strings: <Case>' -ForEach @(
        @{ Case = 'plain lines'; Text = "a = 1`nb = 2"; Expected = @('a = 1', 'b = 2') }
        @{ Case = 'a single-quoted string'; Text = "Description = 'one`ntwo'`nVersion = '1'"; Expected = @("Description = 'one`ntwo'", "Version = '1'") }
        @{ Case = 'a double-quoted string'; Text = "x = ""one`ntwo""`ny = 2"; Expected = @("x = ""one`ntwo""", 'y = 2') }
        @{ Case = 'a here-string'; Text = "x = @'`none`n'@`ny = 2"; Expected = @("x = @'`none`n'@", 'y = 2') }
        @{ Case = 'one line'; Text = 'x = 1'; Expected = @('x = 1') }
    ) {
        InModuleScope Bylaw -Parameters @{ Text = $Text } {
            param($Text)
            @(Split-BylawSourceLine -Text $Text)
        } | Should -Be $Expected
    }
}
