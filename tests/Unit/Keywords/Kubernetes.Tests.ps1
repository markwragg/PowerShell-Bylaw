BeforeAll {
    Import-Module -Name (Join-Path $PSScriptRoot '../../../src/Bylaw.psd1') -Force
    . (Join-Path $PSScriptRoot '../../Helpers/BylawTestHelpers.ps1')

    $script:Url = 'https://store.policy.core.windows.net/kubernetes/block-host-namespace/v4/template.yaml'
    $script:Clusters = "'Microsoft.ContainerService/managedClusters', 'Microsoft.Kubernetes/connectedClusters'"

    # Files a -TemplateFile or -MutationFile reads, beside the script the helper writes in TestDrive.
    $script:TemplateText = "apiVersion: templates.gatekeeper.sh/v1`nkind: ConstraintTemplate`nmetadata:`n  name: k8sazureblockhostnamespace`n"
    $script:MutationText = "apiVersion: mutations.gatekeeper.sh/v1`nkind: ModifySet`nmetadata:`n  name: drop-capabilities`n"
    Set-Content -Path (Join-Path $TestDrive 'template.yaml') -Value $TemplateText -Encoding utf8NoBOM -NoNewline
    Set-Content -Path (Join-Path $TestDrive 'mutation.yaml') -Value $MutationText -Encoding utf8NoBOM -NoNewline
    Set-Content -Path (Join-Path $TestDrive 'deployment.json') -Value '{ "kind": "Deployment" }' -Encoding utf8NoBOM -NoNewline

    function Format-KubernetesPolicy {
        # A Kubernetes policy: Mode, the cluster types, and the given Kubernetes statement.
        param(
            [string] $Kubernetes = "Kubernetes -Effect (Param Effect) -TemplateUrl '$Url' -Kinds @('Pod')",
            [string] $Extra = 'Parameter Effect -AllowedValues Audit, Deny, Disabled -Default Audit',
            [string] $Properties = "DisplayName = 'k8s'; Category = 'Kubernetes'; Version = '1.0.0'; Mode = 'Microsoft.Kubernetes.Data'",
            [string] $Resource = "Resource $Clusters"
        )
        @"
Policy 'k8s' {
    Properties @{ $Properties }
    $Extra
    $Resource
    $Kubernetes
}
"@
    }

    function Get-Then {
        param([Parameter(Mandatory)] $Result)
        $Result.Errors | Should -BeNullOrEmpty -Because ($Result.Diagnostics -join '; ')
        $Result.RuleObject['then']
    }

    function Get-Message {
        param([Parameter(Mandatory)] $Result, [Parameter(Mandatory)] [string] $Code)
        @($Result.Diagnostics | Where-Object Code -EQ $Code | ForEach-Object Message)
    }
}

AfterAll {
    Remove-Module -Name Bylaw -Force -ErrorAction SilentlyContinue
}

