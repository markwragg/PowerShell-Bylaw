---
status: accepted
date: 2026-12-06
decision-makers: Bylaw maintainers
---

# A Caller keyword tests the identity making the request

## Context and Problem Statement

Azure Policy can test who makes a request, not just what it asks for, through `requestContext().identity` ([Learn: using request context identity](https://learn.microsoft.com/azure/governance/policy/how-to/using-request-context-identity), updated 2026-07-08; [Tech Community, 2026-11-05](https://techcommunity.microsoft.com/blog/azuregovernanceandmanagementblog/who-not-just-what-identity-aware-azure-policy-for-real-time-governance/4570015)). A claim is read with `tryGet(requestContext().identity, '<claim>')`, in a value condition:

```json
{ "value": "[tryGet(requestContext().identity, 'appid')]", "notIn": "[parameters('allowedClientAppIds')]" }
```

Learn lists these claims, "at a high level", so not necessarily all of them:

| Claim | Meaning |
|---|---|
| `idtyp` | The caller's type: `app`, `user`, or null |
| `appid` | The client application's ID |
| `acrs` | Authentication context class references, comma-separated (such as `p1` for a step-up policy) |
| `http://schemas.microsoft.com/identity/claims/objectidentifier` | The caller's object ID, a user or service principal |

Learn's other points:

* Enforcement at request time applies to `deny`, `modify` and `deployIfNotExists`. The blog also uses `denyAction`.
* Compliance scans of such a policy are marked `NotApplicable`.
* Claims can be missing, which is why `tryGet` is used. It then returns null.
* Neither page says whether the feature is in preview or generally available.

Bylaw can already write this, since `Arm` can be piped to `Must` (ADR-0025):

```powershell
Arm "[tryGet(requestContext().identity, 'appid')]" | Must -BeIn (Param AllowedClientAppIds)
```

That compiles to Learn's example exactly (checked 2026-11-28). But the expression and the object ID claim's URI are hard to read, and two behaviours are easy to get wrong without help from the compiler:

* **A missing claim.** In a `Require`, `Must -BeIn` is inverted to `notIn`, which is true for null, so a request without the claim is denied. That is usually the safe outcome, but nothing in the source says so, unlike a missing field, where the author chooses with `-IfPresent` (ADR-0003, ADR-0004).
* **Effects and compliance.** Under `Audit` or `AuditIfNotExists` the policy never reports anything, and its compliance state is always `NotApplicable`.

Should Bylaw have a keyword for the caller's identity, and how should a missing claim behave?

### Measured on 2026-12-06

[build/verify-caller-identity](../../build/verify-caller-identity/README.md) measured these in a sandbox subscription, in `uksouth`, as a user signed in to Az PowerShell, at request time: one Deny definition per case, each matching one route table, so a denied create means the condition was true. Each result held in both passes, 10 minutes apart.

* **Claim names are a list Azure checks, in their exact casing.** Azure rejects a definition that reads any other claim when it is created: `InvalidRequestContextIdentityExpression: The language expression property 'oid' is not supported for 'requestContext().identity'`. Of 50 names probed, in two casings each (every claim in the token, common token claims and Learn's), it accepted 10: `acrs`, `appid`, `idtyp`, `iss`, `xms_act_fct`, `xms_idrel`, `xms_mirid`, `xms_sub_fct`, `http://schemas.microsoft.com/identity/claims/objectidentifier` and `http://schemas.microsoft.com/claims/authnmethodsreferences`. It rejected `oid`, `AppId`, `upn`, `tid`, `roles`, `groups` and `amr`, and every name in capitals. A misspelled claim can't silently never match: the definition doesn't deploy.
* **Present claims compare as written.** `appid` equals the token's, and is `in` a list holding it; `idtyp` is `user`; the object ID claim, by its URI, equals the token's `oid`; `exists: true` is true for each; `not` inverts as expected. The token's `amr` reaches policy under the authentication methods URI.
* **A missing claim fails closed.** For `xms_mirid`, a managed identity's resource ID, which a user doesn't have, every condition that reads it was treated as a match, so the request was denied: `equals 'x'` and `notEquals 'x'`, `in` and `notIn`, `exists: true` and `exists: false`, `equals ''`, `empty()`, `split()`, `split(coalesce(..., ''))`, `not { equals 'x' }` and `not { notEquals 'x' }`, and an `anyOf` whose other branch was false. It is an evaluation error that denies, not a value: `tryGet` doesn't return null, and nothing that reads the claim gets past it.
* **An earlier false condition stops evaluation.** A missing-claim policy never denied another case's route table: the `name` condition before the claim was false, so the claim wasn't read.
* **`contains(requestContext().identity, '<claim>')` tells a missing claim from a present one without failing.** It was false for `xms_mirid` and true for `appid`. As the first condition of an `allOf`, it stopped the missing claim being read: `allOf [ contains(...) equals true, <claim> equals 'x' ]` was allowed.
* **DenyAction enforces an identity condition.** A delete blocked by `denyAction` with `appid` equal to the caller's was denied, as was its control. Learn's list leaves `denyAction` out; it works.
* **Assignments take effect unevenly.** The control was denied once, then allowed, in the first run. A run waits for 3 denials in a row.
* **Not measured in the first runs:** a service principal's token, `modify` and `deployIfNotExists`, and the authentication methods claim's form.

Two more runs the same evening, as the user and as a temporary service principal, measured the rest. Cases whose two passes disagreed were allowed in the first pass and denied in the second, so assignments were still taking effect; the second pass decides those.

* **Azure accepts an identity condition only with `Deny`, `Audit`, `DenyAction`, `AuditAction` and `Disabled`.** It rejects a definition with `modify`, `append`, `auditIfNotExists`, `deployIfNotExists` or `manual` when it is created: `InvalidRequestContextIdentityExpression: The language expression property 'requestContext().identity' is supported only with 'Disabled, Deny, Audit, DenyAction, AuditAction' effects.` An effect parameter must allow only those: `Audit, Deny, Disabled` and `DenyAction, AuditAction, Disabled` were accepted, `Modify, Disabled` rejected. Learn's list of `deny`, `modify` and `deployIfNotExists` is wrong on two of three.
* **A service principal's token:** `idtyp` is `app`, and `appid` and the object ID claim equal its own. It has no `acrs` and no authentication methods claim, and Bylaw's strict guarded form, `anyOf [ contains(...) equals false, ... ]`, denied it for the missing one.
* **The authentication methods claim is text, not an array:** it equals the token's `amr` joined with commas, `pwd,mfa`, and `string()` of it doesn't start with `[`. `acrs` is text too: `p1`.
* **The `contains` condition doesn't test a member of a `split()` array:** `split(<claim>, ',') contains 'pwd'` was false although the claim held `pwd`. The `contains()` function does: `[contains(split(<claim>, ','), 'pwd')]` with `equals: true` was true, and false for `pw`, part of a member. So was `'pwd' in split(...)`.

## Decision Drivers

* Reads like the rest of the language: `Caller AppId | Must -BeIn (Param AllowedClientAppIds)`.
* A missing claim behaves as the author intends, and the source shows it.
* The checks Azure can't do at authoring time are done at build time.
* Claims Learn doesn't list yet can still be used.
* `ConvertTo-Bylaw` can write the keyword back from the JSON (ADR-0039).

## Considered Options

* A `Caller` value keyword, with named claims and `-Claim` for others
* Document the `Arm` pattern only
* A `Caller` block that holds the identity conditions, like `When`

## Decision Outcome

Chosen option: "A `Caller` value keyword, with named claims and `-Claim` for others", because it reads like the rest of the language and lets the compiler guard missing claims, which the sandbox showed Azure fails closed on.

```powershell
Resource *
Require 'Only approved apps write resources' {
    Caller AppId | Must -BeIn (Param AllowedClientAppIds)
}
Effect Deny
```

* **Claims.** `Caller Type` (`idtyp`), `Caller AppId` (`appid`), `Caller ObjectId` (the object identifier URI) and `Caller Issuer` (`iss`) emit `[tryGet(requestContext().identity, '<claim>')]`. `Caller AuthContext` (`acrs`) and `Caller AuthMethods` (the authentication methods URI) are text with the members separated by commas, tested for a member with `Must -ContainText 'p1'`, which compiles to `{ value: "[contains(split(tryGet(requestContext().identity, 'acrs'), ','), 'p1')]", equals: true }`, as measured (BYL1075 for any other operator but `-Exist`). `Caller ManagedIdentity` (`xms_mirid`) is a managed identity's resource ID.
* **`Caller -Claim '<name>'`** takes any of the claim names Azure was measured to accept, in their exact casing. Another name is a warning (BYL1074), not an error: Azure rejects the definition when it is created, but its list may grow before Bylaw's does. An unknown name after `Caller` is an error (BYL1073).
* **It is only tested, in `Require` and `When`,** and the groups in them (ADR-0025). Anywhere else, including `Each` and `-Where`, is BYL1002, and as a value to compare with or set, such as `Must -Be (Caller AppId)`, BYL1007: nothing was measured there. In the `Require` of `AuditIfNotExists` or `DeployIfNotExists`, which Azure checks against the related resource after the request, it is an error (BYL3171).
* **A missing claim is strict, and the output says so.** Azure fails closed on a missing claim, whatever the condition (measured above), so Bylaw never lets the outcome rest on that. Every claim test is guarded by `contains(requestContext().identity, '<claim>')`, emitted before the claim is read:
  * By default, as for a strict field (ADR-0004), `Must` on a missing claim is unmet. In `Require`, a request without the claim is a violation: `anyOf [ contains(...) equals false, <violation> ]`, measured to deny it. In `When`, the policy doesn't apply to it: `allOf [ contains(...) equals true, <condition> ]`.
  * `-IfPresent` meets `Must` when the claim is missing: in `Require`, `allOf [ contains(...) equals true, <violation> ]`, measured to let a request without the claim through.
  * `Must -Exist` is the guard alone, `contains(...) equals true`, which reads nothing: `Caller ManagedIdentity | Must -Not -Exist` blocks managed identities.
  * `split()` is only reached once the claim is known to be there, so `Caller AuthContext` needs no `coalesce`.
  * An app has no `acrs` or authentication methods, so `Caller AuthMethods | Must -ContainText 'mfa'` denies apps unless it has `-IfPresent`.
* **Effects, as Azure accepts them (measured above).** `Deny`, `Audit`, `DenyAction`, `AuditAction` and `Disabled`. Any other literal effect is an error (BYL3168), and so is an effect parameter that allows one (BYL3169): Azure would reject the definition. This replaces the first version of this decision, which followed Learn in allowing `Modify` and `DeployIfNotExists` and made `Audit` an error.
* **Compliance.** One Information diagnostic (BYL3170) per policy that uses `Caller`: its compliance state is `NotApplicable`, and `Audit` and `AuditAction` report each matching request in the activity log instead. That is how Azure works, not a mistake, so it isn't a warning (ADR-0053).
* **Values.** Comparing `Caller Type` with a literal other than `user` or `app` is a warning (BYL3172), not an error, in case Azure adds types. Completion offers the claim names after `Caller`, the accepted names after `-Claim`, and `user` and `app` after `Caller Type | Must -Be` or `-BeIn`.
* **Preview.** Neither Learn page says the feature is in preview, and Bylaw doesn't warn. Revisit if Learn marks it.
* **Audit and AuditAction report through the activity log** (measured later that evening): with an identity condition that was true, each request recorded a `Microsoft.Authorization/policies/audit/action` event, as the controls with no condition did; with one that was false, none. So with `Caller`, `Audit` reports each matching request, though a compliance scan marks the policy `NotApplicable`.
* **Not measured:** a managed identity's token, the only one with `xms_mirid`, which needs a resource to run on.
* Out of scope: `resourceSelectors`, `overrides`, `enforcementMode` and identity-based exemptions, which belong to assignments and exemptions, not definitions. Bylaw doesn't write those; EPAC does.

### Amendment: Caller IpAddress

Added on 2026-12-06. `requestContext().clientIpAddress` (IP filtering, in preview) was written with `Arm` (ADR-0017, #121). It belongs with the caller, so `Caller IpAddress` names it, tested with a new operator, `Must -BeInRange`, which compiles to `ipRangeContains`, as Learn's examples do:

```powershell
Resource 'Microsoft.Storage/storageAccounts' {
    Require 'Deleted only from an allowed IP range' {
        Caller IpAddress | Must -BeInRange (Param AllowedIPAddressRange)
    }
}
DenyAction Delete
```

* **A range from a `String` parameter** compiles to Learn's form exactly: `{ value: "[ipRangeContains(parameters('allowedIPAddressRange'), requestContext().clientIpAddress)]", equals: false }`. An `Array` parameter is an error (BYL3174): `ipRangeContains` takes one range.
* **Literal ranges,** one or several, are each an address, a CIDR range or start-end of one family, checked at build time (BYL3173). Learn says testing an address against a range of the other family fails evaluation, which denies, so each literal range is tested only for a client of its family, with `contains(requestContext().clientIpAddress, ':')` ahead of it. A list can then mix IPv4 and IPv6: in a range is `anyOf [ allOf [ family is r's, contains(r) equals true ] ... ]`, in none of them `allOf [ anyOf [ family isn't r's, contains(r) equals false ] ... ]`. A parameter's family isn't known at build time, so its range is tested as Learn writes it.
* **Measured on 2026-12-06,** from an IPv4 client: `ipRangeContains` with `0.0.0.0/0` was true; `contains(clientIpAddress, ':')` was false; `allOf` stopped at a false family check and `anyOf` at a true one, as for claims; IP filtering worked with `DenyAction`. `ipRangeContains('::/0', ...)` returned false rather than failing, so in that direction the family check wasn't needed; it stays, for the direction not measured and for Learn's documented failure.
* **Only `-BeInRange`,** with no `-IfPresent` or `-Strict` (BYL1076): every request has an address, and `tryGet(requestContext(), 'clientIpAddress')` existed. `-BeInRange` tests nothing else yet; `ipRangeContains` also works on fields, such as address prefixes, so it could extend to `Field` later.
* **Effects** are BYL3054's, as before: `Deny`, `DenyAction` and `AuditAction`, or a parameter that allows only those and `Disabled`. The claims' effect checks and compliance note don't apply to it.
* `ConvertTo-Bylaw` writes `Caller IpAddress` for Learn's parameter form and for the guarded literal forms Bylaw writes; a literal range without its family check stays `Arm`.

### Consequences

* Good, because identity rules read as plainly as resource rules, and their pitfalls are caught at build time.
* Neutral, because the `Arm` form keeps working. `ConvertTo-Bylaw` writes `Caller` for the guarded forms Bylaw emits, but leaves an unguarded `tryGet`, such as Learn's example, as `Arm`: a `Caller` statement would add the guard, which changes what Azure does with a missing claim, and its proof would rightly fail.
* Bad, because the claim list may change, and the keyword has to keep up. The verification script's probe finds the names Azure accepts again.
* Bad, because every claim test is longer in the JSON, with its `contains` guard. In return, a missing claim does what the source says, rather than whatever Azure's evaluation error does.

### Confirmation

Unit and golden tests for each claim, the guards and the effect checks. The sandbox runs above, with `build/verify-caller-identity`; each emitted guard form is one of its cases.

## Pros and Cons of the Options

### Document the `Arm` pattern only

* Good, because it needs no new language.
* Bad, because the missing-claim behaviour stays implicit, and nothing warns about effects or compliance.

### A `Caller` block that holds the identity conditions, like `When`

* Good, because it groups identity conditions visibly.
* Bad, because identity conditions belong in `Require` and `When` alongside resource conditions, as Learn's examples combine them, and a block of its own would need its own inversion rules.

## More Information

* ADR-0025 (value conditions), ADR-0003 and ADR-0004 (missing fields), ADR-0017 (DenyAction, and IP filtering's effects), ADR-0039 (ConvertTo-Bylaw)
