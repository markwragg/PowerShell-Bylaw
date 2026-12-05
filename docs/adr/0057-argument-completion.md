---
status: accepted
date: 2026-12-04
decision-makers: Bylaw maintainers
---

# Argument completion for keywords, from native completers that read the syntax tree

## Context and Problem Statement

Writing a policy means knowing names: the resource type, its fields as `Field` takes them, the effects, the values `Mode` and `Parameter -Type` take, and the policy's own parameters for `Param`. Today they come from the documentation and `Get-BylawAlias`. An editor could offer them as you type, as it does for other PowerShell commands, through argument completion. That is the first item in Milestone 10's editor support, and it works in any editor that uses PowerShell Editor Services, which uses the same completion engine as `TabExpansion2`.

Bylaw's keywords make this harder than usual. They are private functions, defined only while a `Policy` or `Initiative` block runs, so they don't leak into the session or clash with other modules (ADR-0005). While someone is editing a policy, nothing is running, so PowerShell doesn't know `Field`, `Must` or `Resource` exist.

Measured with `TabExpansion2` on 2026-12-04, with Bylaw imported, inside a `Policy` block:

| Where Tab is pressed | What PowerShell offers |
|---|---|
| `Policy 'p' -` (an exported command) | Its parameters |
| `Fiel` (a keyword's name) | Nothing |
| `Must -B` (a keyword's parameter) | Nothing |
| `Field ` or `Effect ` (a keyword's argument) | File names from the current folder |
| `Resource 'Microsoft.St` | Nothing |
| `Get-BylawAlias Microsoft.Sto` (an exported command) | Nothing: it has no completer |

The file names are the worst of these: PowerShell offers them for any argument of a command it doesn't know, so completion is misleading, not just missing.

What can make completion work, without undoing ADR-0005?

## Decision Drivers

* Keywords stay out of the session outside a policy, as ADR-0005 decided.
* Completion never runs the file. It reads the syntax tree, as restricted mode's check does (ADR-0047), so completing in a file nobody has reviewed is safe.
* It answers within a keypress. Loading the alias snapshot took 482 ms the first time in a session, and a lookup 30 to 150 ms after that.
* It offers what the build would accept: the fields of the type the field resolves against, the effects the keyword allows, the parameters the policy declares.
* It works in any editor that uses PowerShell Editor Services, not only in VS Code.

## Considered Options

* Native argument completers for each keyword's name, which read the command's syntax tree
* Argument completers by command and parameter name
* Exported stub functions with each keyword's parameters, which throw outside a policy
* Completion only in the planned VS Code extension

## Decision Outcome

Accepted on 2026-12-04.

Chosen option: "Native argument completers for each keyword's name", because it is the only option that completes keyword arguments without exporting the keywords. Parameter names, such as `-Be` after `Must -B`, aren't completed: that would need the stubs below, which ADR-0005 rejected for the same names.

### How it works

* **Registration.** On import, the module registers `Register-ArgumentCompleter -Native` for every keyword name. A native completer is looked up by the command's name alone, so it is called even though the keyword doesn't exist at completion time. Measured: `Field <Tab>` and `Must -Be <Tab>` called it, with the command's syntax tree. It isn't called for a word that starts with `-`, so it can't offer parameter names, and PowerShell offers none either.
* **Which argument.** The completer is given the command's syntax tree and the cursor. It works out which parameter is being completed from the elements before the cursor: the parameter name before it, or the position, from the keyword's own parameter metadata, which the module can read.
* **Context.** For a field, it walks up the syntax tree to the enclosing `Resource`, and takes its type when it is a literal. Inside the block of `AuditIfNotExists` or `DeployIfNotExists`, fields resolve against the related type, as the build resolves them (ADR-0030), and inside `Count -Where` or `Each`, against the array's elements (ADR-0032). For `Param`, it reads the `Parameter` statements of the enclosing `Policy`. Nothing is run.
* **The alias snapshot.** The one `Get-BylawAlias` reads: your alias cache, then the bundled snapshot. The completer can't see which `bylaw.json` a file belongs to, so it doesn't read `aliasCache`. It loads the snapshot once, on the first completion that needs it, and keeps it for the session.
* **When it can't tell.** A type that isn't a literal, such as a variable, or a position it doesn't recognise, completes nothing, rather than file names. Built on 2026-12-05, this turned out to depend on the PowerShell version. A completer that returns nothing gets PowerShell's file names. From PowerShell 7.7, a completer that returns one empty string gets nothing, and Bylaw's completer does. Before 7.7, one empty string fails the whole completion ("completionText is null", found in CI on 7.6), so there Bylaw returns nothing, and file names still appear. Bylaw doesn't put placeholder entries in the list to hide them.
* **Editors.** The completers exist once Bylaw is imported into the session the editor completes in, as for any module's completers. In VS Code, that is the PowerShell extension's session. The planned VS Code extension can import it there.

### What it completes, first

* `Resource` and the related type of `AuditIfNotExists` and `DeployIfNotExists`: resource types from the snapshot, matching what is typed so far.
* `Field`, and `Count`'s path: field names as `Field` takes them, for the type in context, as `Get-BylawAlias` lists them.
* `Effect`, and each effect keyword's literal values, such as `Manual -DefaultState` and `DenyAction`'s action: the values the keyword accepts.
* `Param`: the parameters the policy declares.
* `Parameter -Type`: the parameter types Azure has.
* `Modify -Role` and `DeployIfNotExists -Role`: role names from the role map.
* `Get-BylawAlias` and `Update-BylawAliasCache` `-ResourceType` and `-Namespace`: an ordinary argument completer, since they are exported.

Inside a hashtable argument, such as `Properties @{ Mode = 'Indexed' }`, a native completer isn't called, for a key or for a value: measured on 2026-12-04. So `Properties`' keys and values, and options given in the hashtable form, don't complete. They are left out.

### Consequences

* Good, because completion offers the names a policy needs, for the type in context, and stops offering file names where they mean nothing.
* Good, because keywords stay out of the session, and completion never runs anything in the file.
* Bad, because parameter names don't complete. The keyword help lists them, and the planned VS Code extension's snippets can offer the common forms.
* Bad, because the completer has to work out the parameter being completed from the syntax tree itself, which PowerShell does for ordinary commands. Each keyword's parameter metadata is the source, so a new parameter needs no change to the completer.
* Bad, because completion needs Bylaw imported in the editor's session.

### Confirmation

* Tests through `TabExpansion2`, as an editor calls it, with the cursor in each place above: inside `Require`, `When`, `Each`, groups, a `Count -Where`, and an existence condition. Each checks what is offered and that no file names are.
* A test that the completers don't run anything: a policy whose other statements would write a file completes without writing it.
* A test that the first completion that loads the snapshot, and one after, answer within a set time on the CI runners.

Built on 2026-12-05, in `src/Private/ArgumentCompletion.ps1`, with the tests in `tests/Unit/ArgumentCompletion.Tests.ps1`. The no-file-names tests run on PowerShell 7.7 and later, as above. The timing test times Bylaw's completer on its own, about 6 ms once the snapshot is loaded. Measured through `TabExpansion2`, PowerShell spends about 300 ms looking up any command name it doesn't know before it calls a native completer, Bylaw's or any other, and several seconds the first time in a session, while it builds its module analysis cache. Bylaw can't change that, so a test through `TabExpansion2` would time PowerShell, not Bylaw.

## Pros and Cons of the Options

### Native argument completers for each keyword's name

* Good, because they are called for a command PowerShell can't resolve, with its syntax tree.
* Good, because they need nothing exported.
* Bad, because they can't complete parameter names, and must work out the parameter themselves.

### Argument completers by command and parameter name

`Register-ArgumentCompleter -CommandName Field -ParameterName Name`.

* Good, because PowerShell works out the parameter.
* Bad, because PowerShell calls them only when it can resolve the command. Measured: for `Field <Tab>`, it offered file names, and the completer wasn't called.

### Exported stub functions with each keyword's parameters

A function per keyword, exported, with the real parameters and an error outside a policy. Inside a policy, the real keyword is defined in a nearer scope, so it would still be the one that runs.

* Good, because PowerShell then completes parameter names too. Measured: with a stub `Must`, `Must -B<Tab>` offered `-Be`, `-BeIn` and `-BeLike`.
* Bad, because it is the option ADR-0005 rejected: about 35 short, common names, such as `Field`, `Tag`, `Count`, `Parameter` and `Condition`, exported into every session that imports Bylaw, where they can shadow or clash with other modules' commands.
* Bad, because a stub's parameters could drift from the keyword's, unless they are generated from it.

### Completion only in the planned VS Code extension

* Good, because the extension controls its own session.
* Bad, because only VS Code would have it, and it would wait for the extension.

## More Information

* Milestone 10, "Adoption, alongside the beta": editor support.
* Stubs can be reconsidered if parameter-name completion turns out to matter, weighed against ADR-0005, perhaps as an opt-in, with each stub generated from its keyword.
