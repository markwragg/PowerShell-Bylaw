---
status: accepted
date: 2026-12-03
decision-makers: Bylaw maintainers
---

# A policy can name several resource types: in one Resource, or in several Resource blocks

## Context and Problem Statement

A policy has one `Resource`, naming one type or `*` (ADR-0002, BYL1004). Several types in one `Resource` are allowed only for the two Kubernetes cluster types, which have no block (ADR-0051, BYL3161), because a short field name could belong to either type. A policy on several types is written as `Resource *` with `When { Field type | Must -BeIn ... }`, and every field as a full alias.

Many of Azure's own policies cover several types, in two shapes:

* **One type condition naming several types**, `{ "field": "type", "in": [ ... ] }`, with one set of conditions for all of them. Azure Landing Zones' `Audit-AzureHybridBenefit` checks `virtualMachines` and `virtualMachineScaleSets` together.
* **An `anyOf` of branches, each on its own type**, with its own conditions. "Virtual machines and virtual machine scale sets should have encryption at host enabled" checks `securityProfile.encryptionAtHost` on one and `virtualMachineProfile.securityProfile.encryptionAtHost` on the other.

Both already convert. The cost is how the result reads. The first loses short names. The second becomes `Resource *` with a `Require` per branch, each saying "the type isn't this one, or the property is right", which is the inverted logic the language is meant to hide (ADR-0002):

```powershell
Resource * {
    Require 'type and securityProfile.encryptionAtHost are as required' {
        AnyOf {
            Field type | Must -Not -Be 'Microsoft.Compute/virtualMachines' -IfPresent
            Field 'Microsoft.Compute/virtualMachines/securityProfile.encryptionAtHost' | Must -Be 'true'
        }
    }
    Require 'type and virtualMachineProfile.securityProfile.encryptionAtHost are as required' {
        AnyOf {
            Field type | Must -Not -Be 'Microsoft.Compute/virtualMachineScaleSets' -IfPresent
            Field 'Microsoft.Compute/virtualMachineScaleSets/virtualMachineProfile.securityProfile.encryptionAtHost' | Must -Be 'true'
        }
    }
}
```

How should a policy on several types be written?

### How many policies this affects

Counted over the definitions the conversion gallery shows (ADR-0050), at its pinned commits, on 2026-12-03:

| Shape | Built-in | Community Policy | ALZ | Total | Converts today |
|---|---|---|---|---|---|
| One type condition naming several types | 110 | 26 | 2 | 138 | 116, 1 escape hatch; the 21 that fail are the older Kubernetes form (BYL6002) |
| ...of which every alias exists on every type | | | | 72 | 71 |
| The whole `if` an `anyOf` of branches on different types | 153 | 20 | 8 | 181 | 177, 1 escape hatch; the 3 that fail do so for other reasons |

The 181 by effect: 65 `AuditIfNotExists`, 62 `DeployIfNotExists`, 1 either, and 53 `Audit`, `Deny` or `Disabled`. No branch names more than one type. The counts look at type conditions at the top level of the rule only, and match definitions to gallery entries by display name, so they are close rather than exact. The regulatory compliance placeholders the gallery leaves out are not counted.

So the decision doesn't change how many policies convert. It changes how nearly 300 of them read.

## Decision Drivers

* A policy reads as what a compliant resource looks like, type by type, without hand-inverted type conditions (ADR-0002).
* Short field names stay unambiguous: a name resolves to exactly one alias, or the build fails (ADR-0008).
* The compiled rule looks like the hand-written JSON it replaces, so a converted policy round-trips through the proof (ADR-0039).
* Existing policies compile to the same JSON as before.

## Considered Options

* Several types in one `Resource`, resolving a short name only when it is the same alias on every type, and several `Resource` blocks, each with its own `When` and `Require`
* Several types in one `Resource` as shorthand for `Resource *` with a type condition, full aliases only
* Several `Resource` blocks only
* One type per policy, as now

## Decision Outcome

Chosen option: "Several types in one `Resource`, resolving a short name only when it is the same alias on every type, and several `Resource` blocks", because together they cover both shapes, and each keeps short names wherever they are unambiguous.

