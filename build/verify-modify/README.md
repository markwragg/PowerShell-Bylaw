# Modify and Append verification

This is a developer-only tool behind [ADR-0069](../../docs/adr/0069-simulating-modify-and-append.md). It is not part of the Bylaw module and is never shipped. Bylaw itself never deploys anything ([ADR-0007](../../docs/adr/0007-compile-only.md)).

`Test-BylawCompliance` applies a `Modify` or `Append` policy's operations to a copy of the resource. Where Microsoft Learn doesn't say what Azure does, the evaluator reports the operation as `Unknown`. This script measures those cases in a sandbox subscription. The results are recorded in [`tests/Conformance/modify-results.json`](../../tests/Conformance/modify-results.json).

## What it creates

A storage account with no data costs nothing.

* A resource group (`rg-bylaw-verify-modify` by default).
* One policy definition per case, named `bylaw-verify-modify-<case>`, at subscription scope. Each one's `if` matches one storage account by name. Its `then` is the case's `Modify` operations, plus one that sets the tag `bylawMarker`, which shows that the policy acted, or the case's `Append` details.
* An initiative, `bylaw-verify-modify`, that contains them, assigned to the resource group with a system-assigned identity, which is given Storage Account Contributor on the group.
* During `Collect`, one storage account per case, created with the properties and tags that case gives.

`Modify` and `Append` act on the request, which is what the evaluator simulates, so the cases are measured on create requests rather than through remediation tasks.

## The cases

| Case | What it asks |
|---|---|
| `add-tag-same`, `add-tag-different`, `add-tag-different-deny` | `add` on a tag that already has the same value, or another one, with `conflictEffect` `audit` and `deny` |
| `add-alias-same`, `add-alias-different` | `add` on a modifiable alias, `minimumTlsVersion`, that has the same value, or another one |
| `remove-missing-tag` | `remove` of a tag that isn't there |
| `value-reads-earlier` | whether a later operation's value, `[field('tags[first]')]`, sees an earlier operation's change |
| `add-star-*`, `replace-star-*` | `add` and `addOrReplace` on `networkAcls.ipRules[*]`, with the array missing, empty, or with members |
| `replace-star-prop-*` | `addOrReplace` on `networkAcls.ipRules[*].value`, with the array missing or empty |
| `condition-false` | an operation whose condition is false |
| `append-star-list`, `append-star-list-missing` | `Append` of a list to `ipRules[*]`, with members or with the array missing |
| `append-star-object` | `Append` of one object to `ipRules[*]` with members |
| `append-star-prop` | `Append` to `ipRules[*].value` |
| `append-same`, `append-different` | `Append` on a field that has the same value, or another one |

The cases marked as controls in the script have answers Learn documents. If a control doesn't give that answer, the assignment hasn't taken effect yet.

## Running it

You need PowerShell 7.2 or later, `Az.Accounts`, a sign-in with `Connect-AzAccount`, and Owner, or Contributor and User Access Administrator, on a sandbox subscription.

```powershell
./Invoke-ModifyVerification.ps1 -Action Deploy -SubscriptionId <id>
# Wait 15-30 minutes for the assignment to take effect.
./Invoke-ModifyVerification.ps1 -Action Collect -SubscriptionId <id> -OutputPath ../../tests/Conformance/modify-results.json
./Invoke-ModifyVerification.ps1 -Action Remove -SubscriptionId <id>
```

`Collect` deletes and creates each case's storage account again, so it can be run again until the controls pass.
