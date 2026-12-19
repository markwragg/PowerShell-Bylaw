---
status: accepted
date: 2026-11-30
decision-makers: Bylaw maintainers
---

# A restricted mode compiles only policy files made of keywords and literals, checked before they run

## Context and Problem Statement

A `.bylaw.ps1` file is a PowerShell script, and `Build-Bylaw` runs it with the caller's permissions. Each file has its own runspace, but that isn't a security sandbox (ADR-0014), and the README warns that compiling a policy file runs it.

Security teams adopting policy as code are likely to object for two reasons:

* A pull request that changes a policy file runs code in the pipeline that builds it. That pipeline may also hold the credentials that deploy policy.
* Reviewers have to read PowerShell. A loop, helper function or dot-sourced file can hide what a policy does in a way that policy JSON can't.

Most policy files don't need anything but Bylaw's keywords. A survey of the repository's files on 2026-11-30 found:

* All 193 files that `ConvertTo-Bylaw` wrote for the Azure Landing Zones Library (ADR-0042) use only these: keyword calls; string, number and boolean literals; hashtables and arrays; `[ordered]`; keyword calls in parentheses, such as `(Param EffectDisks)`; and variables assigned a literal hashtable, which are initiative members (252 assignments).
* The 11 golden-test files and the 1 sandbox-verification file use the same constructs.
* 4 of the 24 example files use more on purpose: dot-sourcing, `foreach`, `if`, string interpolation, method calls and `Import-PowerShellDataFile`. They are `examples/powershell/allowed-skus`, `public-network-access` and `require-tag`, and `examples/storage/storage-require-baseline`.

How can a pipeline compile policy files without running arbitrary code from them?

## Decision Drivers

* The pipeline decides whether a file may use full PowerShell, not the file or the pull request being built.
* A file is checked before any of it runs, so nothing in a rejected file executes.
* Converted files and plain policies compile in restricted mode unchanged.
* Authors who want PowerShell's loops, helpers and data files keep them.
* Errors point at the line that broke the rule, like Bylaw's other diagnostics.

## Considered Options

* A check of the file's syntax tree against an allowlist, before it runs
* Constrained Language Mode in the compile runspace
* PowerShell's restricted language, as used by `data` sections
* Hiding every command except Bylaw's keywords in the runspace
* A data format instead of PowerShell
* Guidance only: review the compiled JSON, and build without credentials

## Decision Outcome

Chosen option: "A check of the file's syntax tree against an allowlist, before it runs", together with the guidance. On 2026-11-30, PowerShell's own mechanisms were tried and failed (see the options below), and a data format would be a second language. The guidance is still worth giving, because restricted mode doesn't sandbox Bylaw itself.

Accepted on 2026-12-03, as opt-in, in 1.0 and after: see "Why opt-in" below. The review before building it added the limits on file reads, the runspace, and nesting, in "What else it limits".

Built on 2026-12-03, as `Build-Bylaw -Restricted` and `"restricted": true`, with BYL1068 and BYL1069. Building it settled small points the sections below now include: a negative number such as `-1` is a value; a script block may also be assigned to a variable or put in a hashtable, since its contents are checked wherever it is; `#requires` is refused, since it can import modules; and the nesting limit is 64, where no file in the repository nests more than 10.

### What restricted mode allows

The file is parsed, and every node in its syntax tree must be one of the following:

* **Commands:** Bylaw's keywords, called by their bare name, such as `Field` or `Must`. Calls with `&`, dot-sourcing, module-qualified names, splatting and redirection are not allowed.
* **Statements:** a pipeline of keyword commands, such as `Field minimumTlsVersion | Must -Be 'TLS1_2'`, or an assignment `$name = <value>`. The variable must be a plain name, not an automatic, preference, scoped or `env:` variable, and the value must be allowed.
* **Values:**
  * numbers, including negative ones, and single-quoted strings;
  * double-quoted strings with no `$` or subexpression;
  * `$true`, `$false` and `$null`;
  * variables assigned earlier in the file;
  * hashtables with constant keys, and `[ordered]` on a hashtable literal;
  * arrays, with `,` or `@()`;
  * a keyword call in parentheses, such as `(Param EffectDisks)` or `(Current)`.
* **Script blocks:** literals passed to a keyword, or held in a variable or hashtable for one. Their contents are checked by the same rules.
* **Comments**, other than `#requires`.

Everything else is an error, including:

* function, class, enum and `param` definitions, `using` statements and `#requires`;
* `if`, `foreach`, `while`, `switch`, `try` and `trap`;
* member access and method calls;
* casts and type literals other than `[ordered]`;
* operators;
* expandable strings that interpolate.

PowerShell runs code through commands, script blocks, property and method access, type conversion and string interpolation. The allowlist lets through only Bylaw's keywords and script blocks whose contents are checked too.

The check runs in the compile runspace. Bylaw runs the checked syntax tree, through `Ast.GetScriptBlock()`, instead of reading the file again, so the file can't change between the check and the run. A tried script block made this way kept the file name and line number in its error records.

### Who chooses

