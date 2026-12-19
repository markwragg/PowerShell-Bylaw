# Change Log

The Bylaw extension for VS Code. A `vscode-v<version>` tag publishes it to the Marketplace (ADR-0060); the version is the one in `package.json`, which the release checks matches the tag.

## 0.4.0 - 2026-12-19

* **Policy JSON is checked as you save.** Opening or saving a policy or initiative definition's JSON file checks it with `Test-Bylaw`, as a `.bylaw.ps1` file is checked, and shows its problems in the Problems panel. Each goes on the first name its message quotes that the file has, such as an alias, as Bylaw checks the Bylaw it converts the file to and has no line for it. Only JSON with a `policyRule` or `policyDefinitions` is checked, so other files, such as `package.json`, never are. `bylaw.checkJson` turns it off. Needs Bylaw 1.4.0 or later; with an older one, the output says so, once.
* **Bylaw: Create Behaviour Test** checks that a Modify or Append policy fixes each violation, with `Should -BeRemediatedBy`, with Bylaw 1.4.0 or later. The README says so.
* A snippet, `bylaw-test-remediated`: a test that a Modify or Append policy fixes a resource that violates it, which passes against the policy `bylaw-policy-modify` inserts.

## 0.3.0 - 2026-12-14

* **Bylaw: Show Compiled Bicep** opens the Bicep a `.bylaw.ps1` file compiles to beside it, as `Build-Bylaw -Format Bicep` would write it, whatever format `bylaw.json` sets, and compiles it again on save, as the JSON preview does. It's in the editor's **...** menu, the explorer's **Bylaw** menu and the command palette. An initiative compiled with its project deploys its members from the project as modules. It's coloured as Bicep when Microsoft's Bicep extension is installed. Needs Bylaw 1.2.0 or later; an older Bylaw says to update it.
* The preview button on a `.bylaw.ps1` file, now **Bylaw: Show Compiled Output**, shows what `Build-Bylaw` would write: Bicep in a project whose `bylaw.json` sets `"format": "Bicep"`, and JSON otherwise. **Bylaw: Show Compiled JSON** always shows the JSON.
* On Windows, a file whose path has a character outside ASCII, such as an accented letter in a user's folder name, is checked, previewed and converted. PowerShell read the extension's requests in the console's code page, so the path was garbled and the file reported as not found (BYL5040), and messages with such characters were garbled.

## 0.2.0 - 2026-12-10

* **Bylaw: Create Behaviour Test** writes a Pester file of behaviour tests for a `.bylaw.ps1` file's policies beside it, as `<name>.Tests.ps1`, and opens it, with Bylaw's `New-BylawTest`. For each policy, it evaluates example resources with `Test-BylawCompliance` to find one that complies, the changes that make it violate the policy or put it out of reach, and, for AuditIfNotExists and DeployIfNotExists, a related resource that satisfies the existence condition. Each test it writes gives the result it expects, and where it can't find a case, it leaves a TODO. Needs Bylaw 1.1.0 or later.
* **Bylaw: Convert to Bylaw** writes a policy or initiative definition's JSON file as a `.bylaw.ps1` file beside it, named for the definition, and opens it, with Bylaw's `ConvertTo-Bylaw`, which checks that the file compiles back to the same definition before writing it. Conditions Bylaw has no keyword for are kept in `Condition` blocks, with a note; a file that exists is opened as it is; a policy rule on its own is shown, unsaved.
* **Several files at once:** select files in the explorer to run Create Behaviour Test or Convert to Bylaw on each in turn, behind a notification you can cancel, which ends with what was written, left and failed, and the failures in the Bylaw output channel. The explorer's commands for Bylaw are in a **Bylaw** menu.
* **Bylaw: Create Behaviour Test** works on a policy definition's JSON file too, such as one from the portal or the Azure Landing Zones Library: `deny-public-ip.json` gets `deny-public-ip.Tests.ps1`, whose tests read the JSON. It's offered on every `.json` file, and for one that isn't a policy definition, such as `package.json`, it says so at once, without waiting for PowerShell to start.
* Snippets for behaviour tests: `bylaw-test`, a test file for the policy beside it, and `bylaw-test-compliant`, `bylaw-test-violates`, `bylaw-test-notapply`, `bylaw-test-related` and `bylaw-test-compliance` for single tests. Each one passes with Pester against a policy another snippet inserts.

## 0.1.2 - 2026-12-09

* Bylaw 1.0.0 is a stable release, so the README installs it without `-Prerelease`, and the message for a Bylaw too old for the extension says to update it with `Update-PSResource Bylaw`.

## 0.1.1 - 2026-12-07

* The description and README say what the extension does first, and what it needs: PowerShell 7.2 or later and the Bylaw module, 0.12.0-beta or later, with how to install it. Errors and warnings are no longer headed "Problems", which read like the extension's own.

## 0.1.0 - 2026-12-07

* A preview of a file's compiled JSON: **Bylaw: Show Compiled JSON**, or the button on a `.bylaw.ps1` file's editor, opens what `Build-Bylaw` would write beside it, in the format `bylaw.json` sets, and compiles it again on save. While the file has errors, it shows them above the JSON it last compiled to. An initiative with members in other files is compiled with its project.
* BYL diagnostics in the Problems panel. Opening or saving a `.bylaw.ps1` file checks it with `Test-Bylaw -Partial` (ADR-0061), in one PowerShell session that imports Bylaw once, and underlines each problem from its column, with its code linked to its documentation. **Bylaw: Check Workspace** checks every file with every check. In a workspace you haven't trusted, files are checked in restricted mode, and the workspace's `bylaw.powerShellPath` and `bylaw.modulePath` are ignored. Needs Bylaw 0.12.0-beta or later.
* Snippets for Bylaw's keywords and common policies, each starting `bylaw-`: whole policies with `Effect`, `AuditIfNotExists`, `DeployIfNotExists` and `Modify`, an initiative, and the keywords that go inside them. Each one compiles with Bylaw 0.12.0-beta or later in restricted mode, with no errors or warnings.
* Bylaw's keywords are highlighted in PowerShell files, as your theme colours commands, without waiting for the PowerShell extension's session, which until now was the only thing that coloured them. A grammar injected into PowerShell's colours a keyword only where a command would be, spelt as Bylaw writes it, so ordinary scripts are barely affected.
