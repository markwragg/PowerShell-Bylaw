---
status: accepted
date: 2026-12-16
decision-makers: Bylaw maintainers
---

# Test-BylawCompliance applies Modify and Append operations, and checks the result against the same rule

## Context and Problem Statement

A behaviour test of a `Modify` or `Append` policy says whether Azure would act on a resource, not what the resource would be afterwards (ADR-0038). Most mistakes in these policies happen in that gap. Examples are an operation that sets `'TLS1_2'` when the `Require` wants `'1.2'`, an `Add` on a tag the resource already has with another value, an operation `-Condition` that is never true, and an `AddOrReplace` on `x[*]` that removes the members the rule needs. Each of these compiles, and each test passes. Azure then remediates the resource, and it is still non-compliant on the next scan, or it loses array members.

The build already catches the structural version of this. BYL3070 and BYL3083 warn when an operation changes a field that no `Require` checks. They can't see the values, because those come from parameters, ARM expressions and the resource itself. ADR-0038 listed "applying Modify and Append operations, to test the remediated resource against the rule" under Later.

How can a test check what a `Modify` or `Append` policy does to a resource, without Azure?

## Decision Drivers

* The evaluator gives the answer Azure would, or says it can't (ADR-0038). This matters more here than for conditions: Learn doesn't document several of the cases below, so a guess would look like an answer.
* Tests read like the existing ones: an example resource, one assertion, and a trace when it fails.
* Agreement with Azure is recorded from a sandbox, not read from the documentation, as for the conformance suite.
* It must not slow down tests that don't use it.

## Considered Options

* Apply the operations in the evaluator, return the resulting resource, and evaluate it against the rule again
* Extend the build-time check (BYL3070) to compare operation values with `Must` values
* Leave remediation to sandbox tests

## Decision Outcome

Chosen option: "Apply the operations in the evaluator, return the resulting resource, and evaluate it against the rule again". It is the only option that sees parameters, expressions and the resource's own values, and that catches the mistakes above on every change.

### Writing a test

```powershell
It 'is fixed by remediation when TLS is too old' {
    New-StorageAccount -Properties @{ minimumTlsVersion = 'TLS1_0' } |
        Should -BeRemediatedBy $policy
}

It 'sets TLS 1.2' {
    $result = Test-BylawCompliance $policy (New-StorageAccount -Properties @{ minimumTlsVersion = 'TLS1_0' })
    $result.Remediated.properties.minimumTlsVersion | Should -Be 'TLS1_2'
}
```

* **`Test-BylawCompliance` gains two properties.** `Remediated` is a copy of the resource with the operations applied. It is `$null` when the policy doesn't act, when the effect isn't `Modify` or `Append`, or when the result is `Inconclusive`. `Operations` traces each operation, in the same shape as `Trace`: its path (`then.details.operations[1]`), what it does, the value it resolved to, and whether it was `Applied`, `Skipped` (its condition is false, or `Add` found a value) or `Unknown`, with a reason.
* **`Should -BeRemediatedBy $policy`** passes when the resource is non-compliant and its `Remediated` copy is compliant with the same policy, with the same `-Parameters`, `-ResourceGroup`, `-Subscription` and `-RequestContext`. If the copy is still non-compliant, the failure message shows both traces, so it is clear which `Require` the operations didn't satisfy. A compliant resource fails the assertion, because there is nothing to remediate. An inconclusive result fails, as it does for every assertion.
* **`Should -Not -BeRemediatedBy`** passes when the copy is still non-compliant. That is the case for an operation that only applies under a condition.
* The remediated copy isn't evaluated against other policies. Two `Modify` policies on the same field are what `conflictEffect` is for, and that needs assignments, not one definition.

### Applying the operations

