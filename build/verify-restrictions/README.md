# Restriction verification (spike)

`Invoke-RestrictionVerification.ps1` checks whether Azure's [`checkPolicyRestrictions`](https://learn.microsoft.com/rest/api/policy/policy-restrictions/check-at-resource-group-scope) API gives the answers a compliance scan gives, for the conformance suite's cases ([build/verify-conformance](../verify-conformance/README.md)). It is a developer-only spike, not part of the module, and writes nothing to the repository.

Today, checking `Test-BylawCompliance` against Azure means deploying fixtures, assigning the cases, and waiting 15-30 minutes for a compliance scan. `checkPolicyRestrictions` evaluates the assignments at a scope against resource content given in the request, so the resource needn't exist. If it agrees with the scan, conformance cases could use any resource type and shape, at no cost, and record in minutes. The idea comes from [AzResourceTest](https://github.com/globalbao/AzurePolicyAgents/tree/main/infra/pwsh/AzResourceTest) (MIT), which uses the API to test Deny and Audit policies.

## What it asks

For each fixture, it calls the API at `rg-bylaw-conf` twice, with `includeAuditEffect`, since the cases are Audit:

- **As recorded:** the fixture as Azure Resource Manager returned it, from `tests/Conformance/azure-results.json`, read-only properties such as `provisioningState` included.
- **As requested:** the fixture as the conformance Deploy's PUT request gives it, as an undeployed resource would be.

Each case's answer is the evaluation for its reference in the conformance assignment, compared with the recorded compliance scan result.

## Running it

You need the sandbox subscription the conformance suite uses, and Az.Accounts.

```powershell
Connect-AzAccount
./build/verify-conformance/Invoke-ConformanceVerification.ps1 -Action Deploy -SubscriptionId <id>
# Wait for the assignment to take effect; the conformance suite allows 15-30 minutes.
./build/verify-restrictions/Invoke-RestrictionVerification.ps1 -SubscriptionId <id>
./build/verify-conformance/Invoke-ConformanceVerification.ps1 -Action Remove -SubscriptionId <id>
```

It is safe to run it again while you wait: a case Azure doesn't evaluate yet is `NotListed`.

## Output

In `out/`, which isn't committed:

- `comparison.md`: each case, its kind (condition, applicability or existence), the compliance scan's result, and the two answers, with disagreements in bold, and whether Azure gave evaluation details.
- `restrictions.json`: Azure's responses, with subscription and tenant ids replaced with zeros.

The console shows, for each kind of case, how many answers agree with the scan.

## What it should settle

- Whether the answers match the scan, for condition cases and for which conditions decide that a policy applies.
- Whether resource content as written, without the properties Azure adds, gives the same answers. If it does, cases needn't be deployed.
- Whether existence cases (AuditIfNotExists, DeployIfNotExists) are evaluated at all.
- Whether `evaluationDetails` gives each condition's value and result, which could be compared with `Test-BylawCompliance`'s trace.
- How long after Deploy the API starts answering, against the scan's 15-30 minutes.
