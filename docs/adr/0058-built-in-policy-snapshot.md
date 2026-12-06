---
status: accepted
date: 2026-12-05
decision-makers: Bylaw maintainers
---

# A bundled snapshot of the built-in policies, from the gallery's pinned commit, checks initiative members by -Id

## Context and Problem Statement

ADR-0034 checks an initiative's members from the build: the policy exists, the parameters passed are its own, the ones without a default are passed, the values fit, and `-Version` matches. A member by `-Id` is checked only for the shape of its ID, because Bylaw has no copy of the built-in definitions. Built-ins are most members in practice: 429 of the Azure Landing Zones Library's 685. Azure reports a misspelled parameter, a missing one or an effect the policy doesn't allow only when the initiative is created. ADR-0034 left room for a snapshot, like the alias snapshot (ADR-0008). What goes in it, where does it come from, how is it kept current, and what does it check (#81)?

Measured on 2026-12-05, at the `Azure/azure-policy` commit the gallery pins (`ef6a0f9`):

* **Size:** 3,744 public cloud built-in policies. Their names, display names, versions, modes, effects and parameters, without rules, are 1.6 MB of JSON, against 9.4 MB for `aliases.json`.
* **Versions:** every definition has `version` and `versions`, the versions Azure keeps. 655 keep more than one. 386 are deprecated and 213 in preview.
* **ALZ's built-in members:** all 429 are in the snapshot. None passes an unknown parameter, leaves out a required one or passes a value a parameter rejects. 7 are deprecated, 15 are in preview, and 18 pin an older major version than the latest. 6 pass an initiative parameter that allows any value to a built-in's parameter that allows only some (BYL3128): an assignment could pass a value the built-in rejects.

## Decision Drivers

* Built-in members get the checks ADR-0034 gives members from the build, offline, with no Azure sign-in.
* The snapshot is the same data the gallery shows, from the same pinned commit, so the two never disagree (ADR-0050).
* A snapshot is always some weeks old. A built-in newer than it, or one in another cloud, must not fail a build.
* Kept current without anyone remembering to, through a reviewed pull request (ADR-0046).

## Considered Options

* A bundled snapshot generated from the gallery's pinned `Azure/azure-policy` commit, regenerated when the gallery sync moves the pin
* A snapshot from `Get-AzPolicyDefinition -Builtin`, in the weekly data refresh
* A user cache, refreshed by a new `Update-BylawBuiltInCache` command, as for aliases and roles

## Decision Outcome

Chosen option: "A bundled snapshot generated from the gallery's pinned commit". The repository has every field the checks need, including `versions`, it is public and MIT licensed, and the gallery already downloads and licence-checks it at a pinned commit. No sign-in is needed, so the snapshot can be regenerated in the gallery sync, which already opens a pull request when the pin moves.

### The snapshot

* `src/Data/builtins.json`, bundled with the module:

  ```json
  {
    "schemaVersion": 1,
    "source": "Azure/azure-policy",
    "commit": "ef6a0f9af504ba0a6171aa4199a0d60065595675",
    "policies": {
      "0015ea4d-51ff-4ce3-8d8c-f3f8f0179a56": {"displayName":"...","version":"1.0.0","versions":["1.0.0"],"mode":"All","effects":["Audit","Disabled"],"parameters":{"effect":{"type":"String","defaultValue":"Audit","allowedValues":["Audit","Disabled"]}}},
    }
  }
  ```

* **Contents:** each public cloud built-in policy, by name: display name, `version`, `versions`, mode, effects, `preview` and `deprecated` when true, and each parameter's type, default and allowed values. No rules, descriptions or metadata beyond those. Placeholders and policies in built-in-only modes are included: the gallery leaves them out of its listing, but initiatives include them.
* **Layout:** one policy per line, sorted by name, so a refresh's diff shows the policies that changed. Within a policy, keys are in a fixed order and parameter names are sorted, so the file is the same from any PowerShell version (7.2's `ConvertFrom-Json -AsHashtable` doesn't keep the source's order).
* **No user cache or setting,** unlike aliases (ADR-0008) and roles (ADR-0022). A stale snapshot never blocks a build: a built-in newer than the snapshot, or a parameter added since, gives a warning that can be suppressed on the member. A stale alias snapshot gives an error, which can't be (ADR-0054), so `Update-BylawAliasCache` is the way to use a new alias before a release. Here a refresh would unblock nothing, and would need a second source, `Get-AzPolicyDefinition`, that could disagree with the gallery's pin. A newer snapshot comes with each release, as the gallery does.
* **Generated** by `./build/data/Update-BuiltInSnapshot.ps1`, from the `builtin` source in `build/gallery/sources.psd1`, downloaded and licence-checked by the gallery's own code. A test checks the snapshot's commit is the pinned one.
* **Kept current** by the gallery sync (ADR-0050): when it moves the `builtin` pin, it regenerates the snapshot in the same pull request, whose description says how many built-ins were added, removed and changed, and which became deprecated.

