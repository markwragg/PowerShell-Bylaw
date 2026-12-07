# Change Log

The Bylaw extension for VS Code. A `vscode-v<version>` tag publishes it to the Marketplace (ADR-0060); the version is the one in `package.json`, which the release checks matches the tag.

## Unreleased: 0.1.0

* Snippets for Bylaw's keywords and common policies, each starting `bylaw-`: whole policies with `Effect`, `AuditIfNotExists`, `DeployIfNotExists` and `Modify`, an initiative, and the keywords that go inside them. Each one compiles with Bylaw 0.12.0-beta or later in restricted mode, with no errors or warnings.
