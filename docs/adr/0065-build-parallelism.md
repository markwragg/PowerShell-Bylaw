---
status: accepted
date: 2026-12-14
decision-makers: Bylaw maintainers
---

# Build-Bylaw compiles half as many files at once as there are processors, at most 4

## Context and Problem Statement

`Build-Bylaw` compiles each file in a fresh runspace (ADR-0014), several at once. Until now it compiled as many at once as there are processors, at most 16. A build of the Azure Landing Zones Library's 151 converted policies took 337 seconds on GitHub's 4-processor runners, and 2 at once took 107.

How many files should a build compile at once by default?

## Decision Drivers

* Most builds run on small CI runners: GitHub's hosted runners have 2 or 4 processors.
* An author's files still compile in fresh runspaces (ADR-0014), so each one imports Bylaw.
* `-ThrottleLimit` still overrides the default, and output is the same at any throttle limit.

## Considered Options

* Half the processors, at most 4
* One per processor, at most 16, as before
* Always 2
* Parse Bylaw once and share it between the runspaces

## Decision Outcome

Chosen option: "Half the processors, at most 4", because it was quickest, or within a few per cent of it, everywhere it was measured.

`Test-Bylaw` uses the same default. `ConvertTo-Bylaw`'s proof and the gallery's Bicep build keep at most 2, which was quickest for their reused runspaces (ADR-0014).

### Measurements

Each file's runspace imports Bylaw, which parses about 0.4 seconds of script and allocates heavily: about 19 gen0 garbage collections a file. PowerShell runs .NET's workstation garbage collector, whose collections stop every thread in the process, so runspaces compiling at once mostly wait for each other. However many run at once, about 2 processors are busy.

The Azure Landing Zones Library's 151 converted policies, with Bylaw 1.2.0, on GitHub's hosted 4-processor runners:

| Files at once | windows-latest | ubuntu-latest |
|---|---|---|
| 1 | 145 s | 157 s |
| 2 | 107 s | 114 s |
| 3 | 144 s | 147 s |
| 4 | 337 s | 348 s |
| 6 | 1,243 s | killed by the runner (exit code 137) |
| 8 | 5,977 s | |

At 6 and 8 at once the processors were nearly idle: 0.4 and 0.1 busy.

On a 12-processor ARM64 Windows workstation:

| Files at once | 12 files | 48 files |
|---|---|---|
| 1 | 25.6 s | |
| 2 | 13.6 s | 52.6 s |
| 4 | 9.9 s | 39.4 s |
| 12 | 9.8 s | 41.2 s |

So the best throttle grows with the processors but stops gaining at about 4, and going past it can cost far more than it saves. Half the processors, at most 4, gives 2 on a 4-processor runner, 1 on a 2-processor one, and 4 on the workstation.

### Consequences

* Good, because a large build on a 4-processor runner takes a third of the time it did.
* Good, because a build no longer risks running out of memory from many runspaces each holding a copy of Bylaw.
* Bad, because a machine with many processors can't use them all in one process. Server garbage collection, which collects on every processor at once, built the same 151 files in 63 seconds 4 at once on the Windows runner, against 107. A module can't turn it on for its own process: it is set before .NET starts, with `DOTNET_gcServer=1`. ADR-0066 compiles large builds in worker processes that have it.

## Pros and Cons of the Options

### One per processor, at most 16, as before

* Good, because it was a little quicker for small builds on many processors: 12 files took 9.8 seconds 12 at once, against 9.9 4 at once.
* Bad, because on a 4-processor runner it made a large build 3 times slower than 2 at once, and on more processors than that it can stall the build or exhaust memory.

### Always 2

* Good, because it was quickest on the runners.
* Bad, because on 12 processors 4 at once was 25 to 30 per cent quicker.

### Parse Bylaw once and share it between the runspaces

Tried and rejected. A shared parse still defines Bylaw's classes again in each runspace, while the shared functions keep the first runspace's types, so a value fails to convert to its own type, with or without `[NoRunspaceAffinity()]`. Classes defined once in the calling runspace can't be found from the compile runspaces. Sharing them would mean writing Bylaw's 52 classes in C#.

## More Information

The measurements came from `Build-Bylaw -Format PlainJson -AllowUnknownAlias -ThrottleLimit <n>` over `tests/Alz/converted/policy_definitions`, on 2026-12-14.
