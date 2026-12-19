---
status: accepted
date: 2026-12-16
decision-makers: Bylaw maintainers
---

# Test-Bylaw checks Azure Policy JSON by converting it, and reports each problem at the JSON

## Context and Problem Statement

Most of Bylaw's checks are about the policy, not the PowerShell: an alias the snapshot doesn't have (BYL2001), a parameter declared but never used (BYL3029), an effect parameter that allows an effect the policy can't have (BYL3062), EPAC's metadata (BYL4xxx), an initiative member that isn't in the build (BYL3120). A team that keeps its policies as JSON, such as an EPAC repository, gets none of them without converting everything to `.bylaw.ps1` files first.

`ConvertTo-Bylaw` already turns a definition into a file and proves that the file compiles back to the same definition (ADR-0039, ADR-0041). `Test-Bylaw` already returns every diagnostic a build would report, as objects (ADR-0061). Could `Test-Bylaw` take JSON, so a JSON repository can be checked in CI, or a definition checked before it's converted?

## Decision Drivers

* The same checks as for a `.bylaw.ps1` file, from the same code, so a definition that converts cleanly builds cleanly.
* JSON and `.bylaw.ps1` files in one build, so an initiative in either can name policies in either, and names are unique across both.
* Nothing written beside the JSON.
* No change to what `Test-Bylaw` does for a project of `.bylaw.ps1` files, which may hold `bylaw.json` and a build's JSON output in the same folders.
* A problem reported at the file the user owns: the JSON, not a converted file they never see.

## Considered Options

* Convert each definition in memory, as `ConvertTo-Bylaw` does, and check the converted files with the rest of the build
* A second set of checks that reads the JSON directly
* Leave it to users: `ConvertTo-Bylaw -OutputPath`, then `Test-Bylaw` on the output

## Decision Outcome

Chosen option: "Convert each definition in memory", because it is the only option that makes exactly the checks a build makes, and it reuses the converter's proof, so a check never reads a file that means something other than the JSON.

### The command

```powershell
Test-Bylaw [[-Path] <string[]>] [-IncludeJson] ...
```

* **A `.json` or `.jsonc` file named in `-Path`**, directly or through a wildcard, is a definition to check. A file piped from `Get-ChildItem` is named, since `-Path` binds its `FullName`.
* **`-IncludeJson`** also searches the folders in `-Path` for `*.json` and `*.jsonc`, apart from `bylaw.json`. Without it, a folder is searched for `.bylaw.ps1` files only, as before: a Bylaw project's folders often hold its settings and its build's output, whose policies would otherwise be checked twice. A file found that is only part of a definition, or an ARM deployment template, is skipped, as `ConvertTo-Bylaw` skips it; any other JSON that isn't a definition is BYL6001.
* Each definition is converted with `ConvertTo-Bylaw`'s code, proved, and written with its templates to a folder of its own under a new temporary folder, which is removed when the check ends. The converted files are checked with the `.bylaw.ps1` files in one call to the build's checks (ADR-0061), so the checks across the build and suppressions apply to both.
* `bylaw.json` is found from the first `.bylaw.ps1` file, as before, or, with none, from the first JSON file's folder.

### What is reported

* **A diagnostic about a converted file is given back to its JSON.** `File` is the JSON. `Line` and `Column` are 0, which ADR-0061 says means not known: they were the converted file's. Mapping each one to the JSON's line was considered, but the converter only knows the JSON path for checks on values it copies (BYL6013), and a wrong line is worse than none. A message that names the converted file, such as BYL5020's, names the JSON instead. `Keyword` is kept, as it says which part of the definition is meant.
* **A definition that can't be converted** is reported with its BYL6xxx error, as `ConvertTo-Bylaw` reports it, and isn't checked further. A conversion error counts as an error for `-Quiet`. It doesn't stop the checks across the build, as a file that fails to compile does: the definition isn't in the build, so one stray JSON file in a folder doesn't hide the other files' problems. An initiative with a member in that file reports the member as missing from the build. The conversion's warnings that say something about the JSON are kept, such as BYL6012, a definition without a mode. Those that stand for something the check reports itself are dropped: BYL6005, conditions written with `Condition`, which isn't a problem with the JSON; BYL6007, an unknown alias; and BYL6009, a warning the converted file compiles with.
* **An unknown alias is BYL2001,** as in any file. `ConvertTo-Bylaw` writes `-AllowUnknownAlias` on each field the snapshot doesn't have, so the file it writes builds; the check removes it, so `-AllowUnknownAlias` on `Test-Bylaw` decides, as it does for `.bylaw.ps1` files.
* **A policy rule on its own** is checked inside the stand-in definition its proof uses, and the warnings only the stand-ins could cause (BYL3040) are left out, as `ConvertTo-Bylaw` leaves them out.
* **`bylaw.json`'s `suppress`** applies to the JSON's diagnostics, conversion errors included. A `bylaw-suppress` comment can't be written in JSON.

### Format and definition scope

* With neither `-Format` nor `format` in `bylaw.json`, the check is in the EPAC format when every JSON definition is EPAC, so EPAC's own checks (BYL4xxx) are made, and in plain JSON otherwise, as before.
* With neither `-DefinitionScope` nor `definitionScope` in `bylaw.json`, an initiative whose members are scoped by a token the deployment replaces is checked with the token as its scope, as `ConvertTo-Bylaw`'s BYL6017 says to build it. With more than one token, the first is used: the check writes no member IDs, so any of them does. The scope is only the JSON's: a `.bylaw.ps1` initiative with members from the build still needs one of its own, and is BYL4012 without it, as `Build-Bylaw` reports it.
* Restricted mode, from `-Restricted` or `bylaw.json`, applies to the converted files too, which pass it (ADR-0047). Each is checked with its own folder as its project root, so its templates are inside it.

### Consequences

* Good, because a JSON repository gets every check Bylaw makes, and the result is the same as building its converted files.
* Good, because the converter's proof means each check reads a file that compiles to the same definition as the JSON.
* Good, because a project can move to Bylaw one definition at a time, with JSON and `.bylaw.ps1` files checked together.
* Bad, because a problem in JSON has no line, and names fields as Bylaw writes them, such as a short alias for a full one. Parameters, and a deployment's template, are named as the JSON has them, as `ConvertTo-Bylaw` names them. An editor can only underline the file.
* Bad, because each definition is compiled twice, once for the proof and once for the check: checking JSON takes about as long as `ConvertTo-Bylaw` and a build together.
* Bad, because a converter bug that fails a proof (BYL6003, BYL6004) is reported as an error in the JSON, though the JSON may be fine. Its message says it is a bug.

### Confirmation

`tests/Unit/Public/Test-Bylaw.Tests.ps1` checks a JSON file named, a folder with `-IncludeJson`, JSON and `.bylaw.ps1` files together, an initiative's member in JSON, a scope token beside a `.bylaw.ps1` initiative, a JSON file that isn't a definition beside an initiative, a template named as the JSON has it, EPAC, suppression, unknown aliases, a rule on its own, and that no converted files are left behind.

## Pros and Cons of the Options

### A second set of checks that reads the JSON directly

* Good, because each problem could have the JSON's line.
* Bad, because every check would be written twice, and the two would drift: a definition could pass one and fail the other.

### Leave it to users: `ConvertTo-Bylaw -OutputPath`, then `Test-Bylaw`

* Good, because nothing changes.
* Bad, because the problems are reported at files the user doesn't keep, and a JSON repository's CI has to write and clean up a folder of them.
