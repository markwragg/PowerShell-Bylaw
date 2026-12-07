---
status: accepted
date: 2026-11-26
decision-makers: Bylaw maintainers
---

# Effects supported in language version 1.0, and how they are validated

## Context and Problem Statement

The effect produces the policy rule's `then` block. Which effects are valid in language version 1.0, how are they written, and what does the compiler check?

## Considered Options

* `Audit`, `Deny` and `Disabled` with `Effect`, and each effect that needs a `details` block through its own keyword
* `Effect` for every effect, with a details hashtable
* Only the effects without details

## Decision Outcome

Chosen option: "`Audit`, `Deny` and `Disabled` with `Effect`, and each effect that needs a `details` block through its own keyword", because each detail can then be validated, and the keyword reads as what the policy does.

| Effect | Written as | ADR |
|---|---|---|
| `Audit`, `Deny`, `Disabled` | `Effect Deny`, or `Effect (Param Effect)` | this ADR |
| `Modify` | `Modify -Role ... { operations }` | [ADR-0024](0024-modify-effect.md) |
| `DenyAction` | `DenyAction Delete` | [this ADR](#denyaction) |
| `Manual` | `Manual` | [this ADR](#manual) |
| `Append` | `Append { Add operations }` | [ADR-0029](0029-append-effect.md) |
| `AuditIfNotExists`, `DeployIfNotExists` | `AuditIfNotExists ... { }`, `DeployIfNotExists ... { }` | [ADR-0030](0030-if-not-exists-effects.md), [ADR-0031](0031-deployment-templates.md) |

* `Effect Deny` emits a literal effect. `Effect (Param Effect)` emits `[parameters('effect')]`.
* Effect names are case-insensitive in the DSL and emitted in canonical casing (`Audit`, `Deny`, `Disabled`).
* `Effect` with the name of an effect that has its own keyword, such as `Effect Modify`, is a compile error that points to the keyword.
* A policy has exactly one of `Effect`, `Modify`, `Append`, `DenyAction`, `Manual`, `AuditIfNotExists` and `DeployIfNotExists`. None is a compile error (BYL1006), and so is a second one (BYL1026).
* Each keyword sets its own effect, and takes `-Effect (Param Effect)` to make it a parameter instead.
* When the effect is a parameter, the compiler checks that:
  * the parameter exists and is of type `String`,
  * `AllowedValues` is set and contains only effects the rule supports: `Audit`, `Deny` and `Disabled` with `Effect`; for a keyword, its own effect, `Disabled`, and any other values its ADR lists,
  * `Default`, if set, is one of `AllowedValues`.

The effects whose details need a design of their own have their own ADRs, as the table shows. `DenyAction` and `Manual` have small `details` blocks, so they are described here. They were in ADR-0028 until 2026-11-29, when that ADR was folded into this one, since its decision was this one's.

### DenyAction

`denyAction` blocks an action, currently only deletion, on matching resources.

```powershell
DenyAction Delete -CascadeBehavior Deny
```

* The action is positional and required. Learn: "The only supported action today is `DELETE`." It is emitted as `"actionNames": ["delete"]`. Other actions are a compile error.
* `-CascadeBehavior Deny` or `Allow` emits `"cascadeBehaviors": { "resourceGroup": "deny" }` (or `"allow"`). It's omitted when not set, and Azure's default is `deny`. Learn: it is "only supported in policy definitions with mode set to `indexed`", so using it with any other `Mode` is a compile error.
* The effect is emitted as `DenyAction`.
* Warning: a `Resource` type that DenyAction never applies to. Learn lists `Microsoft.Authorization/policyAssignments`, `Microsoft.Authorization/denyAssignments`, `Microsoft.Blueprint/blueprintAssignments`, `Microsoft.Resources/deploymentStacks`, `Microsoft.Resources/subscriptions` and `Microsoft.Authorization/locks`.

### Manual

`manual` lets owners attest compliance by hand, and is used by regulatory compliance initiatives.

```powershell
Manual -DefaultState Unknown
```

* `-DefaultState` is `Unknown`, `Compliant` or `NonCompliant`. It is emitted as `"defaultState": "Unknown"`, `"Compliant"` or `"Non-compliant"`, the spellings Learn uses. Without it, there is no `details` block, and Azure's default is `Unknown`.
* The effect is emitted as `Manual`.

### DenyAction and Manual

* `-Effect (Param Effect)` makes the effect a parameter. Its allowed values may be the keyword's effect and `Disabled`. Amended 2026-12-02 (#116): Audit and Deny read nothing from `details`, so Azure accepts them on any policy and applies them to every resource that matches the rule's `if`. Some built-ins allow them on purpose, such as `Audit` on an AuditIfNotExists policy, so since 2026-12-02 they are BYL3076, a warning, rather than an error (#116). Anything else is still an error. A literal effect gets a generated EPAC effect parameter with those two values (ADR-0023).
* Both effects apply to every resource that matches `Resource` and `When`: those are the resources that can't be deleted, or whose compliance is attested. So they are usually written with `When` and no `Require`, and BYL3041 ("no Require block") isn't reported for them.
* Front-end diagnostics:
  * BYL1033: an action other than `Delete`, or none.
  * BYL1034: an invalid `-CascadeBehavior`.
  * BYL1035: an invalid `-DefaultState`.
  * As for `Modify`, BYL1030 is a literal `-Effect`, and BYL1026 is a second effect keyword.
* Validation diagnostics:
  * BYL3072: an effect parameter that allows a value other than the keyword's effect, `Disabled`, `Audit` and `Deny`.
  * BYL3076, a warning: an effect parameter that allows `Audit` or `Deny`. It applies to every keyword in place of `Effect`: Modify, Append, AuditIfNotExists, DeployIfNotExists, DenyAction and Manual.
  * BYL3073: `-CascadeBehavior` without `Mode = 'Indexed'`.
  * BYL3074, a warning: a `Resource` type DenyAction never applies to.
* A DenyAction policy's effect parameter may also allow `AuditAction`. Amended 2026-12-02 (#116): Learn's list of effects doesn't include it, but the built-in `MFA_DenyAction` (version 1.1.0, not preview) defaults to it. Measured in the sandbox on 2026-12-02:
  * Azure accepts a custom definition with `AuditAction`, as a literal effect or an allowed value of the effect parameter, and an assignment that chooses it.
  * It checks `AuditAction` as it checks `DenyAction`: a definition without `details` fails with `InvalidPolicyRuleEffectDetails`, and so does one with `actionNames: ["read"]`. A made-up effect name fails with `InvalidPolicyRuleEffect`, so the name is checked too.
  * With the same definition assigned to two resource groups, `DenyAction` blocked the delete of a network security group (`RequestDisallowedByPolicy`), and `AuditAction` let it through and logged `Microsoft.Authorization/policies/audit/action` with `policyDefinitionEffect: AuditAction`.
  * So `AuditAction` is DenyAction's audit-only form, and it's allowed without a diagnostic. On any other policy it's BYL3072. A literal `AuditAction` effect isn't supported yet: `DenyAction` takes a literal effect only as itself.

### IP filtering

Amended 2026-12-02 (#121). `requestContext().clientIpAddress` (IP filtering, in preview) adds no syntax: it's written with `Arm`. Learn says it is "supported only in policy definitions that use the deny or denyAction effect", and doesn't say what happens otherwise. Measured in the sandbox on 2026-12-02:

* Azure rejects the definition when it's created (`InvalidClientIpAddressExpression`): "supported only with 'DenyAction, AuditAction, Deny' effects". That covers a literal `audit`, `modify`, `auditIfNotExists` and `disabled`, and an effect parameter that allows `Audit`.
* It accepts an effect parameter that allows `Deny` and `Disabled`, or `DenyAction`, `AuditAction` and `Disabled`.
* It matches the expression as text, ignoring case: `requestcontext().CLIENTIPADDRESS` is rejected with `audit`, and `tryGet(requestContext(), 'clientIpAddress')` is accepted.
* `ipRangeContains` with an IPv4 and an IPv6 literal is accepted when the definition is created. Learn says it fails at evaluation.

So:

* BYL3054 is an error when the compiled rule contains `requestContext().clientIpAddress`, matched as Azure matches it, and the effect isn't `Deny`, `DenyAction` or `AuditAction`, or an effect parameter allows anything else but `Disabled`. An `Arm` effect isn't checked.
* In EPAC output, the effect parameter generated for a literal effect (ADR-0023) leaves out the values Azure would reject, so `Effect Deny` gets `Deny` and `Disabled`.
* No check for mixed IP families: the client's address isn't known at build time, so only a call with two literals could be checked, and IP filtering isn't written that way.
* A typed value, such as `Caller IpAddress`, belongs with the caller identity values (ADR-0044). Done on 2026-12-06: `Caller IpAddress | Must -BeInRange`, in ADR-0044's amendment.

### Consequences

* Good, because every effect the compiler accepts is fully validated.
* Bad, because each effect with details adds a keyword. They are named after the effects, so they're easy to find.

### Confirmation

Unit tests cover each valid effect, each rejected effect and each parameter check. For `DenyAction` and `Manual`, they also cover each option, each error and warning, and the generated effect parameter. Golden tests cover both keywords in EPAC and plain JSON.

## Pros and Cons of the Options

### A keyword per effect with details

* Good, because each detail is typed and checked.
* Bad, because each new Azure effect needs a new keyword.

### `Effect` with a details hashtable

* Good, because there is one keyword.
* Bad, because the details aren't validated.

### Only the effects without details

* Good, because there is little to build.
* Bad, because 82 of the 149 custom definitions in the Azure Landing Zones Library couldn't be written.

## More Information

* [DenyAction effect](https://learn.microsoft.com/azure/governance/policy/concepts/effect-deny-action), [Manual effect](https://learn.microsoft.com/azure/governance/policy/concepts/effect-manual)
