---
status: accepted
date: 2026-11-25
decision-makers: Bylaw maintainers
---

# How Properties keys map into the definition, and their defaults

## Context and Problem Statement

`Properties @{ }` accepts `DisplayName`, `Description`, `Category`, `Version`, `Mode`, `Preview`, `Deprecated` and `Metadata`. Where does each key go, which keys are required, and what are the defaults? Azure has also added a top-level `version` property for custom policy versioning, which is in preview, alongside the customary `metadata.version`.

## Considered Options

* `Version` maps to `metadata.version` only, and `Mode` defaults to `All`
* `Version` maps to both `metadata.version` and `properties.version`
* No default `Mode` (it must be set)

## Decision Outcome

Chosen option: "`Version` maps to `metadata.version` only, and `Mode` defaults to `All`".

| Key | Emitted as | Required | Validation |
|---|---|---|---|
| `DisplayName` | `properties.displayName` | yes | 1 to 128 characters. Azure rejects a longer one on a custom policy or initiative, though some built-ins have one (measured 2026-12-02, #118). |
| `Description` | `properties.description` | no | at most 512 characters. Azure rejects a longer one on a custom definition (measured 2026-12-02, #118). |
| `Mode` | `properties.mode` | no, defaults to `All` | `All` or `Indexed`, ignoring case, emitted as `All` or `Indexed`. Since 2026-12-02 also `Microsoft.Kubernetes.Data`, with the `Kubernetes` keyword (ADR-0051). |
| `Version` | `metadata.version` | no | SemVer `major.minor.patch`, optionally with a `-preview` or `-deprecated` suffix |
| `PolicyVersion` | `properties.version`, plain JSON only | no | `major.minor.patch`, optionally with `-preview`, as Learn gives it. EPAC output reports BYL4013. |
| `Category` | `metadata.category` | no | string |
| `Preview` | `metadata.preview` | no | boolean |
| `Deprecated` | `metadata.deprecated` | no | boolean |
| `Metadata` | merged into `metadata` | no | hashtable. A key that clashes with a generated key (`version`, `category`, `preview`, `deprecated`) is an error, and so is `deployedBy` (ADR-0011). A value of a type its `Properties` key can't take, such as `preview = 'true'`, a string, is kept in `metadata` as written instead (added 2026-12-01, #115: two built-ins have `"preview": "true"`). The whole `metadata`, with the generated keys, is at most 32,768 characters as compact JSON. Amended 2026-12-02 (#118): it was each value at most 1024 characters once serialised, from Learn, until a sandbox run showed that Azure accepts a value of 4,096 characters, as a string or an object, on a policy or an initiative, and built-ins such as the Guest Configuration baselines have longer ones. Azure's limit is on the whole property: `PolicyEntityMetadataTooLarge`, "exceeds the limit of '65536' bytes", where it counts two bytes per character of the JSON sent, so 32,768 characters is accepted and 32,769 isn't. The keys Azure adds, such as `createdBy`, don't count. |

* Unknown keys fail the build. The error lists the valid keys and suggests the closest match.
* Resource provider modes (such as `Microsoft.Kubernetes.Data`) are not supported in language version 1.0. They have different rule and effect requirements and would need their own ADR.
* `All` is the default because it is what Azure PowerShell uses. Policies on tags or location usually want `Indexed`, so the compiler warns when `Mode` is `All` and the rule references `tags` or `location` (BYL3040). On 2026-12-05 that warning stopped applying to a `Resource` block on `Microsoft.Resources/subscriptions/resourceGroups` or `Microsoft.Resources/subscriptions` alone: `Indexed` never evaluates them (BYL3043, below), so `All` is right there, and the warning only pushed people towards an error.
* `Indexed` leaves out resource groups and subscriptions, which `All` evaluates. On 2026-12-02 a check was added for that (#131). A policy whose `Resource` is `Microsoft.Resources/subscriptions/resourceGroups` or `Microsoft.Resources/subscriptions` with `Mode` `Indexed` compiles and deploys but never applies, so it's an error (BYL3043). On `Resource *` with a `When` that lists one of those types, only that part never applies, so it's a warning (BYL3044). The `When` check looks only at a `type` field tested with `-Be` or `-BeIn` against literal values. A parameter or a negated test isn't followed.
* The top-level `properties.version` was at first not emitted, because custom policy versioning is still in preview. On 2026-11-28 `PolicyVersion` was added for it, as a key of its own rather than a second use of `Version`: the Azure Landing Zones Library has initiatives whose top-level version (1.0.0) differs from `metadata.version` (1.1.0), so one key can't express both (ADR-0042). Only plain JSON output writes it: EPAC's schemas don't have a top-level `version`, and its initiative schema forbids other properties. Initiative members that pin `-Version` are checked against `PolicyVersion` when the policy has one (BYL3126), and otherwise warned that the pin may not select the version expected (BYL3129).
* `-deprecated` was added beside `-preview` on 2026-11-28 (Milestone 5): Azure's versioning convention marks retired definitions with it, as the built-in policies and 56 of the Azure Landing Zones Library's definitions do (ADR-0042).

### Consequences

* Good, because the output follows established built-in policy conventions.
* Good, because `PolicyVersion` lets plain JSON output use Azure's preview versioning, without changing what `Version` means.
* Bad, because EPAC output can't use it until EPAC's schemas do.

### Confirmation

Unit tests cover each key, each validation rule and the defaults.

## More Information

* [Definition structure basics](https://learn.microsoft.com/azure/governance/policy/concepts/definition-structure-basics)
