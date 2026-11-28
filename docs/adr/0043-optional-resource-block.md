---
status: accepted
date: 2026-11-28
decision-makers: Bylaw maintainers
---

# The Resource block is optional

## Context and Problem Statement

`Resource 'type' { }` took a mandatory scriptblock. With `AuditIfNotExists` and `DeployIfNotExists` (ADR-0030), the conditions usually live in the effect's own block, and every resource of the type is evaluated, so authors had to write an empty `{ }`. It looks like a mistake, and it suggests that the effect's `-Type` could replace `Resource`, which it can't: `Resource` is the resource evaluated, and `-Type` is the related resource looked for alongside it. Should `Resource` work without a block?

## Decision Drivers

* `Resource` must stay: it emits the type condition in `policyRule.if` and sets the type that short field names resolve against.
* An empty block is noise, and the empty block in the key vault example confused people.
* The change shouldn't alter any output.

## Considered Options

* Make the block optional, for every effect
* Make the block optional only with `AuditIfNotExists` and `DeployIfNotExists`
* Let the effect keyword take the evaluated type, such as `DeployIfNotExists -ResourceType ...`, in place of `Resource`
* Keep the block mandatory

## Decision Outcome

Chosen option: "Make the block optional, for every effect".

```powershell
Resource 'Microsoft.KeyVault/vaults'

DeployIfNotExists -Type 'Microsoft.Insights/diagnosticSettings' -Role $roles {
    ...
}
```

* `Resource 'type'` with no block compiles exactly as `Resource 'type' { }`: a type condition, with no `When` and no `Require`.
* Every existing check still applies. `Resource 'type'` with `Effect Deny` still reports BYL3041 (no `Require` block), and `Resource *` with no block still reports BYL3042 (no conditions at all).
* `Resource` itself is still required, and a second one is still BYL1004.

### Consequences

* Good, because policies whose conditions are all in the effect's block read without an empty block.
* Good, because the rule is the same for every effect, so authors don't need to know which effects allow it.
* Neutral, because the output doesn't change, and existing files with `{ }` still compile.

### Confirmation

Unit tests check that `Resource` without a block records the type with no conditions, compiles the same rule as an empty block, and still gets BYL3041 with `Effect Deny`.

## Pros and Cons of the Options

### Optional for every effect

* Good, because it's one rule, and the existing diagnostics already cover policies with no conditions.

### Optional only with the IfNotExists effects

* Good, because it nudges authors towards a `Require` for other effects.
* Bad, because BYL3041 already does that, and the rule would depend on a keyword that comes later in the file.

### The evaluated type on the effect keyword

* Good, because a whole policy could be one block.
* Bad, because there would be two ways to name the evaluated type, and `When` and `Require` for it would have nowhere to go.

### Keep the block mandatory

* Good, because nothing changes.
* Bad, because the empty block stays.

## More Information

* Related: [ADR-0002](0002-desired-state-semantics.md), [ADR-0030](0030-if-not-exists-effects.md)
