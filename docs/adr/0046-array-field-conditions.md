---
status: proposed
date: 2026-11-29
decision-makers: Bylaw maintainers
---

# ConvertTo-Bylaw writes every `[*]` field condition as a count, and the language keeps rejecting them outside Each and Count

## Context and Problem Statement

Milestone 7 lists "`[*]` fields inside a count's `-Where`, for arrays inside array elements" as a gap, and ADR-0045 left its step 4 to it. Converting the Azure Landing Zones Library (ALZ, ADR-0042) still needs `Condition` (ADR-0040) for 17 conditions in 8 policy definitions (2026-11-29). 8 of the 17 are a condition on a `[*]` field that no enclosing count iterates:

| Where | Count | Example |
|---|---|---|
| In a count's `where`, under a second array | 5, all in `Deny-MgmtPorts-From-Internet` | `not(securityRules[*].destinationPortRanges[*] notEquals '*')` inside `count(securityRules[*] where ...)` |
| The same, without `not` | 2, in `Deploy-Private-DNS-Generic` | `privateLinkServiceConnections[*].groupIds[*] equals groupId` inside `count(privateLinkServiceConnections[*] where ...)` |
| At the top level, without `not` | 1, in `Deny-Storage-ResourceAccessRulesTenantId` | `networkAcls.resourceAccessRules[*].tenantId notEquals [subscription().tenantId]` |

The heading suggests the language can't handle an array inside an array element, but it can. `Count` nests inside `-Where`, and `Each` and `Count` nest inside `Each`, with paths relative to the element (ADR-0032). BYL2005's fix already says "nest one Each or Count per level". The converted `Deny-MgmtPorts-From-Internet` already has `Count 'destinationPortRanges[*]' -Where { ... }` inside the `-Where` of a count over `securityRules[*]`.

