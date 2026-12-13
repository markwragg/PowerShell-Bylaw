# Architecture

This is a map of Bylaw's code for people who want to change it. It assumes you know PowerShell and Azure Policy, and have read the [README](../README.md)'s quick start. It says where things are and how they fit together. The reasons behind each decision are in the [ADRs](adr/), which this page links where they matter.

## The big picture

Bylaw has two directions:

- **`Build-Bylaw`** compiles `.bylaw.ps1` files into Azure Policy JSON. This is the compiler.
- **`ConvertTo-Bylaw`** turns policy JSON back into `.bylaw.ps1` files. This is the decompiler. It then proves each file it writes by compiling it with the compiler and comparing the result with the input.

Both directions run offline. Bylaw never talks to Azure when it builds or converts. The only Azure calls are in `Update-BylawAliasCache` and `Update-BylawRoleCache`, which refresh the bundled data ([ADR-0007](adr/0007-compile-only.md)).

```mermaid
flowchart LR
    src[".bylaw.ps1 files"] -->|Build-Bylaw| json["Policy JSON<br/>(plain or EPAC)"]
    json2["Policy JSON"] -->|ConvertTo-Bylaw| out[".bylaw.ps1 file"]
    out -.->|"proof: compile and compare"| json2
```

## Where the code is

```
src/
  Bylaw.psd1, Bylaw.psm1   The manifest, and the loader used in development
  Public/                  The commands users run, and the two top-level keywords, Policy and Initiative
  Private/
    IR/IR.ps1              Every class: the intermediate representation, diagnostics, the alias snapshot
    Keywords/              The keywords used inside a Policy block: Resource, Require, Field, Must ...
    Compiler/              The passes, the checks, and file compilation
    Decompiler/            ConvertTo-Bylaw's steps: the decompiler, and the proof's comparison
    Emitters/              IR to JSON, in each output format
    ArgumentCompletion.ps1 Tab completion for keyword arguments, from the syntax tree (ADR-0057)
    ModuleInit.ps1         Runs once at import
  Data/                    The bundled alias snapshot and built-in role map
docs/
  adr/                     Architecture decision records, one per decision
  diagnostics/             The catalogue of every BYL code: severity, explanation, fix
  site/                    The documentation site's hand-written pages
  SPEC.md                  The original specification and the milestones
examples/                  Example policies, each beside the exact JSON it compiles to
tests/                     Pester tests, described in Testing below
build/                     build.ps1 and the scripts behind its tasks
```

`Bylaw.psm1` loads the folders in a fixed order: `IR` first, because PowerShell classes must be defined before anything uses them, then `Compiler`, `Decompiler`, `Emitters`, `Keywords`, and `Public`. Files are parsed afresh on every import rather than dot-sourced. Dot-sourced scripts are cached per process, which would make every runspace share one runspace's classes ([ADR-0006](adr/0006-intermediate-representation.md)). The release build merges every file into one, in the same order ([ADR-0014](adr/0014-runspace-isolation.md)).

## Compiling: Build-Bylaw

`Build-Bylaw` ([src/Public/Build-Bylaw.ps1](../src/Public/Build-Bylaw.ps1)) runs these steps, numbered in its code, with the work of each in [BuildSteps.ps1](../src/Private/Compiler/BuildSteps.ps1):

```mermaid
flowchart TD
    A["Find the .bylaw.ps1 files<br/>Discovery.ps1"] --> B["Read bylaw.json, the alias snapshot and role map<br/>Settings.ps1, AliasSnapshot.ps1, RoleMap.ps1"]
    B --> C["Compile each file in its own runspace, several at once<br/>FileCompile.ps1"]
    C --> D["Checks across the whole build: unique names,<br/>initiative members, resource checks<br/>MemberChecks.ps1, ResourceChecks.ps1"]
    D --> E["Apply suppressions<br/>Suppression.ps1"]
    E --> F{"Any errors?"}
    F -->|yes| G["Report them and write nothing"]
    F -->|no| H["Write the JSON, mirroring the source folders"]
```

