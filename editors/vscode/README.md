# Bylaw for VS Code

Snippets for [Bylaw](https://bylaw.cloud), a PowerShell DSL that compiles to Azure Policy JSON. Bylaw files are `.bylaw.ps1`, so the [PowerShell extension](https://marketplace.visualstudio.com/items?itemName=ms-vscode.PowerShell) already highlights them; this extension adds snippets for Bylaw's keywords and common policies.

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

Every snippet is tested with the version of Bylaw it ships beside: with its placeholders as they are, it compiles in restricted mode with no errors or warnings.

## Also useful

- **Completion:** with Bylaw imported in the PowerShell extension's session, Tab completes resource types, fields, effects, roles and parameter names from what the file says. See [Completion in your editor](https://bylaw.cloud/latest/guide/writing-policies/#completion-in-your-editor).
- **Building:** `Build-Bylaw -Path ./policies -OutputPath ./out` compiles your files. See the [documentation](https://bylaw.cloud).

## Licence

MIT. Part of [PowerShell-Bylaw](https://github.com/markwragg/PowerShell-Bylaw), in `editors/vscode` (ADR-0060).