Describe 'Kubernetes (ADR-0051)' {
    Context 'what it emits' {
        It 'emits a URL template, the match and values, and the two cluster types as type in' {
            $kubernetes = "Kubernetes -Effect (Param Effect) -TemplateUrl '$Url' -ApiGroups @('') -Kinds @('Pod') -ExcludedNamespaces (Param ExcludedNamespaces) -Source 'Original' -Values @{ excludedImages = (Param ExcludedImages) }"
            $extra = "Parameter Effect -AllowedValues Audit, Deny, Disabled -Default Audit; Parameter ExcludedNamespaces -Type Array -Default @('kube-system'); Parameter ExcludedImages -Type Array -Default @()"
            $result = Invoke-BylawTestCompile -Script (Format-KubernetesPolicy -Kubernetes $kubernetes -Extra $extra)
            $then = Get-Then $result
            $then['effect'] | Should -Be "[parameters('effect')]"
            $details = $then['details']
            @($details.Keys) | Should -Be @('templateInfo', 'apiGroups', 'kinds', 'excludedNamespaces', 'source', 'values')
            $details['templateInfo']['sourceType'] | Should -Be 'PublicURL'
            $details['templateInfo']['url'] | Should -Be $Url
            @($details['apiGroups']) | Should -Be @('')
            $details['excludedNamespaces'] | Should -Be "[parameters('excludedNamespaces')]"
            $details['values']['excludedImages'] | Should -Be "[parameters('excludedImages')]"
            $if = $result.RuleObject['if']
            $if['field'] | Should -Be 'type'
            @($if['in']) | Should -Be @('Microsoft.ContainerService/managedClusters', 'Microsoft.Kubernetes/connectedClusters')
            $result.Codes | Should -Not -Contain 'BYL3029' -Because 'Kubernetes uses the parameters'
        }

        It 'emits the mode as written' {
            $result = Invoke-BylawTestCompile -Script (Format-KubernetesPolicy)
            ($result.Emitted.Text | ConvertFrom-Json).properties.mode | Should -Be 'Microsoft.Kubernetes.Data'
        }

        It 'embeds a template file as Base64Encoded, and one cluster type as type equals' {
            $result = Invoke-BylawTestCompile -Script (Format-KubernetesPolicy -Resource "Resource 'Microsoft.ContainerService/managedClusters'" -Extra '' -Kubernetes 'Kubernetes -Effect Deny -TemplateFile ./template.yaml')
            $then = Get-Then $result
            $then['effect'] | Should -Be 'Deny'
            $then['details']['templateInfo']['sourceType'] | Should -Be 'Base64Encoded'
            [System.Text.Encoding]::UTF8.GetString([System.Convert]::FromBase64String($then['details']['templateInfo']['content'])) | Should -BeExactly $TemplateText
            $result.RuleObject['if']['equals'] | Should -Be 'Microsoft.ContainerService/managedClusters'
        }

        It 'emits a mutation as mutationInfo, with Mutate' {
            $result = Invoke-BylawTestCompile -Script (Format-KubernetesPolicy -Extra 'Parameter Effect -AllowedValues Mutate, Disabled -Default Mutate' -Kubernetes 'Kubernetes -Effect (Param Effect) -MutationFile ./mutation.yaml')
            $then = Get-Then $result
            @($then['details'].Keys) | Should -Be @('mutationInfo')
            $then['details']['mutationInfo']['sourceType'] | Should -Be 'Base64Encoded'
        }

        It 'takes its options as a hashtable' {
            $result = Invoke-BylawTestCompile -Script (Format-KubernetesPolicy -Kubernetes "Kubernetes @{ Effect = (Param Effect); TemplateUrl = '$Url'; Kinds = @('Pod'); Warn = `$true }")
            $then = Get-Then $result
            $then['details']['warn'] | Should -BeTrue
            @($then['details']['kinds']) | Should -Be @('Pod')
        }

        It 'generates an EPAC effect parameter for a literal Mutate, and says the EPAC schema doesn''t list it (BYL4014)' {
            $result = Invoke-BylawTestCompile -Script (Format-KubernetesPolicy -Extra '' -Kubernetes "Kubernetes -Effect Mutate -MutationUrl 'https://example.com/mutation.yaml'")
            $effect = ($result.Emitted.Text | ConvertFrom-Json).properties.parameters.effect
            @($effect.allowedValues) | Should -Be @('Mutate', 'Disabled')
            $effect.defaultValue | Should -Be 'Mutate'
            $info = @($result.Emitted.Diagnostics | Where-Object Code -EQ 'BYL4014')
            $info.Count | Should -Be 1
            "$($info[0].Severity)" | Should -Be 'Information'
            $info[0].Message | Should -BeLike "*allows 'Mutate'*EPAC schema*"
        }
    }

    Context 'errors in the statement' {
        It 'reports BYL1066 for <Case>' -ForEach @(
            @{ Case = 'no template or mutation'; Kubernetes = 'Kubernetes -Effect Deny'; Message = 'Kubernetes takes exactly one of*' }
            @{ Case = 'a template and a mutation'; Kubernetes = "Kubernetes -Effect Deny -TemplateUrl 'https://a/t.yaml' -MutationUrl 'https://a/m.yaml'"; Message = 'Kubernetes takes exactly one of*' }
            @{ Case = 'no effect'; Kubernetes = "Kubernetes -TemplateUrl 'https://a/t.yaml'"; Message = 'Kubernetes needs -Effect: Audit, Deny, Disabled*' }
            @{ Case = 'Mutate with a template'; Kubernetes = "Kubernetes -Effect Mutate -TemplateUrl 'https://a/t.yaml'"; Message = "*-Effect 'Mutate' isn't one a constraint template can have. Use Audit, Deny, Disabled*" }
            @{ Case = 'Deny with a mutation'; Kubernetes = "Kubernetes -Effect Deny -MutationUrl 'https://a/m.yaml'"; Message = "*-Effect 'Deny' isn't one a mutation can have. Use Mutate, Disabled*" }
            @{ Case = 'a URL that isn''t https'; Kubernetes = "Kubernetes -Effect Deny -TemplateUrl 'http://a/t.yaml'"; Message = "*'http://a/t.yaml' is not an https URL." }
            @{ Case = 'an unknown hashtable key'; Kubernetes = "Kubernetes @{ Effect = 'Deny'; TemplateUrl = 'https://a/t.yaml'; Kind = 'Pod' }"; Message = "Unknown Kubernetes key 'Kind'*" }
        ) {
            $result = Invoke-BylawTestScript -Script (Format-KubernetesPolicy -Extra '' -Kubernetes $Kubernetes)
            $result.Codes | Should -Contain 'BYL1066'
            @(Get-Message $result 'BYL1066')[0] | Should -BeLike $Message
        }

        It 'reports BYL1067 for <Case>' -ForEach @(
            @{ Case = 'a template file that isn''t there'; Kubernetes = 'Kubernetes -Effect Deny -TemplateFile ./missing.yaml'; Message = "*-TemplateFile './missing.yaml' was not found*" }
            @{ Case = 'a template file that isn''t a constraint template'; Kubernetes = 'Kubernetes -Effect Deny -TemplateFile ./mutation.yaml'; Message = '*must be a Gatekeeper constraint template, of kind ConstraintTemplate, but its kind is ModifySet.' }
            @{ Case = 'a mutation file that isn''t a mutation'; Kubernetes = 'Kubernetes -Effect Mutate -MutationFile ./template.yaml'; Message = '*must be a Gatekeeper mutation, of kind Assign, AssignMetadata, ModifySet, AssignImage, but its kind is ConstraintTemplate.' }
            @{ Case = 'a file with no kind'; Kubernetes = 'Kubernetes -Effect Deny -TemplateFile ./deployment.json'; Message = '*but it has no kind: line.' }
        ) {
            $result = Invoke-BylawTestScript -Script (Format-KubernetesPolicy -Extra '' -Kubernetes $Kubernetes)
            @(Get-Message $result 'BYL1067')[0] | Should -BeLike $Message
        }
    }

    Context 'the policy around it' {
        It 'reports BYL3160 for Kubernetes without its mode' {
            $result = Invoke-BylawTestCompile -Script (Format-KubernetesPolicy -Properties "DisplayName = 'k8s'")
            @(Get-Message $result 'BYL3160')[0] | Should -Be "Kubernetes needs Mode = 'Microsoft.Kubernetes.Data', but the policy has no Mode. Set Mode = 'Microsoft.Kubernetes.Data' in Properties."
            $indexed = Invoke-BylawTestCompile -Script (Format-KubernetesPolicy -Properties "DisplayName = 'k8s'; Mode = 'Indexed'")
            @(Get-Message $indexed 'BYL3160')[0] | Should -BeLike "Kubernetes needs Mode = 'Microsoft.Kubernetes.Data', but Mode is 'Indexed'.*"
        }

        It 'reports BYL3160 for the mode with another effect' {
            $script = Format-KubernetesPolicy -Extra '' -Kubernetes 'Effect Deny'
            $result = Invoke-BylawTestCompile -Script $script
            @(Get-Message $result 'BYL3160')[0] | Should -BeLike "Mode = 'Microsoft.Kubernetes.Data' needs Kubernetes in place of Effect, since a Kubernetes policy's rule is a constraint template or mutation.*"
        }

        It 'reports BYL3162 for <Case>' -ForEach @(
            @{ Case = 'a type that isn''t a cluster type'; Resource = "Resource 'Microsoft.Storage/storageAccounts'"; Message = "'Microsoft.Storage/storageAccounts' isn't a cluster type. Under Mode = 'Microsoft.Kubernetes.Data', Resource names the clusters*" }
            @{ Case = 'a Resource block'; Resource = "Resource 'Microsoft.ContainerService/managedClusters' { When { Field name | Must -Be 'x' } }"; Message = "Resource can't have a block under Mode = 'Microsoft.Kubernetes.Data'.*" }
            @{ Case = 'a second Resource'; Resource = "Resource 'Microsoft.ContainerService/managedClusters'; Resource 'Microsoft.Kubernetes/connectedClusters'"; Message = "A policy has one Resource under Mode = 'Microsoft.Kubernetes.Data', naming one or both cluster types*" }
        ) {
            $result = Invoke-BylawTestCompile -Script (Format-KubernetesPolicy -Resource $Resource)
            @(Get-Message $result 'BYL3162')[0] | Should -BeLike $Message
        }

        It 'allows several types without the Kubernetes mode (ADR-0055)' {
            $script = @"
Policy 'two-types' {
    Properties @{ DisplayName = 'Two types' }
    Resource 'Microsoft.Storage/storageAccounts', 'Microsoft.KeyVault/vaults'
    Effect Audit
}
"@
            $result = Invoke-BylawTestCompile -Script $script
            $result.Errors | Should -BeNullOrEmpty -Because ($result.Diagnostics -join '; ')
        }

        It 'reports BYL3072 for an effect parameter that allows Mutate with a template, not BYL3076 for Audit with a mutation' {
            $template = Invoke-BylawTestCompile -Script (Format-KubernetesPolicy -Extra 'Parameter Effect -AllowedValues Audit, Mutate, Disabled -Default Audit')
            @(Get-Message $template 'BYL3072')[0] | Should -BeLike "*Kubernetes policy allows 'Mutate'. Allowed values: Audit, Deny, Disabled."
            $mutation = Invoke-BylawTestCompile -Script (Format-KubernetesPolicy -Extra 'Parameter Effect -AllowedValues Mutate, Audit -Default Mutate' -Kubernetes 'Kubernetes -Effect (Param Effect) -MutationFile ./mutation.yaml')
            @(Get-Message $mutation 'BYL3072')[0] | Should -BeLike "*allows 'Audit'. Allowed values: Mutate, Disabled."
            $mutation.Codes | Should -Not -Contain 'BYL3076'
        }

        It 'reports BYL3020 for a parameter Kubernetes uses but doesn''t declare' {
            $result = Invoke-BylawTestCompile -Script (Format-KubernetesPolicy -Kubernetes "Kubernetes -Effect (Param Effect) -TemplateUrl '$Url' -Namespaces (Param Namespaces)")
            @(Get-Message $result 'BYL3020')[0] | Should -BeLike "Parameter 'Namespaces' is used by Kubernetes but not declared*"
        }

        It 'reports BYL3004 for a mode Azure allows only in built-in definitions, saying so' {
            $script = Format-KubernetesPolicy -Properties "DisplayName = 'kv'; Mode = 'Microsoft.KeyVault.Data'" -Extra '' -Resource "Resource 'Microsoft.KeyVault/vaults'" -Kubernetes 'Effect Audit'
            @(Get-Message (Invoke-BylawTestCompile -Script $script) 'BYL3004')[0] | Should -BeLike "Mode 'Microsoft.KeyVault.Data' is one Azure allows only in built-in definitions*InvalidPolicyDefinitionMode*"
        }
    }
}

