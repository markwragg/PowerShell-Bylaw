# Change Log

The Bylaw extension for VS Code. A `vscode-v<version>` tag publishes it to the Marketplace (ADR-0060); the version is the one in `package.json`, which the release checks matches the tag.

## 0.1.2 - 2026-12-09

* Bylaw 1.0.0 is a stable release, so the README installs it without `-Prerelease`, and the message for a Bylaw too old for the extension says to update it with `Update-PSResource Bylaw`.

## 0.1.1 - 2026-12-07

* The description and README say what the extension does first, and what it needs: PowerShell 7.2 or later and the Bylaw module, 0.12.0-beta or later, with how to install it. Errors and warnings are no longer headed "Problems", which read like the extension's own.

## 0.1.0 - 2026-12-07

* A preview of a file's compiled JSON: **Bylaw: Show Compiled JSON**, or the button on a `.bylaw.ps1` file's editor, opens what `Build-Bylaw` would write beside it, in the format `bylaw.json` sets, and compiles it again on save. While the file has errors, it shows them above the JSON it last compiled to. An initiative with members in other files is compiled with its project.
* BYL diagnostics in the Problems panel. Opening or saving a `.bylaw.ps1` file checks it with `Test-Bylaw -Partial` (ADR-0061), in one PowerShell session that imports Bylaw once, and underlines each problem from its column, with its code linked to its documentation. **Bylaw: Check Workspace** checks every file with every check. In a workspace you haven't trusted, files are checked in restricted mode, and the workspace's `bylaw.powerShellPath` and `bylaw.modulePath` are ignored. Needs Bylaw 0.12.0-beta or later.
* Snippets for Bylaw's keywords and common policies, each starting `bylaw-`: whole policies with `Effect`, `AuditIfNotExists`, `DeployIfNotExists` and `Modify`, an initiative, and the keywords that go inside them. Each one compiles with Bylaw 0.12.0-beta or later in restricted mode, with no errors or warnings.
* Bylaw's keywords are highlighted in PowerShell files, as your theme colours commands, without waiting for the PowerShell extension's session, which until now was the only thing that coloured them. A grammar injected into PowerShell's colours a keyword only where a command would be, spelt as Bylaw writes it, so ordinary scripts are barely affected.
