# Architecture decision records

Bylaw records significant design decisions as [MADR 4.0.0](https://adr.github.io/madr/) files. See [ADR-0001](0001-record-architecture-decisions.md). New ADRs start from [adr-template.md](adr-template.md).

| ADR | Title | Status |
|---|---|---|
| [0001](0001-record-architecture-decisions.md) | Record architecture decisions as MADR files | Accepted |
| [0002](0002-desired-state-semantics.md) | Authors describe the compliant state; the compiler inverts it | Accepted |
| [0003](0003-requirements-combine-with-and.md) | Multiple Require blocks and multiple Must statements combine with AND | Accepted |
| [0004](0004-strict-missing-field-behaviour.md) | Missing fields fail requirements by default (strict), with explicit leniency | Accepted |
| [0005](0005-keyword-scoping.md) | Only Policy and the utility cmdlets are exported; inner keywords exist only inside Policy | Accepted |
| [0006](0006-intermediate-representation.md) | Keywords build an IR of PowerShell classes; passes transform it; emitters serialise it | Accepted |
| [0007](0007-compile-only.md) | Bylaw compiles policy definitions and never deploys them | Accepted |
| [0008](0008-bundled-alias-snapshot.md) | Resolve and validate aliases offline against a bundled snapshot | Accepted |
| [0009](0009-deterministic-output.md) | Byte-identical output from a canonical JSON writer | Accepted |
| [0010](0010-definition-name-stability.md) | The definition name comes only from Policy 'name', and can be any name Azure accepts that is also a safe file name | Accepted |
| [0011](0011-output-formats-and-layout.md) | Plain definition JSON is the default output, with EPAC one setting away, one file per policy | Accepted |
| [0012](0012-language-versioning.md) | The language version is set in a bylaw.json project settings file, defaulting to 1.0 | Accepted |
| [0013](0013-discovery-by-convention.md) | Build-Bylaw discovers *.bylaw.ps1 files recursively; names are unique across a build | Accepted |
| [0014](0014-runspace-isolation.md) | Each source file is compiled in a fresh runspace | Accepted |
| [0015](0015-must-operator-vocabulary.md) | Must operator names follow PowerShell expectations, not raw Azure operator names | Accepted |
| [0016](0016-properties-mapping-and-defaults.md) | How Properties keys map into the definition, and their defaults | Accepted |
| [0017](0017-effects-in-language-version-1-0.md) | Effects supported in language version 1.0, and how they are validated | Accepted |
| [0018](0018-parameter-name-casing.md) | Parameter name casing in emitted JSON | Accepted |
| [0019](0019-provenance-metadata.md) | Provenance metadata in emitted definitions | Accepted |
| [0020](0020-arm-expression-helpers.md) | Which typed ARM expression helpers ship in v1 | Accepted |
| [0021](0021-parameter-usage-validation.md) | Compile-time validation of parameter declarations and usage | Accepted |
| [0022](0022-modify-role-resolution.md) | Resolving built-in role names for Modify -Role | Accepted |
| [0023](0023-epac-schema-conformance.md) | Conforming to the EPAC policy definition schema | Accepted |
| [0024](0024-modify-effect.md) | Modify is a block that replaces Effect, with operations that take their field from the pipeline | Accepted |
| [0025](0025-value-conditions.md) | Must can test an expression as well as a field, emitting a value condition | Accepted |
| [0026](0026-anyof-and-allof-groups.md) | AnyOf and AllOf groups let a requirement have alternatives | Accepted |
| [0027](0027-plain-json-output.md) | Plain JSON output is a policy definition with name and properties, emitted as written | Accepted |
| [0028](0028-denyaction-and-manual.md) | DenyAction and Manual are keywords that take the place of Effect | Superseded by [0017](0017-effects-in-language-version-1-0.md) |
| [0029](0029-append-effect.md) | Append is a block of Add operations, like Modify | Accepted |
| [0030](0030-if-not-exists-effects.md) | AuditIfNotExists and DeployIfNotExists describe the related resource's compliant state | Accepted |
| [0031](0031-deployment-templates.md) | DeployIfNotExists takes its template from a JSON file or a hashtable, with checked parameters | Accepted |
| [0032](0032-count-expressions.md) | Count is piped to Must, for field counts and value counts | Accepted |
| [0033](0033-initiatives.md) | Initiative is a top-level keyword like Policy, with PolicyDefinition for each policy it includes | Accepted |
| [0034](0034-initiative-member-checks.md) | Initiative members are checked against the emitted definitions after every file has compiled | Accepted |
| [0035](0035-initiative-output.md) | Initiatives are emitted as EPAC policy set definitions or plain JSON, to their own output folder | Accepted |
| [0036](0036-release-process.md) | Releases are published from main when CHANGELOG.md has a "## !Deploy" heading | Accepted |
| [0037](0037-wiki-documentation.md) | Reference documentation is generated from the source and published to the GitHub wiki | Accepted |
| [0038](0038-policy-behaviour-tests.md) | Policies are tested against example resources with a local evaluator | Accepted |
| [0039](0039-decompiler.md) | ConvertTo-Bylaw turns policy JSON into Bylaw files that compile back to the same rule | Accepted |
| [0040](0040-raw-conditions.md) | Condition writes a raw policy condition, for what the language can't express | Accepted |
| [0041](0041-semantic-comparison.md) | Definitions are compared by meaning, through a normal form and a truth table over their conditions | Accepted |
| [0042](0042-alz-coverage.md) | A pinned copy of the Azure Landing Zones Library is test data, with a coverage report and a regression baseline | Accepted |
| [0043](0043-key-vault-secret.md) | A KeyVaultSecret keyword passes a Key Vault secret to a deployment template parameter | Accepted |
| [0044](0044-caller-identity.md) | A Caller keyword tests the identity making the request | Accepted |
| [0045](0045-negated-conditions.md) | ConvertTo-Bylaw rewrites negated and `[*]` conditions into forms the language has, rather than the language gaining a Not group or bare `[*]` fields | Accepted |
| [0046](0046-data-refresh.md) | The bundled role map and alias snapshot are refreshed weekly from a sandbox, signed in by OIDC, through a reviewed pull request | Accepted |
| [0047](0047-restricted-mode.md) | A restricted mode compiles only policy files made of keywords and literals, checked before they run | Accepted |
| [0048](0048-documentation-site.md) | A versioned documentation site, built with Zensical and published to GitHub Pages, beside the wiki | Accepted |
| [0049](0049-each-where.md) | Each takes a -Where block that selects the elements its requirement applies to | Accepted |
| [0050](0050-conversion-gallery.md) | A conversion gallery of Azure's built-in policies, Community Policy and the ALZ library, generated at each release | Accepted |
| [0051](0051-resource-provider-modes.md) | Resource provider modes: Kubernetes gets a keyword, and the data-plane modes stay unsupported while Azure allows only built-in definitions to use them | Accepted |
| [0052](0052-policy-linter-in-ci.md) | Run azure-policy-linter over Bylaw's output in CI, as an advisory check | Accepted |
| [0053](0053-diagnostics-from-linter-rules.md) | Diagnostics suggested by azure-policy-linter's rules | Accepted |
| [0054](0054-suppressing-diagnostics.md) | Suppressing a diagnostic someone has accepted | Accepted |
| [0055](0055-several-resource-types.md) | A policy can name several resource types: in one Resource, or in several Resource blocks | Accepted |
| [0056](0056-network-data-mode.md) | Virtual Network Manager policies: an AddToNetworkGroup keyword for the Microsoft.Network.Data mode | Accepted |
| [0057](0057-argument-completion.md) | Argument completion for keywords, from native completers that read the syntax tree | Accepted |
| [0058](0058-built-in-policy-snapshot.md) | A bundled snapshot of the built-in policies, from the gallery's pinned commit, checks initiative members by -Id | Accepted |
| [0059](0059-output-schemas.md) | JSON schemas for plain JSON output, describing what Bylaw writes | Accepted |
| [0060](0060-vs-code-extension-in-this-repository.md) | The VS Code extension lives in this repository, in editors/vscode, and is released on its own | Accepted |
| [0061](0061-diagnostics-as-data.md) | Test-Bylaw checks files without building them, and returns every diagnostic as an object | Accepted |
| [0062](0062-running-a-file-builds-it.md) | Running a .bylaw.ps1 file builds it and returns its JSON | Accepted |
| [0063](0063-behaviour-tests-written-from-a-policy.md) | New-BylawTest writes behaviour tests from a policy, each one checked with Test-BylawCompliance | Accepted |
| [0064](0064-bicep-output.md) | Bicep output is written as text, one file per definition, with an initiative deploying its members as modules | Accepted |
| [0065](0065-build-parallelism.md) | Build-Bylaw compiles half as many files at once as there are processors, at most 4 | Accepted |
| [0066](0066-build-worker-processes.md) | A large build compiles in worker processes with server garbage collection | Accepted |
| [0067](0067-checking-policy-json.md) | Test-Bylaw checks Azure Policy JSON by converting it, and reports each problem at the JSON | Accepted |
| [0068](0068-splitting-related-type-expressions.md) | ConvertTo-Bylaw splits a policy whose related type depends on the resource's type into a policy for each type and an initiative | Accepted |
| [0069](0069-simulating-modify-and-append.md) | Test-BylawCompliance applies Modify and Append operations, and checks the result against the same rule | Accepted |