### Several types in one Resource

```powershell
Resource 'Microsoft.Compute/virtualMachines', 'Microsoft.Compute/virtualMachineScaleSets' {
    When {
        Field imagePublisher | Must -Be 'MicrosoftWindowsServer'
        Field imageOffer | Must -Be 'WindowsServer'
    }
    Require 'licenseType is Windows_Server' {
        Field licenseType | Must -Be 'Windows_Server'
    }
}
```

* **The type condition** is `{ "field": "type", "in": [ ... ] }`, types in the order written.
* **A short name** resolves to the one alias of that name that every type has, ignoring case: `imagePublisher` is `Microsoft.Compute/imagePublisher` on both types above. Otherwise it is an error, BYL2021, that lists what it could be on each type. The fix is the full alias, or a `Resource` block for each type. Reserved fields and full aliases are unchanged. The same applies inside `Each`, to the array's alias, and to every other field resolved against the `Resource` type, such as `Modify` and `Append` operations.
  Amended 2026-12-03, while building it: the draft said a short name resolves by ADR-0008's rule 3 on each type, and must give the same alias on all of them. That rejects the example above. A virtual machine has both `Microsoft.Compute/virtualMachines/imagePublisher` and `Microsoft.Compute/imagePublisher`, and rule 3 picks the first, the exact `<type>/<name>`, while a scale set has only the second. So under several types, the candidates on each type are every alias whose property path is the name, and the one they all share is the alias. Under one type, rule 3 is unchanged.
* **A type named twice** in one `Resource` is an error, BYL1072.
* **Casing** (ADR-0008): the type segments of a resolved alias are spelled as the first type in `Resource` whose segments they match.
* **Checks that depend on the type** run for each type. A check that is an error for one type is an error, and names the type. Examples are the Indexed mode checks (BYL3044, extended from `When` to `Resource`), `identity.type` under `Modify` (BYL3065), and the checks that compare `AuditIfNotExists` and `DeployIfNotExists`'s `-Type` with the `Resource` type (BYL3090, BYL3092, and the `-Name` rule).
* **Kubernetes** is unchanged: under `Microsoft.Kubernetes.Data`, `Resource` names one or both cluster types and has no block (ADR-0051, BYL3162).
* BYL3161 is retired: several types are no longer an error outside that mode.

### Several Resource blocks

```powershell
Resource 'Microsoft.Compute/virtualMachines' {
    Require 'encryption at host' {
        Field securityProfile.encryptionAtHost | Must -Be $true
    }
}

Resource 'Microsoft.Compute/virtualMachineScaleSets' {
    Require 'encryption at host' {
        Field virtualMachineProfile.securityProfile.encryptionAtHost | Must -Be $true
    }
}
```

* **The compiled rule** is an `anyOf` with one branch for each block, in the order written. Each branch is that block's rule from ADR-0002: its type condition, its `When` conditions, and its inverted `Require` blocks. One block compiles exactly as now, so existing policies don't change. Single-element groups are unwrapped and nested groups merged as usual.
* **Short names** in a block resolve against that block's type or types. Fields outside a block that resolve against the `Resource` type, such as `Modify` and `Append` operations, resolve against every type of every block, by the rule above.
* **The effect and its details are shared** by every block, as Azure has one `then`. This needs no restriction by effect. The existence condition of `AuditIfNotExists` and `DeployIfNotExists` resolves against `-Type`, the related resource (ADR-0030), not the `Resource` type. 128 of the 181 policies counted above use one of them, often with one related type for every branch, such as `Microsoft.Insights/diagnosticSettings`.
* **A block may name several types**, so the two forms combine.
* **Two blocks may name the same type**, for example with different `When` blocks. Azure evaluates the branches independently, so this is only a warning, BYL3167, when the two blocks are identical: the same types, and the same block text, ignoring whitespace.
* **`Resource *`** stays on its own: with another `Resource` block it is an error, BYL1071, since a type-less branch makes the others redundant.
* **A block without `{ }`** works as it does now (ADR-0002): every resource of its type matches, with the same warning.
* BYL1004 no longer applies to `Resource`. It still applies to `Properties` and `Deployment`.

