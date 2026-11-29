---
status: accepted
date: 2026-11-29
decision-makers: Bylaw maintainers
---

# ConvertTo-Bylaw rewrites negated conditions, rather than the language gaining a Not group

## Context and Problem Statement

Milestone 7 aims to need `Condition` (ADR-0040) less when converting the Azure Landing Zones Library (ALZ, ADR-0042). With the full alias snapshot, ALZ needs it for 27 conditions in 11 policy definitions (2026-11-29). 18 of them use `not`, so the roadmap proposed a `Not { }` group, or `-Not` on `AnyOf` and `AllOf`. How should Bylaw handle them?

Looking at the 18, none is a `not` around a group. Each wraps one condition, and they fall into three kinds:

| Kind | Count | Example | Already expressible as |
|---|---|---|---|
| A plain field | 3 | `not(keySource equals 'Microsoft.Keyvault')` | the complementary operator, `keySource notEquals 'Microsoft.Keyvault'`, which `ConvertTo-Bylaw` already writes |
| A `[*]` field outside a count | 12, 5 of them inside another count's `where` | `not(destinationPortRanges[*] notEquals '*')` | `Count destinationPortRanges[*] -Where { Element \| Must -Be '*' } \| Must -BeGreaterThan 0` |
| A value count | 3 | `not(count(mandatoryTags where ...) equals length(...))` | `Count -Value ... \| Must -Not -Be ...`, once `Current` works in `-Where` (a separate Milestone 7 item) |

* **Plain fields.** Azure's operators come in complementary pairs, `equals`/`notEquals`, `in`/`notIn`, `contains`/`notContains`, `like`/`notLike`, `match`/`notMatch`, `containsKey`/`notContainsKey`, and `exists: true`/`exists: false`, and on a single value each pair is exact, including for a missing field (one of the two is true; ADR-0004's truth table). So `not(f op v)` is `f notOp v`.
* **`[*]` fields.** A condition on `a[*]` outside a count means "every element satisfies it", and is true for an empty array ([Learn: referencing the array members collection](https://learn.microsoft.com/azure/governance/policy/how-to/author-policies-for-arrays#referencing-the-array-members-collection); ADR-0002, ADR-0008 rule 6). So `not(a[*] cond)` means "some element breaks it", which is a count: `count(a[*] where not cond) greater 0`. For an empty array both are false. On a missing array, a `[*]` condition evaluates as its operator does on a missing field (measured 2026-11-29, ADR-0041), so when that is false, as for `equals` or `in`, the `not` holds there, and the count needs the array missing as an alternative: `anyOf[ a exists false, count(...) greater 0 ]`. It is not `a[*] notCond`: for `["a", "b"]`, `a[*] equals 'a'` and `a[*] notEquals 'a'` are both false.

The language can already write the first two kinds: `Must -Not` and the operators, `AnyOf`/`AllOf` with De Morgan, and `Count ... -Where`. `ConvertTo-Bylaw` just doesn't rewrite a `not` into those forms, so it falls back to `Condition`.

One more finding. The semantic comparison that proves conversions (ADR-0041) turns every negated operator into `not(positive)`. For a `[*]` field that is wrong, for the reason above, so it could call two different definitions equivalent. `ConvertTo-Bylaw` never writes a `[*]` field outside a count today, which is likely why no proof has gone wrong, but the rewrite for the second kind depends on the comparison getting exactly this right.

## Decision Drivers

* Fewer `Condition`s in converted policies, each conversion still proven equivalent.
* The language stays small: no keyword without a case that needs it.
* The proof must be sound for `[*]` fields before a rewrite relies on it.

## Considered Options

* Rewrite negated conditions in `ConvertTo-Bylaw`, and fix the comparison for `[*]` fields
* Add a `Not { }` group to the language
* Both

## Decision Outcome

Chosen option: "Rewrite negated conditions in `ConvertTo-Bylaw`, and fix the comparison for `[*]` fields", accepted 2026-11-29. ALZ has no case a `Not` group would serve that the language can't already write, so it waits for one.

In order, as separate pull requests:

1. **Fix the comparison** (ADR-0041). A field condition on a `[*]` path outside a count becomes a quantified form, "no element breaks it": the same normal form as `count(a[*] where not cond) equals 0`, so `a[*] notEquals v` is no longer taken as `not(a[*] equals v)`, and the two count forms compare equal. Tests: `a[*] notEquals v` and `not(a[*] equals v)` are different; `not(a[*] notEquals v)` and `count(a[*] where a[*] equals v) greater 0` are equivalent; the same inside a count's `where`. Done (ADR-0041, step 6).
2. **Plain fields.** `ConvertTo-Bylaw` pushes a `not` around a single field condition into the complementary operator, then writes it as usual, for the equality operators and `exists`, whose complements the comparison folds; a `not` around an ordering operator stays `Condition`. Done: 3 of the 18.
3. **`[*]` fields at the top level.** `not(a[*] cond)` becomes `Count a[*] -Where { <cond on the element, inverted> } | Must -BeGreaterThan 0`. A path with a property after `[*]`, such as `a[*].b`, uses `Field b` in `-Where`; one that ends in `[*]` uses `Element`. Only when the snapshot has the array, so the language can count it; otherwise the `not` is kept, for `Condition`. As a violation, the count is written as `Each` when its `-Where` is the language's own, as `ConvertTo-Bylaw` writes any such count. Done: 7 more.
4. **`[*]` fields inside a count's `where`** need a `Count` inside `-Where`, an array inside an array element: the separate Milestone 7 item for nested arrays. 5 of the 18 wait for it. The language already has nested counts, so this is the same rewrite at every level, proposed in ADR-0046.

After steps 1 to 3, ALZ's `Condition` count should fall from 27 to 17, and `Deny-MgmtPorts-From-Internet` from 10 to 5. After step 2 it was 24, in 9 policy definitions, and after step 3 it is 17, in 8. The 3 value counts wait for `Current` in `-Where`.

### Consequences

* Good, because the conversions use the language people already write, and stay proven.
* Good, because the comparison becomes sound for `[*]` fields, which matters whatever the decompiler does.
* Neutral, because an author who thinks in `not` writes `Must -Not`, or De Morgan with `AnyOf` and `AllOf`, as today.
* Bad, because a `not` around a whole group, if a definition has one, still needs `Condition` until a case justifies the keyword.

### Confirmation

Unit tests for the comparison's `[*]` forms, the decompiler's two rewrites, and the ALZ baseline recording the improvement (ADR-0042).

## Pros and Cons of the Options

### Add a `Not { }` group to the language

* Good, because it reads as written for a `not` around a group.
* Bad, because none of ALZ's 18 is a `not` around a group, so it removes none of them as written: each would still need the rewrites above to be idiomatic.
* Bad, because it adds a second way to say what `Must -Not` and De Morgan already say, with its own missing-field rules to define and test.

### Both

* Good, because it covers a future `not` around a group.
* Bad, because it builds the keyword before anything needs it.

## More Information

* [Author policies for array properties](https://learn.microsoft.com/azure/governance/policy/how-to/author-policies-for-arrays): a `[*]` field condition outside a count, and `count`.
* ADR-0002 (desired state and `[*]` outside `Each`), ADR-0004 (missing fields), ADR-0032 (Count), ADR-0039 (ConvertTo-Bylaw), ADR-0040 (Condition), ADR-0041 (semantic comparison), ADR-0042 (ALZ coverage).
