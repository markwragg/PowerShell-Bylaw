---
status: accepted
date: 2026-12-02
decision-makers: Bylaw maintainers
---

# Run azure-policy-linter over Bylaw's output in CI, as an advisory check

## Context and Problem Statement

Microsoft's [azure-policy-linter](https://github.com/Azure/azure-policy-linter) reads policy definition JSON and reports 57 rules, from how conditions are written to whether an alias is set when a resource is created. Bylaw writes the conditions, so some of those rules check Bylaw itself, and the rest check the policies it builds. How should Bylaw use it, without depending on it (#76)?

The linter is young: first published in February 2026, at 0.11.1 on NuGet, with no GitHub releases, and not accepting pull requests. It's a .NET tool targeting .NET 8. Its exit code doesn't reflect findings, so results are read from `-o results.json`. It reads policy definitions, not initiatives, resource provider modes or `source`.

## Decision Drivers

* Bylaw stays pure PowerShell: nothing the module needs at run time.
* A failure should mean something Bylaw should fix, not an opinion a policy chose against, such as a hard-coded `Deny`.
* The examples are what people copy, and the ALZ round trip is a large body of real policy, so both are worth linting.

## Considered Options

* An advisory CI job that fails only on what Bylaw is responsible for
* A CI job that fails on any finding
* No linter, with its rules reimplemented as Bylaw diagnostics only

## Decision Outcome

Chosen option: "An advisory CI job that fails only on what Bylaw is responsible for", because it catches Bylaw writing a condition badly as soon as it happens, while the opinions stay a report.

* `./build/build.ps1 -Task Lint` installs the pinned linter (0.11.1) into `out/tools` with `dotnet tool install`, unless `policylinter` is on the PATH, and runs it with `DOTNET_ROLL_FORWARD=Major`. It lints:
  * the examples' compiled policy definitions, not initiatives, deployment templates or `bylaw.json`;
  * what Bylaw builds from the converted ALZ Library (`tests/Alz/converted`), as plain JSON with `-AllowUnknownAlias`, beside the ALZ originals for comparison.
* It fails on:
  * any finding from a structural rule, `implicit-array-enumeration`, `unnecessary-quantifier-wrapper`, `nested-same-type-quantifiers-should-be-flattened` and `type-condition-first-in-allof`, since Bylaw writes those conditions;
  * an `Error` finding that isn't in `build/lint/baseline.json`, keyed by set, file, rule and JSON path, not line. `-UpdateLintBaseline` accepts the current ones.
* Everything else is reported in `out/lint/lint-report.md` and the job summary: a table per rule, with the ALZ originals beside what Bylaw builds, so a rule where Bylaw adds findings shows.
* The CI job, "Policy linter (advisory)", runs on every push and pull request, and the release doesn't wait for it.

On 2026-12-02 the ALZ originals have 601 findings and what Bylaw builds from them 600. Bylaw's output has none of the 22 structural findings the originals have (`implicit-array-enumeration` 15, `nested-same-type-quantifiers-should-be-flattened` 7), and adds findings only in `optional-field-alias` and `field-alias-unavailable-in-old-api-versions`, where its missing-field guards refer to the alias again. The baseline accepts six `Error` findings that the ALZ originals have too: five `resource-types-not-supported-by-indexed-mode` and one `resource-type-not-evaluated-by-policy`.

### Consequences

* Good, because a change that makes Bylaw write a condition the linter flags fails the pull request that makes it.
* Good, because the report shows what the linter thinks of the examples and of real policy, for diagnostics Bylaw could add (#77).
* Bad, because a new linter version can change findings: it is pinned, and upgrading it means rerunning with `-UpdateLintBaseline` and reviewing the report.
* Bad, because the job needs .NET, which only it uses.

### Confirmation

`tests/Build/PolicyLint.Tests.ps1` covers which example files are linted, each failure rule, the baseline key, and the report, without running the linter. The CI job runs the linter itself.

## Pros and Cons of the Options

### A CI job that fails on any finding

* Bad, because most findings are opinions the examples and ALZ choose deliberately, such as `hard-coded-policy-enforcement-effect` and `risky-effect-parameter-default-value`, so it would always fail.

### No linter, with its rules reimplemented as Bylaw diagnostics only

* Good, because there's no .NET in CI.
* Bad, because nothing would check that Bylaw's own output avoids the structural rules, and the rules worth reimplementing are easier to choose from a report of real findings. #77 does that, alongside this.

## More Information

* Issue #76. The examples' findings that look like real problems are #79. Diagnostics suggested by the linter's rules are #77.
* The linter's rules: [docs/Rules](https://github.com/Azure/azure-policy-linter/tree/main/docs/Rules).