Describe 'ConvertTo-Bylaw with Kubernetes (ADR-0051)' {
    BeforeAll {
        function Format-KubernetesDefinition {
            param([string] $If = '{ "field": "type", "in": [ "Microsoft.ContainerService/managedClusters", "Microsoft.Kubernetes/connectedClusters" ] }', [string] $Then, [string] $Mode = 'Microsoft.Kubernetes.Data')
            @"
{ "name": "k8s-converted", "properties": { "displayName": "k8s", "mode": "$Mode",
  "parameters": { "effect": { "type": "String", "allowedValues": [ "Audit", "Deny", "Disabled" ], "defaultValue": "Audit" }, "excludedNamespaces": { "type": "Array", "defaultValue": [ "kube-system" ] } },
  "policyRule": { "if": $If, "then": $Then } } }
"@
        }
        $script:UrlThen = '{ "effect": "[parameters(''effect'')]", "details": { "templateInfo": { "sourceType": "PublicURL", "url": "https://store.policy.core.windows.net/kubernetes/block-host-namespace/v4/template.yaml" }, "apiGroups": [ "" ], "kinds": [ "Pod" ], "excludedNamespaces": "[parameters(''excludedNamespaces'')]", "values": { "allowed": [ "a" ] } } }'
    }

    It 'converts a built-in''s shape to Kubernetes, and proves it' {
        $result = Format-KubernetesDefinition -Then $UrlThen | ConvertTo-Bylaw -WarningAction SilentlyContinue
        $result.Status | Should -Be 'Converted' -Because (($result.Diagnostics | ForEach-Object { "$_" }) -join '; ')
        $result.Script | Should -BeLike "*Mode * = 'Microsoft.Kubernetes.Data'*"
        $result.Script | Should -BeLike "*Resource 'Microsoft.ContainerService/managedClusters', 'Microsoft.Kubernetes/connectedClusters'*"
        $result.Script | Should -BeLike "*TemplateUrl * = 'https://store.policy.core.windows.net/kubernetes/block-host-namespace/v4/template.yaml'*"
        $result.Script | Should -BeLike '*ExcludedNamespaces * = (Param ExcludedNamespaces)*'
    }

    It 'writes an embedded template beside the file' {
        $content = [System.Convert]::ToBase64String([System.Text.Encoding]::UTF8.GetBytes("kind: ConstraintTemplate`n"))
        $then = '{ "effect": "[parameters(''effect'')]", "details": { "templateInfo": { "sourceType": "Base64Encoded", "content": "' + $content + '" } } }'
        $result = Format-KubernetesDefinition -Then $then | ConvertTo-Bylaw -WarningAction SilentlyContinue
        $result.Status | Should -Be 'Converted' -Because (($result.Diagnostics | ForEach-Object { "$_" }) -join '; ')
        $result.Script | Should -BeLike "*TemplateFile './templates/k8s-converted.yaml'*"
    }

    It 'converts a single cluster type written as type in, with one value' {
        $result = Format-KubernetesDefinition -If '{ "field": "type", "in": [ "Microsoft.ContainerService/managedClusters" ] }' -Then $UrlThen | ConvertTo-Bylaw -WarningAction SilentlyContinue
        $result.Status | Should -Be 'Converted' -Because (($result.Diagnostics | ForEach-Object { "$_" }) -join '; ')
        $result.Script | Should -Match "Resource 'Microsoft\.ContainerService/managedClusters'`r?`n"
    }

    It 'reports <Case>' -ForEach @(
        @{ Case = 'a mode Azure allows only in built-in definitions'; Mode = 'Microsoft.KeyVault.Data'; Then = '{ "effect": "audit" }'; Message = '*Its mode, Microsoft.KeyVault.Data, is one Azure allows only in built-in definitions*' }
        @{ Case = 'the deprecated constraintTemplate form'; Mode = 'Microsoft.Kubernetes.Data'; Then = '{ "effect": "audit", "details": { "constraintTemplate": "https://a/t.yaml", "constraint": "https://a/c.yaml" } }'; Message = '*constraintTemplate and constraint, the form before templateInfo*' }
    ) {
        $result = Format-KubernetesDefinition -Mode $Mode -Then $Then | ConvertTo-Bylaw -WarningAction SilentlyContinue -ErrorAction SilentlyContinue
        $result.Status | Should -Be 'Failed'
        @($result.Diagnostics | Where-Object Code -EQ 'BYL6002')[0].Message | Should -BeLike $Message
    }

    It 'reports the constraintTemplate form, not its AKS Engine type' {
        $if = '{ "field": "type", "in": [ "AKS Engine", "Microsoft.Kubernetes/connectedClusters", "Microsoft.ContainerService/managedClusters" ] }'
        $then = '{ "effect": "audit", "details": { "constraintTemplate": "https://a/t.yaml", "constraint": "https://a/c.yaml" } }'
        $result = Format-KubernetesDefinition -If $if -Then $then | ConvertTo-Bylaw -WarningAction SilentlyContinue -ErrorAction SilentlyContinue
        $result.Status | Should -Be 'Failed'
        @($result.Diagnostics | Where-Object Code -EQ 'BYL6002')[0].Message | Should -BeLike '*constraintTemplate and constraint, the form before templateInfo*'
    }
}