What the 8 have in common is a bare `[*]` field condition. Outside a count that iterates the array, such a condition means "every element satisfies it", and it is true for an empty array ([Learn: referencing the array members collection](https://learn.microsoft.com/azure/governance/policy/how-to/author-policies-for-arrays#referencing-the-array-members-collection)). On a missing array, it evaluates as its operator does on a missing field (measured 2026-11-29, [build/verify-array-fields](../../build/verify-array-fields/README.md)): `notEquals` is true there, but `equals` is false. A count of a missing array's elements is 0. So `a[*] cond` is the same as `count(a[*] where <the complement of cond>) equals 0` when `cond`'s operator is true on a missing field. When it is false there, the array must also exist. `not(a[*] cond)` is the negation of either form (ADR-0045). The comparison proves all of these forms equivalent (ADR-0041, step 6).

The language rejects a bare `[*]` field everywhere, including in `When` and `-Where`, where nothing is inverted (BYL2005). `ConvertTo-Bylaw` only rewrites a bare `[*]` field when it has a `not` around it, is outside any count, and has a single array level (ADR-0045 step 3). So the question is: should the decompiler write these conditions as counts, or should the language accept them where it doesn't invert them?

## Decision Drivers

* Fewer `Condition`s in converted policies, each conversion still proven equivalent.
* The language stays small: no keyword or rule without a case that needs it.
* A file says what it means. "Every element, and true when there are none" is easy to misread as "some element". Authors often write `groupIds[*] equals x` when they mean "contains x".
* A statement means the same wherever it is written: moving it between `When`, `Require` and `-Where` shouldn't change whether it compiles.

## Considered Options

* `ConvertTo-Bylaw` writes every `[*]` field condition as a count; the language is unchanged
* The language accepts `[*]` fields in `When` and `-Where`, emitted as written
* The language accepts `Each` inside `-Where`, as `count(...) equals 0`

## Decision Outcome

Proposed option: "`ConvertTo-Bylaw` writes every `[*]` field condition as a count; the language is unchanged", to be revisited and accepted before work starts. ADR-0032 already gives the language every form these conditions need. What is missing is the rewrite.

### The rewrite

ADR-0045's rewrite of `not` around a `[*]` field is generalised:

* A field condition is rewritten when its path has a `[*]` beyond the arrays enclosing counts iterate, with or without a `not`. Let `a[*]` be the path up to the first such `[*]`, and `c'` the complement of the condition, the same field with the complementary operator, as in ADR-0045 step 2:
  * `a[*] ... cond` becomes `count(a[*] where c') equals 0`.
  * `not(a[*] ... cond)` becomes `count(a[*] where c') greater 0`.
  * When `cond`'s operator is false on a missing field, such as `equals`, `in`, `like`, `contains` or `exists: true`, the rewrite also says whether the array `a` exists, as Azure does for a missing array (ADR-0041 step 6). `a[*] ... cond` becomes `allOf[ a exists true, count(...) equals 0 ]`, and `not(a[*] ... cond)` becomes `anyOf[ a exists false, count(...) greater 0 ]`, as ADR-0045's step 3 already writes. For `notEquals`, `notIn` and the others that are true on a missing field, the count alone is exact, since it is 0 for a missing array.
* The new count iterates `a[*]`, so inside its `where`, `c'` is rewritten again if its path has another `[*]`. That gives one count per array level, at the top level or inside another count's `where`.
* As in ADR-0045, only the equality operators and `exists` are rewritten, since the comparison folds their complements. The rewrite applies only when the snapshot has every array the rewrite counts, and the array itself where the guard tests it, so the language can name them. Otherwise the input is kept, for `Condition`, as written.
* The result is written by the decompiler's existing forms. In a `Require`, a violation count is written as `Each` when its `where` is the language's own. Elsewhere it is written as `Count ... -Where { } | Must`, beside `Field a | Must -Exist` when there is a guard. A path ending in `[*]` uses `Element`, and one with a property after it uses `Field`. For example, the Private DNS condition is an `equals`, so it is guarded:

```powershell
Count 'privateLinkServiceConnections[*]' -Where {
    Field privateLinkServiceId | Must -ContainText (Param ResourceType)
    Field groupIds | Must -Exist
    Count 'groupIds[*]' -Where {
        Element | Must -Not -Be (Param GroupId)
    } | Must -Be 0
} | Must -BeLessThan 1
```

### Related fix

BYL2005's suggested fix names the field after the array, so for a path ending in `[*]` it prints `Field  | Must`. It should print `Element | Must`.

### Expected result

All 8 conditions convert. The 2 in `Deploy-Private-DNS-Generic` use `equals`, so they are guarded. The other 6 use `notEquals` or `notIn`, so they are not. This leaves 9 `Condition`s in 5 policy definitions. Of the 9:

* 3 need `Current` in a value count's `-Where` (Milestone 7).
* 4 are `anyOf[ exists: false, notEquals ]`, a guard Bylaw never writes, since `notEquals` is already true on a missing field.
* 1 is `allOf[ exists: true, less ]`, a guard Bylaw never writes either, since `less` is already false on a missing field.
* 1 compares a string that looks like an expression, `current(...)` without brackets, which Azure reads as text.

### Consequences

* Good, because the language is unchanged, and ALZ's array conditions convert to forms authors already write.
* Good, because a converted file says what "every element" means, as a count of the elements that break it, with the array required to exist where Azure requires it. So the empty and missing cases are visible rather than implied.
* Neutral, because the rewrite is ADR-0045's, applied at every level instead of once.
* Bad, because a converted `[*]` condition is longer than the input, especially when nested.

### Confirmation

* Unit tests:
  * the rewrite with and without `not`, at the top level, in a count's `where`, and under two arrays at the top level;
  * the guard: present for an operator that is false on a missing field, and absent for one that is true there;
  * a field the snapshot lacks, which stays `Condition` as written;
  * the BYL2005 message for a path ending in `[*]`.
* The ALZ baseline records the improvement (ADR-0042).

## Pros and Cons of the Options

### `ConvertTo-Bylaw` writes every `[*]` field condition as a count

* Good, because it needs no language change, and the comparison already proves it.
* Good, because the result is explicit about empty arrays.
* Bad, because the written form is longer than the input.

### The language accepts `[*]` fields in `When` and `-Where`, emitted as written

* Good, because the conversion is literal and short.
* Bad, because the same statement would compile in `When` and fail in `Require`, which breaks the rule that a statement means the same wherever it is.
* Bad, because the implicit "every element, true when empty" is the meaning authors most often get wrong, and Bylaw would no longer catch it.

### The language accepts `Each` inside `-Where`

* Good, because `Each` reads well for "every element".
* Bad, because `Each` is a requirement, inverted and guarded, while `-Where` is written as is. ADR-0032 keeps them apart for that reason, and `Count ... | Must -Be 0` already says it.
* Bad, because it covers only the forms without `not`.

## More Information

* [Author policies for array properties](https://learn.microsoft.com/azure/governance/policy/how-to/author-policies-for-arrays): [`[*]` field conditions outside a count](https://learn.microsoft.com/azure/governance/policy/how-to/author-policies-for-arrays#referencing-the-array-members-collection), and [field count expressions](https://learn.microsoft.com/azure/governance/policy/how-to/author-policies-for-arrays#field-count-expressions).
* [Policy rule: count](https://learn.microsoft.com/azure/governance/policy/concepts/definition-structure-policy-rule#count): nested counts, and [the current function](https://learn.microsoft.com/azure/governance/policy/concepts/definition-structure-policy-rule#the-current-function).
* ADR-0032 (Count, nested counts, BYL2005), ADR-0040 (Condition), ADR-0041 (semantic comparison, step 6), ADR-0042 (ALZ coverage), ADR-0045 (negated conditions; this is its step 4).