A build either writes everything or nothing. If any file has an error, no output is written.

### One file: a runspace each

Each file runs in a fresh runspace ([ADR-0014](adr/0014-runspace-isolation.md)), so one file can't leave anything behind that affects another. [FileCompile.ps1](../src/Private/Compiler/FileCompile.ps1) does this. Inside the runspace:

1. Bylaw is imported, and the file is run as a script. Running it executes the keywords, which build the IR. This step is the **front end**. In restricted mode ([ADR-0047](adr/0047-restricted-mode.md)), [RestrictedMode.ps1](../src/Private/Compiler/RestrictedMode.ps1) first checks the file's syntax tree against an allowlist of keywords and literals, and the checked tree runs, not the file; the runspace's commands are private, and keywords read files only under the project root.
2. `Invoke-BylawFileCompile` then runs the compiler passes on each policy the file defined, and the emitter for the output format.
3. Only plain data comes back: the JSON text and the diagnostics as hashtables. Each runspace has its own copy of Bylaw's classes, so an object from one can't be used in another.

### The front end: keywords build the IR

A `.bylaw.ps1` file is ordinary PowerShell. `Policy` and `Initiative` are public commands. Every other keyword, such as `Resource`, `Require`, `Field` and `Must`, is a private function that exists only while a `Policy` block runs. [KeywordHost.ps1](../src/Private/Keywords/KeywordHost.ps1) defines them in a scope of the caller's session state for the length of the block, so nothing leaks out ([ADR-0005](adr/0005-keyword-scoping.md)).

Each keyword checks where it is, such as `Require` only inside `Resource`, and adds a node to the IR:

- **Frames** track nesting. When a block keyword starts, `Enter-BylawFrame` pushes a `BylawFrame` holding the keyword and its IR node. `Exit-BylawFrame` pops it, and an inner keyword reaches its parent with `Get-BylawCurrentFrame`.
- **`Field | Must`** works through the frame: `Field` leaves a pending field reference on the frame, and `Must` takes it and adds an assertion.
- **Problems** in the front end are reported with `Add-BylawDiagnostic`, as BYL1xxx codes. They're collected rather than thrown, so one file reports all its mistakes at once.

### The IR

All classes are in [IR.ps1](../src/Private/IR/IR.ps1), in one file, because classes that refer to each other must be parsed together. The IR has two layers ([ADR-0006](adr/0006-intermediate-representation.md)):

| Layer | What it is | Main classes |
|---|---|---|
| **DSL layer** | What the keywords wrote, exactly as written. "This must be true." | `BylawPolicy`, `BylawResourceScope`, `BylawRequirement`, `BylawAssertion`, `BylawEach`, `BylawConditionGroup`, the effect classes (`BylawModify`, `BylawDeployIfNotExists`, `BylawKubernetes` ...) |
| **Policy layer** | Azure Policy's conditions. "This is a violation." | `BylawFieldCondition`, `BylawValueCondition`, `BylawCountCondition`, `BylawGroup`, `BylawNot`, in a `BylawPolicyRule` |

Every node carries a `BylawSourceLocation`, so any pass can report a file, line and keyword.

### The passes

[Pipeline.ps1](../src/Private/Compiler/Pipeline.ps1) runs the passes on one policy, in order:

