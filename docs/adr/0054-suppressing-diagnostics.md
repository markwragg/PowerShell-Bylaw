---
status: accepted
date: 2026-12-02
decision-makers: Bylaw maintainers
---

# Suppressing a diagnostic someone has accepted

## Context and Problem Statement

There's no way to silence a Bylaw diagnostic (#143). Once someone has read a warning and decided the policy is right, such as BYL3041 on a policy that denies a whole resource type, or BYL3040 on a location check meant to run under `Mode = 'All'`, it prints on every build for good. People who see the same accepted warnings every time learn to skim past them, including new ones that matter. The `Information` severity (ADR-0053) keeps "nice to know" out of the way, but a warning is still a warning after someone has judged it.

The opposite need exists too: a pipeline that wants a clean build to mean no warnings has no way to say so.

How should a project suppress a diagnostic it has accepted, and how should a pipeline ask for no warnings at all?

## Decision Drivers

* An error is something Azure rejects or Bylaw can't compile, so it can never be suppressed.
* The narrower a suppression, the less it hides by accident: a new instance of the same warning elsewhere should still show.
* Why it was accepted should be in the source, where a reviewer reads it, as PSScriptAnalyzer's `SuppressMessageAttribute` takes a justification.
* A suppression that no longer matches anything should be noticed, or suppressions pile up.
* Tools and CI should still see what was suppressed.
* It must work for the diagnostics checked across the build, such as BYL3145, which point at a policy's first line.
* A policy file should still describe only the policy. What compiles to the definition shouldn't change.

## Considered Options

* A comment in the `.bylaw.ps1` file, at the line a diagnostic points to, and a list in `bylaw.json` for the whole project
* A `Suppress` keyword in a `Policy` or `Initiative` block
* Only a list in `bylaw.json`
* A `-Suppress` parameter on `Build-Bylaw`

## Decision Outcome

Chosen option: "A comment in the `.bylaw.ps1` file, and a list in `bylaw.json`", because it is as narrow as a single statement where that's what's meant, needs a reason in both places, and adds nothing to the language.

### In a file: a comment

```powershell
Policy 'deny-public-ip' {
    # bylaw-suppress BYL3041: denies every public IP address, by design
    Resource 'Microsoft.Network/publicIPAddresses'
    Effect Deny
}
```

* `# bylaw-suppress <codes>: <reason>`, with one or more codes separated by commas. It applies to diagnostics at the line it is on, as a comment at the end of the statement, or at the next line that isn't blank or a comment, when it is on a line of its own.
* A diagnostic reported at a policy's first line, as the checks across the build are, is suppressed by a comment above the `Policy` line.
* Bylaw reads comments from the parser's tokens, so a comment inside a string isn't one.
* The reason is required. A comment without one, or with a code that isn't a Bylaw diagnostic, is a warning, since it suppresses nothing.

### For a project: `bylaw.json`

```json
{
  "suppress": {
    "BYL3029": "Parameters are kept for assignments that set them, though the rule doesn't use them yet."
  }
}
```

* A code and its reason, for every file in the project. For a team that has decided a warning doesn't apply to it at all. A missing or empty reason is BYL5xxx, as other bad settings are.

### Either way

* Only warnings and Information can be suppressed. Suppressing an error's code is a warning that says it has no effect.
* A suppressed diagnostic isn't shown and doesn't count as a warning. The summary line says how many were suppressed: `with 1 warning, 2 suppressed`. `-PassThru` results have them in `Suppressed`, each with its reason.
* A comment that suppressed nothing in a build is Information, so a stale one is found without failing anything. A `bylaw.json` entry isn't reported, since it is meant for diagnostics that may not occur in every build.
* `ConvertTo-Bylaw` doesn't suppress: its diagnostics are reported once, for the file it is writing. A converted file's own warnings (BYL6009) are reported whether or not a comment would suppress them later.

### Warnings as errors

* `Build-Bylaw -WarningsAsErrors`, or `"warningsAsErrors": true` in `bylaw.json`, fails the build when a warning that isn't suppressed remains, as an error does, so nothing is written. Information never fails it. This is for a pipeline that wants a clean build to mean no warnings.

### Consequences

* Good, because a reviewer sees each accepted warning, and why, at the line it is about.
* Good, because a suppression in a file is as narrow as one statement, and the same warning elsewhere still shows.
* Good, because the policy's definition, and so its JSON, is the same with or without suppressions.
* Bad, because a comment's syntax isn't checked by PowerShell: a misspelled `# bylaw-supress` is just a comment. Bylaw warns about a malformed `bylaw-suppress`, but can't see a misspelled one.
* Bad, because the build has to read each file's comments, and match diagnostics to lines, including those it adds across the build.

### Confirmation

Unit tests cover a comment at the end of a line, above a statement, above `Policy` for a diagnostic checked across the build, several codes, a missing reason, an error's code, a stale comment, a `bylaw.json` entry and a bad one, the summary, `-PassThru`'s `Suppressed`, and `-WarningsAsErrors` with a warning, a suppressed warning and Information.

## Pros and Cons of the Options

### A `Suppress` keyword in a `Policy` or `Initiative` block

`Suppress BYL3041 -Reason 'denies every public IP address, by design'`.

* Good, because PowerShell checks it: a misspelled keyword is an error.
* Bad, because it applies to the whole policy, not one statement, so a second instance of the warning in the same policy is hidden too.
* Bad, because it is the one statement in a policy that says nothing about the policy, and every tool that reads the language, such as `ConvertTo-Bylaw` and the gallery, would have to know to ignore it.

### Only a list in `bylaw.json`

* Good, because it is one place, and simple.
* Bad, because it is the whole project or nothing, so accepting one policy's BYL3041 hides BYL3041 everywhere, including where a `Require` really is missing.

### A `-Suppress` parameter on `Build-Bylaw`

* Good, because it needs nothing in the files.
* Bad, because the decision lives in a pipeline, not the source, where a reviewer can't see it, and a build run by hand reports differently from CI.

## More Information

* Issue #143. Related: the `Information` severity and the warnings moved to it (ADR-0053, #144).
* Other tools take the same approach: ESLint's `// eslint-disable-next-line rule -- reason` comments and its report of unused directives, and PSScriptAnalyzer's `SuppressMessageAttribute` with a justification.
* Accepted as proposed on 2026-12-02, with the comment syntax `# bylaw-suppress CODE[, CODE]: reason`, and a comment above `Policy` applying only to diagnostics at the policy's first line. The diagnostics about suppressions are BYL5050 (a comment that can't apply), BYL5051 (one that suppressed nothing, Information), BYL5052 (an error named in a suppression) and BYL5008 (an invalid `suppress` or `warningsAsErrors` setting).
