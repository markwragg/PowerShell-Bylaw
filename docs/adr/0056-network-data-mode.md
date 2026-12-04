---
status: accepted
date: 2026-12-03
decision-makers: Bylaw maintainers
---

# Virtual Network Manager policies: an AddToNetworkGroup keyword for the Microsoft.Network.Data mode

## Context and Problem Statement

Azure Virtual Network Manager uses Azure Policy to add virtual networks to a network group: a custom definition in the `Microsoft.Network.Data` mode, whose `if` selects the virtual networks and whose `then` is `addToNetworkGroup` with `details.networkGroupId` ([Learn: configure network groups with Azure Policy](https://learn.microsoft.com/azure/virtual-network-manager/concept-azure-policy-integration)). ADR-0051 found that Azure accepts this mode in a custom definition, unlike the other data-plane modes, and left it to #152. Bylaw doesn't accept the mode or the effect, so these policies can't be written or converted.

Learn documents the policy's shape but not what else the mode allows: which effects, fields and resource types, and whether the network group can be a parameter.

## Decision Drivers

* Bylaw reports at build time what Azure would reject when the definition is created (ADR-0003), and what Azure accepts but can't mean.
* A keyword in place of `Effect` for an effect with details, as `Kubernetes`, `DenyAction` and `Manual` are (ADR-0017, ADR-0051).
* `ConvertTo-Bylaw` converts these policies, and the files it writes read as the policy means.

## What Azure accepts

Measured in a sandbox on 2026-12-03 with [build/verify-network-data](../../build/verify-network-data/README.md), 34 cases, each a definition created and deleted:

* **Effects:** `addToNetworkGroup` and `disabled` only. `audit`, `deny` and `modify` are rejected in the mode, and `addToNetworkGroup` in `All` or `Indexed`.
* **Details:** required, with exactly `networkGroupId`, which must be a network group's full resource ID. An expression such as `[parameters('networkGroupId')]` doesn't match Azure's pattern, so it can't be a parameter. Azure also checks that the group exists and that the caller can join it.
* **Fields:** `id`, `name`, `type`, `location` and `tags`, in any tag form. No aliases, and not `fullName`, `kind` or `identity.type`. Value conditions, such as `resourceGroup().name` and value counts, are accepted.
* **Resource types:** not checked. A network group holds virtual networks or subnets.
* **An effect parameter:** its allowed values and default aren't checked; one allowing `Audit` is accepted.
* **What Bylaw builds:** the example, in both formats, was accepted.

## Considered Options

* An `AddToNetworkGroup` keyword in place of `Effect`
* `Effect addToNetworkGroup` with a `-NetworkGroupId` option on `Effect`
* Leave the mode unsupported

## Decision Outcome

Chosen option: "An `AddToNetworkGroup` keyword in place of `Effect`", as the other effects with details have.

```powershell
Policy 'network-avnm-production-group' {
    Properties @{ DisplayName = 'Production virtual networks join the production network group'; Mode = 'Microsoft.Network.Data' }
    Resource 'Microsoft.Network/virtualNetworks' {
        When {
            Tag Environment | Must -Be 'Production'
        }
    }
    AddToNetworkGroup -NetworkGroupId '/subscriptions/<id>/resourceGroups/rg-network/providers/Microsoft.Network/networkManagers/nm-hub/networkGroups/ng-production'
}
```

* **The keyword.** `AddToNetworkGroup -NetworkGroupId '<id>'`, with `-Effect (Param Effect)` for an effect parameter, as `Manual` and `DenyAction` take. It emits `"effect": "addToNetworkGroup"` and `"details": { "networkGroupId": "<id>" }`, with Azure's spelling of the effect. The ID must be written out: a parameter or expression, or an ID that doesn't match Azure's pattern, is BYL1070. Bylaw can't check that the group exists, or that you can join it; Azure does, when the definition is created.
* **The mode.** `Mode = 'Microsoft.Network.Data'` is accepted, and goes with `AddToNetworkGroup`: either one without the other is BYL3163.
* **Fields.** Under the mode, a field other than `id`, `name`, `type`, `location` or `tags` is BYL3164. The alias snapshot would accept a virtual network's aliases, but Azure doesn't in this mode.
* **When, not Require.** The `if` selects what to add, so the conditions are `When`. A `Require` block is BYL3165: it would add the virtual networks that break the requirement, which reads backwards. `ConvertTo-Bylaw` writes every condition of such a policy as `When`.
* **Resource types.** A type other than `Microsoft.Network/virtualNetworks` or `Microsoft.Network/virtualNetworks/subnets` is the warning BYL3166, since Azure accepts it but a network group can't hold it.
* **Effects.** The effect parameter may allow `addToNetworkGroup` and `Disabled`. Anything else, `Audit` and `Deny` included, is BYL3072, an error rather than the warning BYL3076 other keywords get, since the mode supports no other effect. In EPAC, a literal `AddToNetworkGroup` generates an effect parameter of `addToNetworkGroup` and `Disabled`, and BYL4014 notes that the EPAC schema's list of effects leaves `addToNetworkGroup` out.
* **ConvertTo-Bylaw** recognises the details by `networkGroupId`, and converts only one written-out ID with nothing else in the details, which is all Azure accepts.

### Consequences

* Good, because Virtual Network Manager's policies can be written, built, and converted, and Azure accepted what Bylaw built.
* Good, because what Azure rejects when the definition is created is reported at build time, except the group's existence and the caller's access, which only Azure can check.
* Bad, because the network group ID is written into the policy, as Azure requires, so a policy for another group is another definition.
* Neutral: what an assignment does when its effect parameter is set to something other than `addToNetworkGroup` or `Disabled` wasn't measured. Bylaw reports such an allowed value as an error regardless.

## More Information

* Issue: #152. Builds on ADR-0051, which found the mode allowed in custom definitions.
* Diagnostics: BYL1070, BYL3163, BYL3164, BYL3165 and BYL3166.