| Pass | File | What it does | Diagnostics |
|---|---|---|---|
| Alias resolution | [AliasResolution.ps1](../src/Private/Compiler/AliasResolution.ps1) | Turns each short field name, such as `minimumTlsVersion`, into its full alias, using the snapshot and the policy's `Resource` type ([ADR-0008](adr/0008-bundled-alias-snapshot.md)) | BYL2xxx |
| Validation | [Validation.ps1](../src/Private/Compiler/Validation.ps1), which calls a file per part of the policy: [PropertyValidation.ps1](../src/Private/Compiler/PropertyValidation.ps1), [ParameterValidation.ps1](../src/Private/Compiler/ParameterValidation.ps1), [AssertionValidation.ps1](../src/Private/Compiler/AssertionValidation.ps1) and [EffectValidation.ps1](../src/Private/Compiler/EffectValidation.ps1), and for the effects with rules of their own, [KubernetesValidation.ps1](../src/Private/Compiler/KubernetesValidation.ps1), [NetworkDataValidation.ps1](../src/Private/Compiler/NetworkDataValidation.ps1), [ModifyValidation.ps1](../src/Private/Compiler/ModifyValidation.ps1), [AppendValidation.ps1](../src/Private/Compiler/AppendValidation.ps1) and [IfNotExistsValidation.ps1](../src/Private/Compiler/IfNotExistsValidation.ps1) | Checks the DSL layer: names, parameters, properties, effects, and each effect's own rules | BYL3xxx |
| Inversion | [Inversion.ps1](../src/Private/Compiler/Inversion.ps1), [Flattening.ps1](../src/Private/Compiler/Flattening.ps1), [Operators.ps1](../src/Private/Compiler/Operators.ps1) | Builds the policy layer from the DSL layer: turns "must be true" into "is a violation", then flattens nested groups ([ADR-0002](adr/0002-desired-state-semantics.md)) | none |
| Rule checks | [RuleLimits.ps1](../src/Private/Compiler/RuleLimits.ps1), [ExpressionValidation.ps1](../src/Private/Compiler/ExpressionValidation.ps1), [ResourceChecks.ps1](../src/Private/Compiler/ResourceChecks.ps1), [StyleChecks.ps1](../src/Private/Compiler/StyleChecks.ps1) | Check the finished rule: Azure's limits, expressions that fail evaluation, resource-model traps, style | BYL3xxx |

Inversion and the rule checks run only if the earlier passes found no errors.

**Inversion is the core idea.** A Bylaw author writes what a compliant resource looks like, but Azure Policy's `if` describes a violation. Inversion negates each requirement and pushes the negation inward, swapping each operator for its opposite. It also adds a guard only where a missing field would otherwise give the wrong answer ([ADR-0004](adr/0004-strict-missing-field-behaviour.md)). The comment at the top of [Inversion.ps1](../src/Private/Compiler/Inversion.ps1) has the full rules. For example, from [examples/storage/storage-require-secure-transfer.bylaw.ps1](../examples/storage/storage-require-secure-transfer.bylaw.ps1):

```powershell
Resource 'Microsoft.Storage/storageAccounts' {
    Require 'Only HTTPS traffic with a current TLS version' {
        Field supportsHttpsTrafficOnly | Must -Be $true
        Field minimumTlsVersion | Must -BeIn (Param AllowedTlsVersions)
    }
    Require 'No anonymous blob access' {
        Field allowBlobPublicAccess | Must -Not -Be $true -IfPresent
    }
}
```

compiles to an `if` that matches any resource breaking any requirement:

```json
"allOf": [
  { "field": "type", "equals": "Microsoft.Storage/storageAccounts" },
  { "anyOf": [
      { "field": "Microsoft.Storage/storageAccounts/supportsHttpsTrafficOnly", "notEquals": true },
      { "field": "Microsoft.Storage/storageAccounts/minimumTlsVersion", "notIn": "[parameters('allowedTlsVersions')]" },
      { "field": "Microsoft.Storage/storageAccounts/allowBlobPublicAccess", "equals": true }
  ] }
]
```

### The emitters

An emitter turns a `BylawPolicy` with its compiled rule into JSON. [Emitter.ps1](../src/Private/Emitters/Emitter.ps1) registers each output format, and each format provides three functions: **Test**, which reports what the format needs that the policy lacks, as BYL4xxx; **Emit**, which builds ordered objects; and **Serialize**, which writes text.

