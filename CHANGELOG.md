# Change Log

A `## !Deploy` heading publishes the changes under it to the PowerShell Gallery when they reach `main`, and the build replaces it with the version and date. `## !Deploy 0.2.0` or `## !Deploy 0.2.0-beta` sets the version; without one, the build takes the next patch after the newest published version. See [ADR-0036](docs/adr/0036-release-process.md).

## Unreleased

* `ConvertTo-Bylaw` writes a missing-field guard that Bylaw itself never writes, such as `anyOf[ exists: false, notEquals true ]`, as its parts, `Must -Exist` beside `Must -Be $true`, instead of with `Condition` (ADR-0039). A `Require` whose statements all test one field names it once, as in `'encryption.services.blob.enabled exists and is true'`. Against the Azure Landing Zones Library, conditions that need `Condition` fall from 9 to 4, and policies from 5 to 3.
* `ConvertTo-Bylaw` writes every `[*]` field condition outside a count as a count, at every array level, with or without a `not` around it (ADR-0045 step 4): `a[*].b[*]` becomes a count inside a count, and an operator that is false on a missing field, such as `equals`, also requires the array to exist. Against the Azure Landing Zones Library, conditions that need `Condition` fall from 17 to 9, and policies from 8 to 5. BYL2005's suggested fix says `Element` for a path that ends at `[*]`, and to nest one `Each` per level for a field under two arrays.
* Diagnostics link to their page in the [wiki](https://github.com/markwragg/PowerShell-Bylaw/wiki/Diagnostics), which explains each code and how to fix it. A failed build ends with "More about these codes:" and each code's link once, and a warning ends with "See <link>". Diagnostic objects have a `HelpUri`, and an error's exception a `HelpLink` (ADR-0037).
* Fixed: on a missing array, a `[*]` field condition outside a count evaluates as its operator does on a missing field, so `a[*] equals v` is false there, not true as for an empty array (measured in a sandbox, ADR-0041). The comparison behind `ConvertTo-Bylaw`'s proof had treated it as true, so it could have called two different rules equivalent, and the rewrite of `not` around such a field now allows for the array being missing. Of the Azure Landing Zones Library's conversions, `Deny-VNET-Peering-To-Non-Approved-VNETs` now requires its peerings to exist where it requires each one's ID to be allowed; its rule was the same either way.
* `ConvertTo-Bylaw` writes a `not` around a single field condition as the complementary operator, such as `not(keySource equals 'Microsoft.Keyvault')` as `Field keySource | Must -Be 'Microsoft.Keyvault'`, instead of with `Condition` (ADR-0045). Around a `[*]` field, where the complement isn't the same, `not` means "some element breaks it", and is written as `Each`: `not(destinationPortRanges[*] notEquals '*')` as `Each destinationPortRanges[*] { Element | Must -Not -Be '*' }`. A field in an array inside another array is left to `Condition` for now. Against the Azure Landing Zones Library, conditions that need `Condition` fall from 27 to 17, and policies from 11 to 8.
* Fixed: the semantic comparison behind `ConvertTo-Bylaw`'s proof treated `notEquals` on a `[*]` field as `not(equals)`, which on an array means something else ("no element is x" against "not every element is x"), so it could have called two different rules equivalent. A `[*]` field condition is now compared as the count of the elements that break it, equal to 0. No conversion relied on the old behaviour: every Azure Landing Zones Library conversion still proves equivalent.
* `ConvertTo-Bylaw` reports the warnings a converted file compiles with, as BYL6009 with the warning's own code and line, so they show at conversion rather than at the first build. Against the Azure Landing Zones Library, 10 of 193 definitions have one.
* Fixed: BYL3029 warned that a parameter was never used when it was used only in an expression string inside a literal, such as the hashtable a `Modify` or `Append` adds.
* Fixed: BYL3070 warned that no `Require` checked a field a `Modify` changes when a `Count` checked it.

## [0.4.0-alpha] - 2026-11-29

* The module bundles every built-in role and every resource type's aliases, as of 2026-11-29: 995 roles and 1,531 types, up from a starter set of 8 and 6. Role names such as `Security Admin` work in `-Role` without `Update-BylawRoleCache`, real policies build without `Update-BylawAliasCache` or `-AllowUnknownAlias`, and `ConvertTo-Bylaw` writes role names and short field names. The refresh commands still get roles and types Azure has added since.
* `ConvertTo-Bylaw` indents the hashtable in `-Parameters ([ordered]@{ ... })` as PSScriptAnalyzer expects, so converted files pass its consistent indentation rule.
* `ConvertTo-Bylaw` names more `Require` blocks in words: each plain field test it holds, such as `'supportsHttpsTrafficOnly is true and minimumTlsVersion is TLS1_2'`, a list as a count (`'type is not one of 6 values'`), or otherwise the fields it tests (`'logs.enabled, metrics.enabled and workspaceId are as required'`). `'Requirement 1'` is left only for blocks that test no field: 2 of 216 in the Azure Landing Zones Library, down from 118.
* Fixed: converting an `Append` or `Modify` whose field's type part differs in case from the `Resource` type (as in the Azure Landing Zones Library's Redis policies) failed its proof, though Azure ignores the difference.
* Against the Azure Landing Zones Library, policies that need `Condition` fall from 21 to 11.

