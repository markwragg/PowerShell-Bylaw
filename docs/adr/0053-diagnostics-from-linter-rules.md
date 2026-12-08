---
status: accepted
date: 2026-12-02
decision-makers: Bylaw maintainers
---

# Diagnostics suggested by azure-policy-linter's rules

## Context and Problem Statement

azure-policy-linter (ADR-0052) has about a dozen rules that Bylaw could check at build time, with the source line and the policy's own context (#77). Which should become BYL diagnostics, at what severity, and in what order?

## Decision Drivers

* An error is for what Azure rejects. A definition Azure accepts, but that behaves badly, gets a warning (as BYL3012 and BYL3076 became, #116).
* A warning should point at the line that causes it, which the linter, reading the compiled JSON, can't.
* The worst outcome comes first: an expression that fails evaluation denies the request, so it blocks requests the policy never meant to.
* Bylaw has two severities, Error and Warning, and 35 warnings already. Some say "this is probably wrong", such as BYL3074, and some "this is fine, but you should know", such as BYL3029. Adding the linter's Informational rules as warnings would print more of the second kind on every build of a policy that works, and teach people to skim past warnings, including the ones that matter.

## Considered Options

* Three groups, in order of harm, each its own change
* All the rules at once
* Leave them to the linter in CI

## Decision Outcome

Chosen option: "Three groups, in order of harm, each its own change", because each group is reviewable on its own, and the most harmful is first. Amended 2026-12-02: an `Information` severity comes before the third group, so its rules don't add warnings.

1. **Expressions that fail evaluation**, done 2026-12-02. Learn: "If the result of a template function is an error, policy evaluation fails. A failed evaluation is an implicit deny." Warnings:
   * BYL3140: `substring()` of a value that isn't a literal, unless an `if()` whose test uses `length()` is around it (`unguarded-substring-function`).
   * BYL3141: a compared value that is only `tryGet()`, which is null when the property is missing (`unguarded-tryget-operator-value`).
   * BYL3142: a claim of `requestContext().identity` read directly, as `.appid` or `['...']`, rather than with `tryGet()` (`unguarded-request-context-identity-access`).
2. **Resource-model traps**, done 2026-12-02: a policy that looks right but doesn't apply to some requests. Warnings:
   * BYL3143: the VM OS type alias, which Azure sets only after the VM is created, tested by an effect that acts on the request: Audit, Deny, Append or Modify (`vm-os-type-field-alias`).
   * BYL3144: an App Service `siteConfig` setting in `Require` without `-IfPresent`, which Azure can return as null, so a missing value would be a violation (`app-service-config-field-alias`).
   * BYL3145: NSG security rules checked through the security group, or as their own resource, and not the other way (`nsg-security-rule-parent-only-enforcement`, `nsg-security-rule-child-only-enforcement`).
   * BYL3146: an App Service setting checked through `siteConfig` or `sites/config`, and not the other way (`app-service-config-field-alias`).

   A Bylaw policy has one resource type, so the fix for BYL3145 and BYL3146 is a second policy. They are checked across the build, once every file has compiled, so a policy whose partner is in another file isn't reported. The linter reads one definition at a time, so it reports both halves of a correct pair: the examples' fixed NSG policies are such a pair. A policy on more than one type that checks both ways, as ALZ's `Deny-MgmtPorts-From-Internet` does, isn't reported, and nor is a count of the rules alone, as in ALZ's `Modify-NSG`, which is about the group. On the ALZ Library, the one warning is BYL3146 for `Append-AppService-latestTLS`, which the linter reports too.

   Moved to group 4: `type` compared with `like`, `match` or `contains` (`broad-type-matching-operator`). `Resource *` with a pattern on `type` is often deliberate, the linter leaves the rule out of its default set, and without suppression (#143) a warning would stay.
3. **An `Information` severity**, before group 4, done 2026-12-02. It never fails a build. `Build-Bylaw` writes it to PowerShell's information stream, so it is hidden by default and shown with `-InformationAction Continue` or `$InformationPreference`. It is always in `-PassThru` results, as `Information` beside `Warnings`, and the diagnostic catalogue lists it. The summary line counts it, and, when it is hidden, says that `-InformationAction Continue` shows it. `ConvertTo-Bylaw`'s BYL6009 repeats a converted file's warnings only. This keeps a warning meaning "look at this".
4. **Style and clarity**, last, as `Information`, each still judged on whether it is worth reporting. Done 2026-12-02. None of these patterns, but `if()` in a value condition, is in the ALZ Library or the examples, so they matter for policies written by hand:
   * BYL3150: a description that repeats the display name, ignoring case and surrounding spaces, as the linter compares them (`description-duplicates-display-name`). Three ALZ definitions have one.
   * BYL3151: `type` compared with `like`, `match` or `contains`, or their negations (`broad-type-matching-operator`).
   * BYL3152: `and()`, `or()` or `not()` at the top of a value condition (`logical-functions-in-value-conditions`). `if()` isn't reported: it is how an expression avoids a failed evaluation, which BYL3140 suggests, and it is the 9 uses in ALZ.
   * BYL3153: `length()` of an array alias, as a value condition or as what a count of the same array is compared with (`length-function-on-array-alias`, `count-less-than-array-length`).
   * Left out, as not worth reporting even as `Information`: numeric `equals` (`numeric-field-or-value-in-equality-operator`, `numeric-parameter-in-equality-operator`), since comparing numbers as text is almost always what's meant; and `tryGet()` as a subject with an operator that treats null as an empty string (`tryget-use-with-null-coercing-operator`), since that is the usual way to read a caller's claims (ADR-0044).

5. **Alias data types**, added on 2026-12-08 (#78). These are warnings, since the definitions are accepted but probably wrong. They use the type the alias snapshot keeps for each alias that Azure gives a type for, 1,375 of about 79,000, so an alias without one isn't checked:
   * BYL3175: an ordering operator on a field that is a Boolean, an Array or an Object (`ordering-operator-on-incompatible-field-type`). The linter also reports text. Bylaw doesn't, because Azure orders text ordinally (measured for ADR-0004), and the ALZ Library's TLS version policies, 8 of them, compare a String alias with `less` on purpose.
   * BYL3176: `equals`, `in`, `like`, `match` or `matchInsensitively`, or their negations, on a field that is an Array or an Object, which compares the whole value (`array-compared-as-scalar`, `object-compared-as-scalar`). `contains` is left out, since it also looks in a list. The type of an alias that ends in `[*]` is its elements', so an element is checked inside `Each`.

   Neither is in the ALZ Library or the examples.

Follow-ups, each its own issue:

* #144, done 2026-12-02: move the existing warnings that are really information to `Information`. Each was reviewed on whether, when the policy is as intended, its author would want to see it on every build. Moved: BYL3091 (`AuditIfNotExists` on the resource itself), BYL3096 (`AuditIfNotExists -Role`), BYL3114 (a definition group with no members), BYL4009 and BYL4010 (what EPAC's schema leaves out, which EPAC deploys). Kept as warnings: BYL3029 (an unused parameter, which an assignment can set to no effect) and BYL3041 (no `Require`, usually a missing one); and the BYL6xxx conversion warnings, which show once per conversion, and some of which, BYL6008, BYL6010 and BYL6012, change a deployed definition's identity or behaviour.
* #143: let a project suppress a diagnostic it has accepted. `Information` keeps "nice to know" out of the way. Suppression is for a warning someone has judged and accepted, which otherwise prints on every build.

Left out: `request-context-identity-is-enforcement-only`, that a policy using the caller's identity has no compliance data. Whether every such policy should warn, or it should only be documented, is an open question in ADR-0044, the caller identity design, and is decided there.

For group 1, Bylaw reads the expressions with a small parser (`ConvertFrom-BylawArmExpression`) of calls, literals, and member and index access. It gives up on anything else, so a check never reports what it can't read. The checks run on the compiled rule, after inversion, so they see `Arm` values, `Condition` statements (whose `[...]` strings Azure evaluates too), the existence condition, and Modify and Append operations. Each is reported once per expression and line, though inversion can copy an expression into a guard.

### Consequences

* Good, because a policy that would deny requests by accident warns at build time, at its line.
* Good, because none of group 1 fires on the examples or the ALZ Library, as the linter finds none there either.
* Bad, because the parser is a second reader of ARM expressions, beside the ones that find parameters and fields in them. It is kept small, and gives up rather than guesses.
* Bad, because `Information` is a third severity for everything that reports diagnostics to handle: the host output, `ConvertTo-Bylaw`'s BYL6009, the gallery and the catalogue.

### Confirmation

`tests/Unit/Compiler/ExpressionValidation.Tests.ps1` covers the parser, each warning and the cases that stay quiet: a guarded `substring()`, a literal, `tryGet()` as a subject or with `coalesce()`, and `tryGet(requestContext().identity, ...)`.

## Pros and Cons of the Options

### All the rules at once

* Bad, because it is one large change mixing errors in evaluation with matters of style, which are judged differently.

### Leave them to the linter in CI

* Good, because there's nothing to build.
* Bad, because the linter runs only in Bylaw's own CI, on its examples and ALZ. Bylaw's users get its checks only through Build-Bylaw.

## More Information

* Issue #77. The linter's rules: [docs/Rules](https://github.com/Azure/azure-policy-linter/tree/main/docs/Rules).
