# Array field verification

This is a developer-only tool behind [ADR-0041](../../docs/adr/0041-semantic-comparison.md), [ADR-0045](../../docs/adr/0045-negated-conditions.md) and [ADR-0046](../../docs/adr/0046-array-field-conditions.md). It is not part of the Bylaw module and is never shipped. Bylaw itself never deploys anything ([ADR-0007](../../docs/adr/0007-compile-only.md)).

Learn says a condition on a `[*]` field outside a count is true for an empty array ([Learn: referencing the array members collection](https://learn.microsoft.com/azure/governance/policy/how-to/author-policies-for-arrays#referencing-the-array-members-collection)). Bylaw also relies on two things Learn doesn't say:

* The condition is true for a **missing** array too.
* `a[*] cond` is the same as a count of the elements that break it, equal to 0, and `not(a[*] cond)` the same count greater than 0. The comparison proves conversions with this (ADR-0041 step 6), and `ConvertTo-Bylaw` writes it (ADR-0045, ADR-0046).

This script measures both in a sandbox subscription.

## What it creates

The script creates the following. Route tables cost nothing.

* A resource group, `rg-bylaw-verify-arrays` by default.
* Two route tables:
  * `rt-bylaw-one-route` has one route, `r1`, and no subnets, so its `subnets` property is missing.
  * `rt-bylaw-no-routes` is deployed with `routes: []`.
* 33 Audit policy definitions, `bylaw-verify-array-01` to `-33`, at subscription scope. Each one is a case below, run on one of three arrays.
* One initiative, `bylaw-verify-array-set`, containing them, and an assignment of it to the resource group.

Each rule is `type == routeTables AND name == <table> AND <case>`. If the route table is NonCompliant, the case evaluated to true. If it is Compliant, the case evaluated to false.

The three arrays are:
* **present**: `routes` on `rt-bylaw-one-route`.
* **empty**: `routes` on `rt-bylaw-no-routes`.
* **missing**: `subnets` on `rt-bylaw-one-route`.

| Case | Condition |
|---|---|
| `arrayExistsFalse` | `a exists false`. It shows whether Azure keeps `[]` as an empty array or leaves it out. |
| `countEquals0` | `count(a[*]) equals 0` |
| `elementEquals` | `a[*].name equals 'r1'` |
| `elementNotEquals` | `a[*].name notEquals 'r1'` |
| `notElementEquals` | `not(a[*].name equals 'r1')` |
| `elementIn` | `a[*].name in [ 'r1', 'other' ]` |
| `elementGreaterOrEquals` | `a[*].name greaterOrEquals 'a'` |
| `elementExistsTrue` | `a[*].name exists true` |
| `elementExistsFalse` | `a[*].name exists false` |
| `countBreaking0` | `count(a[*] where a[*].name notEquals 'r1') equals 0`, the count Bylaw compares `elementEquals` with |
| `countBreakingGt0` | The same count, `greater 0`, the count Bylaw compares `notElementEquals` with |

## Requirements

* PowerShell 7.2 or later.
* Az.Accounts, Az.Resources 7 or later, and Az.PolicyInsights.
* `Connect-AzAccount` already run, with rights to create policy definitions and assignments in the sandbox subscription.

## Usage

```powershell
$verify = @{
    SubscriptionId = '<sandbox subscription id>'
    OutputPath     = './out'
}

./Invoke-ArrayFieldVerification.ps1 -Action Deploy @verify -WhatIf   # preview
./Invoke-ArrayFieldVerification.ps1 -Action Deploy @verify

# Wait 15-30 minutes for the assignment to take effect.
./Invoke-ArrayFieldVerification.ps1 -Action Collect @verify          # re-run if cases are still 'missing'

./Invoke-ArrayFieldVerification.ps1 -Action Remove @verify
```

`Collect` writes `array-field-results.md`. It has one row per case, the result for each array, and what Bylaw relies on.

## Reading the results

* Each row says what Bylaw relies on for the present, empty and missing arrays. A run that differs means Azure's behaviour has changed, and the comparison and `ConvertTo-Bylaw` need to change with it (ADR-0041 step 6).
* The **present** column is the control. If it differs, the run is invalid.
* On the **missing** array, `arrayExistsFalse` must be `true`. Otherwise the array isn't missing, and the column tests nothing new.

## Results

Measured 2026-11-29 in `uksouth`, twice: the first run had the first seven cases, and the second added `elementIn`, `elementGreaterOrEquals` and the two `exists` cases. Both runs agreed on the cases they shared.

| Case | present | empty | missing |
|---|---|---|---|
| `arrayExistsFalse` | false | false | true |
| `countEquals0` | false | true | true |
| `elementEquals` | true | true | **false** |
| `elementNotEquals` | false | true | true |
| `notElementEquals` | false | false | **true** |
| `elementIn` | true | true | **false** |
| `elementGreaterOrEquals` | true | true | true |
| `elementExistsTrue` | true | true | **false** |
| `elementExistsFalse` | false | true | true |
| `countBreaking0` | true | true | true |
| `countBreakingGt0` | false | false | false |

* **Empty array:** Azure keeps `[]` as an empty array. A `[*]` condition is true for it, as Learn says, and it matches the count of the elements that break it.
* **Missing array:** a `[*]` condition evaluates as its operator does on a missing field (ADR-0004). So `equals`, `in` and `exists true` are false, while `notEquals`, `greaterOrEquals` and `exists false` are true. A count of a missing array's elements is 0.
* So `a[*] cond` is `count(a[*] where not cond) equals 0` only when `cond`'s operator is true on a missing field. Otherwise it is `allOf[ a exists true, count(...) equals 0 ]`, which is the form the comparison now uses.