---
status: accepted
date: 2026-11-28
decision-makers: Bylaw maintainers
---

# ConvertTo-Bylaw turns policy JSON into Bylaw files that compile back to the same rule

## Context and Problem Statement

Teams adopting Bylaw already have policy definitions as JSON: their own, EPAC's, the Azure Landing Zones Library's, or exported from Azure. Rewriting them by hand is slow, and easy to get subtly wrong, which is the problem Bylaw exists to solve. A decompiler, `ConvertTo-Bylaw`, was planned from the start (ADR-0005, ADR-0006), and the IR already keeps `Not` and generic groups for it.

Decompiling isn't the reverse of a single step. An `if` condition finds violations, while Bylaw describes compliance, split into `When` and `Require`. Compiling also adds missing-field guards (ADR-0004), generates effect parameters (ADR-0017) and resolves short alias names (ADR-0008). Hand-written JSON follows none of Bylaw's patterns. How does `ConvertTo-Bylaw` produce a readable `.bylaw.ps1` file, and how does it know the file is right?

## Decision Drivers

* **Correct first:** a converted file compiles to a rule with the same meaning as the input. A readable file that means something else is worse than none.
* **Readable second:** the output looks like what a person would write: short field names, `Require` blocks that say what they require, and an effect parameter only when the input had a real one.
* **Honest:** what can't be converted is reported, per definition, never silently dropped or approximated.
* Works on any policy JSON, not only Bylaw's own output.

## Considered Options

* Convert, then prove the result by compiling it and comparing
* Convert with fixed patterns, without checking
* Convert everything to raw conditions

## Decision Outcome

Chosen option: "Convert, then prove the result by compiling it and comparing".

### The command

The command is `ConvertTo-Bylaw`: it reads as "convert this JSON to Bylaw", and carries Bylaw's name like the other commands, so it is unlikely to clash with another module's. The spec's earlier name was `ConvertFrom-PolicyJson`.

```powershell
ConvertTo-Bylaw -Path ./Definitions -OutputPath ./policies
Get-AzPolicyDefinition -Custom | ConvertTo-Bylaw -OutputPath ./policies
```