* **Operations run in the order written, on one copy.** Each operation's `value` and `condition` are resolved by the existing expression evaluator, against the resource as it was before any operation. Learn doesn't say whether a later operation's value sees an earlier one's change, so the sandbox run decides (below). Until it does, a value that reads `field()` of a field an earlier operation changed is `Unknown`.
* **A field is written through the same alias paths the evaluator reads**, from `aliases.paths.json`, so `Field minimumTlsVersion` writes to `properties.minimumTlsVersion`. Tags are written to `tags`, and `identity.type` to `identity.type`. Missing objects on the way are created. An alias with no path is `Unknown`, as it is when reading.
* **`addOrReplace`** sets the field. On `x[*]` it makes the array the one member, the value, whatever it held (measured on 2026-12-18; the evaluator first read Learn as a copy of the value for each member). On `x[*].property` it sets the property on every member, as Learn documents.
* **`add`** sets a missing field. On `x[*]` it appends the member, and on `x[*].property` it sets the property on every member that lacks it. When the field already has a value, Learn says only that "`Add` behaves similar to the append effect". Until the sandbox run records what Azure does, a different value is `Unknown`, and the same value is `Skipped`.
* **`remove`** deletes a tag. Removing a tag that isn't there is `Skipped`, pending the sandbox run.
* **Append** adds each value in order. A `[*]` field appends to the array and creates it if it is missing, as Learn documents. A field that already has a different value makes the result `Denied`: Learn says Append "acts as a deny effect and rejects the request". `Remediated` is then `$null`, and `Should -BeRemediatedBy` fails with that reason.
* **An effect parameter of `Audit` or `Disabled`** applies no operations, as in Azure.
* **The result is a request, not a stored resource.** Azure applies Modify and Append to the request content of a create or update, and Modify also applies through remediation tasks. Properties Azure sets later aren't on the copy. The behaviour-test guide already says this about `Deny`, and it will say it here too.

### Keeping it honest

A sandbox script, `build/verify-modify`, follows the pattern of `build/verify-missing-field`. It deploys a resource for each case, assigns a `Modify` policy, runs a remediation task (`Start-AzPolicyRemediation`), reads the resource back with `Get-AzResource -ExpandProperties`, and records it in `tests/Conformance/modify-results.json`. It also creates each resource through a request with an `Append` policy assigned. The cases are the ones Learn leaves open:

* `add` on a tag, and on a Modifiable alias, that already has the same value, and that has a different value;
* `remove` of a tag that doesn't exist;
* a later operation whose value reads `field()` on a field an earlier operation changed, which shows whether values see earlier changes;
* `add` and `addOrReplace` on `x[*]` and `x[*].property` with the array missing, empty, and with members;
* an operation `condition` that is false.

Each `Unknown` rule above becomes a decided one only when the run records Azure's answer. The conformance suite then checks the simulator against the recording on every run.

### Consequences

* Good, because a test can show that remediation fixes what the rule finds. That is the reason to use `Modify` at all, and today it can only be checked in a sandbox.
* Good, because `New-BylawTest` (ADR-0063) can write a `Should -BeRemediatedBy` test for each violation it finds in a `Modify` policy, and a TODO when the copy is still non-compliant. That finds the mistake when the test file is first written.
* Good, because it works on any policy JSON, so built-in and ALZ `Modify` policies can be checked too.
* Neutral, because tests that don't read `Remediated` pay nothing extra beyond copying the resource for a policy that acts.
* Bad, because the evaluator becomes a second implementation of Modify as well as of conditions. The cases Learn doesn't document are where it is most likely to drift. They stay `Unknown` until a recording decides them, which limits the risk but doesn't remove it.
* Bad, because writing through alias paths is new. Reading a path that doesn't exist gives "missing", but writing one has to decide what to create. A path through an array the resource doesn't have is `Unknown` rather than created.

### Confirmation

* Unit tests cover each operation form, each documented array case, operation conditions, effect parameters, and each `Unknown` reason.
* The conformance suite's Modify and Append cases match `modify-results.json` from a recorded sandbox run.
* The behaviour-test guide gains a section on testing remediation, and the "What behaviour tests can't tell you" list is updated.
* Status on 2026-12-16: the evaluator, `Remediated`, `Operations`, `Should -BeRemediatedBy`, the unit tests and the guide are done. An `Append` conflict is an operation in state `Denied`, with `Remediated` `$null`. Still to do: the sandbox recording behind `modify-results.json`, and `New-BylawTest` writing `Should -BeRemediatedBy` tests.
* Status on 2026-12-16, later: `New-BylawTest` writes `Should -BeRemediatedBy` for a violation the operations fix, a failing test marked TODO for one they leave non-compliant, and `Should -ViolatePolicy` with the reason when Azure would deny the request or an operation is `Unknown`. A field given by an expression, as the tag inheritance policies write it, is worked out before it is written. Still to do: the sandbox recording.
* Recorded on 2026-12-16, in a sandbox subscription with `build/verify-modify`, as `tests/Conformance/modify-results.json`, which `tests/Conformance/Modify.Tests.ps1` checks the evaluator against. The cases were create requests for storage accounts, as Modify and Append act on the request. What Azure did:
  * `add` on a field, a tag or an alias, with the same value: nothing changes, and the other operations apply. With another value, the operation conflicts, and the policy's `conflictEffect` decides it for all of its operations: with `audit`, none are applied and the request goes through; with `deny`, the request is denied (`AppendPoliciesFieldsExist`).
  * `remove` of a tag that isn't there: nothing changes, and the other operations apply.
  * A later operation's value that reads `field()` of a field an earlier one changed: it reads the value in the request, not the change.
  * `add` and `addOrReplace` on `x[*]`, with the array missing or empty: the array is created with the member. `addOrReplace` on `x[*].property`, with the array missing or empty: nothing is written.
  * Append of a list to `x[*]`: denied when the array has members, and rejected as invalid JSON (`RequestIsNotValidJson`) when it is missing. Append to `x[*].property` when a member has another value: denied. Append with the value a field already has: the request goes through unchanged.
  * The controls, which Learn documents, agreed with it: `add` on `x[*]` with members appends, `addOrReplace` with one member replaces it, Append of one object to `x[*]` appends, a false condition skips the operation, and Append on a field with another value is denied.
  * Azure also refuses a definition whose operation `condition` is constant, such as `[equals(1, 2)]`, with `InvalidModifyOperationCondition`: Azure's message says a condition needs "at least one assignment-time or evaluation-time" expression, so Bylaw takes one that reads `parameters()`, `requestContext()`, `policy()` or `utcNow()`. Only the constant case was measured.
  * Left `Unknown` then: `remove` on an array, more than one `[*]`, Append of a list to an empty array, Append to `x[*].property` where a member lacks it, and a `conflictEffect` of `disabled`.
