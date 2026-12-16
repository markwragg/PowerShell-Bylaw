# Build Bylaw: a Pester-style PowerShell DSL that compiles to Azure Policy

## Context

I'm building **Bylaw**, an open-source PowerShell module that gives Azure Policy authors a Pester-style DSL. Authors describe the *compliant* state of a resource, and Bylaw compiles that into standard Azure Policy definition JSON (EPAC-compatible by default). Bylaw does not deploy anything. EPAC, Bicep or Terraform handle deployment.

The value is not just shorter syntax. It is:

- Desired-state authoring (`Require` / `Must`), with the compiler inverting to violation logic
- Short alias names, resolved against the resource type and validated at compile time
- Simple array conditions (`Each`) instead of hand-written `count` / `where`
- Generated boilerplate for effect parameters and metadata
- Pester-friendly testing of policies before deployment

Treat this prompt as the spec. Where it is silent or ambiguous, ask me rather than guess.

## How I want you to work

1. **Plan first.** Read this whole prompt, then reply with an implementation plan for Milestone 1 (below) and any questions. Do not write code until I approve the plan.
2. **ADRs before code.** Create `docs/adr/` using the MADR template and write the ADRs listed under "Locked decisions" with status `Accepted`, and the ones under "Open decisions" with status `Proposed`. Number them sequentially from `0001-record-architecture-decisions.md`.
3. **Work in small, reviewable steps.** One logical change per commit, with clear messages. Stop at the end of each milestone step for me to review.
4. **Tests alongside code.** Every keyword and every compiler rule gets Pester tests. Golden-file tests for compiled output.
5. **Verify Azure Policy semantics against Microsoft Learn docs** (policy definition structure, policy rule conditions, `count` expressions, effects). If anything in this prompt contradicts the docs, flag it rather than following the prompt.

## Technical constraints

- PowerShell 7.2+ only. Pester 6.x for tests. PSScriptAnalyzer clean, except for documented suppressions (DSL keywords will not follow Verb-Noun).
- **No backtick line continuation anywhere** (code, examples, docs). Use splatting, hashtables or natural line breaks after pipes and operators.
- No runtime dependency on Az modules for compiling. Az is only needed for the alias cache refresh command.
- MIT licence.
- Cross-platform (Windows, Linux, macOS). CI on GitHub Actions running Pester and PSScriptAnalyzer on Windows and Linux for every push and pull request, and on macOS weekly, since macOS runners are sometimes unavailable for the whole time a job waits.

## Suggested repo layout

```
Bylaw/
  src/
    Bylaw.psd1
    Bylaw.psm1
    Public/          # Build-Bylaw, ConvertTo-Bylaw, Update-BylawAliasCache, Policy
    Private/
      Keywords/      # Properties, Parameter, Resource, When, Require, Each, Field, Tag, Must, Element, Effect, Modify, Param, Arm
      IR/            # IR node classes
      Compiler/      # inversion, flattening, alias resolution, validation
      Emitters/      # Epac, PlainJson (Bicep later)
    Data/
      aliases.json   # bundled alias snapshot
  tests/
    Unit/
    Golden/          # *.bylaw.ps1 inputs with expected *.json outputs
  examples/
  docs/
    adr/
  build/             # build and publish scripts
```

Adjust if you have a better structure, but explain why in the plan.

## The DSL

### Example (use this as the first golden test)

```powershell
Policy 'storage-deny-public-network-access' {

    Properties @{
        DisplayName = 'Storage accounts should disable public network access'
        Description = 'Denies storage accounts that allow public network access or allow-all IP rules.'
        Category    = 'Storage'
        Version     = '1.0.0'
        Mode        = 'All'
    }

    Parameter Effect -AllowedValues Audit, Deny, Disabled -Default Deny

    Resource 'Microsoft.Storage/storageAccounts' {

        When {
            Field kind | Must -BeIn 'StorageV2', 'BlockBlobStorage'
        }

        Require 'Public network access is disabled' {
            Field publicNetworkAccess | Must -Be 'Disabled'
        }

        Require 'No allow-all IP rules' {
            Each networkAcls.ipRules[*] {
                Field value | Must -Not -Be '0.0.0.0/0'
            }
        }
    }

    Effect (Param Effect)
}
```

Expected `policyRule`:

```json
{
  "if": {
    "allOf": [
      { "field": "type", "equals": "Microsoft.Storage/storageAccounts" },
      { "field": "kind", "in": [ "StorageV2", "BlockBlobStorage" ] },
      {
        "anyOf": [
          { "field": "Microsoft.Storage/storageAccounts/publicNetworkAccess", "notEquals": "Disabled" },
          {
            "count": {
              "field": "Microsoft.Storage/storageAccounts/networkAcls.ipRules[*]",
              "where": { "field": "Microsoft.Storage/storageAccounts/networkAcls.ipRules[*].value", "equals": "0.0.0.0/0" }
            },
            "greater": 0
          }
        ]
      }
    ]
  },
  "then": { "effect": "[parameters('effect')]" }
}
```

Note: the parameter is declared as `Effect` in the DSL and emitted as `effect` in JSON. Propose a casing convention for parameter names in the ADRs.

### Keywords

| Keyword | Purpose |
|---|---|
| `Policy 'name' { }` | One policy definition. The only top-level DSL command. |
| `Properties @{ }` | Metadata hashtable. Validated keys: `DisplayName`, `Description`, `Category`, `Version`, `Mode`, `Preview`, `Deprecated`, `Metadata`. Unknown keys fail the build. `Category`, `Version`, `Preview`, `Deprecated` go into `metadata`. |
| `Parameter Name ...` | Policy parameter. One-line form (`Parameter Name -Default x`), or the same options as a hashtable after the name (`Parameter Name @{ Default = 'x' }`) or with `Name` inside it (ADR-0021). |
| `Resource 'type' { }` | Scopes to a resource type and sets the alias resolution context. `Resource *` means no type condition. Every policy has one; the `{ }` block after it is optional (ADR-0002). `Resource 'a', 'b'` names several types, where a short name is the alias every type has; a policy can have several `Resource` blocks, compiled as an `anyOf` of one branch each, but `Resource *` only on its own (ADR-0055). |
| `When { }` | Applicability conditions. Not inverted. |
| `Require 'description' { }` | A named compliance requirement. Inverted. |
| `Each path[*] { }` | Array condition, compiles to `count` / `where`. |
| `Field name` | Field reference, resolved to a full alias. |
| `Element` | The current element of an array of plain values, inside `Each`. |
| `Tag name` | Tag field reference (`tags['name']`), parameter-aware. |
| `ResourceGroupTag name` | The resource group's tag value (`[resourceGroup().tags['name']]`), parameter-aware. |
| `AnyOf { }` / `AllOf { }` | Alternatives in a requirement: `AnyOf` holds if any statement inside holds. `AllOf` is only valid inside `AnyOf` (ADR-0026). |
| `Must` | Assertion, takes a field reference from the pipeline. |
| `Effect value` | The `then` block for simple effects. |
| `Modify -Role ... { }` | Modify effect, in place of `Effect`. Operations take their field from the pipeline: `Tag x \| AddOrReplace 'v'`, `Tag x \| Add 'v'`, `Tag x \| Remove` (ADR-0024). |
| `DenyAction`, `Manual`, `Append { }` | Effects with a `details` block, in place of `Effect` (Milestone 3, ADR-0017, ADR-0029). |
| `AuditIfNotExists ... { }`, `DeployIfNotExists ... { }` | Effects on a related resource, in place of `Effect`. The block describes the related resource's compliant state (Milestone 3, ADR-0030, ADR-0031). |
| `Count path[*]`, `Count -Value ...` | A field or value count, piped to `Must` (Milestone 3, ADR-0032). |
| `Param Name` | Reference a parameter (emits `[parameters('name')]`). `Param Name -Length` emits `[length(parameters('name'))]` (ADR-0020). |
| `Arm '[...]'` | Raw ARM template expression escape hatch. |

`Element` and `Arm` were originally `Item` and `Expr`. They were renamed because, outside a `Policy`, those names resolved to `Get-Item` and the native `expr` program (ADR-0005).

### Must operators

The operator names follow ADR-0015.

