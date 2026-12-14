---
status: accepted
date: 2026-11-25
decision-makers: Bylaw maintainers
---

# Each source file is compiled in a fresh runspace

## Context and Problem Statement

`.bylaw.ps1` files are PowerShell scripts. They can define variables and functions, import modules and change preferences. If they all ran in one session, state could leak between files, and the output would depend on file order.

## Considered Options

* A fresh runspace per file
* One shared runspace, cleaned between files
* The caller's session

## Decision Outcome

Chosen option: "A fresh runspace per file".

* Each file gets a runspace created from `InitialSessionState.CreateDefault2()`, with Bylaw imported from the same module path as the caller's copy. No profile scripts run in it.
* The file is invoked **by path**, not as script text, so `$MyInvocation` and error records carry the real file name and line numbers (ADR-0006).
* All compiler passes and the emitter run inside that runspace. Only plain data comes back: emitted text, diagnostics, and result data for `-PassThru` (ADR-0006).
* The runspace is disposed after use, including on failure.
* The runspace inherits the current working directory, set to the folder that contains the file, so relative paths inside the file resolve predictably.
* Several files compile at once, each in its own fresh runspace. `Build-Bylaw -ThrottleLimit` sets how many: by default half the number of processors, at most 4 (ADR-0065; before, one per processor, at most 16), and a build of 40 or more files compiles in worker processes, each still with a fresh runspace per file (ADR-0066). `-ThrottleLimit 1` compiles one at a time, in the caller's process. A `RunspacePool` is not used, because it reuses runspaces and state could then leak from one file into the next.
* Results are collected in file order (ADR-0013), not completion order, so output, warnings and errors are the same at any throttle limit.
* The alias snapshot is read once by the caller and passed to every runspace. Runspaces only read it, so sharing it across threads is safe.

### Consequences

* Good, because no state can leak between files, and output doesn't depend on file order.
* Bad, because importing the module once per file costs time: about 0.85 seconds per file, because each import parses Bylaw afresh (ADR-0006). Mitigation: files compile in parallel. A 12-file build takes 3.8 seconds on 12 processors, against 10.3 seconds one at a time.
* Bad, because files compiling at once share the process. Anything process-wide a file changes, such as environment variables or `[Environment]::CurrentDirectory`, is visible to the files compiling at the same time. Build files like that with `-ThrottleLimit 1`.
* Bad, because `.bylaw.ps1` files are still arbitrary code with the caller's permissions. Isolating them in a runspace is not a security sandbox. The README must say that compiling a policy file runs it, which matters for CI on pull requests from forks.

### Confirmation

A test defines a variable and a function in file A and checks they're not visible in file B. With several files at once, a test checks that no file sees state set by another. A test checks that the reported file and line numbers point into the source file. Tests check that builds at different throttle limits return the same results, warnings and errors in the same order, including when later files finish first.

### Exception: ConvertTo-Bylaw's proof reuses runspaces (2026-11-30)

`ConvertTo-Bylaw` proves each file it writes by compiling it (ADR-0039), and with a fresh runspace per file the proof took most of a run: 188 of 196 seconds for the Azure Landing Zones Library's 193 definitions, on 12 processors. Measured:

* A fresh runspace and import cost 1.2 to 2.5 seconds per file, against about 15 ms to run the same file in a runspace that has already compiled one. The compile itself took 6 ms.
* Parallel runspaces contend within the process: 24 files took 61 seconds one at a time, 30 seconds 4 at a time, and 35 seconds 12 at a time.
* Each import leaves its classes' dynamic assembly loaded (ADR-0006), one per file.

So the proof passes `-ReuseRunspace`: each runspace imports Bylaw once, then compiles one file after another, with `Reset-BylawFrontEnd` between them, at most 2 at once. The reason for fresh runspaces doesn't apply, because these files are Bylaw's own output: keyword calls and literals, with no dot-sourced helpers or code from the author, so they leave no state behind for the next file. Each file still runs in its own `PowerShell` instance, by path, from its own folder. The Azure Landing Zones Library now converts in about 26 seconds: 25.5 with 2 runspaces, 25.9 with 3, 28.6 with 4, 34.7 with 1 and 41.7 with 12. What remains is mostly the conversion itself and the comparison, about 20 seconds together.

`Build-Bylaw` still uses a fresh runspace per file, because it compiles author's files.

## More Information

Parallel compilation depends on the two rules in ADR-0006. Before those rules, two runspaces importing Bylaw at the same moment defined the classes from one shared parse, and the definitions mixed: for example, a `BylawPolicy` ended up deriving from the other runspace's `BylawNode`. Now each runspace parses its own copy, so nothing is shared to race on. Before adopting parallel compilation, 30 builds of 12 files, 12 at a time and flushing PowerShell's script cache between rounds, all succeeded with identical output.
