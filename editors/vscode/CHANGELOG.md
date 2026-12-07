# Change Log

The Bylaw extension for VS Code. A `vscode-v<version>` tag publishes it to the Marketplace (ADR-0060); the version is the one in `package.json`, which the release checks matches the tag.

## Unreleased: 0.1.0

* Snippets for Bylaw's keywords and common policies, each starting `bylaw-`: whole policies with `Effect`, `AuditIfNotExists`, `DeployIfNotExists` and `Modify`, an initiative, and the keywords that go inside them. Each one compiles with Bylaw 0.12.0-beta or later in restricted mode, with no errors or warnings.
* Bylaw's keywords are highlighted in PowerShell files, as your theme colours commands, without waiting for the PowerShell extension's session, which until now was the only thing that coloured them. A grammar injected into PowerShell's colours a keyword only where a command would be, spelt as Bylaw writes it, so ordinary scripts are barely affected.