| DSL | Policy operator | Inverted form |
|---|---|---|
| `-Be` | `equals` | `notEquals` |
| `-BeIn` | `in` | `notIn` |
| `-BeLike` | `like` | `notLike` |
| `-Match` | `matchInsensitively` | `notMatchInsensitively` |
| `-MatchCase` | `match` | `notMatch` |
| `-ContainText` | `contains` | `notContains` |
| `-ContainKey` | `containsKey` | `notContainsKey` |
| `-Exist` | `exists: true` | `exists: false` |
| `-BeGreaterThan` | `greater` | `lessOrEquals` |
| `-BeGreaterOrEqual` | `greaterOrEquals` | `less` |
| `-BeLessThan` | `less` | `greaterOrEquals` |
| `-BeLessOrEqual` | `lessOrEquals` | `greater` |
| `-Not` | flips any of the above | |
| `-IfPresent` | a missing field is compliant (not inside `Each`) | |
| `-Strict` | a missing element field is a violation (inside `Each` only) | |

Azure `match` patterns are not regular expressions: `#` matches a digit, `?` a letter and `.` any character.

Use `Must` rather than `Should` to avoid clashing with Pester, which users will run in the same session.

## Locked decisions (write as Accepted ADRs)

1. **Desired-state semantics.** `Require` / `Must` describe the compliant state. Compiled rule: `if` = resource type AND `When` conditions AND NOT (all `Require` blocks). Negation is pushed inward using De Morgan's law and operator inversion, never emitted as a wrapping `not` unless unavoidable.
2. **Multiple `Require` blocks combine with AND.** Multiple `Must` statements inside one `Require` also combine with AND.
3. **Strict missing-field behaviour by default.** A missing field fails the requirement. Provide `-IfPresent` on `Must` for lenient checks. Verify how each inverted operator behaves on a missing field against the docs and document the results in the ADR.
4. **Keyword scoping.** Only `Policy` and the build/utility cmdlets are exported. Inner keywords are made available only while a `Policy` scriptblock runs, and calling them outside one throws a clear error.
5. **Intermediate representation.** DSL front-end produces an IR (PowerShell classes). Compiler passes operate on the IR. Emitters serialise the IR. No keyword writes JSON directly. The IR must be lossless enough to support decompiling JSON back to DSL.
6. **Compile only.** No deployment to Azure.
7. **Bundled alias snapshot.** Compilation works offline using `Data/aliases.json`. `Update-BylawAliasCache` refreshes it via Az. Unknown aliases fail the build unless overridden per field or with `-AllowUnknownAlias`.
8. **Deterministic output.** Stable key ordering, stable formatting, UTF-8 without BOM, LF line endings. Recompiling unchanged input produces byte-identical files.
9. **Name stability.** The definition `name` comes only from `Policy 'name'`. Enforce a naming rule (propose one in the ADR). Milestone 3 relaxed the rule in ADR-0010: any name Azure accepts that is also a safe file name.
10. **Default output is EPAC schema**, one file per policy, with plain definition JSON as a second emitter. Design emitters so Bicep can be added later.
11. **Language versioning.** Support a language version via a project settings file (`bylaw.json`), defaulting to `1.0`.
12. **Discovery by convention.** `Build-Bylaw -Path` finds `*.bylaw.ps1` recursively. Multiple policies per file are allowed. Names must be unique across the build.
13. **Isolation.** Each file is compiled in a fresh runspace so state cannot leak between files.

## Open decisions (write as Proposed ADRs, with options and your recommendation)

- Parameter name casing in emitted JSON
- Whether to stamp provenance metadata (e.g. `metadata.generatedBy`) and how to keep it from adding diff noise
- Representation of ARM expressions: which typed helpers ship in v1 beyond `Param`, `Tag`, `ResourceGroupTag`, `Arm`
- Compile-time validation of parameter usage (e.g. array parameter used with `-Be`)
- Built-in role name to ID resolution for `Modify -Role` (bundled map vs lookup)

## Milestones

### Milestone 1: compiler core

- Module scaffold, manifest, build script, CI
- IR classes
- Keywords: `Policy`, `Properties`, `Parameter`, `Resource`, `When`, `Require`, `Field`, `Element`, `Must` (all operators), `Each`, `Effect`, `Param`, `Arm`
- Compiler passes: alias resolution, inversion, `allOf`/`anyOf` flattening, validation
- EPAC emitter
- `Build-Bylaw` with `-Path`, `-OutputPath`, `-Format`, `-PassThru`
- Alias cache: bundled snapshot loader and `Update-BylawAliasCache`. For the initial bundled file, include just enough aliases for the tests and examples, and I'll generate the full snapshot myself.
- Golden tests: the storage example above plus at least five more covering each operator, `When`, multiple `Require` blocks, `Each`, `-Not`, `-IfPresent`, and `Resource *`
- Helpful errors: file name, line number and the keyword involved for every compile error

### Milestone 2: Modify and helpers

- `Modify` with `AddOrReplace`, `Add`, `Remove`, `-Role`
- `Tag`, `ResourceGroupTag`
- Plain JSON emitter
- Tag inheritance golden test
- Value conditions: `ResourceGroupTag`, `Param` and `Arm` piped into `Must` (ADR-0025)
- From Milestone 1's gaps: `AnyOf` and `AllOf` groups (ADR-0026), and repeated `exists` guards emitted once (ADR-0004)

### Milestone 3: language coverage

Every effect Azure Policy supports, and the conditions Bylaw can't yet express, so the decompiler (Milestone 5) can target the whole language. In the Azure Landing Zones Library, 82 of 149 custom policy definitions use effects that language version 1.0 lacked, and 11 of the remaining 67 use conditions it couldn't express (a field count without `where`, a value count, or a `[*]` field outside a count).

- Policy names: accept existing definition names, such as mixed case (ADR-0010)
- `DenyAction` and `Manual` (ADR-0017)
- `Append` (ADR-0029)
- `AuditIfNotExists`, with the related resource and its existence condition (ADR-0030)
- `DeployIfNotExists`, with roles and the deployment template (ADR-0030, ADR-0031)
- `Count` for field and value counts, with `Current` (ADR-0032)
- Golden tests, examples and README for all of the above

### Milestone 4: initiatives

- An initiative keyword: member policies from the same build or built-in policies by ID, parameters passed to members, policy groups (ADR-0033)
- Cross-file checks after every file has compiled: references exist, passed parameters match (ADR-0034)
- EPAC policy set definition output, and plain JSON, with a separate output folder for initiatives (ADR-0035)
- Golden tests, examples and README for all of the above

### Milestone 5: decompiler and ALZ round-trip