* **`Build-Bylaw -Restricted`** turns it on.
* **`"restricted": true` in `bylaw.json`** (ADR-0012) also turns it on for a project.
* Nothing in a file or in `bylaw.json` can turn it off when the caller asked for it. A pull request can only weaken it by changing the pipeline definition, which security teams already protect.
* **`ConvertTo-Bylaw`'s proof** (ADR-0039) always compiles in restricted mode. The files it writes must pass, which also enforces what ADR-0014's exception for reused runspaces assumes.
* It is opt-in, in 1.0 and after. A build without `-Restricted` or `"restricted": true` runs files as PowerShell, as it always has.
* It is required where Bylaw builds files nobody in the pipeline wrote: contributed gallery files (ADR-0050), and any later MCP server that compiles bylaw a user supplies (#102). The Agent Skill has agents check the files they write with `Build-Bylaw -Restricted`.

### Why opt-in

Restricted by default was considered, and rejected on 2026-12-03:

* **PowerShell is Bylaw's strength.** Loops, data files and helper functions are what make it better than writing JSON or Bicep, and the PowerShell community is who Bylaw is for first. Restricting by default would make its most versatile form something to ask for, and surprise the users it is aimed at.
* **The threat isn't Bylaw's alone.** A repository that builds Bylaw files in CI also runs its build scripts and Pester tests from the same pull request. Restricting Bylaw alone doesn't close that gap unless the rest of the pipeline is locked down too, and the teams who have done that are the formal environments that will turn it on. Pester runs arbitrary code too, and the community accepts that.
* **The pipeline still decides.** The decision driver is that the pipeline, not the file or the pull request, chooses restricted mode. Opt-in meets it: a pipeline that asks for it gets it, and nothing in a file can turn it off.
* **A later default isn't ruled out.** A later language version (ADR-0012) could make it the default for projects that declare that version, without changing anything for projects on 1.0.

The case for a default was that people rarely turn on a security setting, and that going from opt-in to default after 1.0 is a breaking change. The language version answers the second. The first is answered by making the option easy to find: the README's "Bylaw in a pipeline" section is linked from the install and quick start sections, and `Build-Bylaw`'s help names `-Restricted` beside its warning that building a file runs it.

### What else it limits

The allowlist decides what a file may say. Three limits decide what Bylaw does while running one, so that a keyword can't be used to reach outside the project:

* **File reads.** `Deployment -TemplateFile` reads any path, including `..` and absolute paths, and compiles the contents into the output, where a pull request could publish them. In restricted mode it reads only files under the project root, after resolving links: the folder holding `bylaw.json`, or the folder being built when there is no `bylaw.json`. Anything else is refused with the keyword's own file error, BYL1045. The same rule applies to every keyword that reads a file, such as `Kubernetes -TemplateFile` and `-MutationFile` (BYL1067).
* **The runspace, as a second layer.** In restricted mode, the compile runspace makes every command that isn't a keyword private, turns off module autoloading, and loads no profile. This adds to the allowlist rather than replacing it: hiding commands alone doesn't stop a script from calling them (see the options below), but a keyword bug that let a string reach the command line would find nothing to run. PowerShell's own modules are loaded when the runspace is made, since autoloading is off, and the script that imports Bylaw and runs the file is itself a script block, since a private command can be called from a script but not by the host.
* **Nesting.** A maximum nesting depth for hashtables, arrays and script blocks, so a hostile file fails with a diagnostic rather than exhausting the stack.

A fourth limit, added on 2026-12-18, covers where the build writes, which the three above don't:

* **File writes.** `bylaw.json` is a file in the repository, so when a pipeline builds a pull request's checkout, the pull request can change it, or add one. Its `initiativeOutputPath` is the folder the build writes initiatives to when `-InitiativeOutputPath` isn't given. Through `..` or an absolute path it could be anywhere the pipeline can write, which a reviewer reading the policy files wouldn't see. In restricted mode, `initiativeOutputPath` has to be the project root or a folder under it, after resolving links. Anything else fails the build with BYL5041, before any file is compiled, so nothing is written. `-OutputPath` and `-InitiativeOutputPath` aren't limited: the pipeline chooses them, and the pipeline decides (see "Who chooses"). A pipeline that always gives `-InitiativeOutputPath`, as the pipelines guide does, never uses the setting, so for it this limit changes nothing. It is defence in depth for a pipeline that relies on the setting. A policy or initiative name can't hold `.`, `/` or `\` (BYL3001), so a name can't take its file out of the output folder either.

### Errors

A new front-end error, the next free BYL1xxx code after BYL1067, is "not allowed in restricted mode". It names the construct and points at its line. All of them are reported before anything in the file runs. The file isn't run, and the build fails. A file nested deeper than the limit gets an error of its own, the code after it. A file read outside the project root is the reading keyword's own error, as above, and an `initiativeOutputPath` outside it is BYL5041, the output folder's own error.

### Guidance in the README

A "Bylaw in a pipeline" section recommends:

* Build in a stage with no Azure credentials, and deploy in a separate stage that only reads the build's output.
* Commit the compiled JSON next to the source, and review its diff. Bylaw's output is deterministic (ADR-0009), so CI can rebuild and fail when the committed JSON differs.
* Use `-Restricted` on pull requests, and in any stage that builds files the author of the pipeline doesn't control.

The section is linked from the README's install and quick start sections, and `Build-Bylaw`'s help names `-Restricted` beside its warning that building a file runs it, so the option is found by the people who need it.

### Consequences

* Good, because a security team can require that building a policy file runs nothing but Bylaw's keywords, and enforce it from the pipeline.
* Good, because a restricted file reads as a declaration, and every value it compiles is visible in it.
* Good, because the check is cheap. Parsing and walking the 193 converted Azure Landing Zones files, 65,811 nodes, took 0.7 seconds in one process.
* Bad, because the allowlist is a second set of rules to maintain. Each new keyword, and each new form of value a keyword accepts, has to be allowed.
* Bad, because restricted files can't use loops, helpers or data files. Authors who need them can build those files without `-Restricted` in a stage they trust, or generate plain files from a script.
* Bad, because it is opt-in: a pipeline that doesn't ask for it runs files as PowerShell. The guidance, and the links to it, are what make it found.
* Bad, because it isn't an operating system sandbox. Bylaw itself still runs with the caller's permissions, so a bug in a keyword, or in PowerShell's parameter binding, could still be exploited. The guidance limits what such a bug could reach.

### Confirmation

* Every converted Azure Landing Zones file, every golden-test file, and the 20 example files that use only keywords build with `-Restricted`, with the same output as without it.
* For each disallowed construct, a test checks that the file is rejected with the new error at the right line. It also checks that nothing in the file ran, using a statement with a visible side effect.
* A test checks that the allowlist holds exactly Bylaw's keywords, and that no command in the default runspace, such as an alias, has a keyword's name.
* A test checks that no keyword evaluates a string as code: no `Invoke-Expression`, `[scriptblock]::Create`, `ExpandString` or `NewScriptBlock` under `src/Private/Keywords`.
* Tests check that, in restricted mode, each keyword that reads a file refuses one outside the project root, including through `..`, an absolute path and a link; that a file nested past the limit fails with its error; and that a command other than a keyword can't be called from the compile runspace.
* A test checks that a build without `-Restricted` is unchanged: the 4 examples that use PowerShell still build.
* Tests check that, in restricted mode, an `initiativeOutputPath` through `..`, as an absolute path or through a link is refused with BYL5041 before anything is written, whether restricted mode comes from `-Restricted` or from `bylaw.json`. They also check that one under the project, or the project folder itself, is written to, and that `-OutputPath` and `-InitiativeOutputPath` outside the project are.

## Pros and Cons of the Options

### A check of the file's syntax tree against an allowlist, before it runs

* Good, because it is decided before anything runs, and reports every problem with its line.
* Good, because it works the same on every platform and PowerShell 7.2 or later, with no Windows-only policy.
* Bad, because Bylaw owns the rules and must keep them complete.

### Constrained Language Mode in the compile runspace

* Good, because PowerShell enforces it, and it is what Windows Defender Application Control (WDAC) uses.
* Bad, because Bylaw doesn't run in it. Tried on 2026-11-30 with `InitialSessionState.LanguageMode = ConstrainedLanguage`, building one example gave 123 errors, starting with "Cannot create type. Only core types are supported in this language mode", because Bylaw uses PowerShell classes (ADR-0006). Only a module trusted by a WDAC policy runs in full language there, which needs Windows and a signed module.

### PowerShell's restricted language, as used by `data` sections

* Good, because PowerShell checks it, with `ScriptBlock.CheckRestrictedLanguage` and an allowed command list.
* Bad, because it doesn't allow script block literals. Tried on 2026-11-30, `Policy 'x' { Field a | Must -Be 'b' }` was rejected: "Script block literals are not allowed in restricted language mode or a Data section". Every Bylaw file needs them.

### Hiding every command except Bylaw's keywords in the runspace

This is how Just Enough Administration (JEA) limits a session.

* Good, because the runspace stays in full language, so Bylaw's classes work.
* Bad, because it limits only what the caller invokes directly, not what a script does. Tried on 2026-11-30 with every default command set to private: a direct call to `Get-ChildItem` failed, but a script run in the same runspace listed `C:\` with `Get-ChildItem` and called `[System.IO.File]::Exists`.

### A data format instead of PowerShell

Examples are `.psd1`, YAML or JSON.

* Good, because nothing in the file can run.
* Bad, because it is a second language beside the Pester-style one (ADR-0002). Nested conditions, `Require` blocks and pipelines such as `Field x | Must -Be` don't map well onto data.

### Guidance only: review the compiled JSON, and build without credentials

* Good, because it needs no code, and it protects what is deployed even if the build is compromised.
* Bad, because it doesn't stop a pull request from running code in CI. Reviewers still have to trust the build that made the JSON they review.

## Later

* Making restricted mode the default only through a later language version (ADR-0012), for projects that declare it, with `-AllowScript` for full PowerShell. Never for language version 1.0.
* `Build-Bylaw -Check`, which compares a fresh build with the committed output and fails on a difference, so the guidance needs no script.
* Signing the module, so it can be trusted by WDAC on locked-down machines.