## [0.3.0-alpha] - 2026-11-29

* Resource types, and the type part of aliases, are emitted as the author writes them. Azure's alias data mixes spellings such as `Microsoft.Insights` and `microsoft.insights` within one type, and copying it mixed them in the output. `ConvertTo-Bylaw` keeps the input's spelling in the same way.
* BYL3090 is a warning instead of an error: an `AuditIfNotExists` or `DeployIfNotExists` whose `-Type` is the `Resource` type, without the resource's own name. [Learn requires the name](https://learn.microsoft.com/azure/governance/policy/concepts/effect-deploy-if-not-exists#deployifnotexists-properties), but Azure accepts others, and the Azure Landing Zones Library uses them. Five more of its policy definitions now convert.
* `Properties` takes `PolicyVersion`, the top-level `version` of Azure's custom policy versioning, which is in preview. `Version` is still `metadata.version`. Only plain JSON output writes it, since EPAC's schemas don't have it (BYL4013). Initiative members that pin `-Version` are checked against it, and `ConvertTo-Bylaw` converts plain JSON definitions that have one.
* `KeyVaultSecret` passes a Key Vault secret to a `DeployIfNotExists` template parameter, as `{ reference: { keyVault, secretName, secretVersion } }`, so that the secret is never in the policy. `ConvertTo-Bylaw` converts such references.
* `-EvaluationDelay` on `AuditIfNotExists` and `DeployIfNotExists` takes a parameter or an `Arm` expression as well as a delay. A parameter must be a `String` whose default and allowed values are delays (BYL3095).
* `Modify` can change array elements, `x[*]` and `x[*].property`, with `Add` and `AddOrReplace`, [as Learn documents in preview](https://learn.microsoft.com/azure/governance/policy/how-to/author-policies-for-arrays#modifying-arrays). It warns that the feature is in preview, and that `AddOrReplace` on `x[*]` replaces every member (BYL3075). BYL3066 now applies only to more than one array level.
* Against the Azure Landing Zones Library, all 149 policy definitions and all 44 initiatives convert, all proven equivalent.

## [0.2.0-alpha] - 2026-11-28

* `ConvertTo-Bylaw` converts policy definitions and initiatives, as EPAC or plain JSON, into `.bylaw.ps1` files. Every file is compiled back and compared with its input by meaning before it is written, so each conversion is proven equivalent or reported with a `BYL6xxx` code. It converts every effect with its details, writes DeployIfNotExists templates beside the file, and names a definition without a name after its file.
* `Condition` takes a raw Azure Policy condition, as a hashtable or JSON, for what the language can't express yet. In `Require` and `Each`, `-Violation` or `-Compliant` says which form it is.
* Against the Azure Landing Zones Library, 140 of 149 policy definitions and 42 of 44 initiatives convert, all proven equivalent.
* `Resource 'type'` no longer needs a block, and `AuditIfNotExists` and `DeployIfNotExists` take the related type as their first positional parameter.
* Versions may end in `-deprecated` as well as `-preview`, as Azure's versioning convention does.
* Fixed: an unknown full alias under `Resource *` reported a runtime error beside BYL2001.
* Every keyword has full help, and the reference pages and the diagnostics catalogue are in the [wiki](https://github.com/markwragg/PowerShell-Bylaw/wiki).

## [0.1.0-alpha] - 2026-11-27

* First preview release, to make Bylaw available while the language settles. Expect changes before 1.0.
* `Policy` compiles to Azure Policy definitions: `Properties`, `Parameter`, `Resource`, `When`, `Require`, `Each`, `Field`, `Tag`, `Must` with every Azure Policy operator, `-Not`, `-IfPresent` and `-Strict`, `AnyOf` and `AllOf`, value conditions, `Count` and `Current`.
* Every effect: `Audit`, `Deny`, `Disabled`, `Modify`, `Append`, `DenyAction`, `Manual`, `AuditIfNotExists` and `DeployIfNotExists`.
* `Initiative` compiles to policy set definitions, with `PolicyDefinition` and `DefinitionGroup`, and the build checks each member against the policy it includes.
* `Build-Bylaw` writes EPAC definitions by default, or plain JSON with `-Format PlainJson`, and checks aliases against a bundled snapshot that `Update-BylawAliasCache` refreshes.