- `ConvertTo-Bylaw`: JSON definition (and initiative) to `.bylaw.ps1`, proven by compiling it back and comparing (ADR-0039)
- An escape hatch for raw conditions the language can't express: `Condition` (ADR-0040)
- Round-trip test harness: decompile, recompile, compare semantically (not textually) (ADR-0041)
- Script to pull custom policy definitions from the Azure Landing Zones Library and produce a coverage report (supported / escape hatch / failed), with a pinned copy and a regression baseline (ADR-0042).
- ALZ content may be committed as test data. The [Azure Landing Zones Library](https://github.com/Azure/Azure-Landing-Zones-Library) is under the MIT License, copyright Microsoft Corporation, which allows copying and modifying it if the copyright notice and licence text go with it (checked 2026-11-28). So:
  - Keep it in a folder of its own, such as `tests/Alz/`, with a `THIRD-PARTY-NOTICES.md` beside it: Microsoft's copyright line, the full MIT text, the source repository and the commit it was taken from.
  - Pin it to one ALZ commit, so results are reproducible. The script can still fetch the latest into an ignored folder, to check against it.
  - Never ship it: it stays out of `src/`, so `Package` doesn't publish it.
  - Check the licence again when updating the pinned commit, in case it has changed.

### Milestone 6: ALZ gaps and first-use friction

The language gaps the ALZ conversion found, then what gets in a new user's way.

- Done in PR #18: BYL3090 as a warning; `Properties PolicyVersion` (ADR-0016); `KeyVaultSecret` (ADR-0043); `-EvaluationDelay` from a parameter; `Modify` on array elements, [as Learn documents in preview](https://learn.microsoft.com/azure/governance/policy/how-to/author-policies-for-arrays#modifying-arrays) (ADR-0024). Every ALZ policy definition and initiative now converts (149 and 44).
- Done: the full built-in role map and alias snapshot are bundled (ADR-0008, ADR-0022), so real policies build without a refresh or `-AllowUnknownAlias`, and converted ALZ policies name their roles.
- Done (ADR-0046): keep the bundled data fresh, with a scheduled workflow like the ALZ sync (ADR-0042), that runs `Update-BylawRoleCache` and `Update-BylawAliasCache` into `src/Data` weekly and opens one pull request when either file changes. The description lists roles and resource types added and removed, and aliases whose modifiable flag changed, and the converted ALZ files are regenerated with the new data, so the effect on real policies shows in review. Nothing is merged automatically. Details:
  - **Sign-in:** GitHub's OIDC federation with an Entra app registration in the maintainer's sandbox tenant (`azure/login` with a federated credential). No password or client secret is stored. The credential's subject is limited to this repository's `main` branch (or a `data-refresh` environment), so no other branch, fork or repository can use it.
  - **Access:** Reader on the sandbox subscription only, which covers both commands (`Get-AzRoleDefinition` and `Get-AzPolicyAlias`). Nothing is created or changed in Azure, so the refresh costs nothing: app registrations, federated credentials and read calls are free, and Actions minutes are free for a public repository.
  - **Privacy:** the client ID, tenant ID and subscription ID are repository secrets, never committed, and masked in logs. Before writing, the workflow checks the generated files contain no subscription or tenant ID, and fails if they do (the files hold built-in role names and GUIDs and alias metadata, which are the same in every tenant).
  - **Setup, done once by the maintainer:** create the app registration, add the federated credential for `repo:markwragg@6706196/PowerShell-Bylaw@1471870191:ref:refs/heads/main` (GitHub's immutable subject, with the owner's and repository's IDs), assign Reader on the sandbox subscription, and add the three IDs as repository secrets `AZURE_CLIENT_ID`, `AZURE_TENANT_ID` and `AZURE_SUBSCRIPTION_ID`. The workflow can't run before this.
  - **Releases:** fresh data reaches users when it is released, so the data pull request is merged before a release, or a release can be made for the data alone.
  - A short ADR records the decision: refreshed weekly by OIDC against a sandbox, as opposed to by hand before releases.
- Done: `ConvertTo-Bylaw` reports the warnings its converted files compile with, such as BYL3090 or BYL3075, beside its own, as BYL6009 (ADR-0039), released in 0.5.0-alpha. It was listed as moved to Milestone 9 by mistake.
- Done: faster CI. The ALZ test is tagged `Alz` and runs once, in its own job beside the OS matrix (ADR-0042).

### Milestone 7: less Condition

ALZ still needs `Condition` for 1 condition in 1 policy definition (2026-11-29; it was 27 in 11 before the rewrites below, and 43 in 21 with the small alias snapshot). Each pattern below is something the language should say itself. The coverage report (ADR-0042) measures progress; the target was to halve the 27.

Done, released in 0.7.0-alpha: from 27 conditions in 11 definitions to the 1 below, which ALZ itself would have to change.

- `not` around a condition, 18 of the 27 in four steps (ADR-0045): rewritten by `ConvertTo-Bylaw` into what the language already writes, rather than a `Not { }` group.
  - Done: the comparison treats a `[*]` field outside a count as "every element", so the rewrites are proven soundly.
  - Done: `not` around a plain field becomes the complementary operator: 3 conditions.
  - Done: `not` around a top-level `[*]` field becomes a count of the elements that break it, written as `Each`: 7 conditions, 5 of them in `Deny-MgmtPorts-From-Internet`.
  - Done: `not` around a value count, 3 conditions, below.
  - Done, with `[*]` field conditions below: `[*]` fields inside another count's `-Where`, 5 conditions.
- Done: `[*]` field conditions that no enclosing count iterates, inside a count's `-Where` or at the top level, with or without `not`: 8 conditions, 5 of them the `not`s above (ADR-0045 step 4). The language already nests `Count` per array level (ADR-0032), so `ConvertTo-Bylaw` writes each as a count, with the array required to exist where the operator is false on a missing field (ADR-0041 step 6), rather than the language accepting bare `[*]` fields. Also fixes BYL2005's suggestion for a path ending in `[*]`, which prints `Field  | Must` for `Element | Must`.
- Done: a guard that changes nothing, such as `anyOf[ exists: false, notEquals ]`, is dropped, so it is written as `Must -Be` alone, and the comparison proves it (ADR-0039, ADR-0041). Until 2026-12-04 it was written as its parts, `Must -Exist` beside `Must -Be`.
- Done: `not` around a count, as in ALZ's mandatory-tag policies, written as its comparison inverted, since a count is a number and never missing: `Count -Value (Param MandatoryTags) -Name tagcount -Where { ... } | Must -Be (Param MandatoryTags -Length)`: 3 conditions. `Current` already worked in `-Where` (ADR-0032); the `not` was what needed `Condition`. A resource group tag of the current member is written `ResourceGroupTag (Current name)`.
- The 1 left compares a string that looks like an expression, `current(...)` without brackets, which Azure reads as text, in `Deploy-Sql-vulnerabilityAssessments_20230706`. ALZ itself would need to change, so it stays `Condition`, as written.
- Done: `Append` on `x[*].property`, which [Learn's array table](https://learn.microsoft.com/azure/governance/policy/how-to/author-policies-for-arrays#modifying-arrays) documents, as `Modify` now allows.
- For each: ConvertTo-Bylaw writes the new form, and the ALZ baseline records the improvement.

### Milestone 8: documentation site

Before 1.0. The wiki (ADR-0037) describes `main`, not the installed version. The README, at about 950 lines, has become the user guide. And from 0.5, each release ships diagnostic links into the wiki. So the documentation gains a versioned site, and the wiki stays, generated from the same pages, so the links in every release keep working.

Done: the site and its versioned diagnostic links released in 0.8.0-alpha, and the conversion gallery in 0.9.0-alpha.

- Done: an ADR that adds a versioned site beside ADR-0037's wiki: accepted in ADR-0048, a Zensical site built in GitHub Actions and published to GitHub Pages, with a version per minor release through `mike`. Zensical rather than MkDocs with Material, which is in maintenance mode; a Zensical project still builds with Material as a fallback. The ADR also weighs Read the Docs and a versioned wiki, and leaves the site's address to decide before the first release that links to it.
- Done: the generated pages, for commands, keywords and diagnostics, are built into the site with the ADRs, from the same generator as the wiki (`./build/build.ps1 -Task Site`). Every pull request builds it with Zensical's strict mode, which fails on a link to a missing page or anchor, and uploads it as an artifact. `main` deploys `dev`, and a release deploys its minor version as `latest`.
- Done: the README is split into guide pages in `docs/site/guide/`: writing policies, operators and missing fields, counts, raw conditions, effects, initiatives, converting, building and testing. The README keeps the overview, install, quick start, before and after, and development, and links each guide page on the site. The README tests read the guide pages too, so the Modify example is still checked.
- Done: a landing page at the site's root: an example beside the JSON the build compiles it to, why Bylaw is useful, and links into the latest documentation. It is published with each `latest`.
- Done: diagnostic links (`[BylawDiagnostic]::HelpUri`, ADR-0037) point at the site's page for the installed version, `https://bylaw.cloud/<major>.<minor>/reference/...`, so a message always matches the docs it links to. First released in 0.8.
- Done: the wiki keeps being published from the same pages, describing `main`, so the links in earlier releases lead to current content. Its generated sidebar points to the site for the docs of each version; its Home page is written by hand.
- Done: a conversion gallery: real policy definitions (Azure built-ins, or a pinned subset, and ALZ) shown beside the bylaw `ConvertTo-Bylaw` writes for them, with a diff, search, and filters such as effect and category. The site build generates it in GitHub Actions, decompiling each policy and compiling the result back to check the round trip, so it's static pages on GitHub Pages with no server. It shows how Bylaw reads real policy without installing the module. A live convert-it-yourself page was considered and set aside: Bylaw is PowerShell, so it can't run in the browser, and compiling pasted bylaw on a server would run arbitrary script. Accepted in ADR-0050: public cloud built-ins and Community Policy at pinned commits, and the ALZ copy, generated at each release into `/gallery/` at the site's root, with a coverage page. Side by side with line counts rather than a diff, which lines up nothing between JSON and PowerShell. It leaves room for contributed Bylaw files as a later source, once ADR-0047's restricted mode makes building strangers' files safe. Done: the generator, `./build/build.ps1 -Task Gallery`, which CI runs on the ALZ copy for every pull request. Done: publishing it at release, at `/gallery/` in the root of the site, from a build job outside the `gh-pages` queue and a short publish job inside it; the manual "Documentation site" workflow can publish it too. Done: the weekly sync of the pinned commits, `.github/workflows/gallery-sync.yml`, which opens one pull request when a source moves, with how each added and changed definition converts.

### Milestone 9: diagnostic accuracy and conversion fidelity

Before 1.0. The gallery converts 94% of Azure's public cloud built-ins (2026-12-02), and its failures show where Bylaw's checks disagree with what Azure accepts, and where `ConvertTo-Bylaw` loses something or falls back to `Condition`. A 1.0 should report only real problems, and convert what Azure accepts. The gallery's coverage page measures progress.

Done on 2026-12-03: the gallery now converts 97% of the built-ins (2,999), 19 of them with `Condition`, down from 39. Of the 88 that don't convert, all but four use a mode Azure allows only in built-in definitions, break a limit Azure applies to custom definitions, or have the Kubernetes form before `templateInfo`. The four are three initiatives whose parameters have `allowedvalues`, and a deprecated Kubernetes test definition. With 13 Community Policy definitions, they are the conversion gaps left, tracked in #156.

- Checks that reject what Azure accepts:
  - Done: BYL3012 and some effect-parameter checks become warnings, since Azure accepts what they reject and some of it is intended (#116). `Audit` or `Deny` in the effect parameter of a policy with details is the new warning BYL3076.
  - Done: confirm in a sandbox whether the display name, metadata and Modifiable limits apply only to custom definitions, and relax the checks for what Azure allows (#118). The display name and description limits apply to custom definitions. The metadata limit is on the whole property, 32,768 characters as JSON, not 1,024 per value. The Modifiable check was right, but the alias snapshot missed aliases Modifiable only on some API versions' paths.
  - Done: BYL6003 doesn't blame `ConvertTo-Bylaw` when the source itself breaks a Bylaw check (#119): it's BYL6013, with the check's code.
  - Done: a BYL6013 says where the source breaks the check, as a path in the JSON such as `properties.parameters.softDeleteValue.type`, with its line, and links the check's page (#129).
- Done: a new check: `requestContext().clientIpAddress` (IP filtering, in preview) only with `Deny`, `DenyAction` or `AuditAction` (#121), BYL3054. Azure rejects the definition otherwise, measured in a sandbox. A typed `Caller IpAddress` is left for caller identity, in Milestone 11.
- Conversion fidelity:
  - Done: a parameter's `minValue` and `maxValue` (#103). Azure rejects them on a policy parameter, so `ConvertTo-Bylaw` reports such a definition as BYL6014 rather than failing its proof.
  - Done: a count over a two-level `[*]` path, such as `privateLinkServiceConnections[*].groupIds[*]`: 39 built-ins (#89). `Count` takes a path across nested arrays (ADR-0032).
  - Done: the resource's own fields inside a `Count -Where`, written `Field <name> -Resource` (ADR-0032): 20 built-ins, 55 conditions, all now converted without `Condition` (#90).
  - Done: resource provider modes (#74, ADR-0051, accepted 2026-12-02): a `Kubernetes` keyword for `Microsoft.Kubernetes.Data`, the one mode in the built-ins that Azure allows in custom definitions, with `-TemplateUrl` or `-TemplateFile`, or `-MutationUrl` or `-MutationFile` for `Mutate`, converting 74 of its 76 built-ins, and `Resource` with the two cluster types. The other modes in the built-ins stay unsupported, as Azure rejects them in custom definitions, measured in a sandbox, and `ConvertTo-Bylaw` says so. Moved here from Later on 2026-12-02.
  - Done: several resource types in a policy (ADR-0055, accepted 2026-12-03): `Resource` with several types, where a short name resolves to the alias every type has, and several `Resource` blocks, compiled as an `anyOf` of one branch each. `ConvertTo-Bylaw` writes both, for a top-level `type in [ ... ]` and for an `if` that is an `anyOf` of branches on their own types, which made 232 converted policies in the gallery read type by type, with short names: 51 with several types in one `Resource` and 181 with a block for each, with no change in what converts.
  - Done, already in 0.5.0-alpha: `ConvertTo-Bylaw` reports the warnings its converted files compile with, such as BYL3090 or BYL3075, beside its own, as BYL6009 with the warning's code and line (ADR-0039). Moved here from Milestone 6, but done on 2026-11-29.
- azure-policy-linter:
  - Done: fix the two examples it found problems in (#79): `compute-linux-vm-standards` finds Linux VMs from the request, and `network-deny-inbound-from-internet` has a second policy for rules created on their own.
  - Done: run it over compiled output in CI, as an advisory check (#76, ADR-0052).
  - Diagnostics suggested by its rules, where Bylaw can check them at build time (#77), in three groups (ADR-0053):
    - Done: expressions that fail evaluation, BYL3140 to BYL3142.
    - Done: resource-model traps: the VM OS type alias, App Service settings, NSG rules through only the parent or the child, BYL3143 to BYL3146. Broad `type` operators moved to style and clarity.
    - Done: an `Information` severity, hidden by default and never failing a build, so the style rules don't add warnings. The first is BYL3150, a description that repeats the display name.
    - Done: style and clarity, as `Information`: broad `type` operators, logical functions in a value condition and `length()` of an array alias, BYL3151 to BYL3153. Numeric `equals` and `tryGet()` as a subject were left out, as not worth reporting.
    - Done: move warnings that are really information to it (#144): BYL3091, BYL3096, BYL3114, BYL4009 and BYL4010.
    - Done: let a project suppress diagnostics it has accepted (#143, ADR-0054), with a `# bylaw-suppress` comment or `suppress` in `bylaw.json`, and fail a build on any warning that remains with `-WarningsAsErrors`.

### Milestone 10: 1.0 readiness, released as a beta

Before 1.0. Milestones 8 and 9 were the last ones marked "before 1.0", and the language now covers every effect, initiatives, and conversion of 97% of the built-ins. A 1.0 is a promise not to break what users depend on, so this milestone settles what that promise covers and fixes anything awkward first. It is released as 0.11.0-beta, which tells early users the surface is meant to hold, while a change is still cheap. Staged for release on 2026-12-04, with every item in the beta list below done. 1.0 follows when a beta has gone a while without a breaking change. Policy behaviour tests, Milestone 12, add commands without changing the language, so they can come after 1.0. Caller identity adds to the language, so it moved into Milestone 11, to be shaped in a beta.

Done: released as 0.11.0-beta on 2026-12-04. The naming review came first, and names were frozen for the beta. Editor and AI support, which ran alongside the beta here, is now Milestone 11.

#### The beta

- Done: review what users will depend on, and fix what's awkward. Done first, then names are frozen for the beta. Reviewed on 2026-12-03, from the surface the module exposes. Changed: positions nobody designed made named-only (`Must`'s operators, `Manual -Effect`, `KeyVaultSecret`, `Update-BylawAliasCache -ResourceType` and `-Namespace`), with a module test that every command and keyword declares its positions; `Build-Bylaw -PassThru` returns diagnostics rather than strings, and `ConvertTo-Bylaw`'s results have a type name; `-Settings` is `-SettingsPath`, with the old name as an alias; and the docs separate the bundled alias snapshot from your alias cache. Looked at and kept: `Must -MatchCase` rather than Pester's `-MatchExactly`, since Azure's `match` isn't a regular expression (ADR-0015); `Param`, whose clash with PowerShell's `param` block has its own diagnostic; `Version` and `PolicyVersion` (ADR-0042); `aliasCache` and `roleCache` in `bylaw.json`; and `Kubernetes -Values`, Azure's own name. What the diagnostic codes promise goes in the 1.0 promise, below. The review covered:
  - keyword, parameter and option names, and their positional forms;
  - the `bylaw.json` schema, and the language version it sets (ADR-0012);
  - output paths and file names (ADR-0009, ADR-0010);
  - diagnostic codes and severities, which suppressions now name (ADR-0054);
  - the public commands and their parameters, and what `-PassThru` returns.
- Done on 2026-12-03: restricted mode, for pipelines that can't trust the files they build (ADR-0047, accepted 2026-12-03), as `Build-Bylaw -Restricted` and `"restricted": true`, with BYL1068 and BYL1069, and the "Bylaw in a pipeline" guidance in the README and the building guide. It is opt-in, in 1.0 and after: Bylaw is a tool for the PowerShell community first, and its full PowerShell form is the most versatile, so restricted mode is for the pipelines that ask for it. A later language version (ADR-0012) could make it the default for projects that declare that version, never for 1.0. It is turned on by `Build-Bylaw -Restricted`, or by `"restricted": true` in `bylaw.json`, and nothing in a file can turn it off. Each file's syntax tree is checked against an allowlist before any of it runs. The allowlist holds Bylaw's keywords by bare name, literals, hashtables and arrays, `[ordered]`, variables assigned those, keyword calls in parentheses, and script blocks passed to keywords, whose contents are checked by the same rules. Anything else is a new BYL1xxx error at its line, and the file doesn't run. The checked tree is what runs, so the file can't change in between. PowerShell's own mechanisms were tried and don't fit:
  - Constrained Language Mode breaks Bylaw's classes.
  - The `data` section language rejects script blocks.
  - Hiding commands doesn't stop a script from calling them.
  - What the ADR's review added, now in ADR-0047:
    - **File reads.** `Deployment -TemplateFile` reads any path, including `..` and absolute paths, and compiles the contents into the output, where a pull request could publish them. In restricted mode it reads only files under the project root (the folder holding `bylaw.json`, or the folder being built when there is no `bylaw.json`), after resolving links, and refuses anything else with BYL1045. The same rule applies to any later keyword that reads a file, such as `Kubernetes -TemplateFile`.
    - **The runspace, as a second layer.** This adds to the allowlist and doesn't replace it. In restricted mode, the compile runspace makes every command that isn't a keyword private, turns off module autoloading, and loads no profile. Then a keyword bug that lets a string reach the command line finds nothing to run.
    - **Limits.** A maximum nesting depth for hashtables, arrays and script blocks, so a hostile file fails with a diagnostic rather than exhausting the stack.
    - **Who uses it.** `ConvertTo-Bylaw`'s proof always compiles in restricted mode, so every file it writes passes. The Agent Skill has agents check their files with it. Contributed gallery files (ADR-0050) and any later MCP server that compiles user bylaw (#102) are built only in restricted mode.
    - **What it isn't.** It isn't an operating system sandbox: Bylaw itself still runs with the caller's permissions. The README's "Bylaw in a pipeline" guidance still applies: build without Azure credentials, commit the compiled JSON, and review its diff.
- Done on 2026-12-03: `Microsoft.Network.Data`, Azure Virtual Network Manager's mode, with an `AddToNetworkGroup` keyword and `-NetworkGroupId` (#152, ADR-0056). Measured in a sandbox with `build/verify-network-data`: the mode allows only `addToNetworkGroup` and `Disabled`, the network group ID must be written out, and rules test only `id`, `name`, `type`, `location` and `tags`, not aliases. `ConvertTo-Bylaw` converts such policies, writing their conditions as `When`, and Azure accepted what Bylaw built in both formats. Moved here from Later on 2026-12-03.
- Done on 2026-12-03: an optional file name suffix, `"fileSuffix": true` in `bylaw.json`, writing `<name>.policy.json` and `<name>.initiative.json`. It tells policies and initiatives apart in a shared output folder, lets editors match plain JSON files to a schema by name, and limits the stale-output check to Bylaw's own files. Off by default; a project chooses it once, because switching renames every output file. Part of the output paths review. Moved here from Later on 2026-12-03.
- Done on 2026-12-03: a provenance marker (ADR-0019, accepted 2026-12-03). With `"provenance": true` in `bylaw.json`, the compiler writes a static `metadata.generatedBy: "bylaw"` in every policy and initiative, so generated definitions can be told apart in Azure. It is off by default, so adding it changes no one's output. Moved here from Later on 2026-12-03. The review settled the three points as leaned: no `metadata.source`, since it changes the output when a file moves (ADR-0009); `ConvertTo-Bylaw` and the comparison ignore `generatedBy`, as they ignore EPAC's `deployedBy`; and the building guide and README note that turning it on makes EPAC redeploy every definition once.
- Done on 2026-12-04: what 1.0 promises and what it doesn't, in `docs/site/compatibility.md`, such as diagnostic messages, which can change, and new warnings, which a minor release can add. Linked from the README, the site's navigation and its landing page. Decided on 2026-12-04: a minor release may add an error only for what Azure rejects when a definition is created or assigned, measured first; may fix output that is wrong, listed under "Output changes" in the changelog, but not output that is only written differently; and raises the lowest PowerShell version, 7.2, only when Bylaw needs something it lacks or it can no longer be tested, a release ahead. CI now runs the tests on PowerShell 7.2, on Pester 5, which is the last that loads there.
- Done on 2026-12-04: conversion gaps from the gallery, where they are cheap (#156). Of the 17, 9 convert, 4 are BYL6013 because the source breaks a check (BYL1060, BYL3023, BYL3094 joined the source checks), and 4 are BYL6002, named clearly. The gallery converts 3,003 built-ins and 529 Community Policy definitions. Left for a later language decision, not built: `DenyAction -CascadeBehavior (Param ...)`, whose Azure behaviour hasn't been measured, and a related resource type chosen by an expression, which the existence condition's fields can't resolve against. Done on 2026-12-15 for the second without a language change: `ConvertTo-Bylaw` splits a related type picked by the resource's type into a policy for each type and an initiative, each proved (ADR-0068, BYL6018), so Community Policy's two DSC policies convert.

### Milestone 11: editor and AI support, and caller identity

After the 0.11.0 beta, before 1.0, released as 0.12.0-beta. Staged for release on 2026-12-07, with the VS Code extension's four steps done, so it can be published once the module it needs is on the Gallery. Writing Bylaw should be easy in an editor and for an AI agent; editor and AI support ran alongside the beta in Milestone 10, and moved here on 2026-12-04. Caller identity and the built-in policy snapshot joined it the same day, so new language and its completion are shaped in a beta, while a change is still cheap: once 1.0 is out, a name is frozen the day it ships. Editor and AI support don't change the language; caller identity adds to it.

- Editor support. Bylaw files are `.bylaw.ps1`, so the PowerShell extension already highlights them; this adds what it can't:
  - Done on 2026-12-05: argument completers, from native completers that read the syntax tree, so they work in any editor that uses PowerShell Editor Services (ADR-0057, accepted 2026-12-04): resource types, fields for the type in context, effects and keyword values, `Param` names, `Parameter -Type` and role names, and `Get-BylawAlias`'s and `Update-BylawAliasCache`'s types. Parameter names aren't completed, since that would need exported stubs, which ADR-0005 rejected. Measured: before this, an editor offered file names for keyword arguments. It still does on PowerShell before 7.7, the first version that lets a completer say there is nothing to offer.
  - A VS Code extension, in this repository at `editors/vscode`, with its own workflow and released on its own (ADR-0060, accepted 2026-12-07): snippets for the keywords and common patterns, BYL diagnostics in the Problems panel from `Build-Bylaw`, and a preview of the compiled JSON beside the file. Compiling on save uses restricted mode, or VS Code's workspace trust. In four steps:
    - Done on 2026-12-07: the extension with snippets and keyword highlighting, version 0.1.0, not yet published. The highlighting is a grammar injected into PowerShell's: its grammar leaves bare words such as `Require` uncoloured, and the PowerShell extension's semantic highlighting, which coloured them, comes and goes with its session. The injection colours a keyword only in command position and in Bylaw's casing, since it applies to every PowerShell file. The test checks its list is the module's keywords, and that it colours every keyword in every snippet. 23 snippets, each starting `bylaw-`, since VS Code offers them in every PowerShell file. There are five whole files (a policy with `Effect`, `AuditIfNotExists`, `DeployIfNotExists` or `Modify`, and an initiative) and one for each common keyword. `tests/Build/VsCodeSnippets.Tests.ps1`, in the main CI, compiles each one with its placeholders at their defaults, in restricted mode with no warnings. `vscode.yml` packages it with `vsce` when `editors/vscode` changes, and publishes it on a `vscode-v*` tag. It publishes as the Marketplace publisher `Bylaw`, verified for bylaw.cloud, with Trusted Publishing (OIDC) from `vscode.yml` in the `vscode-marketplace` environment, so no token is stored; the publisher's policy was added on 2026-12-07.
    - Done on 2026-12-07: diagnostics as data (ADR-0061, accepted the same day): `Test-Bylaw`, which runs `Build-Bylaw`'s checks from the same code, but doesn't write or throw. It returns every diagnostic as a flat object: severity, code, message, file, line, column, keyword and link. `-Quiet` returns whether a build would succeed. `-Partial` skips the checks that rest on the rest of the project (BYL3120, BYL3145, BYL3146), so one saved file can be checked honestly. PowerShell syntax errors get their column. `Build-Bylaw` is unchanged.
    - Done on 2026-12-07: BYL diagnostics in the Problems panel. A PowerShell session, `powershell/server.ps1`, imports Bylaw once and answers each check with `Test-Bylaw`, one JSON line a request. Opening or saving a file checks it with `-Partial`, and **Bylaw: Check Workspace** checks everything. Each problem is underlined from its column to the end of the word there, and its code links to its documentation. In an untrusted workspace, files are checked with `-Restricted`, and the workspace can't set which PowerShell or module runs. Node tests cover the placing of diagnostics, and run the session against `src/Bylaw.psd1` in the same commit. They found that a stopped session's exit could stop its replacement, which is fixed.
    - Done on 2026-12-07: a preview of the compiled JSON beside the file. **Bylaw: Show Compiled JSON**, a button on a `.bylaw.ps1` file's editor and in the explorer, opens a read-only tab beside it with the JSON `Build-Bylaw -PassThru` returns, in the format `bylaw.json` sets, compiled in memory by the same session. It compiles again when any Bylaw file or `bylaw.json` is saved. While the file doesn't compile, the tab shows its errors above the JSON it last compiled to. An initiative whose members are in other files fails alone (BYL3120), so then its project is built, from the nearest `bylaw.json` in the workspace, and only this file's results are shown. The session tests compile against `src/Bylaw.psd1`, so `vscode.yml` also runs when `Build-Bylaw` changes.
    - Done on 2026-12-14: a Bicep preview (ADR-0064). **Bylaw: Show Compiled Bicep** opens a `.bicep` tab beside the file with each result's `Text` from `Build-Bylaw -Format Bicep -PassThru`, compiled by the same session, which refuses a Bylaw before 1.2.0 with a message to update it. Its format is known from the tab's file name. It's coloured by Microsoft's Bicep extension when that's installed, and plain text without it. The preview button, **Bylaw: Show Compiled Output**, opens the format the nearest `bylaw.json` sets, found as Bylaw finds it, so a Bicep project's button shows Bicep.
  - A JSON schema matched by file name for `bylaw.json`, and for the output when the suffix is on. Done for `bylaw.json` on 2026-12-05: `docs/site/schemas/bylaw.json`, published with each site version, with `$schema` allowed in the file and a test that it agrees with Bylaw. Matched by name through `json.schemas` for now; the VS Code extension can match it itself, and a SchemaStore entry would match it in every editor that uses SchemaStore. Done for the output on 2026-12-06 (ADR-0059): `docs/site/schemas/policy.json` and `initiative.json`, for plain JSON output, matched by `*.policy.json` and `*.initiative.json`. They describe what Bylaw writes, in Learn's casing, and the golden tests check every plain JSON file against them in place of the hand-written structure test. EPAC output already names EPAC's schemas.
- AI support (#102), without an MCP server:
  - Done on 2026-12-05: an `llms.txt` and a one-page DSL reference on bylaw.cloud, generated by the site build, so they follow any renames. The reference is `reference/dsl.md`, first in the site's Reference, from each keyword's help, in the reading order of `$DslReferenceGroups` in `build/Docs.ps1`, which fails the build when a keyword is missing; `llms-full.txt` is the same text. `llms.txt` is a hand-written introduction, `docs/llms/llms.txt`, with links the build adds from the site's nav and the module, in each version and, linking `latest/`, at the site's root with the landing page.
  - Done on 2026-12-05: an Agent Skill, in this repository at `skills/bylaw/SKILL.md`, versioned with the language it teaches. A `.claude-plugin/marketplace.json` at the repository root makes it installable with `/plugin marketplace add markwragg/PowerShell-Bylaw`; it follows the open Agent Skills format, so other agents can use it, and the site offers it as a download. It isn't shipped in the module, since each tool installs skills its own way, and a fix to the skill shouldn't wait for a module release. The `SKILL.md` is short: when to use Bylaw, and the required loop of writing the file, running `Build-Bylaw -Restricted`, and fixing every BYL error and warning before finishing. References it loads when needed: a keyword cheat sheet, common patterns, and starting from a similar built-in with `ConvertTo-Bylaw`. Built as `references/keywords.md`, `patterns.md` and `converting.md`, with `tests/Build/Skill.Tests.ps1` compiling every pattern in restricted mode. The plugin has no version, so Claude Code updates the skill with each commit, and the site build publishes it as `bylaw-skill.zip` in each version.
  - Done on 2026-12-08, built on 2026-12-05: an evaluation that measures the skill, in `build/eval` (see its README). Each built-in's description is a plain-English request; an agent with the skill writes a bylaw file from it, and the compiled result is compared with the built-in by the same check `ConvertTo-Bylaw`'s proof uses. A fixed sample of 30 to 50 built-ins, spread across effects, gives a figure such as "N of M built-ins written correctly from their descriptions", with and without the skill. Some misses are legitimate, such as an equally valid alias, so the figure is a trend, not a pass mark. It costs model calls, so it runs by hand or at release, not on every pull request. The policy behaviour tests (ADR-0038) can sharpen the comparison later. First full run on 2026-12-08: 11 of 40 with the skill and 12 of 40 without, as scored, every file compiling in restricted mode in both arms. Read by hand, most misses were built-ins that test something their description doesn't say, or rules the scorer can't prove equivalent, leaving 22 of 25 and 23 of 24 where the request said what to test. The skill took a quarter fewer turns, at two thirds of the cost. Its three mistakes were the effect, from its own advice, which named only `Audit` and `Deny`; it now chooses the effect from the request, and a re-run of the 12 "Configure" built-ins wrote all 12 with the right effect, against 9. So the skill doesn't fall short where an MCP server would help, and #102's MCP server stays under Later. The scorer's false misses are mostly booleans tested with `Must -Be $true`, which the alias types in #78 would let it prove.
  - Done on 2026-12-05, with the figures added on 2026-12-08: a "Writing Bylaw with AI" page on the site, `docs/site/guide/ai.md`: one real session from prompt to first draft, the BYL diagnostics it got, the fix, and the compiled JSON, with the evaluation's figure and how to install the skill.
- Done on 2026-12-05 (ADR-0058): initiative members by `-Id` are checked against a snapshot of the built-in policies (#81), with a short ADR first, adding to ADR-0034. It holds each built-in's name, display name, version, mode, effect and parameters, no rules, and the data refresh keeps it current, from the same pinned source as the conversion gallery (ADR-0046, ADR-0050). Members by `-Id` then get the checks members in the build get: unknown and missing parameters, types and allowed values, `-Version`, and deprecated or preview members. Completion offers built-ins for `PolicyDefinition -Id` by display name. Moved here from policy behaviour tests on 2026-12-04, as it doesn't depend on them. Built as `src/Data/builtins.json`, 1.6 MB, from the gallery's pinned `Azure/azure-policy` commit by `build/data/Update-BuiltInSnapshot.ps1`, which the gallery sync runs when it moves the pin. No Azure sign-in is needed, so it's the gallery sync, not the data refresh, that keeps it current. The checks are a warning, BYL3134, not errors, since the snapshot can be older than a built-in and an error can't be suppressed; BYL3131 is a built-in the snapshot doesn't have, BYL3132 a deprecated one and BYL3133, Information, a preview one. Completion inserts the GUID with the display name in a comment, since PowerShell Editor Services filters completions by the text they insert.
- Done on 2026-12-07 (ADR-0050): gallery filters by protection goal and use case (#203), so a built-in to start from is easy to find. Moved here from Later the same day. `build/gallery/goals.psd1` has 11 goals: public access, Private Link, local authentication, Entra ID and managed identity, customer-managed keys, TLS, logging, Defender, backup and resilience, allowed values, and tags. It also has 7 presets, such as "Close public access", each a goal with the effects that achieve it. An entry's goals come from its display name. When the name has none, they come from its description, for the seven goals whose descriptions proved reliable when measured. 1,952 of the 3,801 built-in, Community Policy and ALZ definitions have a goal. The tags are written into `index.json` when the gallery is generated, so the pages that work without JavaScript don't change. The index keeps a goal or preset in its address, entry pages show their goals, and the coverage page counts each one. `tests/Build/GalleryGoals.Tests.ps1` checks the goals of a sample of real definitions, including ones they once got wrong.
- Done on 2026-12-06 (ADR-0044, PR #201): caller identity. ADR-0044 was accepted the same day, after measuring in a sandbox with `build/verify-caller-identity`. Moved here from a future milestone on 2026-12-04. Policies could already test the caller with `Arm "[tryGet(requestContext().identity, '...')]" | Must ...`; this milestone made it readable and safe.
  - Done on 2026-12-06: `Caller Type`, `AppId`, `ObjectId`, `Issuer`, `AuthContext`, `AuthMethods`, `ManagedIdentity` and `Caller -Claim`, piped to `Must` in `Require` and `When`, and `Caller IpAddress | Must -BeInRange`, added to ADR-0044 as an amendment.
  - Done on 2026-12-06: a decided, documented behaviour for a missing claim, confirmed in a sandbox. Azure fails closed on one, so every claim test is guarded by `contains(requestContext().identity, ...)`; strict by default, `-IfPresent` to let it through, and `-Exist` for the guard alone.
  - Done on 2026-12-06: build-time checks: effects Azure rejects with an identity condition (BYL3168, BYL3169), the `NotApplicable` compliance state (BYL3170), an existence condition (BYL3171), claim names Azure didn't accept (BYL1074) and `Caller Type` values (BYL3172).
  - Measured on 2026-12-06, in two more runs: a service principal's token, the effects Azure accepts (not `Modify` or `DeployIfNotExists`, as Learn says), list claims as text, tested with the `contains()` function, and IP filtering's family checks.
  - Done on 2026-12-06: `ConvertTo-Bylaw` writes `Caller` for the guarded forms the compiler emits, in `Require` and `When`, with `-IfPresent` and `-Exist`. An unguarded `tryGet(requestContext().identity, ...)` stays `Arm`: adding the guard changes what Azure does with a missing claim.
  - Done on 2026-12-06: golden tests, `tests/Golden/caller`, round-tripped like the rest; two examples, `general-allowed-client-apps` and `storage-delete-from-trusted-network`; a README line; completion of `user` and `app` after `Caller Type | Must -Be`; and a fourth sandbox run: `Audit` and `AuditAction` record each matching request in the activity log. Not measured, as it needs a paid resource: a managed identity's token.

### Milestone 12: policy behaviour tests

Released as 1.0.0, staged for release on 2026-12-09. Drafted on 2026-12-04. `Build-Bylaw` checks that a policy is valid, not that it means what its author intended. This milestone lets a policy be tested against example resources, locally, with Pester, without Azure (ADR-0038, accepted on 2026-12-08). It adds commands and Pester assertions without changing the language, so it could come either side of 1.0. It comes before 1.0 (decided 2026-12-08), released as a beta: the beta stays out for a while first, for users' feedback, so 1.0 isn't rushed, and this milestone uses that time. The evaluator is still measured against Azure in a sandbox before it is released.

Running a `.bylaw.ps1` file builds it (ADR-0062, accepted on 2026-12-08 after a review of its handling of a `param` block) joined it on 2026-12-07. Like the behaviour tests, it makes Bylaw work the way a Pester user expects, and doesn't change the language. It doesn't depend on the evaluator, so it can be built first.

Suggested order: accept ADR-0038; alias paths; the evaluator, then `Test-BylawCompliance` and the assertions; existence conditions; the conformance suite; the docs. A wrong "compliant" is worse than no answer, so the evaluator says "inconclusive" for anything it doesn't cover, and its agreement with Azure is measured in a sandbox before it is released.

- Done: accepted ADR-0038, on 2026-12-08, after a review that settled:
  - the snapshot's growth: alias paths, about 11 MB uncompressed and 0.56 MB gzipped, ship in a data file of their own that only the evaluator reads, so builds load nothing more;
  - the ARM functions the evaluator covers first, as the ADR lists them, and an inconclusive result fails a Pester assertion, naming what couldn't be evaluated;
  - what Modify, Append and the IfNotExists effects report: whether remediation would be triggered, not its result;
  - the command's name, `Test-BylawCompliance`, and PSRule for Azure, checked again and still not a fit.
- Done, not yet released: alias paths (ADR-0038). `Update-BylawAliasCache` writes each alias's default path, so fields can be read from a resource, beside the snapshot, as `aliases.paths.json` for `aliases.json`, and the data refresh (ADR-0046) keeps the bundled one, `src/Data/aliases.paths.json`, from the next run. Only the evaluator reads it. The snapshot's version 2 format, planned for each alias's type and read-only, required or conditional attributes (#78), was dropped on 2026-12-08: `Get-AzPolicyAlias` reports only `None` and `Modifiable`, and version 1 already keeps `modifiable` and the type, where Azure gives one.
- The evaluator: a policy's `if`, from a Bylaw result or any policy JSON, against a resource in the shape Azure Resource Manager returns, as `Get-AzResource -ExpandProperties` and the portal's JSON view show it. Every condition and field operator, value conditions, `count` with `where` and `current()`, `[*]` fields, and the reserved fields, with the missing-field, case and type behaviour already measured (ADR-0004). ARM expressions it doesn't cover make the result inconclusive, never a guess.
  - Done on 2026-12-08, not yet public: the conditions, in `src/Private/Evaluator`. Each condition is true, false or unknown, and allOf, anyOf and not combine them so that unknown decides only what it could change. A `count` whose `where` is unknown for some elements is a range, decided when the operator gives one answer across it. Aliases are read by the resource's type, since one that doesn't name its type, such as `Microsoft.Compute/imagePublisher`, has a different path in each; an alias of another type reads as a missing field, and one with no path at all is unknown. Every condition goes into a trace with the value it read. The policy's `then`, its mode and the command come with `Test-BylawCompliance`.
- `Test-BylawCompliance -Policy <result or JSON> -Resource <resource> [-Parameters @{...}]`: whether the policy applies, whether the resource complies, or the result is inconclusive, and a trace of each condition with the value it read, so a failing test shows why. `-ResourceGroup` and `-Subscription` for `resourceGroup()` and `subscription()`.
  - Done on 2026-12-08, not yet released. `NotApplicable` joined the results, for a policy that doesn't apply, so `Should -NotApplyTo` has a result to check. Applicability follows Microsoft's documented logic: for most effects, only the `type`, `name` and `kind` conditions count, with its table of special cases; for `AuditIfNotExists` and `DeployIfNotExists`, the whole `if` counts. The conformance suite confirmed it against Azure on 2026-12-08. `Manual`, `DenyAction`, resource provider modes, and an applicable IfNotExists policy, until `-Related`, are inconclusive. `-AliasCachePath` reads a user's own alias paths. Without it, the snapshot is the one a build uses, done on 2026-12-08: `aliasCache` in the `bylaw.json` above the policy's `.bylaw.ps1` file or JSON file, or above the current folder, then the user cache, then the bundled snapshot.
- Pester assertions, registered with `Add-ShouldOperator` when Pester is loaded: `Should -BeCompliantWith`, `Should -ViolatePolicy` and `Should -NotApplyTo`, each showing the trace when it fails. Writing behaviour tests needs Pester 5 or later, which PowerShell 7 doesn't include, so the docs say to install it. It isn't a dependency of the module, so installing Bylaw doesn't install it, and `Test-BylawCompliance` works without it, in a script or a pipeline. Settled on 2026-12-08: Bylaw registers them when it is imported, if Pester 5 or later is loaded. A test file's `Import-Module Bylaw -Force` in `BeforeAll` runs inside Pester, so it always is. A Bylaw imported earlier, such as from a profile, without `-Force`, is imported again by nothing, so the docs say to use `-Force`. An import whose assertions changed can't replace those registered in the same session, which Pester doesn't allow, so it warns. Done on 2026-12-08, not yet released; each takes `-Parameters`, `-ResourceGroup`, `-Subscription` and `-AliasCachePath`, as the command does.
- Existence conditions: `-Related` takes the related resources of an `AuditIfNotExists` or `DeployIfNotExists` policy, and the existence condition is evaluated against each.
  - Done on 2026-12-08, not yet released. The related resources Azure would look at are picked as Microsoft documents the effects: of `details.type`; for a child type, under the resource; otherwise in its resource group, `resourceGroupName`'s, or its subscription for an `existenceScope` of `Subscription`, checked where both resources have an id; and named `details.name`, with `?` for any name. An extension resource, such as a diagnostic setting, counts only on the resource it extends, as Azure's built-in diagnostics policies rely on. One related resource satisfying the existence condition is enough. In it, field conditions read the related resource, and `field()` reads the evaluated one, which the docs imply ("use `[field()]` to check equivalence with values in the `if` condition") rather than state; the conformance suite confirmed it on 2026-12-08. `-Related @()` means none exist; without `-Related`, the result is inconclusive.
- A conformance suite whose expected results come from a recorded sandbox run, as the earlier verification scripts did (`build/verify-*`): each case's result from Azure's compliance scan, kept with the suite, so the evaluator is tested against what Azure did.
  - Done on 2026-12-08, and recorded in a sandbox the same day:
    - **The cases:** 55 cases in `tests/Conformance/Cases.ps1`, each a rule against one of three free fixtures, a route table and two network security groups. They cover:
      - operators and case;
      - booleans compared with text;
      - a missing alias;
      - ARM expressions;
      - `[*]` fields outside a count, and counts;
      - which conditions decide whether a policy applies;
      - existence conditions, including whether `field()` in one reads the evaluated resource.
    - **The script:** `build/verify-conformance/Invoke-ConformanceVerification.ps1` deploys them and records Azure's result for each. It also records the fixtures as Azure Resource Manager returns them, with ids scrubbed.
    - **The test:** `tests/Conformance/Conformance.Tests.ps1` compares the evaluator with the recording, and skips a case that isn't recorded or whose rule changed since.
    - **Checked against recorded results:** it already checks the evaluator against the 103 field and value results recorded for ADR-0004 and ADR-0025, and they agree. Agreement needed three changes:
      - a missing resource group or subscription tag reads as an empty string, as measured;
      - `containsKey` on text is false;
      - `field()` of a `[*]` field outside a count is the list of its values, where every element has one.
    - **The sandbox run:** Azure answered 53 cases as the evaluator did. Those include the documented applicability rules, `field()` in an existence condition, and a nested `[*]` over an empty list. Azure returns an empty list where the rule was created without one, so a missing list, which the evaluator calls inconclusive, wasn't measured. The rest led to changes, each now inconclusive where Azure fails:
      - a resource group without `tags` reads a tag as an empty string, as one with `tags` does;
      - Azure refuses a definition that reads a property of `current()` in a field count, which it allows only in a value count;
      - `field()` of the counted array's `[*]` field, in a value condition in the count's `where`, is an error in Azure.
- Diagnostics from azure-policy-linter's rules that alias types make possible (#78): an ordering operator on a string or boolean field, and `-Be` on a whole array or object, for the aliases whose type Azure gives, which the snapshot already keeps. They are warnings, which a minor release may add. A `Deny` on a read-only property needs a read-only flag, which Azure doesn't report (checked 2026-12-08), so it waits for another source.
  - Done on 2026-12-08, not yet released (ADR-0053, group 5). The snapshot reader keeps each alias's type, and `GetAliasType` gives it. The type is known for 1,375 aliases.
    - **BYL3175:** warns for an ordering operator on a Boolean, Array or Object field.
    - **BYL3176:** warns for `-Be`, `-BeIn`, `-BeLike`, `-Match` or `-MatchCase` on a whole Array or Object.
    - **Text left out:** ordering text isn't reported. Azure orders text, as was measured, and 8 ALZ TLS policies use `less` on a String alias on purpose.
    - **No new warnings:** neither fires on the ALZ Library or the examples.
- Docs: behaviour tests in the Testing policies guide, an example test beside the examples, and the commands' help.
  - Done on 2026-12-08: behaviour tests beside four examples, `*.Tests.ps1`, which the build runs with the tests and analyses, and a section on them in the examples README.
  - Done on 2026-12-08: the Testing policies guide has a section on behaviour tests. It covers the assertions, example resources and `Get-AzResource -ExpandProperties`, parameters and effects, reading a trace, inconclusive results, `-Related`, `-ResourceGroup` and `-Subscription`, and what behaviour tests can't tell you. Its snippets were run against the examples' policies.
  - Done on 2026-12-08: the Agent Skill checks behaviour. After a clean build, an agent checks an example resource that should comply and one that shouldn't, for each `Require`, with `Test-BylawCompliance`. The checks are in a new `references/testing.md`, which covers example resources, results, `Inconclusive`, `-Related`, and the Pester tests a project keeps. Since the skill releases on merge, and the command isn't in 0.12.0-beta, an agent skips the check when the command isn't there.
- Done, not yet released: running a file builds it (ADR-0062). `Policy` and `Initiative`, called from a `.bylaw.ps1` file outside a build, build the whole file once per run, from the same code as `Build-Bylaw` and `Test-Bylaw`, and return one JSON string per policy and initiative, in the format `bylaw.json` sets. Pester 5's `Describe` does the same for a `.Tests.ps1` file. The nearest `bylaw.json` is read, including `restricted`. Errors throw the build's error, and nothing is written to disk. Only the file is built, so the checks `Test-Bylaw -Partial` skips (BYL3120, BYL3145, BYL3146) are skipped. A `Policy` typed at the prompt or called from a Pester test collects as it does today. The compile runspace marks itself as compiling, and a run is identified by the file's frame on the call stack, so running a file twice builds it twice. The build passes the file no arguments, as `Build-Bylaw` does, so a direct run given arguments, typed or entered at PowerShell's prompt for a mandatory parameter, throws BYL5014 before it builds, and points to a policy `Parameter` instead. Tests compare a direct run's output with `Build-Bylaw`'s, in both formats; the docs cover it in the quick start and `Policy`'s help.

### Later (do not build yet, but don't design them out)

- A Bicep emitter (#202): `-Format Bicep` writing `Microsoft.Authorization/policyDefinitions` and `policySetDefinitions` resources, with an initiative's custom members in the same file referenced by symbol. It writes Bicep as text, so the Bicep CLI is needed only to validate the output in tests, and output stays deterministic (ADR-0009). Needs an ADR first.
- YAML: output if a consumer needs it, and possibly reading YAML definitions in `ConvertTo-Bylaw`
- An MCP server for AI agents writing bylaw files (#102), with tools such as alias lookup, compile, diagnose and convert, only if the Agent Skill (Milestone 11) falls short, for agents with no shell. It is built only on restricted mode, since compiling bylaw a user supplies runs arbitrary script.
- After restricted mode (Milestone 10): `Build-Bylaw -Check`, which fails when a fresh build differs from the committed JSON, and a signed module, so WDAC can trust Bylaw on locked-down machines.
- A `.bylaw` file extension, beside `.bylaw.ps1`, for authors who don't want to write PowerShell (considered on 2026-12-05). A `.bylaw` file is always compiled in restricted mode (ADR-0047): the extension can make a build stricter, never looser, so the pipeline still decides. Discovery finds both, and `ConvertTo-Bylaw` can write either. It is cheap, since files are parsed with `ParseFile` and run from the syntax tree, whatever their extension. It doesn't remove PowerShell: the syntax is still PowerShell's, and building still needs `pwsh`, which a container image or GitHub Action wrapping `Build-Bylaw` answers better. Editors and GitHub don't treat `.bylaw` as PowerShell, so it ships with an editor file association (and a `linguist-language` entry in `.gitattributes`), or it loses highlighting and the argument completers (ADR-0057). It is additive, so it can come after 1.0, when someone asks for it.

## Definition of done for Milestone 1

- `Build-Bylaw ./examples` produces EPAC-valid JSON that matches the golden files byte for byte
- All Pester tests pass on Windows, Linux and macOS in CI
- PSScriptAnalyzer clean apart from documented suppressions
- ADRs written
- README with install, a quick start, the storage example before and after, and the operator table

Start with the plan and your questions.
