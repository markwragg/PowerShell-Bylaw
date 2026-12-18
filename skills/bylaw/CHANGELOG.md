# Change Log

Bylaw's Agent Skill. It has no version: Claude Code takes it from this repository's `main` branch, so each change is released when it merges, and is listed here under the date it did. The documentation site's `bylaw-skill.zip` is the skill as it was at that site version's module release.

## 2026-12-18

* The keyword cheat sheet gives `Modify -ConflictEffect` as `Audit` or `Deny`: Azure refuses a definition with `Disabled`, and Bylaw now reports it as BYL1029.

## 2026-12-13

* The keyword cheat sheet lists `-Format Bicep`, in Bylaw 1.2.0.

## 2026-12-11

* For a policy with no test file in a project that keeps tests, the skill has an agent start from `New-BylawTest`, in Bylaw 1.1.0, and then rename the tests, add the cases the request names and fill in or remove each `TODO`. `references/testing.md` says what it writes and what's left to do, and the keyword cheat sheet lists it. With an earlier Bylaw, the agent writes the tests by hand, as before.
* `references/testing.md` covers `-RequestContext`, in Bylaw 1.1.0, for a policy with `Caller`: the request's claims and IP address, with an example, and a `Caller` condition without it as a cause of `Inconclusive`.

## 2026-12-09

* Bylaw 1.0.0 is a stable release, so the skill installs it with `Install-PSResource -Name Bylaw`, without `-Prerelease`. `Test-BylawCompliance`, which the skill uses to check a policy's behaviour, is in 1.0.0.

## 2026-12-08

* After a clean build, the skill has an agent check that the policy does what was asked. It evaluates an example resource that should comply and one that shouldn't, for each `Require`, with `Test-BylawCompliance`, and fixes the policy when a result is wrong. A new reference, `references/testing.md`, covers:
  * what an example resource looks like;
  * the edge cases to try;
  * what each result means, and what to do about an `Inconclusive` one;
  * `-Parameters` and `-Related`;
  * Pester tests for a project that keeps `*.Tests.ps1` files beside its policies.

  `Test-BylawCompliance` is in the Bylaw releases after 0.12.0-beta. With an earlier Bylaw, the agent skips the check and says so.
* The skill tells an agent to choose the effect from what the request asks for: `Modify` to configure, set or enforce a property, `DeployIfNotExists` to deploy or install a related resource, and `Audit`, `Deny` or `AuditIfNotExists` only to check or block. It used to name only `Audit` and `Deny` as an assignable effect, and in the evaluation's first full run, agents with the skill wrote two "Configure ..." built-ins as `Audit` where they fix the resource with `Modify`. With the change, all 12 of the sample's "Configure" built-ins were written with the right effect, against 9 before.
* The Modify pattern takes its effect as a parameter, `Modify, Disabled`, as built-ins do.

## 2026-12-07

* The keyword cheat sheet has `Caller`, for rules on who makes a request, with `Must -BeInRange` for `Caller IpAddress`, and `Test-Bylaw`, which returns a file's problems as objects. Both need Bylaw 0.12.0-beta or later.

## 2026-12-05

* The first version: when to use Bylaw, and the loop of writing a file, building it with `Build-Bylaw -Restricted -WarningsAsErrors` and fixing every error and warning before finishing. It loads references when it needs them: a cheat sheet of every keyword and operator, whole files for the common kinds of policy, and starting from a built-in with `ConvertTo-Bylaw`.