### How it converts

`ConvertTo-Bylaw` (ADR-0039) writes the new forms where the rule has their shape, and the proof checks each one as now:

* A top-level `type in [ ... ]` of literal types becomes `Resource` with those types. Each field is shortened where the short form resolves back to the same alias on every type, and kept in full otherwise. This changes about 116 converted policies, about 71 of them with every field shortened.
* A rule whose whole `if` is an `anyOf`, each branch with a literal type condition at its top level, becomes one `Resource` block for each branch. Each branch then converts as a whole rule does now, its other conditions split into `When` and `Require`. This changes about 177 converted policies. An `anyOf` beside other top-level conditions stays as it is now: copying those conditions into each block would change the compiled shape, and the proof would fail.
* Amended 2026-12-03, once built: a type list is written as `Resource` only when every type is in the alias snapshot. 25 built-ins list a retired classic type, such as `Microsoft.ClassicCompute/virtualMachines`, which Azure no longer publishes aliases for, and as `Resource` they would build only with `-AllowUnknownAlias`; they stay a `When` condition. The gallery rebuilt with this change converts exactly what it did before, and 232 converted policies read differently: 51 with several types in one `Resource`, and 181 with a block for each type, fewer than estimated above, mostly for the classic types.

### Consequences

* Good, because policies on several types read type by type, with short names, and no inverted type conditions.
* Good, because the compiled rule has the shape Azure's own policies have, so conversion round-trips more naturally.
* Good, because existing policies compile to the same JSON.
* Bad, because short-name resolution depends on every type in scope, so adding a type to `Resource` can make an existing short name an error. The error says which type and how to fix it.
* Bad, because every check that depends on the `Resource` type has to handle several types. The IR's policy holds a list of resource scopes in place of one, and each check walks it.
* Neutral, because the gallery's conversion counts don't move: these policies already convert.

### Confirmation

* Unit tests for the shared-alias rule: a name that resolves the same on every type, one that resolves differently, one missing on one type, and casing.
* Unit tests for each type-dependent check under several types.
* Golden tests: `Audit-AzureHybridBenefit` as several types in one `Resource`, encryption at host as two blocks, and an `AuditIfNotExists` on diagnostic settings across two blocks.
* Decompiler tests for both shapes, and the gallery rebuilt with its counts and pages compared before and after.
* SPEC.md, the guide's Writing policies page, BYL1004's text, and BYL3161's retirement updated with the change.

## Pros and Cons of the Options

### Several types in one Resource with the shared-alias rule, and several Resource blocks

* Good, because it covers both shapes Azure uses.
* Good, because a short name is only accepted when it is unambiguous, which keeps ADR-0008's guarantee.
* Bad, because it is the largest change to the compiler, its checks and the decompiler.

### Several types in one Resource as shorthand, full aliases only

`Resource 'A', 'B'` would mean `Resource *` with `When { Field type | Must -BeIn 'A', 'B' }`.

* Good, because it is small, and short names stay unambiguous trivially.
* Bad, because it saves one line and none of the full aliases. That is most of what makes these policies hard to read.
* Bad, because it does nothing for the `anyOf` shape.

### Several Resource blocks only

* Good, because each block keeps today's resolution rule, with no change to how a name resolves.
* Bad, because the `type in` shape would need one block per type, repeating the same conditions, or would stay `Resource *`.

### One type per policy, as now

* Good, because there is no change.
* Bad, because nearly 300 converted policies, and every hand-written policy on several types, stay as `Resource *` with full aliases, and the `anyOf` shape with inverted type conditions.

## More Information

* ADR-0002 (desired-state semantics), ADR-0008 (alias resolution), ADR-0030 (if-not-exists effects), ADR-0039 (decompiler), ADR-0050 (conversion gallery), ADR-0051 (Kubernetes cluster types, BYL3161).
* The counts come from a script over the gallery's pinned sources and `out/gallery/index.json`. It should be rerun, and the table updated, if the pins move before this is built.
