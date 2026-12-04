---
status: accepted
date: 2026-12-02
decision-makers: Bylaw maintainers
---

# Resource provider modes: Kubernetes gets a keyword, and the data-plane modes stay unsupported while Azure allows only built-in definitions to use them

## Context and Problem Statement

A policy's `mode` is normally `All` or `Indexed`, and its rule tests Azure Resource Manager properties through aliases. Azure also has *resource provider modes*, such as `Microsoft.Kubernetes.Data` and `Microsoft.KeyVault.Data`. These evaluate something other than an ARM resource: the objects in a Kubernetes cluster, or the keys and certificates in a vault. ADR-0016 left them out of language version 1.0, so `ConvertTo-Bylaw` stops with BYL6002 when it reads one. SPEC.md lists them under "Later", and ADR-0016 says they need their own ADR.

The conversion gallery (ADR-0050) shows the cost. 148 of Azure's public-cloud built-in policies (at Azure/azure-policy `ef6a0f9`) use a resource provider mode (#74):

| Mode | Built-ins |
|---|---|
| `Microsoft.Kubernetes.Data` | 77 |
| `Microsoft.KeyVault.Data` | 25 |
| `Microsoft.CognitiveServices.Data` | 17 |
| `Microsoft.ContainerService.Data` | 9 |
| `Microsoft.MachineLearningServices.Data` and `.v2.Data` | 9 |
| `Microsoft.ManagedHSM.Data` | 7 |
| `Microsoft.DataFactory.Data` and `Microsoft.LoadTestService.Data` | 4 |

The modes come in two very different shapes:

* **Data-plane modes** such as `Microsoft.KeyVault.Data` have ordinary rules on data-plane aliases. `Key Vault/Certificates_AllowedKeyTypes.json` tests `{ "field": "type", "equals": "Microsoft.KeyVault.Data/vaults/certificates" }` and `{ "field": "Microsoft.KeyVault.Data/vaults/certificates/keyProperties.keyType", "notIn": "[parameters('allowedKeyTypes')]" }`, with the effect from a parameter. Bylaw's language could already write this with `Resource`, `Field` and `Must`.
* **`Microsoft.Kubernetes.Data`** has a rule whose `if` only picks cluster types (`Microsoft.ContainerService/managedClusters` and `Microsoft.Kubernetes/connectedClusters`). The logic is in an OPA Gatekeeper constraint template written in Rego, which `then.details` points to. `Kubernetes/BlockHostNamespace.json` has `details` with `templateInfo` (`{ "sourceType": "PublicURL", "url": "https://store.policy.core.windows.net/..." }`), `apiGroups`, `kinds`, `namespaces`, `excludedNamespaces`, `labelSelector`, `values`, `source` and `warn`.

Two facts checked on 2026-12-01 decide most of this:

* **Microsoft documents most of these modes for built-in definitions only.** Learn ([definition structure basics](https://learn.microsoft.com/azure/governance/policy/concepts/definition-structure-basics)): "Unless explicitly stated, Resource Provider modes only support built-in policy definitions." Only Kubernetes is explicitly stated to support custom definitions. [Azure Policy for Kubernetes](https://learn.microsoft.com/azure/governance/policy/concepts/policy-for-kubernetes) "also support[s] custom definition creation", with the effects audit, deny, disabled and mutate. The Key Vault integration page says nothing about custom definitions. Everything Bylaw builds is a custom definition.
* **Azure doesn't publish data-plane aliases through its alias APIs.** `Get-AzPolicyAlias -ListAvailable`, which `Update-BylawAliasCache` uses, returns `Microsoft.KeyVault` but no `Microsoft.KeyVault.Data` or any other `.Data` namespace. `GET /providers/Microsoft.KeyVault.Data` fails with HTTP 400. Learn's alias page doesn't mention data-plane aliases. Bylaw's alias snapshot has none, and has no source to get them from.

A sandbox run on 2026-12-02 confirmed the first fact, and corrected it for one mode. Each mode was used in a custom policy definition, created through the REST API:

| Mode | Custom definition |
|---|---|
| `Microsoft.Kubernetes.Data`, with `templateInfo` as `PublicURL` or as `Base64Encoded` content | Accepted |
| `Microsoft.KeyVault.Data`, `Microsoft.ManagedHSM.Data`, `Microsoft.CognitiveServices.Data`, `Microsoft.MachineLearningServices.Data` and `.v2.Data`, `Microsoft.DataFactory.Data`, `Microsoft.LoadTestService.Data`, `Microsoft.ContainerService.Data` | Rejected: `InvalidPolicyDefinitionMode`, "The creation of custom policy definition using mode '...' is not allowed. This mode is allowed only in built-in policy definitions." |
| `Microsoft.Network.Data` | The mode is accepted. The test rule was rejected only for its Key Vault aliases (`InvalidPolicyDataAlias`). This is Azure Virtual Network Manager's mode, whose custom policies add virtual networks to network groups. |

Which resource provider modes should Bylaw support, and how?

## Decision Drivers

* Bylaw builds custom definitions, so what it supports must be deployable as one.
* Field names are checked against the alias snapshot (ADR-0008), so a mode whose aliases Bylaw can't get would build without that check.
* Bylaw should add something over the JSON: checks, readable structure, or files it can validate. Otherwise it's only a different spelling.
* `ConvertTo-Bylaw` should convert what it can, and say clearly why it doesn't convert the rest.
* Language version 1.0 is still open, so new keywords can join it (ADR-0012).

## Considered Options

* A `Kubernetes` effect keyword for `Microsoft.Kubernetes.Data`, and no data-plane modes for now
* The data-plane modes first, with their aliases, then Kubernetes
* Every mode through the `Condition` escape hatch and a raw `then`
* No resource provider modes (the status quo), with a clearer conversion message

## Decision Outcome

Chosen option: "A `Kubernetes` effect keyword for `Microsoft.Kubernetes.Data`, and no data-plane modes for now". Kubernetes is the one mode that allows custom definitions, it has the most built-ins (77), and a keyword can check its template the way `Deployment` checks an ARM template (ADR-0031). The data-plane modes can't be deployed as custom definitions, and Bylaw has no aliases to check their fields against.

### Kubernetes

`Mode = 'Microsoft.Kubernetes.Data'` is accepted in `Properties`. The effect is a keyword, in the place of `Effect`, as for the other effects with details (ADR-0030):

```powershell
Policy 'k8s-block-host-namespace' {
    Properties @{ DisplayName = 'Block host namespaces'; Mode = 'Microsoft.Kubernetes.Data' }

    Parameter Effect -AllowedValues Audit, Deny, Disabled -Default Audit
    Parameter ExcludedNamespaces -Type Array -Default 'kube-system', 'gatekeeper-system'

    Resource 'Microsoft.ContainerService/managedClusters', 'Microsoft.Kubernetes/connectedClusters'

    Kubernetes -Effect (Param Effect) -TemplateFile ./templates/block-host-namespace.yaml -Kinds Pod -ExcludedNamespaces (Param ExcludedNamespaces) -Values @{
        excludedImages = (Param ExcludedImages)
    }
}
```

* **The template:** `-TemplateUrl` emits `templateInfo` with `sourceType: PublicURL`. `-TemplateFile` reads a local constraint template and emits it as `sourceType: Base64Encoded` content, so a custom template lives beside the policy, as a deployment template does. Azure accepts both forms in a custom definition (measured 2026-12-02).
* **Checks:** a `-TemplateFile` must exist, and its text must say `kind: ConstraintTemplate`. Constraint templates are YAML, and PowerShell has no YAML reader, so Bylaw doesn't read the template further: it is embedded as it is. Checking the keys of `-Values` against the template's parameter schema (`spec.crd.spec.validation.openAPIV3Schema`), as `Deployment -Parameters` is checked against an ARM template (ADR-0031), waits until Bylaw can read YAML. A URL template can't be checked at build time either.
* **The match:** `-ApiGroups`, `-Kinds`, `-Namespaces`, `-ExcludedNamespaces` and `-LabelSelector` emit the `details` keys of the same names. `-Source` and `-Warn` emit theirs. Each takes a literal or `Param`.
* **Effects:** `Audit`, `Deny` and `Disabled`, literal or from a parameter, with a constraint template. Amended 2026-12-02, while building it: `Mutate` and `Disabled`, with `-MutationUrl` or `-MutationFile`, emitted as `mutationInfo`, as `PublicURL` or `Base64Encoded` content. The draft left `mutate` for later, believing no built-in needed it, but 19 of the 76 Kubernetes built-ins at `ef6a0f9` are Mutate policies. Azure accepts a custom Mutate definition in both forms (measured 2026-12-02), and a mutation file is checked as a template is: it is there, and its `kind:` is `Assign`, `AssignMetadata`, `ModifySet` or `AssignImage`.
* **The cluster types:** under this mode, `Resource` takes one or both of the two cluster types, emitting `{ "field": "type", "in": [ ... ] }` for both, with no body: the cluster's ARM properties aren't what the policy tests. Several types in `Resource` for other policies is left to its own decision, since a short field name could belong to either type.
* **Conversion:** `ConvertTo-Bylaw` writes `Kubernetes` for these policies, in its hashtable form when it is longer than a line. A `PublicURL` template becomes `-TemplateUrl`. `Base64Encoded` content is decoded and written beside the file as `templates/<name>.yaml`, as it does for deployment templates. Of the 76 Kubernetes built-ins at `ef6a0f9`, 74 convert and pass the proof. The other two, both deprecated, have the older `constraintTemplate` and `constraint` strings in place of `templateInfo`, and an `AKS Engine` type that isn't a cluster type, so they are reported rather than converted. Amended 2026-12-03: 18 Community Policy definitions have the same form, so it is reported before the `if` is read, and the report names the form rather than the `AKS Engine` type that goes with it.
* **Diagnostics:** BYL1066 (the options), BYL1067 (a template or mutation file), BYL3160 (the mode without `Kubernetes`, or `Kubernetes` without the mode), BYL3161 (several types in `Resource` outside the mode; retired 2026-12-03, when ADR-0055 allowed several types for any policy), BYL3162 (`Resource` under the mode naming a type that isn't a cluster type, or with a block, and, since ADR-0055, more than one `Resource`), and BYL3004 for a mode Azure allows only in built-in definitions. In EPAC output, BYL4014, Information, notes that the EPAC schema's list of effects leaves out `Mutate`.

`Microsoft.ContainerService.Data` (9 built-ins) isn't in Learn's list of modes. Azure rejects it in a custom definition (measured 2026-12-02), so it stays unsupported, with the data-plane modes.

### The data-plane modes

`Microsoft.KeyVault.Data`, `Microsoft.ManagedHSM.Data`, `Microsoft.CognitiveServices.Data`, `Microsoft.MachineLearningServices.Data` and `.v2.Data`, `Microsoft.DataFactory.Data`, `Microsoft.LoadTestService.Data` and `Microsoft.ContainerService.Data` stay unsupported. Azure rejects each in a custom definition. `ConvertTo-Bylaw` still reports BYL6002 for them, but names the reason: "Its mode, Microsoft.KeyVault.Data, is one Azure allows only in built-in definitions, so Bylaw can't build it (ADR-0051)." The gallery shows these built-ins as not converting, with that reason.

### `Microsoft.Network.Data`

An earlier draft of this ADR counted `Microsoft.Network.Data` as built-in only. It isn't: Azure accepts it in a custom definition, as Azure Virtual Network Manager's policies are. Its rules test ordinary ARM fields of virtual networks, and its effect is `addToNetworkGroup`, with `details.networkGroupId`. It isn't part of this decision. It is supported with an `AddToNetworkGroup` keyword, in ADR-0056, which measured what Azure accepts in the mode: its rules test only `id`, `name`, `type`, `location` and `tags`, not aliases.

This is revisited for a mode when both of these hold:

* Learn says the mode supports custom definitions.
* Its aliases can be read from Azure, or are published somewhere Bylaw can keep up to date.

At that point the mode needs only `Mode` to accept it and the aliases in the snapshot, because its rules are ordinary ones.

### Consequences

* Good, because 74 of the 76 Kubernetes built-ins convert, about half of the resource provider mode failures, and Kubernetes policy can be written as custom definitions.
* Good, because Bylaw doesn't offer to build definitions that Azure doesn't accept as custom definitions.
* Bad, because 71 built-ins in the other modes still don't convert, so the gallery can't show them as Bylaw. Azure rejects all of them as custom definitions, so Bylaw couldn't build them anyway.
* Bad, because the Kubernetes keyword adds few checks: that a local template is a constraint template, and the shape of `details`. The rule itself is Rego, and the template is YAML, which Bylaw doesn't read.
* Neutral: parameter schemas (#71) are already supported, and most Kubernetes built-ins have them.

### Confirmation

* Unit tests for the keyword, its checks and its JSON, and for `Resource` with the two cluster types.
* `ConvertTo-Bylaw` round-trips the Kubernetes built-ins in the gallery's pinned source, and the gallery's coverage numbers record the change.
* A sandbox run creates a custom `Microsoft.Kubernetes.Data` definition built by Bylaw, with a `-TemplateFile` template, to confirm Azure accepts the `Base64Encoded` form Bylaw writes, as it accepted a hand-written one on 2026-12-02. Assigning it to a cluster needs an AKS or Arc cluster, so it is a manual check, not part of every run.

## Pros and Cons of the Options

### A `Kubernetes` effect keyword for `Microsoft.Kubernetes.Data`, and no data-plane modes for now

* Good, because it covers the one mode that allows custom definitions, which is also the largest.
* Good, because a template file can be checked, like a deployment template.
* Bad, because the data-plane built-ins stay unconverted.

### The data-plane modes first, with their aliases, then Kubernetes

The data-plane modes look easiest, because their rules are ordinary.

* Good, because the language needs almost no change for them.
* Bad, because Azure documents them for built-in definitions only, so what Bylaw builds may not deploy.
* Bad, because there is no source for their aliases, so field names would go unchecked, or be checked against a hand-kept list that would go stale.

### Every mode through the `Condition` escape hatch and a raw `then`

Accept any mode, write the rule with `Condition` (ADR-0040) and give `then` as a hashtable.

* Good, because every built-in would convert.
* Bad, because the result is the JSON in PowerShell syntax, with nothing checked.
* Bad, because it would still offer to build modes that Azure doesn't accept in custom definitions.

### No resource provider modes (the status quo), with a clearer conversion message

* Good, because it costs nothing.
* Bad, because Kubernetes policy, which allows custom definitions and is common, can't be written in Bylaw.

## More Information

* Issue: #74. Accepted on 2026-12-02, with the sandbox results above, after review decided: `-TemplateFile` embeds the template with only cheap checks, since Bylaw can't read YAML; several types in `Resource` only under this mode; and `Microsoft.Network.Data` corrected, and left to #152.
* Related: [ADR-0008](0008-bundled-alias-snapshot.md) (the alias snapshot), [ADR-0040](0040-raw-conditions.md) (the escape hatch), [ADR-0012](0012-language-versioning.md) (language versions), [ADR-0016](0016-properties-mapping-and-defaults.md) (properties and modes), [ADR-0030](0030-if-not-exists-effects.md) (effects with details), [ADR-0031](0031-deployment-templates.md) (deployment templates), [ADR-0039](0039-decompiler.md) (the decompiler), [ADR-0050](0050-conversion-gallery.md) (the gallery).
* Learn: [definition structure basics, mode](https://learn.microsoft.com/azure/governance/policy/concepts/definition-structure-basics), [Azure Policy for Kubernetes](https://learn.microsoft.com/azure/governance/policy/concepts/policy-for-kubernetes).
