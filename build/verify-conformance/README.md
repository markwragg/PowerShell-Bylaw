# Conformance verification

`Invoke-ConformanceVerification.ps1` records how Azure Policy evaluates the conformance suite's cases, so that `Test-BylawCompliance` is tested against what Azure did (ADR-0038). It is a developer-only script, not part of the module.

The cases are in [tests/Conformance/Cases.ps1](../../tests/Conformance/Cases.ps1). Each case is a policy rule evaluated against one fixture. A case covers one of these:

- an operator's case rules;
- booleans compared with text;
- a missing alias;
- an ARM expression;
- a `[*]` field outside a count;
- a count form;
- which conditions decide whether a policy applies;
- an existence condition, including whether `field()` in one reads the evaluated resource.

The fixtures are free resources in the resource group `rg-bylaw-conf`:

- a route table, `rt-bylaw-conf`, with one route;
- a network security group, `nsg-bylaw-conf`, with two inbound rules, one with `sourceAddressPrefix` and one with `sourceAddressPrefixes`;
- a network security group with no rules, `nsg-bylaw-conf-empty`.

The recording is [tests/Conformance/azure-results.json](../../tests/Conformance/azure-results.json). It holds:

- each case's rule and Azure's result;
- the fixtures, their routes and rules, the resource group and the subscription, as Azure Resource Manager returns them. The test evaluates each case against these.

Subscription and tenant ids are replaced with zeros, and the subscription's name with `Sandbox`. Review the recording before you commit it.

## Running it

You need a sandbox subscription in which you can create resource groups, policy definitions and assignments, and the Az.Accounts, Az.Resources and Az.PolicyInsights modules.

```powershell
Connect-AzAccount
./build/verify-conformance/Invoke-ConformanceVerification.ps1 -Action Deploy -SubscriptionId <id>
# Wait 15-30 minutes for the assignment to take effect.
./build/verify-conformance/Invoke-ConformanceVerification.ps1 -Action Collect -SubscriptionId <id>
# Run Collect again while it warns that cases are missing, then:
./build/verify-conformance/Invoke-ConformanceVerification.ps1 -Action Remove -SubscriptionId <id>
```

Run `./build/build.ps1 -Task Test -TestPath tests/Conformance` to see where the evaluator and Azure differ.

## Results

| Result | Meaning |
|---|---|
| `NonCompliant` | The fixture's compliance state. A case built from a condition has `type` and `name` conditions for its fixture and effect Audit, so `NonCompliant` means the condition is true. |
| `Compliant` | The fixture's compliance state. For a case built from a condition, the condition is false. |
| `NotApplicable` | The assignment has compliance states, but none for this case's fixture, so the policy didn't apply to it. |
| `Missing` | The assignment has no compliance states yet. Run Collect again. |
| `Rejected` | Azure refused the definition, with its error. |

The test skips these cases, and says why:

- a case Azure hasn't recorded;
- a case recorded as `Missing` or `Rejected`;
- a case whose rule has changed since it was recorded.

Where the evaluator answers `Inconclusive` and the case allows that, the test is also skipped, with Azure's answer. Otherwise the evaluator's result has to match Azure's.

## Adding a case

Add it at the end of `Get-BylawConformanceCase`, so the definitions keep their numbers. Then run Deploy and Collect again. Every case is also evaluated against stand-ins made from the fixtures' definitions, so a new case has to evaluate without an error before anything is recorded.