### What is checked, for a member by `-Id`

The checks apply to a built-in ID: `/providers/Microsoft.Authorization/policyDefinitions/<name>`, with no management group or subscription scope, or the GUID alone. A definition at a scope is a custom one deployed outside the build, and stays unchecked.

* **The built-in is in the snapshot.** Otherwise it's a warning, BYL3131, not an error: the built-in may be newer than the snapshot, or only in another cloud. The warning names the snapshot's commit.
* **Deprecated built-ins** are a warning, BYL3132: Microsoft no longer maintains them, and usually names a replacement in the display name. **Preview built-ins** are Information, BYL3133.
* **`-Version` matches one of the built-in's `versions`,** the versions Azure keeps.
* **Parameters,** with ADR-0034's checks: every name passed is a parameter, every parameter without a default is passed, and literals and initiative parameters fit the type and allowed values. They are checked when the member uses the latest version: it has no `-Version`, or one that matches `version`. The snapshot has only the latest version's parameters, so a member pinned to an older version, as 18 of ALZ's are, isn't checked for them.
* Messages name the built-in by its display name as well as its GUID, and the snapshot's commit.

### Warnings, not errors

For a member from the build, a parameter or `-Version` that doesn't fit is an error (BYL3121 to BYL3126). For a built-in, the same findings are one warning, BYL3134, whose message says which. The build compares a member with a snapshot that can be weeks older than the policy: a parameter Microsoft has added since would be reported as unknown, a new allowed value as not allowed, a new major version as missing. An error can't be suppressed (ADR-0054), so a correct initiative would fail to build until a release brought a newer snapshot. A warning shows the same mistake with the same source location, can be suppressed on the member when the snapshot is behind, and fails the build under `-WarningsAsErrors` for a pipeline that wants that. BYL3128, already a warning, keeps its code.

The checks run in `Build-Bylaw`'s cross-file pass, which reads the snapshot only when an initiative has a built-in member.

### Completion

`PolicyDefinition -Id` completes built-ins by display name (ADR-0057). The word typed is matched against display names, anywhere in them, and against GUIDs from the start. Each completion is the quoted GUID followed by its display name in a comment:

```powershell
PolicyDefinition -Id '0015ea4d-51ff-4ce3-8d8c-f3f8f0179a56' <# Audit VMs that do not use managed disks #> -ReferenceId 'ManagedDisks'
```

The list shows the display name, and the tooltip its version, effects and state. The comment is there because PowerShell Editor Services, and so VS Code, filters completions by the text they insert: with only the GUID, typing part of a name would hide every match. It also leaves a GUID readable in the file. A `#>` in a display name is written `# >`, so it can't end the comment early.

### Consequences

* Good, because built-in members, most members in practice, get the checks custom members get, and Azure's errors at creation become warnings at build time, with a source location.
* Good, because the gallery and the checks read the same commit, and one pull request moves both.
* Good, because the snapshot needs no sign-in, so anyone can regenerate it.
* Neutral, because 1.6 MB is added to the module, a sixth of `aliases.json`. It is read once, in about a fifth of a second, when a build has a built-in member or completion needs it.
* Bad, because the snapshot lags Azure by up to a release, so a built-in or parameter added since is warned about wrongly, until a release brings a newer snapshot.
* Bad, because a misspelled parameter of a built-in is a warning, not an error, unless the build uses `-WarningsAsErrors`.
* Bad, because members pinned to an older version aren't checked for parameters.
* Bad, because Azure Government and other clouds aren't covered: their own built-ins are reported as BYL3131, which can be suppressed (ADR-0054).

### Confirmation

Unit tests cover each check against a small snapshot written by the test, and the completion. A build test checks `builtins.json` against the pinned commit and its format. Building the ALZ library's converted initiatives reports the 7 deprecated members (BYL3132), the 15 in preview (BYL3133), the 6 BYL3128 warnings, and no BYL3134.

## Pros and Cons of the Options

### From the gallery's pinned commit

* Good, because no sign-in, and the same commit as the gallery.
* Bad, because the repository can lag the service slightly.

### From `Get-AzPolicyDefinition -Builtin`

* Good, because it is what Azure serves.
* Bad, because it needs the data refresh's sign-in, and would disagree with the gallery's pin.

### A user cache with its own update command

* Good, because a user could refresh before a release.
* Bad, because a command, a setting and a cache path to support, when a stale snapshot gives only warnings that can be suppressed. The alias cache exists because a stale alias snapshot gives errors.

## More Information

* Related: [ADR-0008](0008-bundled-alias-snapshot.md), [ADR-0033](0033-initiatives.md), [ADR-0034](0034-initiative-member-checks.md), [ADR-0046](0046-data-refresh.md), [ADR-0050](0050-conversion-gallery.md), [ADR-0054](0054-suppressing-diagnostics.md), [ADR-0057](0057-argument-completion.md)
