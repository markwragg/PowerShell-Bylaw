---
status: accepted
date: 2026-12-09
decision-makers: Bylaw maintainers
---

# New-BylawTest writes behaviour tests from a policy, each one checked with Test-BylawCompliance

## Context and Problem Statement

Behaviour tests (ADR-0038) check what a policy does with example resources. Writing the first file of them takes time:

* You have to know the shape of the resource, such as where an alias's value goes in its JSON.
* You have to know which values comply and which don't.
* For an AuditIfNotExists or DeployIfNotExists policy, you also need the related resource the existence condition looks for.

Twenty example policies have tests written by hand. Most of each file is the same kind of thing: a resource that complies, then one field changed at a time.

The VS Code extension's **Bylaw: Create Behaviour Test** wrote such a file, from a script that shipped with the extension. That script needed two of the module's private functions to find alias paths, and only people using VS Code could use it.

How should Bylaw help write a first file of behaviour tests, and where should that live?

## Decision Drivers

* A test that's written passes as it is. A test that claims a result the evaluator didn't give is worse than none.
* It's available from the command line and in a pipeline, as well as from the editor, the Agent Skill and other tools.
* It uses the alias paths that `Test-BylawCompliance` uses, including a project's `aliasCache`.
* It never replaces tests someone has written.

## Considered Options

* A module command, `New-BylawTest`, that writes the file and checks every case with `Test-BylawCompliance`
* The script in the VS Code extension, as it was
* A template with placeholders, and nothing worked out from the policy

## Decision Outcome

Chosen option: "a module command, `New-BylawTest`". It works on files or folders, like `Build-Bylaw`, and writes `<name>.Tests.ps1` beside each `.bylaw.ps1` file. The extension's command calls it.

For each policy, it:

* reads the field conditions in the compiled rule's `if`, with the value each one compares to;
* resolves `[parameters('x')]`, `concat` fields, `current()` in a value count and a resource group's tags;
* finds a value that makes each condition true and one that makes it false, and leaves the field out as another option;
* places each field in the resource with the alias paths;
* evaluates combinations of these with `Test-BylawCompliance`, up to 128, until one complies;
* changes one field at a time, and keeps each change that gives NonCompliant or NotApplicable as a test.

For an AuditIfNotExists or DeployIfNotExists policy, it does the same for the related resource and the existence condition.

Added on 2026-12-09: for a policy on the caller (ADR-0044), the claims and the IP address Caller compiles to are fields too, of the request rather than the resource. It writes a `New-RequestContext` function beside the resource's and gives every assertion `-RequestContext`. A test that changes the request changes a copy of it. Of the resources that comply, it starts from the first one that a single change makes violate the policy, when there is one, so that changes find violations.

Added on 2026-12-09: a policy definition's JSON file, given by its path, gets tests too, which read the file with no build; it was the same search on the same JSON. A folder still gives only its `.bylaw.ps1` files, since the JSON beside them is usually their output, and testing both would test each policy twice.

Added on 2026-12-16: for a `Modify` or `Append` policy, a violation is tested by what remediation makes of it (ADR-0069): `Should -BeRemediatedBy` when the operations fix it, a test marked TODO when they don't, and `Should -ViolatePolicy`, with the reason, when Azure would deny the request or the evaluator can't apply an operation.

Added on 2026-12-17: when the policy reads `requestContext().apiVersion`, the request has an `apiVersion` its comparisons of it take, written out or a parameter's value, in an ARM function or a value condition. They are cut-offs, taken at their word, as Bylaw doesn't keep which API versions have which properties: that would be large to keep up to date, and of little use without each version's schema. A recent version, `2023-05-01`, is used when they take it, as a deployment today would use one; otherwise, of the versions they name and the day either side of each, the one that meets the most, preferring one named, then the newest. The comment on `New-RequestContext` names the cut-offs, or says the version is a placeholder when there are none.

Only what it checked becomes a test:

* If no change gives a violation, it writes a test marked TODO, which fails until it's filled in.
* If the evaluator can't decide the policy, it writes a comment with the reason, such as a Manual effect or a resource provider mode.
* A test file that exists is left alone. `-Force` replaces it.

The template was rejected because it fits no particular policy, and a snippet already provides it. Keeping the script in the extension was rejected because it depends on the module's internals and only helps VS Code users.

### Consequences

* Good, because the first file takes seconds, and passes as it is.
* Good, because the command line, the extension and the Agent Skill share one implementation, tested with the module.
* Bad, because the values it chooses, such as `other-value`, are placeholders, and the test names describe a change rather than its meaning. The file says to rename and change them.
* Bad, because it can't find a violation that needs something it doesn't generate, such as several items in an array, or a request it can't evaluate. Those get a TODO test or a comment.

### Confirmation

`tests/Unit/Public/New-BylawTest.Tests.ps1` writes tests for every example policy and runs them with Pester in another process. Every test passes except the TODO ones, which fail.
