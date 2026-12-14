---
status: accepted
date: 2026-12-14
decision-makers: Bylaw maintainers
---

# A large build compiles in worker processes with server garbage collection

## Context and Problem Statement

Each file compiles in a fresh runspace that imports Bylaw (ADR-0014). The imports allocate heavily, and PowerShell runs .NET's workstation garbage collector, whose collections stop every thread in the process. So in one process about 2 processors are busy however many files compile at once, and more than 4 at once makes a build slower (ADR-0065).

.NET's server garbage collector collects on every processor at once and scales with them. It is chosen when .NET starts, with `DOTNET_gcServer=1`, so a module can't turn it on for the process it was imported into.

How can a large build use the processors it has, without giving up a fresh runspace per file?

## Decision Drivers

* Each file still compiles in a fresh runspace that imports Bylaw (ADR-0014).
* Output, warnings and errors are exactly the same as compiling in the caller's process.
* Nothing to set up: no environment variable for the user to set before starting PowerShell.
* A small build, such as the VS Code extension's one file, is no slower.
* Ctrl+C stops the build and leaves no processes behind.

## Considered Options

* Worker processes with server garbage collection, for large builds
* Tell users to set `DOTNET_gcServer=1` themselves
* Worker processes with the workstation garbage collector

## Decision Outcome

Chosen option: "Worker processes with server garbage collection, for large builds", because it made large builds a quarter to a half quicker, with the same output, and needs nothing from the user.

* When `-ThrottleLimit` isn't given, a build of 40 or more files compiles in worker processes. The caller's process doesn't need them when it already uses server garbage collection, or has one processor.
* There is one worker for every 6 processors, at least 1 and at most 4, and no more than one for every 40 files. Each compiles up to 4 files at once, or as many as there are processors if fewer. On GitHub's 4-processor runners that is 1 worker; on 12 processors, 2.
* A worker is a `pwsh` process started the way `Start-Job` starts one, through `PowerShellProcessInstance` and an out-of-process runspace, with `DOTNET_gcServer=1` and the caller's execution policy in its environment. It imports Bylaw from the same manifest as the caller, reads the alias snapshot and role map from their files, and compiles its share of the files with `Invoke-BylawFileInRunspace`, exactly as the caller would: a fresh runspace each, by path, in restricted mode when the build is.
* Only plain data crosses back, serialized with `PSSerializer` to depth 64. The caller turns the diagnostics back into `BylawDiagnostic`s and puts the results in file order. The checks across the build, suppressions and writing the files happen in the caller, as before.
* The caller shows progress across the workers. Ctrl+C stops them, and disposing each process instance ends its process.
* If a worker can't start or fails, as in a host with no `pwsh` beside it, the files compile in the caller's process instead, with `-Verbose` saying why.
* An explicit `-ThrottleLimit` compiles in the caller's process, that many at once, as before. `-ThrottleLimit 1` remains the way to build files that change process-wide state one at a time.

### Measurements

The Azure Landing Zones Library's 151 converted policies, with Bylaw 1.2.0:

| | Time |
|---|---|
| windows-latest, 4 processors: in the caller, 2 at once (ADR-0065's default) | 107 s |
| windows-latest: one process with server garbage collection, 4 at once | 63 s |
| 12-processor workstation: in the caller, 4 at once | 123 s |
| 12-processor workstation: 1 worker, 4 at once | 85 s |
| 12-processor workstation: 1 worker, 8 or 12 at once | 84 to 87 s |
| 12-processor workstation: 3 workers with the workstation collector, 2 at once each | 98 s |
| 12-processor workstation: 2 workers, 4 at once each | 61 s |

The same files built from source with this decision's code, `Build-Bylaw` with its default against `-ThrottleLimit` in the caller's process:

| | Default, in workers | In the caller |
|---|---|---|
| windows-latest, 4 processors: 1 worker, 4 at once, against 2 at once | 87 to 95 s | 121 s |
| ubuntu-latest, 4 processors: 1 worker, 4 at once, against 2 at once | 75 to 79 s | 102 s |
| 12-processor workstation: 2 workers, 4 at once each, against 4 at once | 37 s | 72 s |

A worker costs a few seconds to start and import Bylaw, about 8 seconds on the workstation, where 12 files took 18 seconds in a worker and 9.9 in the caller. It saves about a quarter of a second a file, so it pays for itself at about 30 files; the threshold is 40.

### Consequences

* Good, because a large build takes about a quarter less time than after ADR-0065 on a 4-processor runner, and half the time on 12 processors.
* Good, because the files still compile in fresh runspaces, so ADR-0014's isolation is unchanged, and a file that changes process-wide state affects only the worker's process, not the caller's.
* Bad, because a large build starts processes, which some locked-down environments may not allow. The build then compiles in the caller's process, more slowly.
* Bad, because the results are serialized, so a property that didn't survive serialization would differ. Tests build the examples, and projects with errors, warnings and initiative member checks, both ways, and compare everything.

## Pros and Cons of the Options

### Tell users to set `DOTNET_gcServer=1` themselves

* Good, because it is no code: the caller's process scales on its own.
* Bad, because few would know to, and it has to be set before PowerShell starts, in every pipeline.

### Worker processes with the workstation garbage collector

* Good, because each process has its own collector, so processes don't stop each other.
* Bad, because it was slower than server garbage collection: 98 seconds with 3 workers, against 61 with 2.

## More Information

Measured on 2026-12-14 with `tests/Alz/converted/policy_definitions`, on GitHub's hosted runners and a 12-processor ARM64 Windows workstation. ADR-0065 sets how many files compile at once in the caller's process.
