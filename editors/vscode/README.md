# Bylaw for VS Code

Snippets and keyword highlighting for [Bylaw](https://bylaw.cloud), a PowerShell DSL that compiles to Azure Policy JSON. Bylaw files are `.bylaw.ps1`, so the [PowerShell extension](https://marketplace.visualstudio.com/items?itemName=ms-vscode.PowerShell) handles them, with completion, its session and the debugger. This extension adds what it doesn't have.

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

VS Code offers snippets by language, and Bylaw files are PowerShell, so they are offered in every PowerShell file. Each starts with `bylaw-` so they stay out of the way elsewhere.

Every snippet is tested with the version of Bylaw it ships beside: with its placeholders as they are, it compiles in restricted mode with no errors or warnings, and every keyword in it is highlighted.

## Also useful

- **Completion:** with Bylaw imported in the PowerShell extension's session, Tab completes resource types, fields, effects, roles and parameter names from what the file says. See [Completion in your editor](https://bylaw.cloud/latest/guide/writing-policies/#completion-in-your-editor).
- **Building:** `Build-Bylaw -Path ./policies -OutputPath ./out` compiles your files. See the [documentation](https://bylaw.cloud).

## Licence

MIT. Part of [PowerShell-Bylaw](https://github.com/markwragg/PowerShell-Bylaw), in `editors/vscode` (ADR-0060).