- [PlainJson.ps1](../src/Private/Emitters/PlainJson.ps1) and [Epac.ps1](../src/Private/Emitters/Epac.ps1) are the JSON formats ([ADR-0011](adr/0011-output-formats-and-layout.md), [ADR-0027](adr/0027-plain-json-output.md)).
- [Bicep.ps1](../src/Private/Emitters/Bicep.ps1) is the Bicep format ([ADR-0064](adr/0064-bicep-output.md)). In each file's runspace it emits the plain JSON document; `Complete-BylawBicepOutput`, a build step, writes each file as Bicep once every output path is known, since an initiative's file refers to its policies' files as modules.
- [Definition.ps1](../src/Private/Emitters/Definition.ps1) and [RuleObject.ps1](../src/Private/Emitters/RuleObject.ps1) hold what both formats share: properties, parameters, and the rule and effect objects.
- [Initiative.ps1](../src/Private/Emitters/Initiative.ps1) emits initiatives in each format.
- [JsonWriter.ps1](../src/Private/Emitters/JsonWriter.ps1) writes the text. Output is byte-identical on every OS and PowerShell version, with keys in a fixed order ([ADR-0009](adr/0009-deterministic-output.md)). The golden tests depend on this.

### Initiatives

`Initiative` is the other top-level keyword ([src/Public/Initiative.ps1](../src/Public/Initiative.ps1)), with `PolicyDefinition` and `DefinitionGroup` inside it ([ADR-0033](adr/0033-initiatives.md)). An initiative is checked on its own in its file's runspace ([InitiativeValidation.ps1](../src/Private/Compiler/InitiativeValidation.ps1)). Its members are checked against the build's policies only after every file has compiled, in `Build-Bylaw`, since each file compiles alone ([MemberChecks.ps1](../src/Private/Compiler/MemberChecks.ps1), [ADR-0034](adr/0034-initiative-member-checks.md)).

## Converting: ConvertTo-Bylaw

`ConvertTo-Bylaw` ([src/Public/ConvertTo-Bylaw.ps1](../src/Public/ConvertTo-Bylaw.ps1)) runs these steps for each definition ([ADR-0039](adr/0039-decompiler.md)):

1. **Read** the JSON, and work out whether it's a policy, an initiative, or only part of one, such as a Community Policy `azurepolicy.rules.json` ([Conversion.ps1](../src/Private/Decompiler/Conversion.ps1)).
2. **Decompile** it to the text of a `.bylaw.ps1` file ([PolicySource.ps1](../src/Private/Decompiler/PolicySource.ps1)). The decompiler works from the parsed JSON and writes source text directly; it doesn't build the IR. It rewrites each violation condition into the compliant form the language uses, and falls back to the `Condition` keyword, which takes raw policy JSON, for anything it can't express ([ADR-0040](adr/0040-raw-conditions.md)).
3. **Prove** it: `Confirm-BylawConversion` compiles every converted file with the compiler, in the input's format. `Compare-BylawDefinition` ([Comparison.ps1](../src/Private/Decompiler/Comparison.ps1)) then checks that the output means the same as the input, allowing differences that don't change the meaning, such as `in` with one value against `equals` ([ADR-0041](adr/0041-semantic-comparison.md)).
4. **Write** only the files that were proved. Each result is `Converted`, `EscapeHatch` (converted, using `Condition`) or `Failed`, with BYL6xxx diagnostics saying why.

The decompiler can be wrong, but a wrong file is caught by the proof rather than written. So its choices are about readability, and correctness is checked separately.

### Inside the decompiler

`ConvertTo-BylawPolicySource`, in [PolicySource.ps1](../src/Private/Decompiler/PolicySource.ps1), takes one parsed definition, policy or initiative, and returns the file's text. For a policy, it reads the `if` as the compiler writes it: `allOf[ type condition, When conditions..., the violation ]`. Then it writes each part, using the files beside it:

