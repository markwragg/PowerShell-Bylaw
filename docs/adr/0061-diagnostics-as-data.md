---
status: accepted
date: 2026-12-07
decision-makers: Bylaw maintainers
---

# Test-Bylaw checks files without building them, and returns every diagnostic as an object

## Context and Problem Statement

The VS Code extension (ADR-0060) will show BYL diagnostics in the Problems panel. It needs each diagnostic as data: its severity, code, message, file, line and column. `Build-Bylaw` is built for people at a console and for scripts that want compiled policies, not for this:

* **Errors aren't returned.** A failed build writes each error as a block on the host and throws one error record (ADR-0037). Its exception, `BylawCompileException`, has a `Diagnostics` property holding the errors as objects, but that isn't documented, and a script has to catch the error to reach it.
* **Warnings are lost when a build fails.** `-PassThru` returns warnings and Information on each policy's result, but it returns nothing when the build throws. An editor needs a file's errors and warnings together.
* **Locations are mostly precise.** A diagnostic from a keyword has the file, line and column of the keyword's call, such as column 13 for a misspelt `Field`, and the keyword's name. Some have a line but no column: file-level checks, suppression comments, and PowerShell syntax errors, though the parser knows their column. Settings errors and `-DefinitionScope` have no file.
* **Some checks need the whole project.** An editor builds the file just saved, but an initiative's member by name must be a policy in the build (BYL3120, ADR-0034), so building one file would report a member defined in another file as missing. BYL3145 and BYL3146, a policy that checks network security rules or an App Service setting one way in with no policy in the build checking the other (ADR-0053), would be reported wrongly in the same way. Building the whole project on every save is too slow: measured on 2026-12-07, a warm session builds one file in about 1.1 seconds, after a 5.5 second import, and the 37 examples in 21 seconds.

What should a tool that needs diagnostics, rather than policies, call?

## Decision Drivers

* Every diagnostic a build would report, errors, warnings and Information alike, as objects, without catching an error.
* The same checks as `Build-Bylaw`, from the same code, so an editor never disagrees with a build.
* Checking part of a project without false reports about the rest.
* No change to `Build-Bylaw`'s behaviour, which scripts and pipelines rely on.
* Usable from CI too, such as for GitHub annotations, not only from VS Code.

## Considered Options

* A new command, `Test-Bylaw`, that checks without writing or throwing
* `Build-Bylaw -PassThru` returns errors as objects too, and doesn't throw
* Document `BylawCompileException.Diagnostics` as the interface
* JSON diagnostics on standard output, such as `Build-Bylaw -DiagnosticFormat Json`

## Decision Outcome

Chosen option: "A new command, `Test-Bylaw`". It meets every driver, and it leaves `Build-Bylaw` as it is.

### The command

```powershell
Test-Bylaw [[-Path] <string[]>] [-Quiet] [-Partial] [-Restricted] [-WarningsAsErrors]
           [-IncludeSuppressed] [-Format <Epac|PlainJson>] [-DefinitionScope <string>]
           [-SettingsPath <string>] [-AliasCachePath <string>] [-RoleCachePath <string>]
           [-AllowUnknownAlias] [-ThrottleLimit <int>]
```

* It runs `Build-Bylaw`'s steps up to its report: discovery, settings, compiling each file in its own runspace, the checks across the build, and suppressions. It never writes output files, never writes diagnostic blocks to the host, and doesn't throw for a problem a build would report.
* The steps move into one internal function that both commands call. `Build-Bylaw` then reports, throws and writes as it does today.
* Its parameters are `Build-Bylaw`'s, without the ones about output (`-OutputPath`, `-InitiativeOutputPath`, `-PassThru`). `-Format` stays, since EPAC output has checks of its own (BYL4xxx). `bylaw.json` is read as a build reads it, including `restricted` and `warningsAsErrors`.
* It throws only for a misuse of the command itself, such as a `-ThrottleLimit` of 0, as any command does.
* **`-Quiet`** returns one Boolean instead of the diagnostics: `$true` when a build of the same files would succeed. That is, no errors, and, with `-WarningsAsErrors` or `warningsAsErrors` in `bylaw.json`, no warnings either. PowerShell 7's `Test-Connection` works the same way, returning objects by default and a Boolean with `-Quiet`. So a script can write `if (-not (Test-Bylaw ./policies -Quiet)) { ... }`. With `-Partial`, it answers for the checks that were made.

### The name

`Test-Bylaw`, beside `Build-Bylaw` and `ConvertTo-Bylaw`: the language's main commands are a verb and `Bylaw`, and a user who wants to check their files without building them would look for it. PowerShell's approved verbs describe Test as verifying "the operation or consistency of a resource", which is what it does.

* Many Test commands return only a Boolean, such as `Test-Path`. `-Quiet` gives that, and the default returns objects, as `Test-Connection` does.
* `Get-BylawDiagnostic` was considered. It reads as a lookup, like `Get-BylawAlias`, and is harder to find.
* ADR-0038, still proposed, names its command `Test-BylawPolicy`. Next to `Test-Bylaw`, that reads as the same check on one policy, though it evaluates how a policy behaves against a resource. It should be renamed when ADR-0038 is accepted. `Invoke-BylawTest` fits if that command grows to run a set of behaviour tests, as `Invoke-Pester` does. `Test-BylawCompliance` fits if it stays one policy evaluated against one resource. ADR-0038's review on 2026-12-08 chose `Test-BylawCompliance`.

### What it returns

One object per diagnostic, `Bylaw.Diagnostic`, flat so that `ConvertTo-Json` and CI annotations need no knowledge of Bylaw's classes:

