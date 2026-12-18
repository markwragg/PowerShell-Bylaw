# Effects

Every effect except `Audit`, `Deny` and `Disabled`, which are written with `Effect`, has its own keyword, in place of `Effect`.

## Modify

`Modify` changes resources instead of denying them: when they're created or updated, and through remediation tasks for existing ones. It takes the place of `Effect`. The `Require` blocks say what a compliant resource looks like, and the operations say how to make one compliant.

This keeps a tag in step with the resource group, as the built-in "Inherit a tag from the resource group" policy does:

```powershell
Policy 'tags-inherit-from-resource-group' {

    Properties @{
        DisplayName = 'Inherit a tag from the resource group'
        Category    = 'Tags'
        Version     = '1.0.0'
        Mode        = 'Indexed'
    }

    Parameter TagName -Type String

    Resource * {
        When {
            ResourceGroupTag (Param TagName) | Must -Not -Be ''
        }
        Require 'The tag matches the resource group' {
            Tag (Param TagName) | Must -Be (ResourceGroupTag (Param TagName))
        }
    }

    Modify -Role 'Tag Contributor' {
        Tag (Param TagName) | AddOrReplace (ResourceGroupTag (Param TagName))
    }
}
```

Its rule and `details` block:

```json
"policyRule": {
  "if": {
    "allOf": [
      {
        "value": "[resourceGroup().tags[parameters('tagName')]]",
        "notEquals": ""
      },
      {
        "field": "[concat('tags[', parameters('tagName'), ']')]",
        "notEquals": "[resourceGroup().tags[parameters('tagName')]]"
      }
    ]
  },
  "then": {
    "effect": "Modify",
    "details": {
      "roleDefinitionIds": [
        "/providers/Microsoft.Authorization/roleDefinitions/4a9ae827-6dc8-4573-8ac7-8239d42aa03f"
      ],
      "operations": [
        {
          "operation": "addOrReplace",
          "field": "[concat('tags[', parameters('tagName'), ']')]",
          "value": "[resourceGroup().tags[parameters('tagName')]]"
        }
      ]
    }
  }
}
```

