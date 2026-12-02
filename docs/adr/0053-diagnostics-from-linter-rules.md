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
2. **Resource-model traps**, next: the VM OS type alias set after creation (`vm-os-type-field-alias`), App Service settings changed through two resource types (`app-service-config-field-alias`), NSG rules enforced through only the parent or only the child (`nsg-security-rule-parent-only-enforcement`, `nsg-security-rule-child-only-enforcement`), and `type` compared with `like`, `match` or `contains` (`broad-type-matching-operator`).
3. **An `Information` severity**, before group 4, added 2026-12-02. It never fails a build. `Build-Bylaw` writes it to PowerShell's information stream, so it is hidden by default and shown with `-InformationAction Continue` or `$InformationPreference`. It is always in `-PassThru` results, and the diagnostic catalogue lists it. This keeps a warning meaning "look at this".
4. **Style and clarity**, last, as `Information`, each still judged on whether it is worth reporting: numeric `equals` (two rules), counts compared with `length()` (`count-less-than-array-length`, `length-function-on-array-alias`), logical functions in a value condition, `tryGet()` as a subject with an operator that coerces null, and a description that repeats the display name.

Follow-ups, each its own issue:

* #144: move the existing warnings that are really information, such as BYL3029 and BYL6012, to `Information`. That changes what users see by default, so each is reviewed and goes in the changelog, before 1.0.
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
