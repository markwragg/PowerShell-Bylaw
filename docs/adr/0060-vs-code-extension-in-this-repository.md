---
status: accepted
date: 2026-12-07
decision-makers: Bylaw maintainers
---

# The VS Code extension lives in this repository, in editors/vscode, and is released on its own

## Context and Problem Statement

Milestone 11 plans a VS Code extension: snippets for the keywords and common patterns, BYL diagnostics in the Problems panel from `Build-Bylaw`, and a preview of the compiled JSON beside the file. `SPEC.md` said it would be "in its own repository and released on its own", but no decision recorded why. Where should its code live, and how is it tested and released?

Every part of the extension depends on the module:

* Its snippets use the keywords, and go stale when one is renamed or changes its parameters.
* Its diagnostics read what `Build-Bylaw` reports, and its preview reads what it writes.

The Agent Skill has the same problem, and it was kept in this repository, "versioned with the language it teaches" (Milestone 11). `tests/Build/Skill.Tests.ps1` compiles every pattern it teaches, so a rename that would break it fails the pull request that makes it.

The extension also brings what the repository doesn't have:

* A Node and TypeScript toolchain. CI today is PowerShell only, plus Python for the documentation site, and runs on every pull request (`ci.yml`).
* A release to the VS Code Marketplace, with its own version numbers and its own way to publish. The module is released to the PowerShell Gallery by a `## !Deploy` heading in `CHANGELOG.md` (ADR-0036).

## Decision Drivers

* What the extension offers stays true of the language. A change that would break a snippet fails the pull request that makes it, as for the skill.
* A change to the diagnostics or the output, and the extension's fix for it, can land together.
* A pull request that doesn't touch the extension doesn't wait for a Node build.
* The extension can be released without a module release, and a module release doesn't need an extension release.
* Only the extension's release can publish to the Marketplace.

## Considered Options

* In this repository, in `editors/vscode`, with its own workflow and release
* A repository of its own
* In this repository, built and released with the module

## Decision Outcome

Chosen option: "In this repository, in `editors/vscode`, with its own workflow and release". It is the only option that tests the snippets against the language in the same pull request, and it keeps Node out of the main CI and the Marketplace token out of every other job.

### Layout

* The extension is in `editors/vscode`: its manifest, source, snippets, tests and `CHANGELOG.md`, which the Marketplace shows. `editors/` leaves room for another editor later, though none is planned.
* The module's package doesn't include it. `Package` builds from `src`, so nothing changes there.

### Tests

* **Snippets, in the main CI:** a Pester test, `tests/Build/VsCodeSnippets.Tests.ps1`, reads the snippets file, which is JSON. It compiles each snippet, with its placeholders filled by their defaults, in restricted mode, with no warnings, as `Skill.Tests.ps1` does for the skill's patterns. Every keyword's name must be one the module exports. This needs no Node, so it runs on every pull request, where a keyword change happens.
* **The extension itself, in its own workflow,** `.github/workflows/vscode.yml`. It runs on pull requests and pushes that change `editors/vscode/**` or the workflow, and by hand. It installs Node, builds, lints and runs the extension's tests against the module from the same commit.

### Release

* An `editors/vscode` release is a `vscode-v<version>` tag, such as `vscode-v0.1.0`, made after its `CHANGELOG.md` and `package.json` have the version. `vscode.yml` publishes on that tag, and only on that tag.
* It publishes as the Marketplace publisher `Bylaw`, verified for bylaw.cloud, with Trusted Publishing: the publisher trusts GitHub's OIDC token from `vscode.yml` in this repository, in a GitHub environment, `vscode-marketplace`, that only `vscode-v*` tags can deploy to. No token is stored, and no other workflow, or this one from a branch, can publish. Azure DevOps retired the global personal access tokens the Marketplace used on 1 December 2026.
* The extension's version numbers are its own. Its `CHANGELOG.md` gives the oldest Bylaw version it supports, and the extension says so when the installed module is older.
* The module's release process (ADR-0036) is unchanged. A `vscode-v*` tag doesn't publish the module, and `## !Deploy` doesn't publish the extension.

### Running Bylaw

* The extension doesn't bundle Bylaw. It uses the module the user has installed, as the PowerShell extension's argument completers do (ADR-0057). How it calls `Build-Bylaw` and reads its diagnostics is decided when it is built.
* Building a `.bylaw.ps1` file runs it (ADR-0014). In a workspace VS Code doesn't trust, the extension builds only in restricted mode (ADR-0047), or not at all, never as an ordinary build.

### Consequences

* Good, because a keyword change that breaks a snippet fails its own pull request, and the extension can never teach syntax the language doesn't have.
* Good, because a change to diagnostics or output and the extension's fix are one pull request, reviewed together.
* Good, because pull requests that don't touch the extension don't pay for Node, and only a tag release can publish.
* Bad, because the repository has two toolchains and two release processes. Contributors to the extension need Node, and the release notes for each live apart.
* Bad, because the extension's issues and the module's share one tracker. A label, `vscode`, separates them.
* Neutral, because it can still move to a repository of its own if it gains contributors of its own, or its CI comes to dominate. The folder and the separate workflow keep that move simple.

### Confirmation

The snippet test in the main CI, `vscode.yml` running only on changes to `editors/vscode`, and the `vscode-marketplace` environment's deployment rule allowing only `vscode-v*` tags.

## Pros and Cons of the Options

### A repository of its own

* Good, because its toolchain, issues and releases are wholly separate, and publishing is trusted for a repository with nothing else in it.
* Bad, because its snippets are tested against a released module, so a rename is found only after it ships, when the extension is already wrong.
* Bad, because a change to diagnostics or output and the extension's fix are two pull requests in two repositories, released in an order someone has to remember.
* Bad, because the deferred move to an organisation would move two repositories rather than one.

### In this repository, built and released with the module

* Good, because one version number and one release.
* Bad, because every pull request would need Node, and every module release would publish an extension, changed or not.
* Bad, because a fix to the extension would wait for a module release, which is the reason the skill isn't shipped in the module either.

## More Information

* `SPEC.md`, Milestone 11: editor support.
* Related: [ADR-0014](0014-runspace-isolation.md), [ADR-0036](0036-release-process.md), [ADR-0047](0047-restricted-mode.md), [ADR-0057](0057-argument-completion.md)