To add the tag only where it is missing, and keep any value a resource already has, require `Tag (Param TagName) | Must -Exist` and use `Add` instead of `AddOrReplace`. Both forms are in [examples/tags/](https://github.com/markwragg/PowerShell-Bylaw/tree/main/examples/tags).

- **`-Role`** names the roles the assignment's managed identity needs, as built-in role names, GUIDs or full role definition IDs. See [Roles](building.md#roles).
- **`-ConflictEffect`** is `Audit` or `Deny` (Azure's default). Azure refuses a definition with `disabled`. When `Modify` changes an alias rather than a tag, Azure recommends `Audit`, so that requests using an API version where the property can't be modified aren't denied. Bylaw warns otherwise.
- **`-Effect (Param Effect)`** makes the effect a parameter you declare, which can allow `Modify`, `Audit` and `Disabled`. `Audit` reports non-compliant resources without changing them. Without `-Effect`, the effect is `Modify`; EPAC output gets a generated `effect` parameter allowing `Modify` and `Disabled`, as built-in Modify policies do.
- **`-Condition (Arm '[...]')`** on an operation applies it only when the expression is true, for example `[greaterOrEquals(requestContext().apiVersion, '2019-04-01')]`. `field()`, `resourceGroup()` and `subscription()` aren't supported there.
- **What can be changed:** tags, `identity.type` on virtual machines and scale sets, and aliases marked Modifiable in the alias snapshot. Only tags can be removed. Anything else fails the build.
- **Array elements** can be changed, [as Learn documents in preview](https://learn.microsoft.com/azure/governance/policy/how-to/author-policies-for-arrays#modifying-arrays), with a warning: `Field 'securityRules[*]' | Add @{ ... }` adds a member, `AddOrReplace` on `x[*]` replaces every member with one, and `Field 'x[*].property' | AddOrReplace ...` sets the property in every member. One array level only.
- **Remediation that works:** the build warns when an operation changes a field that no `Require` checks, because a remediated resource would still be non-compliant. It also warns about tag operations in a policy whose `Mode` isn't `Indexed`.

> [!NOTE]
> An assignment of a Modify policy needs a managed identity with the roles in `-Role`, even if the assignment sets the effect to `Audit`. Bylaw only writes the definition: create the identity and its role assignments when you assign it.

## Append, DenyAction and Manual

Each of these takes the place of `Effect`, and takes `-Effect (Param Effect)` to make the effect a parameter that may also allow `Disabled`.

```powershell
# Adds values to a create or update request. With a [*] field, it adds an array element.
Append {
    Field supportsHttpsTrafficOnly | Add $true
    Field 'networkAcls.ipRules[*]' | Add ([ordered]@{ value = '40.40.40.0/24'; action = 'Allow' })
}

# Blocks deleting the resources that match Resource and When. -CascadeBehavior Deny also blocks
# deleting their resource group, and needs Mode = 'Indexed'.
DenyAction Delete -CascadeBehavior Deny

# Resource owners attest compliance. -DefaultState is Unknown (the default), Compliant or NonCompliant.
Manual -DefaultState NonCompliant
```

- **`Append`** on `x[*]` adds an element to the array. On a property of the elements, such as `Field 'networkAcls.ipRules[*].action' | Add 'Allow'`, it adds the value to that property of every element. One array level is allowed, as [Learn documents](https://learn.microsoft.com/azure/governance/policy/how-to/author-policies-for-arrays#modifying-arrays); `x[*].y[*]` is an error (BYL3080).
- `Append` warns when it adds a tag (Azure recommends `Modify` for tags), and when it adds a field that no `Require` checks. Its `details` are an array, as Azure requires, which the EPAC schema doesn't allow, so EPAC output reports it as Information (BYL4010). EPAC deploys it.
- **`DenyAction` and `Manual`** usually have only `When` conditions: they apply to every resource that matches. A `Resource` type DenyAction never applies to, such as locks, is a warning.
- **`AuditAction`**: a DenyAction policy's effect parameter can allow it. It isn't in Learn's list of effects, but Azure accepts it: it lets the action through and records it in the activity log, rather than blocking it.

### IP filtering

`Caller IpAddress` is the IP address of the client that sent the request, `requestContext().clientIpAddress`, [in preview](https://learn.microsoft.com/azure/governance/policy/concepts/definition-structure-policy-rule#ip-filtering-policy-rule-examples-preview). Test it with `Must -BeInRange`, which compiles to `ipRangeContains`:

```powershell
Resource 'Microsoft.Storage/storageAccounts' {
    Require 'Deleted only from an allowed IP range' {
        Caller IpAddress | Must -BeInRange (Param AllowedIPAddressRange)
    }
}
DenyAction Delete
```

`Require` says which requests are allowed, and the effect applies to the others. The same rule written as `When { Caller IpAddress | Must -Not -BeInRange ... }` compiles to the same JSON, but it reads backwards.

A range is an address, a CIDR range such as `203.0.113.0/24`, or a start and end address, such as `192.168.0.1-192.168.0.9`. `-BeInRange` takes several, of either IP family: `Must -BeInRange '203.0.113.0/24', '2001:db8::/32'`. Testing an address against a range of the other family fails evaluation, which denies the request, so Bylaw tests each range you list only for clients of its family. It can't know a parameter's family, so a parameter holds one range, in a `String`, and is tested as written: use one parameter for IPv4 and one for IPv6, as Learn does.

Azure rejects a definition that uses it unless the effect is `Deny`, `DenyAction` or `AuditAction`, so any other effect is an error (BYL3054). An effect parameter may also allow `Disabled`. In EPAC output, the effect parameter generated for a literal `Effect Deny` allows `Deny` and `Disabled`, without `Audit`. `ConvertTo-Bylaw` writes Learn's examples with `Caller IpAddress`.

## Kubernetes

A policy on what runs in AKS and Arc-enabled Kubernetes clusters has `Mode = 'Microsoft.Kubernetes.Data'`, and `Kubernetes` in place of `Effect`. Its rule is an [OPA Gatekeeper](https://open-policy-agent.github.io/gatekeeper/) constraint template, or for `Mutate` a Gatekeeper mutation, and the policy says which clusters, and what in them, it applies to:

```powershell
Policy 'kubernetes-block-host-namespace' {
    Properties @{ DisplayName = 'Kubernetes pods must not share the host namespace'; Mode = 'Microsoft.Kubernetes.Data' }

    Parameter Effect -AllowedValues Audit, Deny, Disabled -Default Audit
    Parameter ExcludedNamespaces -Type Array -Default 'kube-system', 'gatekeeper-system'

    Resource 'Microsoft.ContainerService/managedClusters', 'Microsoft.Kubernetes/connectedClusters'

    Kubernetes @{
        Effect             = (Param Effect)
        TemplateUrl        = 'https://store.policy.core.windows.net/kubernetes/block-host-namespace/v4/template.yaml'
        Kinds              = @('Pod')
        ExcludedNamespaces = (Param ExcludedNamespaces)
    }
}
```

- **The template:** `-TemplateUrl` for one at a public URL, such as the ones Azure's built-ins use, or `-TemplateFile` for a file beside the policy, which is embedded in the definition. Bylaw can't read YAML, so it checks only that a file is there and that its `kind:` is `ConstraintTemplate`.
- **The effect:** `-Effect` is required, as `Audit`, `Deny` or `Disabled`, or a parameter. `Mutate` takes `-MutationUrl` or `-MutationFile` instead of a template, and `Mutate` or `Disabled`.
- **What it applies to:** `-ApiGroups`, `-Kinds`, `-Namespaces`, `-ExcludedNamespaces` and `-LabelSelector`, with `-Source` and `-Warn`. `-Values` passes the constraint its parameters. Each takes a literal or a parameter.
- **The clusters:** `Resource` names one or both cluster types, with no block: the template decides what complies. This is the one place `Resource` takes more than one type.
- **Other resource provider modes:** apart from `Microsoft.Network.Data`, below, Azure allows the others in the built-ins, such as `Microsoft.KeyVault.Data`, only in built-in definitions, so Bylaw doesn't build them (BYL3004). `ConvertTo-Bylaw` says so for those built-ins.

## Virtual Network Manager: AddToNetworkGroup

[Azure Virtual Network Manager](https://learn.microsoft.com/azure/virtual-network-manager/concept-azure-policy-integration) adds virtual networks to a network group with a policy that has `Mode = 'Microsoft.Network.Data'` and `AddToNetworkGroup` in place of `Effect`. `When` selects the virtual networks to add:

```powershell
Policy 'network-avnm-production-group' {
    Properties @{ DisplayName = 'Production virtual networks join the production network group'; Mode = 'Microsoft.Network.Data' }

    Resource 'Microsoft.Network/virtualNetworks' {
        When {
            Tag Environment | Must -Be 'Production'
            Field location | Must -Be 'uksouth'
        }
    }

    AddToNetworkGroup -NetworkGroupId '/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-network/providers/Microsoft.Network/networkManagers/nm-hub/networkGroups/ng-production'
}
```

- **The network group:** `-NetworkGroupId` is the group's full resource ID, written out. Azure doesn't take a parameter there (BYL1070). When the definition is created, Azure checks that the group exists and that you can join virtual networks to it, which Bylaw can't.
- **The effect:** `addToNetworkGroup`, or `-Effect (Param Effect)` with a parameter that allows `addToNetworkGroup` and `Disabled`. Azure allows no other effect in the mode, and `addToNetworkGroup` in no other mode (BYL3163).
- **The fields:** the mode allows only `id`, `name`, `type`, `location` and `tags`, and no aliases (BYL3164). Value conditions, such as `resourceGroup().name`, work too.
- **When, not Require:** the policy adds what it selects, so its conditions go in `When` (BYL3165). `ConvertTo-Bylaw` writes them that way.
- **The type:** a network group holds virtual networks or subnets, so `Resource` is `Microsoft.Network/virtualNetworks` or `Microsoft.Network/virtualNetworks/subnets` (BYL3166).

## Related resources: AuditIfNotExists and DeployIfNotExists

These effects check a *related* resource: a virtual machine's extensions, or a key vault's diagnostic settings. The first argument, `-Type`, is the related resource's type (the name can be left out, as with `Resource`), and the `Require` blocks inside describe it: what a related resource must look like for the evaluated resource to be compliant. Their field names resolve against `-Type`.

```powershell
Resource 'Microsoft.Compute/virtualMachines' {
    When {
        Field storageProfile.osDisk.osType | Must -Be 'Windows'
    }
}

AuditIfNotExists 'Microsoft.Compute/virtualMachines/extensions' {
    Require 'The antimalware extension is installed' {
        Field publisher | Must -Be 'Microsoft.Azure.Security'
        Field 'Microsoft.Compute/virtualMachines/extensions/type' | Must -Be 'IaaSAntimalware'
    }
}
```

- **The existence condition is emitted as written,** because Azure expects the compliant form there, not the violation. You don't need to think about it: `Require` describes the compliant state everywhere.
- **Missing fields still fail.** A related resource without the field doesn't count, so `Must -Not -Be 'x'` emits `allOf[exists: true, notEquals 'x']`. `-IfPresent` lets a missing field pass.
- **Reserved names** such as `name` and `type` are the related resource's own. A property with the same name as a reserved field, like an extension's `type`, needs its full alias, as above.
- **`-Name`, `-ResourceGroupName`, `-ExistenceScope` and `-EvaluationDelay`** narrow which related resources are checked, and when. `-EvaluationDelay` takes a delay such as `PT30M`, or a parameter, `(Param EvaluationDelay)`, whose values are checked. When `-Type` is the `Resource` type, `-Name` must be `(Arm "[field('name')]")`.
- **`Resource` still says which resources are evaluated.** `-Type` is the related resource, not the one the policy applies to. When every resource of the type is evaluated, leave out the block: `Resource 'Microsoft.KeyVault/vaults'`.
- **Choose resources with `When`.** `Resource` only picks which resources have their related resources checked, so its conditions read best as `When`: `When { Field location | Must -Be (Param Location) }`. `Require` blocks in `Resource` still work, and are inverted as usual: a resource that meets them is compliant whatever its related resources are. That can suit a policy that fixes the resource's own settings, but for a condition that picks resources it reads backwards: `Require { Field location | Must -Not -Be (Param Location) }` compiles to the same rule as the `When` above. `ConvertTo-Bylaw` writes every condition of these policies as `When`.

`DeployIfNotExists` also deploys an ARM template to fix a non-compliant resource. It needs `-Role`, like `Modify`, and a `Deployment`:

```powershell
Resource 'Microsoft.KeyVault/vaults'

DeployIfNotExists 'Microsoft.Insights/diagnosticSettings' -Role 'Contributor' -Effect (Param Effect) {
    Require 'A diagnostic setting sends logs to the workspace' {
        Field workspaceId | Must -Be (Param WorkspaceId)
    }

    Deployment -TemplateFile ./templates/diagnostic-settings.json -Parameters ([ordered]@{
            vaultName   = Arm "[field('name')]"
            workspaceId = Param WorkspaceId
        })
}
```

- **`-TemplateFile`** is an ARM template JSON file, relative to the `.bylaw.ps1` file. `-Template` takes the template as a hashtable instead. Bicep isn't supported yet: build it to JSON first.
- **`-Parameters` is checked against the template:** every name must be a template parameter, and every template parameter without a default must be given. A misspelled parameter fails the build, not the remediation task.
- **`-Scope Subscription`** deploys at subscription scope, and needs `-Location`. The deployment mode is always incremental.
- **Long lines:** the options can go in a hashtable, one per line, with the option names as keys, as `Parameter` and `PolicyDefinition` take them. A misspelled key is an error that lists the valid ones (BYL1064):

  ```powershell
  Deployment @{
      TemplateFile = './templates/budget.json'
      Scope        = 'Subscription'
      Location     = (Param Location)
      Parameters   = [ordered]@{
          amount     = Param Amount
          budgetName = Param BudgetName
      }
  }
  ```
- **Secrets** come from Key Vault with `KeyVaultSecret`, so they're never in the policy: `domainPassword = (KeyVaultSecret -VaultId (Param KeyVaultResourceId) -SecretName 'domain-password')`. Resource Manager reads the secret when it deploys, so the vault must allow template deployment ([ADR-0043](../decisions/0043-key-vault-secret.md)). `-SecretVersion` picks a version; without it, the current one is used.
- **The keyword sets the details, `-Effect` sets the effect.** Azure can run a `deployIfNotExists` rule as `AuditIfNotExists`, which reports without deploying, or as `Disabled`. So the effect parameter may allow `DeployIfNotExists`, `AuditIfNotExists` and `Disabled`, and whoever assigns the policy chooses. You only need `-Effect (Param Effect)` to allow `AuditIfNotExists`: without it, EPAC output gets a generated parameter allowing `DeployIfNotExists` and `Disabled`. `AuditIfNotExists` works the same way, allowing `AuditIfNotExists` and `Disabled`.
- **`AuditIfNotExists -Role`** is accepted, as Azure accepts `roleDefinitionIds` under `auditIfNotExists`, and reported as Information (BYL3096): an audit changes nothing, so Azure doesn't use the roles. It's there so a converted built-in that has them builds back exactly.