* Recorded on 2026-12-18, with the same script and ten more cases, the first run's again with the same results:
  * `addOrReplace` on `x[*]` with two members: the array becomes the one member. The evaluator had written a copy for each member; it now makes the array `[value]`.
  * Through two `[*]`, on a blob service's `cors.corsRules[*].allowedMethods[*]`: `add` appends the value to each inner array, and `addOrReplace` makes each inner array `[value]`, as they do in one array. The evaluator now writes through nested arrays where the outer array has members and each has the inner array; anything else stays `Unknown`.
  * Append of a list to an empty `x[*]`: rejected as invalid JSON, as for a missing array, so `Denied`.
  * Append to `x[*].property` where one member lacks it and another has the same value: not denied, and both stored with the value, so the evaluator writes it in the members without it. The storage account sets that property, `action`, to the same value itself when it is missing, so the recording can't tell Append's write from the resource's default.
  * `remove` on anything but a tag, an array, `x[*]` or a plain alias: Azure refuses the definition, "'Remove' operations are only supported for tags". Bylaw already reports it as BYL3063; the evaluator says Azure refuses it.
  * A `conflictEffect` of `disabled`: Azure refuses the definition, "Supported conflict effects are: 'Audit,Deny'". Bylaw accepted `-ConflictEffect Disabled`, and now reports it as BYL1029; the evaluator says Azure refuses it.
  * Still `Unknown`: writing through nested arrays where the outer array is missing or empty or a member lacks the inner array, `remove` or Append through nested arrays, and Append to `x[*].property` where the array is missing or empty.

## Pros and Cons of the Options

### Apply the operations in the evaluator

* Good, because it uses the real values: parameters, `resourceGroup().tags` in tag inheritance, and the resource's own arrays.
* Good, because a failing test shows which operation did what, and which `Require` still fails.
* Bad, because it needs a sandbox recording before several of its cases can give an answer.

### Extend BYL3070 to compare values

* Good, because it runs at build time with no test to write.
* Bad, because most operation values are `Param`, `Arm` or `ResourceGroupTag`, which have no value at build time. It could compare only literals, and those are the cases where a mistake is easiest to spot by eye.
* Bad, because it can't model `add` skipping an existing value, operation conditions, or what `x[*]` does to an array the resource already has.

### Leave it to sandbox tests

* Good, because Azure is the real implementation, so nothing can drift.
* Bad, because a remediation task takes minutes and needs a subscription, so it can't run on every change. This is the gap ADR-0038 was written to close.

## More Information

* `DeployIfNotExists` is out of scope. Its remediation is an ARM deployment, and simulating one means evaluating a template. ADR-0031 leaves template expressions to ARM on purpose. A smaller check may be worth its own ADR: whether the template's `resources` declares a resource of `details.type`, with literal properties that satisfy the existence condition.
* [Modify effect](https://learn.microsoft.com/azure/governance/policy/concepts/effect-modify), [Append effect](https://learn.microsoft.com/azure/governance/policy/concepts/effect-append) and [Modifying arrays](https://learn.microsoft.com/azure/governance/policy/how-to/author-policies-for-arrays#modifying-arrays), checked 2026-12-15.
* Related: [ADR-0024](0024-modify-effect.md), [ADR-0029](0029-append-effect.md), [ADR-0038](0038-policy-behaviour-tests.md), [ADR-0063](0063-behaviour-tests-written-from-a-policy.md).
