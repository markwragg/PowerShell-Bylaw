---
status: accepted
date: 2026-12-08
decision-makers: Bylaw maintainers
---

# Running a .bylaw.ps1 file builds it and returns its JSON

## Context and Problem Statement

A `.bylaw.ps1` file is a PowerShell script, so the first thing many authors will do is run it: `./storage-require-tls12.bylaw.ps1` at a prompt, or F5 in VS Code. Today that does nothing they can see. Tried on 2026-12-07 with the module imported, running `examples/general/general-allowed-locations.bylaw.ps1`, twice, printed nothing and wrote nothing:

* `Policy` and `Initiative` run in the caller's session, collect the policy and its diagnostics in the module's state, and nothing reads them. Only a compile runspace started by `Build-Bylaw` or `Test-Bylaw` (ADR-0014, ADR-0061) reads them.
* So a file with a mistake in it looks just like a file without one, and the author has to know to call `Build-Bylaw`.

Bylaw is a Pester-style language (`SPEC.md`), and Pester 5 has the same situation: a `.Tests.ps1` file is a script, and running it directly runs its tests. `Describe` sees that it was called outside `Invoke-Pester`, and calls `Invoke-Pester` on its file. PowerShell users expect a Pester file to work that way, and will expect a Bylaw file to as well.

What should running a `.bylaw.ps1` file do?

## Decision Drivers

* Running a file gives a useful result, with no other command to learn.
* The result is the build's own, from the same code, with the same settings, checks and diagnostics. A file that runs cleanly builds cleanly.
* Running a file writes nothing to disk unless the author redirects it.
* No change to `Build-Bylaw`, `Test-Bylaw`, `ConvertTo-Bylaw`, or to tests that call `Policy` in-process.
* Every policy and initiative in the file is built, whichever block is run first.

## Considered Options

* Running the file builds it and returns its JSON
* Running the file builds it and writes the output files, as `Build-Bylaw` would
* Running the file writes a hint to run `Build-Bylaw`
* Leave it as it is

## Decision Outcome

Chosen option: "Running the file builds it and returns its JSON". It was first accepted on 2026-12-07, returned to proposed the same day to review its handling of a `param` block, and accepted again on 2026-12-08 with the handling below. It is what Pester does, and what an author running a file wants to see. Writing files was rejected because running a file shouldn't change the project unasked. A hint was rejected because it is one step short of the result the author was asking for.

### When it happens

`Policy` and `Initiative` treat a call as a direct run when both of these hold:

* **It isn't in a build.** The compile runspace that `Build-Bylaw`, `Test-Bylaw` and `ConvertTo-Bylaw`'s proof use marks itself as compiling, with `Reset-BylawFrontEnd -Compiling`. The unit tests' helper that runs a file in-process marks itself the same way, since it stands in for a compile runspace. In a direct run, no such mark is set, so the build the run starts can't start another.
* **It comes from a `.bylaw.ps1` file.** The call stack has a frame for a script whose name ends in `.bylaw.ps1`. A `Policy` typed at the prompt, or called from a Pester test or a script block, collects as it does today, so the unit tests that call keywords in-process are unaffected.

### What it does

On the first `Policy` or `Initiative` of a run, Bylaw builds the whole file:

* **The file, not the block.** The block hands the file to the same internal build that `Build-Bylaw` and `Test-Bylaw` share (ADR-0061). The build runs the file in a fresh runspace (ADR-0014) and compiles every `Policy` and `Initiative` in it. The first block to run starts the build only because it is the first to know the file is being run.
* **Once per run.** The later blocks of the same run don't build again, since their policies are already in the result, and they do nothing in the caller's session. A run is identified by the file's frame on the call stack: each run of a file has its own frame, so running a file twice, even on one line, builds it twice. Tried on 2026-12-07: the frame's `InvocationInfo` is the same object for every call in one run, and a different one for each run. When a `.bylaw.ps1` file dot-sources another, the outermost one is the file built.
* **The settings a build would use.** The nearest `bylaw.json` at or above the file is read, as `Build-Bylaw -Path <file>` reads it, including `format`, `definitionScope`, `restricted` and `warningsAsErrors`. The output is the same JSON a build of the project writes for these policies.
* **Restricted mode still applies to the build.** With `"restricted": true`, the build checks the file before it runs it (ADR-0047). By then, the author has already run the file in their own session by choice, so this protects nothing, but the result agrees with CI: a file that a restricted build rejects is rejected here too.
* **Only this file.** The other files in the project aren't built. As with `Test-Bylaw -Partial` (ADR-0061), the checks whose finding rests on something being absent from the build are skipped: BYL3120 (an initiative's member by name that isn't in the build, ADR-0034), and BYL3145 and BYL3146 (ADR-0053). Building the whole project on each run would be too slow: 21 seconds for the 37 examples on 2026-12-07. A full build still makes every check.

### What it returns

* **One JSON string per policy and initiative**, in the order the build writes them (ADR-0013), in the `format` the build uses: plain JSON (ADR-0027) or EPAC. This is the same text `Build-Bylaw` writes to each output file, so `./x.bylaw.ps1 > x.json`, `| Set-Clipboard` and `| ConvertFrom-Json` all work.
* **Diagnostics as a build shows them.** Warnings and Information are written to their streams. Errors fail the run as they fail `Build-Bylaw`: the error blocks are written and a terminating error is thrown, so `./x.bylaw.ps1` returns no JSON, and `$?` is false, for a file that wouldn't build.
* **Nothing is written to disk**, and `initiativeOutputPath` in `bylaw.json` is ignored. (This said `outputPath` until 2026-12-08, but `bylaw.json` has no such setting: the output folder is `Build-Bylaw -OutputPath`.)