| File | Writes |
|---|---|
| [ParameterSource.ps1](../src/Private/Decompiler/ParameterSource.ps1) | `Properties` and `Parameter` |
| [EffectSource.ps1](../src/Private/Decompiler/EffectSource.ps1) | The effect: `Effect`, or the effect's own keyword, such as `Modify`, `DeployIfNotExists` with its `Deployment`, or `Kubernetes` |
| [PositiveForm.ps1](../src/Private/Decompiler/PositiveForm.ps1) | Nothing directly: it rewrites a condition the language can't write as it is, such as a `not` around a field condition, into one it can, where that is exact ([ADR-0045](adr/0045-negated-conditions.md)) |
| [StatementSource.ps1](../src/Private/Decompiler/StatementSource.ps1) | The statements: each violation as `Field ... \| Must` in its compliant form, `Each` and `Count` for arrays, and `Condition` for anything else |
| [RequirementDescription.ps1](../src/Private/Decompiler/RequirementDescription.ps1) | The description of each `Require`, made from its statements, since the JSON has none |
| [InitiativeSource.ps1](../src/Private/Decompiler/InitiativeSource.ps1) | An initiative's `PolicyDefinition` and `DefinitionGroup` statements |
| [SourceText.ps1](../src/Private/Decompiler/SourceText.ps1) | Values as PowerShell source: strings, literals and hashtables, and long lines split |

A step that can't write something returns a problem rather than throwing. `ConvertTo-BylawPolicySource` passes it back, and `ConvertTo-BylawConversion`, in [Conversion.ps1](../src/Private/Decompiler/Conversion.ps1), reports it as BYL6002.

## Diagnostics

Every problem Bylaw reports is a `BylawDiagnostic` with a severity (Error, Warning or Information), a code, a message and a location. The code's first digit says which stage raised it:

| Range | Raised by |
|---|---|
| BYL1xxx | The front end, while a file runs |
| BYL2xxx | Alias resolution, and loading the snapshot and role map |
| BYL3xxx | Validation and the rule checks, and the checks across the build |
| BYL4xxx | An emitter's Test step, for the output format |
| BYL5xxx | `Build-Bylaw` itself: settings, discovery, running files, output |
| BYL6xxx | `ConvertTo-Bylaw` |

Each code has an entry in [docs/diagnostics/](diagnostics/), one file per range, with its explanation, fix and example. The documentation pages are generated from these, and each diagnostic links to its page for the installed version ([ADR-0037](adr/0037-wiki-documentation.md)). `tests/Build/Diagnostics.Tests.ps1` checks that the catalogue lists exactly the codes the source raises, with the same severities.

Errors fail the build. Warnings show but don't fail it, unless `-WarningsAsErrors` is set. Information is hidden unless the caller asks for it with `-InformationAction Continue` ([ADR-0053](adr/0053-diagnostics-from-linter-rules.md)). A project can suppress a warning or Information diagnostic it has accepted ([ADR-0054](adr/0054-suppressing-diagnostics.md)).

## Data

- **The alias snapshot** ([src/Data/aliases.json](../src/Data/aliases.json)) lists every resource type and its aliases, so builds can resolve field names offline ([ADR-0008](adr/0008-bundled-alias-snapshot.md)). [AliasSnapshot.ps1](../src/Private/Compiler/AliasSnapshot.ps1) loads it into a `BylawAliasSnapshot`. A project can use its own snapshot, from `Update-BylawAliasCache`.
- **The role map** ([src/Data/roles.json](../src/Data/roles.json)) maps built-in role names to IDs, for `Modify -Role` ([ADR-0022](adr/0022-modify-role-resolution.md)).
- A weekly CI job refreshes both from Azure, as a pull request ([ADR-0046](adr/0046-data-refresh.md)).

## Testing

| Folder | What it tests |
|---|---|
| `tests/Unit/` | Each part on its own, mirroring `src/`: `Keywords/`, `Compiler/`, `Decompiler/`, `Emitters/`, `IR/`, `Public/`. The decompiler itself is tested through `tests/Unit/Public/ConvertTo-Bylaw.Tests.ps1`. |
| `tests/Golden/`, `tests/GoldenPlainJson/`, `examples/` | Golden files: each `.bylaw.ps1` beside the exact JSON it must compile to, byte for byte. [GoldenRoots.psd1](../tests/Golden/GoldenRoots.psd1) lists the folders and their formats. After an intended change to the output, run `./build/build.ps1 -Task UpdateGolden` and review the diff. |
| `tests/RoundTrip/` | Every golden file and example converted back with `ConvertTo-Bylaw` and proved |
| `tests/Alz/` | The Azure Landing Zones Library at a pinned commit, converted and proved, against a recorded baseline ([ADR-0042](adr/0042-alz-coverage.md)) |
| `tests/Build/` | The build scripts, the diagnostics catalogue, the generated documentation, the gallery and the release process |
| `tests/Meta/` | Repository rules, such as LF line endings |

