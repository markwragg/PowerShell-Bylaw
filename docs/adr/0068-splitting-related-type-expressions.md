---
status: accepted
date: 2026-12-15
decision-makers: Bylaw maintainers
---

# ConvertTo-Bylaw splits a policy whose related type depends on the resource's type into a policy for each type and an initiative

## Context and Problem Statement

`AuditIfNotExists` and `DeployIfNotExists` take the related resource type written out, because the existence condition's fields resolve against it (ADR-0030). Some definitions pick the related type with an expression of the resource's own type. Community Policy's two DSC policies, "Onboard Azure VM and Arc connected machines to Azure Automation DSC" and "Deploy DSC Extension to Azure VM and Arc connected machines", cover virtual machines and Arc machines in one rule:

```json
"if": { "anyOf": [
    { "allOf": [ { "field": "type", "equals": "Microsoft.Compute/virtualMachines" }, ... ] },
    { "allOf": [ { "field": "type", "equals": "Microsoft.HybridCompute/machines" }, ... ] } ] },
"then": { "details": {
    "type": "[if(equals(tolower(field('Type')),'microsoft.compute/virtualmachines'),'Microsoft.Compute/virtualMachines/extensions','Microsoft.HybridCompute/machines/extensions')]",
    ...
```

`ConvertTo-Bylaw` reported these as BYL6002, and SPEC left them "for a later language decision" (#156). They are the only two of the gallery's 3,600 definitions that fail this way. Written by hand, each becomes one policy per type and an initiative that assigns them. Should `ConvertTo-Bylaw` do the same split itself, and how can a split be trusted when the proof (ADR-0039, ADR-0041) compares a file with its input?

## Decision Drivers

* Every file `ConvertTo-Bylaw` writes is proved, and nothing unproved is written (ADR-0039).
* The language shouldn't grow a related type that resolves at evaluation time: the existence condition's fields need one type to be checked against (ADR-0030).
* A conversion is one result, written to one file, as the gallery, the BYL6011 collision check and `-OutputPath`'s mirroring expect.
* Assigning the converted definitions should be as close as possible to assigning the original: one thing, with the same parameters.

## Considered Options

* Split into a policy for each type and an initiative that assigns them, in one file
* Split into a policy for each type, without an initiative
* A related type expression in the language, resolved per resource
* Leave it as BYL6002

## Decision Outcome

Chosen option: "Split into a policy for each type and an initiative that assigns them, in one file", because it is what a person writes by hand, each part is proved, and the result is still assigned as one thing.

### When it splits

Only a policy whose `details.type` is an expression, and only when the split can be shown to be the same rule:

* **The if admits only the types it names.** Its type conditions are `field: type` with `equals` or `in`, of types written out. Each is decided for one type at a time, and `allOf` and `anyOf` simplify around them. For any type it doesn't name, the if must be false, so the parts cover every resource the original matches. A type tested any other way, such as with `like`, or read inside `not`, a count, or a value condition, stops the split.
* **The type alone decides the related type.** The expression may read `field('type')` and use functions of their arguments only, such as `if`, `equals` and `toLower`. A parameter, another field, `resourceGroup()` or anything else stops it. It is evaluated with the evaluator's functions (ADR-0038) for each type, as written, in lower case and in upper case, since Azure gives the type in its own case: the three must agree, and give a type written out.
* **At least two types.** With one, there's nothing to split: the message says to write the type.

Anything else is BYL6002, as before, with the reason it can't be split added.

### What it writes

One file, named after the definition, with:

* A `Policy` for each type, named `<name>-<last segment of the type>`, such as `dsc-virtualmachines` and `dsc-machines`, or `<name>-<provider>-<segment>` when two types share a last segment. Its display name is the definition's with the type after it in brackets. Everything else is the definition's own: the description, metadata, parameters, effect details and deployment template. Its if is the type's condition followed by what is left of the original if for that type, and its related type is the expression's value for it.
* An `Initiative` with the definition's name, display name, description, metadata and parameters, which assigns each policy with every parameter passed through. Its members' reference IDs are the policies' suffixes.

The deployment template is kept whole, including any resources conditioned on another type and the deployment's `field('type')` parameter. Those still evaluate the same way for the one type each policy now matches, so the template doesn't need editing, and the deployment doesn't change.

### How it's proved

The file compiles to several definitions. Each is compared, by meaning, with a definition derived from the input: for a policy, the input with its name, display name, if and related type changed as above; for the initiative, the initiative built from the input's properties. The derivation itself is what the proof can't check, so it is kept to the rules above, under which each derived if is the original if with the resource's type known.

An EPAC initiative names its members by `policyDefinitionName`. A plain JSON initiative needs their IDs, which `Build-Bylaw` gives members from the build only with a definition scope (ADR-0035). So the proof builds it with a stand-in token scope, `{definitionScope}`, and the file needs the user's real scope to build.

### Diagnostics

* BYL6018, a warning: the definition was split, naming each policy and its type, and the initiative. Assign the initiative in place of the policy, and remove the policy's assignments: remediation tasks and compliance history don't carry over. In plain JSON, it also says to set a definition scope.
* BYL6002: a related type that is an expression and can't be split, with the reason.

### Consequences

* Good, because the two DSC policies convert, and each part is proved.
* Good, because the result is one file and one result, so the gallery, the collision check and `-OutputPath` don't change.
* Good, because the language doesn't change: each part uses `AuditIfNotExists` or `DeployIfNotExists` as they are.
* Bad, because the definitions have new names, and an initiative in place of a policy. A deployed policy's assignments, exemptions and remediation tasks don't carry over, so BYL6018 is a warning, not information.
* Bad, because the split itself is argued here, not proved by comparison. Its rules are narrow so the argument is simple: decide the type conditions, keep everything else as written.
* Neutral, because the deployment template is written once for each policy, identical in all.

### Confirmation

`tests/Unit/Public/ConvertTo-Bylaw.Tests.ps1`, context "a related type picked by the resource's type (ADR-0068)": the DSC shape in plain JSON and EPAC, with a condition beside the branches, the file built with a definition scope, and each reason a split is refused. The gallery converts both Community Policy DSC policies.

## Pros and Cons of the Options

### Split into a policy for each type, without an initiative

* Good, because everything written is compared with something derived from the input, with no initiative built from scratch.
* Bad, because one assignment becomes several, each needing the same parameters.

### A related type expression in the language, resolved per resource

* Good, because the definition would convert as one policy, with its name.
* Bad, because the existence condition's fields couldn't be checked against one type (ADR-0030), and Bylaw would have to say which types an expression can give.
* Bad, because it's a language feature for two definitions.

### Leave it as BYL6002

* Good, because nothing changes.
* Bad, because users have to work out the split by hand, as the gallery's page for these two policies shows.
