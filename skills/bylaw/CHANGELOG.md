# Change Log

Bylaw's Agent Skill. It has no version: Claude Code takes it from this repository's `main` branch, so each change is released when it merges, and is listed here under the date it did. The documentation site's `bylaw-skill.zip` is the skill as it was at that site version's module release.

## 2026-12-08

* The skill tells an agent to choose the effect from what the request asks for: `Modify` to configure, set or enforce a property, `DeployIfNotExists` to deploy or install a related resource, and `Audit`, `Deny` or `AuditIfNotExists` only to check or block. It used to name only `Audit` and `Deny` as an assignable effect, and in the evaluation's first full run, agents with the skill wrote two "Configure ..." built-ins as `Audit` where they fix the resource with `Modify`. With the change, all 12 of the sample's "Configure" built-ins were written with the right effect, against 9 before.
* The Modify pattern takes its effect as a parameter, `Modify, Disabled`, as built-ins do.

## 2026-12-07

* The keyword cheat sheet has `Caller`, for rules on who makes a request, with `Must -BeInRange` for `Caller IpAddress`, and `Test-Bylaw`, which returns a file's problems as objects. Both need Bylaw 0.12.0-beta or later.

## 2026-12-05

* The first version: when to use Bylaw, and the loop of writing a file, building it with `Build-Bylaw -Restricted -WarningsAsErrors` and fixing every error and warning before finishing. It loads references when it needs them: a cheat sheet of every keyword and operator, whole files for the common kinds of policy, and starting from a built-in with `ConvertTo-Bylaw`.