[tests/Helpers/BylawTestHelpers.ps1](../tests/Helpers/BylawTestHelpers.ps1) has the helpers most unit tests use, such as `Invoke-BylawTestCompile`, which compiles a script and returns its diagnostics and output.

Run `./build/build.ps1 -Task Analyze, Test` before a pull request. The [README](../README.md#development) lists the other build tasks.

The conversion gallery (`./build/build.ps1 -Task Gallery`) converts Azure's built-in policies and Community Policy ([ADR-0050](adr/0050-conversion-gallery.md)). It isn't a test, but its counts of converted and failing definitions are a good check that a change to the compiler or decompiler hasn't broken anything.

## Making common changes

### Adding a diagnostic

1. Pick an unused code in the range for the stage that raises it. Related codes are often kept together, such as BYL3150 to BYL3153 for the style checks, so look at the catalogue first.
2. Raise it: with `Add-BylawDiagnostic` in a keyword, or by returning a `BylawDiagnostic` from a pass or check.
3. Add its entry to the catalogue file in [docs/diagnostics/](diagnostics/), with the same severity.
4. Add a unit test that triggers it.

### Adding a check to a compiled policy

Add a function to the validation file for its area, or to one of the rule-check files if it looks at the finished rule, and call it from the pass that runs that file. Return diagnostics rather than writing them. A check that needs more than one policy, such as one across an initiative's members, runs in `Build-Bylaw` after every file has compiled.

### Adding a keyword

1. Write the function in [src/Private/Keywords/](../src/Private/Keywords/), following one like it. It checks its parent with `Test-BylawParent` and adds a node to the IR, or opens a frame for its block.
2. Add its name to `$script:BylawKeywordNames` in [KeywordHost.ps1](../src/Private/Keywords/KeywordHost.ps1), and to `$script:BylawEffectKeywordNames` if it sets the effect.
3. Add an IR class in [IR.ps1](../src/Private/IR/IR.ps1) if it needs one, then handle it in the passes and emitters it affects.
4. Give it comment-based help, with a comment on each parameter. The documentation is generated from these, and `tests/Build/Docs.Tests.ps1` checks they're there.
5. Teach the decompiler to write it, if conversions should use it.
6. Add unit tests, an example with its golden JSON, and a section in the guide in [docs/site/guide/](site/guide/).

A new keyword, or any change to what the language accepts, gets an ADR first.

### Changing the output

Change the emitter, run `./build/build.ps1 -Task UpdateGolden`, and check that the diff in the golden files is the change you meant.

## Conventions

- **Strict mode is on** everywhere. A common catch: an `if` or a pipeline that returns one item gives a scalar, not an array, so wrap it in `@()` before using `.Count`.
- **Files use LF line endings.** A repository test fails on any CR.
- **Decisions are recorded as ADRs** in [docs/adr/](adr/), using [the template](adr/adr-template.md). Code comments name the ADR behind a rule, such as `(ADR-0004)`, so you can find the reasoning. A comment says what the code does and why. When a rule was decided, and which issue asked for it, belong in the ADR and git history, not the comment.
- **Behaviour of Azure is measured.** Where the documentation is unclear, a decision about what Azure accepts is checked in a sandbox subscription first, and the ADR records what was found.
- **Changes are listed in [CHANGELOG.md](../CHANGELOG.md)** under `## Unreleased`, for the user, not the code. A `## !Deploy` heading publishes a release when it reaches `main` ([ADR-0036](adr/0036-release-process.md)).