* **Input:** `-Path` takes files and folders of policy and policy set definitions in the EPAC format, plain `{ name, properties }` JSON, or a bare `properties` object, and objects from `Get-AzPolicyDefinition` and `Get-AzPolicySetDefinition` on the pipeline. Built-in definitions can be converted too.
* **Output:** one `.bylaw.ps1` file per definition, named after it, mirroring the input folders. A DeployIfNotExists template is written beside it, in `templates/<name>.json`, and referenced with `-TemplateFile` (ADR-0031). `-PassThru` returns, per definition: name, source, the script text, a status, and diagnostics. Without `-OutputPath`, nothing is written.
* **Status:** `Converted` (the file uses only the language), `EscapeHatch` (it uses raw conditions for some parts, ADR-0040), or `Failed` (nothing was written, and the diagnostics say why). Diagnostics are a new range, BYL6xxx, in the catalogue (ADR-0037). Since 2026-11-29, the warnings a converted file compiles with are reported too, as BYL6009 with the warning's own code and line, so they show at conversion rather than at the first build. Unknown-alias warnings are left out, since BYL6007 covers them.
* **A parameter key Azure doesn't have.** A definition whose parameter has a key other than `type`, `metadata`, `defaultValue`, `allowedValues` and `schema`, such as an ARM template's `minValue` and `maxValue`, fails with BYL6014, naming the parameter and the keys, and nothing is written. Added 2026-12-02 (#103): three Community Policy soft delete definitions have `minValue` and `maxValue` on a parameter, two of them a `String`, reported upstream as [Azure/Community-Policy#560](https://github.com/Azure/Community-Policy/issues/560). They were dropped, so the proof failed with BYL6004, which looked like a bug. A sandbox run showed that Azure rejects any such key in every API version up to 2026-07-01 (`InvalidRequestContent`: "Could not find member 'minValue' on object of type 'PolicyParameterDefinition'"), so there is nothing to keep or check. Like BYL6013, it says the definition is the problem, not the conversion, and the gallery shows such a definition as one Azure rejects.
* Existing files are never overwritten unless `-Force` is given.

### A rule on its own

Accepted 2026-12-03.

Someone who knows Azure Policy will often want to see what one rule looks like in Bylaw, without wrapping it in a definition first:

```powershell
'{ "if": { "allOf": [ { "value": "[resourceGroup().name]", "like": "*netrg" }, { "field": "type", "notLike": "Microsoft.Network/*" } ] }, "then": { "effect": "deny" } }' | ConvertTo-Bylaw
```

Until now this fails with BYL6001, because a bare `{ if, then }` is only part of a definition. Instead, `ConvertTo-Bylaw` converts it to the part of a Bylaw file that a rule is: the `Resource` block and the effect. For the rule above, that is what the decompiler writes today for the same rule in a full definition:

```powershell
Resource * {

    When {
        Arm '[resourceGroup().name]' | Must -BeLike '*netrg'
    }

    Require 'type is like Microsoft.Network/*' {
        Field type | Must -BeLike 'Microsoft.Network/*'
    }
}

Effect Deny
```

* **Which inputs.** A bare policy rule, `{ if, then }`, given directly: as text or an object on the pipeline, or a file named in `-Path`. One found by a search, in a folder or piped from `Get-ChildItem`, is still skipped, as Community Policy's `azurepolicy.rules.json` is, since the full definition beside it converts. Other parts of a definition, such as a parameters map or an initiative's members, are still BYL6001: they have no rule to show.
* **What it writes.** The `Resource` block, with its `When` and `Require` blocks, and the effect statement, as they would appear inside `Policy`. Nothing that isn't in the input is written: no name, display name, mode, or `Parameter` statements. A parameter the rule uses is written as `Param <Name>`, as in a full definition, and `[parameters('effect')]` as `Effect (Param Effect)`.
* **The proof.** The rule is still proved, so the snippet is known to be right. `ConvertTo-Bylaw` wraps it in a definition with stand-ins: the file's name, or `rule` for piped input, as the name and display name, `Mode = 'All'`, and a declaration for each parameter the rule uses, typed from how it's used (`Array` with `in`, `notIn` or as a count's value, otherwise `String`). Building it settled three details. The parameter used as the effect allows the effects its details allow, as the compiler requires (BYL3032, BYL3062, BYL3072): `Audit`, `Deny` and `Disabled` without details, and each effect keyword's own list otherwise. A Kubernetes rule, with `templateInfo` or `mutationInfo`, gets `Mode = 'Microsoft.Kubernetes.Data'` in place of `All` (ADR-0051). And a warning's line is counted in the part the caller sees, not in the definition it was proved in. It converts that definition, proves it as usual, and returns only the body of the converted file. The stand-ins are the same on both sides of the comparison, so only the rule is really compared. They never appear in the output, and a warning about them, such as one about the mode, isn't reported as BYL6009.
* **The result.** The result has a new `Partial` property, `$true` for a rule on its own, so a script can tell a snippet from a file. `Status` is `Converted`, `EscapeHatch` or `Failed`, as for a definition. A DeployIfNotExists template is returned in `Templates`.
* **Not written to disk.** A partial isn't a file `Build-Bylaw` can build, since a `Resource` outside a `Policy` is an error. So with `-OutputPath` it isn't written: it is reported with BYL6015, a warning, and returned, even without `-PassThru`, so it isn't lost.

Considered and rejected: writing a complete `.bylaw.ps1` with placeholder values for the name, display name and mode. It could be written to disk and built, but the placeholders look real enough to be deployed by mistake, and the parameter declarations would show types Bylaw guessed.

### A definition without a name

Accepted 2026-12-03.

Microsoft Learn's examples are often definitions without a name: a rule wrapped in `policyRule`, or a `properties` object with a display name, mode, parameters and rule. Piped to `ConvertTo-Bylaw`, both fail with BYL6002, because there is no file to name them after:

```powershell
'{ "policyRule": { "if": { "value": "[substring(field(''name''), 0, 3)]", "equals": "abc" }, "then": { "effect": "audit" } } }' | ConvertTo-Bylaw
# BYL6002: It has no name. Add a name, or convert it from a file, which gives it the file's name.
```

They are two different cases. The first is only a rule, with nothing else of a definition, so it converts as one. The second has a definition's real content, so it gets a name from the caller.

* **A wrapped rule is a rule on its own.** `{ "policyRule": { if, then } }`, or `{ "properties": { "policyRule": { if, then } } }`, with no other key at either level, converts as a bare `{ if, then }` does, to its `Resource` block and effect with `Partial` set, when it is given directly and nothing names it: piped, without `-Name`. From a file it is still a whole definition named after the file, with BYL6008 and BYL6012, as now, and a search still converts it, since it is a definition's shape, not Community Policy's `azurepolicy.rules.json`.
* **`-Name` names a definition that has none.** A new parameter, `-Name <string>`, gives the name to an input without one, policy or initiative, in place of the file's name, so BYL6008 isn't reported. The file is complete and can be built: the name is one the caller chose, not a placeholder, which is what the rejected option above lacked. A missing mode is still BYL6012.
  * **The display name.** Bylaw requires one (BYL3002, ADR-0016), and a definition copied from Microsoft Learn often has none, so without one `-Name` is the display name too, with a warning, BYL6016. The proof compares a copy of the input with it filled in, as for an initiative member's reference ID, so the input isn't changed. Building it settled this: as proposed, with the display name only what the input has, the wrapped rule above failed with BYL6013 every time. It is the caller's own name, not a placeholder, so the rejected option's concern doesn't apply. A definition named after its file still needs a display name of its own.
  * **One input.** `-Name` with more than one input, piped or found in `-Path`, stops before anything is converted, as a parameter error: one name can't identify two definitions.
  * **Only to fill a gap.** An input with a name of its own fails with BYL6002, which says so. Renaming on conversion, such as giving a built-in a readable name in place of its GUID, would change the definition's identity in Azure (ADR-0010) and what the proof compares, so it is left for its own decision. Amended 2026-12-16: ADR-0068 makes that decision for one case only. A policy whose related type is an expression of the resource's type is split into policies named `<name>-<type>` and an initiative with the definition's own name, and BYL6018 says the policies are new definitions. A definition is still never renamed otherwise.
  * **Checked first.** A name Bylaw doesn't allow (ADR-0010) is a parameter error, before anything is converted.
  * **A bare rule.** `{ if, then }` with `-Name` is still a rule on its own: `-Name` replaces the stand-in name `rule`, which never appears in the output. Only a definition's shape becomes a whole file.
* **BYL6002's message** for an input with no name suggests `-Name` too: "It has no name. Add one, give one with -Name, or convert it from a file, which gives it the file's name."

Considered and rejected: prompting for a name. `ConvertTo-Bylaw` runs in scripts and CI, where a prompt hangs or fails, and with several inputs it would stop partway through the pipeline for each one. A parameter is how a PowerShell command is given a value it can't find.

### How it converts

1. **Read** the JSON into the IR, which can hold any supported condition, including `not` and generic groups.
2. **Recognise** each part, and choose the Bylaw form for it:
   * **Resource:** a top-level `type equals` becomes `Resource '<type>'`; with no type condition, `Resource *`. Field names are shortened to the form `Field` resolves back to the same alias, and kept in full when the short form would be ambiguous (ADR-0008).
   * **When and Require:** the top-level conjuncts other than the type are applicability conditions, written in `When` as they are, except one, which is the violation: an `anyOf`, if there is one, or otherwise the last conjunct. Each alternative of the violation becomes a `Require`, inverted back into its compliant form. Any split compiles to the same rule, so this is a readability choice, and the proof in step 4 checks it. Changed on 2026-12-07: for `AuditIfNotExists` and `DeployIfNotExists`, as for `AddToNetworkGroup` (ADR-0056), every conjunct is `When`. Their `if` only picks the resources whose related resources are checked, and the requirement is the existence condition, so a picking condition written as a `Require` read as forbidding what it picks: `Require 'location is not the VnetRegion parameter'` for a policy that deploys to virtual networks in `VnetRegion`. Measured on the gallery's sources, this affected 1,080 of 1,396 built-in `IfNotExists` policies, 145 of 239 in Community Policy and 13 of 74 in the Azure Landing Zones Library.
   * **Statements:** each condition is matched against the forms the compiler emits. A violation `notEquals` with no guard is `Must -Be`; an `equals` with no guard is `Must -Not -Be -IfPresent`; an `equals` inside `anyOf` with `exists: false` is the strict `Must -Not -Be`; and so on through ADR-0004's table. To stay exact, candidate statements are compiled with Bylaw's own inversion, and the one that reproduces the condition is chosen. A guard that changes nothing, such as `anyOf[ exists: false, notEquals ]`, where `notEquals` is already true on a missing field, or `allOf[ exists: true, less ]`, where `less` is already false, is dropped: the condition is written as if unguarded, `Must -Be` or `Must -BeGreaterOrEqual -IfPresent`, and the comparison proves the two equivalent (ADR-0041). A guarded violation at the top is one `Require`, not one for each part. Until 2026-12-04, such a guard was written as its parts, `Must -Exist` beside `Must -Be` (added 2026-11-29). Amended 2026-12-15: a guard is read in either place, first as Bylaw writes it or after its condition, as some built-ins do, such as Key Vault's soft delete policy, `anyOf[ equals false, exists false ]`. The order in an `anyOf` or `allOf` doesn't change what Azure does, and the proof compares the logic, not the order, so it is one statement either way, `Must -Not -Be 'false'`, not a `-IfPresent` requirement and a `Must -Exist` one. Of the gallery's sources, 12 definitions write a guard second, and 11 of them read better: 6 built-ins, 3 in Community Policy, 1 in AzPolicyFactory and 1 in the Azure Landing Zones Library. In the twelfth, the guard is inside a count, which is written as it was.
   * **Arrays:** `count` with `where` becomes `Each` when it's the form `Each` emits, and `Count -Where` otherwise (ADR-0032).
   * **Values:** `[parameters('x')]` becomes `Param X`, recognised tag and resource group expressions become `Tag` and `ResourceGroupTag`, and other expressions `Arm`.
   * **Effect:** `[parameters('effect')]` with a declared parameter becomes `Parameter Effect ...` and `Effect (Param Effect)`. A parameter identical to the one Bylaw generates for a literal effect becomes the literal, e.g. `Effect Deny`. Effects with details become their keywords: Modify with its operations, and roles by name from the role map (ADR-0022); Append; DenyAction; Manual; AuditIfNotExists and DeployIfNotExists with their existence condition as `Require` (ADR-0030).
   * **Parameters and properties:** parameter names become PascalCase DSL names, with `JsonName` where the original wouldn't round-trip (ADR-0018). Unknown metadata goes to `Properties.Metadata`.
   * **Initiatives:** an EPAC member referenced by `policyDefinitionName` becomes `PolicyDefinition '<name>'`; a built-in becomes `-Id <guid>`; any other ID is kept in full, including a plain JSON member from the user's own build, because naming it needs a `definitionScope` the converted file can't be built without (ADR-0035). Amended 2026-12-05: a member whose ID is scoped by a token a deployment replaces, such as AzPolicyFactory's `{policyLocationResourceId}/providers/Microsoft.Authorization/policyDefinitions/<name>`, becomes `PolicyDefinition '<name>'`. The token is the same wherever the definitions are deployed, so it is the definition scope, and the proof builds the initiative with it, which gives back each ID exactly. BYL6017 says to set `definitionScope` to the token. Only one token per initiative is read that way; a member with a second one keeps its ID. Groups become `DefinitionGroup`. A member or group too long for one line has its options in a hashtable after the name, one per line, or for a member by ID all in the hashtable; it was splatted from a variable until 2026-12-01 (ADR-0033). A member without a `policyDefinitionReferenceId`, which Azure generates when it's left out, is named after its policy, its name or the last part of its ID, made unique with `-2` and so on, since Bylaw always writes one; the proof compares the input with those names filled in, and BYL6010 lists them, because a deployed initiative needs the IDs Azure gave its members (added 2026-11-30).
3. **Write** the file in Bylaw's style: the README's layout, the hashtable form for parameters with several options (ADR-0021), and `Require` descriptions made from the condition, such as `'publicNetworkAccess is Disabled'`, because the JSON has none. A comment at the top says which file it was converted from.
4. **Prove** it: the converted file is compiled in memory and compared with the input by meaning (ADR-0041). A file that doesn't prove `Equivalent` isn't written, and is reported as `Failed` with the first difference. Amended 2026-12-16: a split file (ADR-0068) compiles to several definitions, and each is compared with a definition derived from the input, not with the input itself. The derivation is the one step the comparison doesn't check, so ADR-0068 limits it to cases it can argue are the same rule: the `if` with the resource's type known, and the related type the expression gives for it.

Anything step 2 can't express in the language is written with the escape hatch (ADR-0040), for that condition only, so the rest of the policy stays readable. A definition fails outright only when even that can't express it, for example a resource provider mode such as `Microsoft.Kubernetes.Data`, which language version 1.0 doesn't support.

### Consequences

* Good, because every converted file is known to compile to the same rule as its input.
* Good, because the readable choices, such as the `When` and `Require` split and the descriptions, are safe to improve later: the proof catches a mistake.
* Good, because migrating a set of definitions is one command, with a status per definition.
* Bad, because the generated `Require` descriptions describe the condition, not the intent, and need a person to improve them.
* Bad, because the proof is only as strong as the comparison (ADR-0041): a pair it can't prove equivalent is reported as failed, even if it is.
* Good, because a quick look at one rule needs no wrapping, and is still proved.
* Bad, because `Script` is no longer always a file that builds: a script that writes it somewhere itself must check `Partial`.

### Confirmation

The round-trip tests (ADR-0041) convert every golden file and every example back to Bylaw, prove each one, and compare the converted source with the original where the original is in the style the converter writes. The ALZ coverage report (ADR-0042) runs it over the Azure Landing Zones Library.

## Pros and Cons of the Options

### Convert, then prove the result by compiling it and comparing

* Good, because correctness doesn't depend on every pattern being right.
* Bad, because it needs a comparison that understands meaning.

### Convert with fixed patterns, without checking

* Good, because it is simpler.
* Bad, because a wrong pattern, such as a missed guard, silently changes the policy, which is the worst outcome for a migration.

### Convert everything to raw conditions

* Good, because it is always exact.
* Bad, because the output isn't Bylaw in any useful sense: no checked aliases, no inversion, nothing to read.
