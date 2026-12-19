# Compatibility: what 1.0 promises

Bylaw follows [semantic versioning](https://semver.org/). From 1.0, a minor or patch release doesn't break what this page lists: a policy that builds keeps building to the same files, and a script or pipeline that uses Bylaw keeps working. Anything that would break it waits for the next major version, and the changelog says so.

It holds from 1.0.0. The betas, 0.11.0-beta and 0.12.0-beta, held to it too.

## What doesn't change in a minor or patch release

### Your policies and their output

- **The language.** Every keyword, its parameters, their names and positions, and what they mean. New keywords, parameters and operators may be added.
- **The output.** The same source files and settings build to the same files, byte for byte, on every operating system ([ADR-0009](decisions/0009-deterministic-output.md)). A new release may make new input valid, but doesn't change what existing input builds to, except to fix output that is wrong, as below. Nothing is added to a definition unless you turn it on, as `"provenance": true` does.
- **The language version.** `languageVersion` in `bylaw.json` pins what your policies mean ([ADR-0012](decisions/0012-language-versioning.md)). 1.0 is language version `1.0`. A later minor language version only adds things; a change to the meaning of existing input needs a new major language version, which you choose by changing `languageVersion`. A module release that supports a language version keeps supporting it until a major release.
- **Output file names and folders.** One file per policy or initiative, named after it, in folders that mirror the sources, or with `.policy.json` and `.initiative.json` when `fileSuffix` is on ([ADR-0011](decisions/0011-output-formats-and-layout.md)).
- **Restricted mode.** A file that builds with `-Restricted` keeps building with it ([ADR-0047](decisions/0047-restricted-mode.md)). New keywords join what restricted mode allows.

### Your scripts and pipelines

- **The commands.** `Build-Bylaw`, `ConvertTo-Bylaw`, `Get-BylawAlias`, `New-BylawTest`, `Test-Bylaw`, `Test-BylawCompliance`, `Update-BylawAliasCache` and `Update-BylawRoleCache`, with their parameters, and the Pester assertions `Should -BeCompliantWith`, `-ViolatePolicy` and `-NotApplyTo`, names and positions. New parameters may be added, never required ones.
- **What they return.** The properties of `Build-Bylaw -PassThru`'s results, `ConvertTo-Bylaw`'s results and `Get-BylawAlias`'s results, and of the diagnostics in them: `Code`, `Severity`, `Message`, `Location` and `HelpUri`. The properties of `Test-Bylaw`'s diagnostics: `Severity`, `Code`, `Message`, `File`, `Line`, `Column`, `Keyword`, `HelpUri`, `Suppressed` and `SuppressionReason`, and that `-Quiet` returns whether a build would succeed. The properties of `Test-BylawCompliance`'s results: `Policy`, `Resource`, `Result`, `Applies`, `Effect`, `Reason`, `Summary`, `Trace`, `Remediated` and `Operations`. New properties may be added.
- **`bylaw.json`.** Every key and what it means. New keys may be added. An unknown key stays an error, so a misspelling is never ignored.
- **Diagnostic codes.** A code always means the same check. Codes are never reused or renumbered. A check that is removed keeps its code retired. Each code's `HelpUri` keeps leading to its page.
- **Severities.** A warning or Information never becomes an error, so a build that passes keeps passing, unless you use `-WarningsAsErrors` (see below). An error may become a warning, when Azure is found to accept what it reported, which only lets more builds pass.
- **Suppressions.** A `# bylaw-suppress` comment or `suppress` entry keeps suppressing the same code ([ADR-0054](decisions/0054-suppressing-diagnostics.md)).

## What a minor release may change

- **New warnings and Information.** A minor release may add checks, as warnings or Information, for things that are probably wrong. With `-WarningsAsErrors` or `"warningsAsErrors": true`, a new warning can fail a build that passed. Suppress it, or fix what it reports. Pin the module version in pipelines that can't take that.
- **New errors, only for what Azure rejects.** A new check is an error only if Azure rejects the definition when it is created or assigned, measured in a sandbox first, so the build was already producing something that couldn't be deployed: the error moves that failure to the build, with the line to fix. Something Azure accepts but that misbehaves when evaluated starts as a warning, as does anything else. If an error turns out to be wrong, a patch release makes it a warning.
- **New errors for security fixes.** If Bylaw lets a build do something unsafe, such as writing files outside the project in restricted mode, a minor or patch release may make it an error, even though Azure would accept the output. The changelog calls it a security fix and names the error code.
- **Fixes to wrong output.** If Bylaw builds a definition that doesn't do what the source documents, or that Azure rejects, a minor or patch release may fix it, which changes that output, so EPAC redeploys it. The changelog lists every such change under "Output changes", with the source it affects. Only wrong output is changed this way: output that is right but could be written more simply, or in another order, stays as it is until a major release or a new language version.
- **Messages and console output.** The wording of a diagnostic's message, the console's error blocks and summary line, and progress. Scripts should read `Code` and `Severity`, not parse `Message`.
- **`ConvertTo-Bylaw`'s files.** The `.bylaw.ps1` it writes for a definition may read differently in a later release, as it learns to write more of the language. Each file is still proved to build to the same rule.
- **`Test-BylawCompliance`'s results.** The evaluator is a second implementation of Azure's rules, tested against answers recorded from Azure ([ADR-0038](decisions/0038-policy-behaviour-tests.md)). A release may decide what was `Inconclusive`, and may change a result found to differ from Azure's, so that it matches Azure. A behaviour test that passed can then fail, because it was checking an answer that Azure wouldn't give. The changelog lists each change to a result. The text of a `Reason` and of each step in `Trace` is a message, and may change like one.
- **The bundled alias snapshot and role map.** A release may refresh them from Azure. A refresh adds types and aliases; one Azure has removed may then be reported, as Azure would reject it. Point `aliasCache` and `roleCache` in `bylaw.json` at your own copies to keep them fixed.
- **The lowest PowerShell version.** Bylaw runs on PowerShell 7.2 or later, and CI runs its tests on 7.2 as well as the current version. A minor release raises that only when Bylaw needs something an older version lacks, or when it can no longer be tested there, and the changelog says so a release ahead. `Install-PSResource` then refuses to install it on an older PowerShell, rather than installing something that half works.

## What isn't covered

- Anything not exported by the module: private functions, Bylaw's classes, the compiler's intermediate forms, and files inside the module folder.
- The documentation site's pages other than the diagnostic pages `HelpUri` links to, and the policy gallery.
- Pre-release versions, such as `-beta`, as far as semantic versioning goes. The betas are meant to hold, as above.
- Behaviour that contradicts this page or the documentation. That is a bug, and is fixed.