### Parameters

A `.bylaw.ps1` file can start with a `param` block, as any script can. A build passes a file no arguments, and nothing in `Build-Bylaw`, `Test-Bylaw` or `bylaw.json` can give it any. Tried on 2026-12-07, with `param` at the top of `examples/network/network-avnm-production-group.bylaw.ps1`:

* An optional parameter with a default builds, with the default in the JSON.
* A mandatory parameter fails the build with BYL5010: "Cannot process command because of one or more missing mandatory parameters".
* Restricted mode refuses the `param` block with BYL1068, and each use of its variables too, since they aren't assigned in the file (ADR-0047).

Running a file directly makes arguments look possible (`./x.bylaw.ps1 -Environment Dev`), but the build's run of the file still gets none. So a direct run doesn't accept them:

* **The build runs the file with no arguments**, as `Build-Bylaw` does, so a direct run returns the JSON CI writes, and a `param` block builds as the list above says.
* **A direct run given arguments fails before it builds.** When the file's frame on the call stack has any bound parameters or unbound arguments, whether typed or entered at PowerShell's prompt for a mandatory parameter, the first `Policy` or `Initiative` throws a new error, BYL5014. The error says that a build passes a file no arguments, so the JSON couldn't reflect them, and that values which change per environment belong in a policy `Parameter` instead. Using the arguments would return JSON that no build can reproduce. Ignoring them would quietly return JSON for values the author didn't ask for.
* **Builds don't change.** Whether a build should warn about a `param` block, or refuse one outside restricted mode, is left for later.

### Consequences

* Good, because running a file, or pressing F5 in an editor, shows the JSON it compiles to, or why it doesn't compile.
* Good, because the result is the build's, with the project's settings, so it never disagrees with CI.
* Good, because authors who know Pester find it working the way they expect.
* Bad, because the file runs twice: once in the author's session and once in the build's runspace. A file with side effects, such as one that writes a file or reads a counter, does them twice. Pester has the same trade-off.
* Bad, because the run's first pass is still in the author's session, so variables and functions the file defines are left there, as they would be for any script. The build's own pass is isolated as usual.
* Bad, because a missing initiative member is only reported by a full build, as with `Test-Bylaw -Partial`.
* Bad, because a file whose `param` block makes it look reusable can't be run with arguments. The error names the alternative, a policy `Parameter`, which Azure sets for each assignment.
* Neutral, because each run pays for a fresh runspace and an import of Bylaw, about a second (ADR-0014). That is what a build of one file costs anyway.

### Confirmation

* A test runs an example file directly and checks that its output is exactly the JSON `Build-Bylaw` writes for it, in plain JSON and in EPAC.
* A test runs a file with two policies and an initiative, and checks it returns three strings and builds once.
* A test runs the same file twice on one line, and checks it builds twice.
* A test runs a file with an error, and checks it throws the build's error and returns no JSON; and a file with a warning, which returns its JSON and writes the warning.
* Tests check that `Build-Bylaw`, `Test-Bylaw` and `ConvertTo-Bylaw` don't trigger a direct run, and that a `Policy` called from a Pester test or the prompt doesn't either.
* A test runs a file under `"restricted": true` that uses a loop, and checks that it is rejected with BYL1068.
* A test checks that a direct run writes no files.
* A test runs a file whose `param` block has a default, and checks that it returns the JSON `Build-Bylaw` writes. A test runs the same file with an argument, and checks that it throws the new error and doesn't build.

## Pros and Cons of the Options

### Running the file builds it and returns its JSON

* Good, because it shows the result, and leaves what to do with it to the author.
* Bad, because the file runs twice.

### Running the file builds it and writes the output files

* Good, because it matches `Build-Bylaw`.
* Bad, because running a file would change the project, and with no `outputPath` in `bylaw.json` there is nowhere sensible to write.
* Bad, because writing one file's output into the output folder leaves the rest of the folder stale, which a full build never does.

### Running the file writes a hint to run `Build-Bylaw`

* Good, because it is simple, and the file runs once.
* Bad, because the author still has to run another command to see the result.

### Leave it as it is

* Good, because there is nothing to build.
* Bad, because running a file looks like success whether or not it is.

## Later

* A `Policy` typed at the prompt, outside any file, could compile that one block and return its JSON. It isn't done here, because a block on its own has no file to find `bylaw.json` from, and the unit tests call keywords that way.
* A build could warn about a `param` block, since only its defaults are ever used, or `bylaw.json` could give a file's parameters values. Neither is done here: nobody has asked for parameterised files, and a policy `Parameter` already covers values that change per environment.
* The VS Code extension (ADR-0060) could offer a "Show compiled JSON" command that uses the same path.

## More Information

* Pester 5 does the same: running a `.Tests.ps1` file directly runs `Invoke-Pester` on it.
* Related: [ADR-0013](0013-discovery-by-convention.md), [ADR-0014](0014-runspace-isolation.md), [ADR-0027](0027-plain-json-output.md), [ADR-0034](0034-initiative-member-checks.md), [ADR-0047](0047-restricted-mode.md), [ADR-0053](0053-diagnostics-from-linter-rules.md), [ADR-0060](0060-vs-code-extension-in-this-repository.md), [ADR-0061](0061-diagnostics-as-data.md)
