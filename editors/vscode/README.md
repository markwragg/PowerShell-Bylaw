# Bylaw for VS Code

Write Azure Policy in PowerShell with [Bylaw](https://bylaw.cloud). This extension shows errors and warnings in your Bylaw files, and in policy definitions' JSON files, as you save them, previews the Azure Policy JSON each one compiles to, converts your existing policy JSON to Bylaw, writes behaviour tests for your policies, and adds snippets and keyword highlighting.

Bylaw files are `.bylaw.ps1`, so the [PowerShell extension](https://marketplace.visualstudio.com/items?itemName=ms-vscode.PowerShell) still handles them, with completion, its session and the debugger. This extension adds what it doesn't have.

## Getting started

Checking files and the JSON preview need [PowerShell 7.2 or later](https://learn.microsoft.com/powershell/scripting/install/installing-powershell), as `pwsh` on your path or set in `bylaw.powerShellPath`, and the Bylaw PowerShell module, 0.12.0-beta or later; checking policy JSON needs 1.4.0 or later. Windows PowerShell 5.1 can't run Bylaw. Install the module from the PowerShell Gallery:

```powershell
Install-PSResource Bylaw
```

Or, with PowerShellGet 2, `Install-Module Bylaw`. Then open a folder with `.bylaw.ps1` files, and the extension finds Bylaw when you open or save one. The **Bylaw** output channel says which version it found, or why it couldn't start. Snippets and keyword highlighting work without the module.

New to Bylaw? [Getting started](https://bylaw.cloud/latest/) walks through writing and building a first policy.

## Errors and warnings as you save

When you open or save a `.bylaw.ps1` file, the extension checks it with Bylaw's `Test-Bylaw`, and shows each error, warning and piece of information in VS Code's Problems panel and underlined in the code. Each one's code links to its page in the documentation, which explains it and how to fix it.

- **A saved file is checked as part of its project**, with `Test-Bylaw -Partial`. Checks that need the rest of the project are left out: an initiative's member defined in another file, and a policy whose partner checking the other way is in another file. **Bylaw: Check Workspace**, from the command palette, checks every file with every check, as a build does.
- **Checking a file runs it,** as building it does, since a `.bylaw.ps1` file is a PowerShell script. In a workspace you haven't trusted, files are checked in restricted mode, which runs only Bylaw's keywords. A file that uses anything else reports BYL1068 and doesn't run. The workspace's settings for which PowerShell and module to use are ignored there.
- **Policy JSON is checked too.** Opening or saving a policy or initiative definition's JSON file, such as one from the portal, the Azure Landing Zones Library or an EPAC repository, checks it as `Test-Bylaw` does, by the same checks as a `.bylaw.ps1` file, without converting it. As Bylaw checks the Bylaw it converts the file to, each problem goes on the first name its message quotes that the file has, such as an alias, or the first line, and names fields as Bylaw writes them. A definition Bylaw can't convert is reported with its BYL6xxx code. Only JSON with a `policyRule` or `policyDefinitions` is checked, so other files, such as `package.json`, never are. It needs Bylaw 1.4.0 or later; with an older Bylaw, the **Bylaw** output channel says so, once. **Check Workspace** checks only `.bylaw.ps1` files: to check a folder of definitions, run `Test-Bylaw -Path ./policies -IncludeJson`.
- **One PowerShell session** checks every file, so Bylaw is imported once. A check takes about a second. **Bylaw: Restart Session** starts it again, such as after updating Bylaw.

| Setting | |
|---|---|
| `bylaw.checkOnSave`, `bylaw.checkOnOpen` | When to check a file. Both on by default. |
| `bylaw.checkJson` | Check policy and initiative definitions' JSON files too. On by default. |
| `bylaw.powerShellPath` | PowerShell 7.2 or later to check with: `pwsh` by default, or a path to it. |
| `bylaw.modulePath` | A Bylaw module to use instead of the installed one, such as a clone's `src/Bylaw.psd1`. |

## Compiled JSON and Bicep

The preview button at the top right of a `.bylaw.ps1` file, or **Bylaw: Show Compiled Output**, opens what the file compiles to beside it, as `Build-Bylaw` would write it, in the format your `bylaw.json` sets: Bicep when it sets `"format": "Bicep"`, and JSON otherwise. **Bylaw: Show Compiled JSON** always shows the JSON. It compiles in memory and writes nothing, and compiles again whenever you save a Bylaw file or `bylaw.json`. A file with several policies shows each one, named.

While a file doesn't compile, the preview shows its errors, above the JSON it last compiled to. An initiative whose members are defined in other files is compiled with its project, the folder holding the nearest `bylaw.json`, or the workspace, so their IDs and parameters are filled in. In a workspace you haven't trusted, it compiles in restricted mode, as checking does.

**Bylaw: Show Compiled Bicep**, in the editor's **...** menu, the explorer's **Bylaw** menu and the command palette, opens the Bicep the file compiles to, as `Build-Bylaw -Format Bicep` would write it, whatever format your `bylaw.json` sets. It works like the JSON preview, and needs Bylaw 1.2.0 or later. An initiative compiled with its project deploys its members from the project as modules. With [Microsoft's Bicep extension](https://marketplace.visualstudio.com/items?itemName=ms-azuretools.vscode-bicep) installed, it's coloured as Bicep; without it, it's plain text. In a project whose `bylaw.json` sets `"format": "Bicep"`, **Show Compiled JSON** shows the definition as plain JSON. A preview keeps its format while it's open, so after changing `format`, open it again.

## Converting policy JSON to Bylaw

**Bylaw: Convert to Bylaw**, from the command palette or by right-clicking a policy or initiative definition's JSON file, writes it as a `.bylaw.ps1` file beside it, named for the definition, and opens it. It uses Bylaw's `ConvertTo-Bylaw`, which compiles the file it writes and checks that it gives the same definition, so a file that wouldn't isn't written. A DeployIfNotExists policy's template is written to `templates`, beside it.

- **Conditions Bylaw has no keyword for** are kept as JSON, in `Condition` blocks, and a note says so.
- **A file that exists** is left as it is, and opened.
- **A policy rule on its own**, `{ "if": ..., "then": ... }`, is shown in Bylaw, unsaved: it needs a `Policy` block around it to build.
- **Require blocks** are named from their condition, as the JSON has no descriptions: rename them to say what they require.

## Several files at once

In the explorer, the **Bylaw** menu holds the commands for the file you right-click. Select several files first to run **Create Behaviour Test** or **Convert to Bylaw** on each in turn. A notification shows the progress, and you can cancel it. When it ends, it says what it wrote, what it left because it exists, and what failed, with each failure in the **Bylaw** output channel. Files the command doesn't take, such as a `.ps1` file in a selection for **Convert to Bylaw**, are skipped.

A JSON file that isn't a policy definition, such as `package.json`, is refused at once, without waiting for PowerShell.

## Behaviour tests

**Bylaw: Create Behaviour Test**, from the command palette or by right-clicking a `.bylaw.ps1` file or a policy definition's JSON file, writes a Pester file of behaviour tests for its policies beside it, named as it is with `.Tests.ps1`, and opens it. The tests for a JSON file read it as it is. If that file already exists, it's opened as it is. It uses Bylaw's `New-BylawTest`, so it needs Bylaw 1.1.0 or later, and the tests need Pester 5. Run them with `Invoke-Pester`, or write tests for a whole folder with `New-BylawTest ./policies`.

For each policy, `New-BylawTest` works out from the compiled JSON which fields it reads and what values its conditions suggest. It then evaluates example resources with those values to find:

- a resource that complies;
- for each field, a change that makes it violate the policy, or puts it out of the policy's reach;
- for AuditIfNotExists and DeployIfNotExists, a related resource that satisfies the existence condition, and the changes that make it stop;
- for Modify and Append, with Bylaw 1.4.0 or later, that the policy's operations fix each violation, with `Should -BeRemediatedBy`. Where they leave the resource non-compliant, it writes a TODO test that fails, as that's usually a mistake in the operations.

Every test it writes has been checked to give the result it expects, so the file passes as it is. Rename the tests for what they mean, change the values to ones that matter to you, and add the cases it couldn't find. Where it can't find one, such as a violation that needs more items in an array, it leaves a test marked TODO, which fails until you fill it in. For a policy `Test-BylawCompliance` can't decide, such as one with a Manual effect, a comment says why.

## Keyword highlighting

PowerShell's grammar leaves words such as `Policy`, `Require` and `Must` uncoloured. Only the PowerShell extension's session colours them, and only while it is running. This extension adds Bylaw's keywords to PowerShell's grammar, so they are always coloured, the way your theme colours commands.

Bylaw files stay PowerShell, so this applies to every PowerShell file. To stay out of the way elsewhere, a keyword is coloured only where a command would be: at the start of a statement, or after `|`, `{`, `(` or `=`. It must also be spelt as Bylaw writes it, such as `Require` and not `require`. `Param` is coloured only before a name, as in `Param Effect`, so a PowerShell `param (` block isn't.

## Snippets

Type `bylaw` in a PowerShell file to list them. Tab moves between the parts to fill in, and the policy's name starts as the file's name.

| Prefix | Inserts |
|---|---|
| `bylaw-policy` | A whole policy: one resource type, a requirement, and an effect parameter |
| `bylaw-policy-auditifnotexists` | A policy that audits a resource with no related resource |
| `bylaw-policy-deployifnotexists` | A policy that deploys a template when a related resource is missing |
| `bylaw-policy-modify` | A policy that fixes a resource: inheriting a tag from its resource group |
| `bylaw-initiative` | An initiative with a built-in member |
| `bylaw-properties`, `bylaw-parameter`, `bylaw-parameter-effect` | A policy's properties and parameters |
| `bylaw-resource`, `bylaw-when`, `bylaw-require` | What a policy checks |
| `bylaw-field`, `bylaw-tag`, `bylaw-caller` | A test of a field, a tag or the caller |
| `bylaw-anyof`, `bylaw-allof`, `bylaw-each`, `bylaw-count` | Alternatives and arrays |
| `bylaw-effect`, `bylaw-modify`, `bylaw-auditifnotexists` | Effects |
| `bylaw-policydefinition`, `bylaw-definitiongroup` | Initiative members and groups |
| `bylaw-test` | A behaviour test file for the policy beside it, with a compliant and a violating resource |
| `bylaw-test-compliant`, `bylaw-test-violates`, `bylaw-test-notapply` | A test that a resource complies, violates the policy, or isn't checked |
| `bylaw-test-related` | A test with the related resource an AuditIfNotExists or DeployIfNotExists policy looks for |
| `bylaw-test-remediated` | A test that a Modify or Append policy fixes a resource that violates it, with Bylaw 1.4.0 or later |
| `bylaw-test-compliance` | `Test-BylawCompliance`, with its result and effect |

VS Code offers snippets by language, and Bylaw files are PowerShell, so they are offered in every PowerShell file. Each starts with `bylaw-` so they stay out of the way elsewhere.

Every snippet is tested with the version of Bylaw it ships beside: with its placeholders as they are, it compiles in restricted mode with no errors or warnings, and every keyword in it is highlighted. Each behaviour test snippet passes with Pester against the policy `bylaw-policy`, `bylaw-policy-auditifnotexists` or `bylaw-policy-modify` inserts.

## Also useful

- **Completion:** with Bylaw imported in the PowerShell extension's session, Tab completes resource types, fields, effects, roles and parameter names from what the file says. See [Completion in your editor](https://bylaw.cloud/latest/guide/writing-policies/#completion-in-your-editor).
- **Building:** `Build-Bylaw -Path ./policies -OutputPath ./out` compiles your files. See the [documentation](https://bylaw.cloud).

## Licence

MIT. Part of [PowerShell-Bylaw](https://github.com/markwragg/PowerShell-Bylaw), in `editors/vscode` (ADR-0060).