| Property | |
|---|---|
| `Severity` | `Error`, `Warning` or `Information`, as a string |
| `Code` | Such as `BYL2001` |
| `Message` | As the console shows it |
| `File` | Full path, or empty for a diagnostic about the command's input, such as `-DefinitionScope` |
| `Line`, `Column` | 1-based; 0 when not known. `Column` is where the keyword's call starts |
| `Keyword` | The keyword the diagnostic is about, such as `Field`, or empty |
| `HelpUri` | The code's section of the documentation site, for the installed version |
| `Suppressed`, `SuppressionReason` | With `-IncludeSuppressed`: whether a suppression hid it, and why (ADR-0054) |

* Errors, warnings and Information are all returned. A warning that `-WarningsAsErrors` or `warningsAsErrors` would make fail a build stays a warning in the objects, so an editor shows it as one; `-Quiet` counts it as a failure.
* Suppressed diagnostics are left out, as a build leaves them out, unless `-IncludeSuppressed`.
* The order is fixed: by file, line, column and code, so the same input gives the same output (ADR-0009).
* `ToString()` gives the line the console's error message has, `file:line [Keyword] CODE: message`.
* At the console, they print as a table of severity, code, line and message for each file, under the file's path from the current folder, or its full path when it is outside it, as `Get-ChildItem` prints a table for each folder (`Bylaw.Format.ps1xml`). A line that isn't known, such as for a JSON definition, is left blank, and diagnostics about the command's input are under `(none)`. Added 2026-12-19: a single table, with no file, gave no way to tell which file a problem was in when several were checked.
* A folder with no `.bylaw.ps1` files returns nothing, and writes the PowerShell warning `Build-Bylaw` writes, so a caller can tell "nothing found" from "nothing checked" by `-WarningVariable`.

### Checking part of a project

`-Partial` says the files given are part of a larger build, so checks whose finding rests on something being absent from the build are skipped:

* BYL3120: an initiative's member by name that isn't in the build (ADR-0034);
* BYL3145 and BYL3146: a policy that checks one way in, with no policy in the build checking the other (ADR-0053).

Everything else is checked as usual, including members by name that are in the build. A full build, such as in CI, still makes every check. Each check that `-Partial` skips is listed in its diagnostic's documentation, and a test fails when a new check depends on the build's contents without saying whether `-Partial` skips it.

### Columns

PowerShell syntax errors get their column from the parser, and file-level diagnostics keep column 0. An editor underlines from `Column` to the end of the word there, or the whole line when it is 0.

### Consequences

* Good, because the extension's diagnostics are the build's own, from the same code, with every severity, in one call.
* Good, because `Build-Bylaw` doesn't change, so no script or pipeline breaks.
* Good, because CI can annotate pull requests with the same objects: `Test-Bylaw | ForEach-Object { "::$($_.Severity.ToLower()) file=$($_.File),line=$($_.Line)::$($_.Code) $($_.Message)" }`, with Information mapped to `notice`.
* Good, because `-Partial` makes checking one file honest: it skips what it can't know, rather than reporting it wrongly.
* Bad, because a command is added, and its parameters must follow `Build-Bylaw`'s. A test compares the two commands' parameters.
* Bad, because `-Partial` hides a missing member until a full build. The extension can offer a full check of the workspace, by hand or when idle.
* Neutral, because checking a file still takes about a second, in a fresh runspace (ADR-0014). The extension keeps one PowerShell session, so the import is paid once.

### Confirmation

* A test runs both commands over the examples, the golden folders and fixtures that fail, and compares their errors and warnings.
* Unit tests for the object's properties, the order, `-IncludeSuppressed`, `-Partial`'s skipped checks, the column of a syntax error, and `-Quiet` with and without `-WarningsAsErrors`, agreeing with whether `Build-Bylaw` succeeds.
* A test that `Test-Bylaw`'s parameters are `Build-Bylaw`'s, less the ones it leaves out.

## Pros and Cons of the Options

### `Build-Bylaw -PassThru` returns errors as objects, and doesn't throw

* Good, because no new command.
* Bad, because a script that relies on a failed build throwing would carry on as if it had passed. During the beta that is allowed, but it is the most common way to use `Build-Bylaw` in a pipeline.
* Bad, because `-PassThru`'s results are per policy, and a file that fails to compile has no policy to hang its errors on.

### Document `BylawCompileException.Diagnostics`

* Good, because nothing changes in the code.
* Bad, because warnings are still lost when a build fails, and a caller has to catch an error to reach the diagnostics.
* Bad, because the exception's class becomes part of the interface, and the diagnostics are nested objects rather than flat ones.

### JSON diagnostics on standard output

* Good, because a tool that doesn't host PowerShell could read them.
* Bad, because Bylaw needs PowerShell to build anyway, and `Test-Bylaw | ConvertTo-Json` gives the same JSON.
* Bad, because a JSON format is another output whose shape must stay stable, beside the objects.

## More Information

* The extension's use of it is step 3 of the editor support in `SPEC.md`'s Milestone 11.
* Related: [ADR-0009](0009-deterministic-output.md), [ADR-0014](0014-runspace-isolation.md), [ADR-0034](0034-initiative-member-checks.md), [ADR-0037](0037-wiki-documentation.md), [ADR-0047](0047-restricted-mode.md), [ADR-0053](0053-diagnostics-from-linter-rules.md), [ADR-0054](0054-suppressing-diagnostics.md), [ADR-0060](0060-vs-code-extension-in-this-repository.md)
