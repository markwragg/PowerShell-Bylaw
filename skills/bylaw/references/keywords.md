# Bylaw keywords

Every keyword, what it takes, and where it goes. `Policy` and `Initiative` are the top level of a file; every other keyword exists only inside them.

## Files and blocks

| Keyword | Takes | Goes in |
|---|---|---|
| `Policy 'name' { }` | The definition name: its identity and file name. Lowercase with hyphens. | The file |
| `Initiative 'name' { }` | An initiative (policy set definition). | The file |
| `Properties @{ }` | `DisplayName`, `Description`, `Category`, `Version` (metadata version, such as `'1.0.0'`), `Mode` (`'All'`, the default, or `'Indexed'` for types with tags and location), `Preview`, `Deprecated`, `Metadata`, `PolicyVersion`. EPAC output needs `Category` and `Version`. | `Policy`, `Initiative` |
| `Parameter Name` | `-Type` (String, Array, Object, Boolean, Integer, Float, DateTime; inferred from `-Default` or `-AllowedValues`), `-AllowedValues`, `-Default`, `-DisplayName`, `-Description`, `-JsonName`, `-Metadata`, `-Schema`. Many options: `Parameter Name @{ Type = 'Array'; Default = 'a', 'b' }`. The JSON name has its first letter lower-cased. | `Policy`, `Initiative` |
| `Resource 'type' { }` | The resource type, or several (`'a', 'b'`), or `*` for every type. The block is optional. Several `Resource` blocks are allowed, each with its own conditions. | `Policy` |
| `When { }` | Which resources the policy applies to. Emitted as written. | `Resource` |
| `Require 'description' { }` | What a compliant resource has. All statements must hold. | `Resource`, `AuditIfNotExists`, `DeployIfNotExists` |

## Conditions

| Keyword | Takes | Goes in |
|---|---|---|
| `Field name` | A short alias name under `Resource 'type'`, a full alias, or a standard field: `name`, `fullName`, `kind`, `type`, `location`, `id`, `tags`, `identity.type`. `-AllowUnknownAlias` accepts one the snapshot lacks. `-Resource`, in a `-Where`, means the resource's field, not the element's. Pipe it to `Must`. | Conditions, `Modify`, `Append` |
| `Tag name` | `tags['name']`. `Tag (Param TagName)` takes the name from a parameter. Pipe it to `Must`, or in `Modify` to an operation. | Conditions, `Modify`, `Append` |
| `ResourceGroupTag name` | The resource group's value for a tag, as a value or piped to `Must`. | Anywhere, as a value |
| `Caller name` | A claim of the identity making the request: `Type`, `AppId`, `ObjectId`, `Issuer`, `AuthContext`, `AuthMethods` or `ManagedIdentity`, or `-Claim 'name'`. Pipe it to `Must`. A request without the claim is a violation unless `-IfPresent`; `Must -Exist` tests for the claim. Only with `Deny`, `Audit`, `DenyAction`, `AuditAction` or `Disabled`. `Caller IpAddress` is the client's address, tested with `-BeInRange`, only with `Deny`, `DenyAction` or `AuditAction`. | `When`, `Require`, `AnyOf`, `AllOf` |
| `Must` | One operator, below. | After `Field`, `Tag`, `Element`, `Count`, `Caller` or a value |
| `AnyOf { }` | Alternatives: holds when one statement holds. | `When`, `Require`, `Each`, `AnyOf`, `AllOf`, `-Where` |
| `AllOf { }` | Inside `AnyOf`, one alternative of several statements. | `AnyOf` |
| `Each path[*] { }` | Every element must meet the block. `-Where { }` before the block picks the elements it applies to. Field names inside are relative to the element. A missing or empty array passes. Nest one `Each` per array level. | `Require`, `Each`, `AnyOf`, `AllOf` |
| `Element` | The element itself, in an `Each` over an array of plain values. Pipe it to `Must`. | `Each`, `Count -Where` |
| `Count path[*] -Where { }` | How many elements match, piped to `Must`. `Count -Value (Param List) -Name x -Where { }` counts members of a list. | Conditions |
| `Current [name]` | The member being counted, in `Count -Where`. | `Count -Where` |
| `Condition @{ }` | A raw Azure Policy condition, for what the keywords can't say. In `Require` and `Each` it needs `-Violation` or `-Compliant`, to say which the condition describes. | Conditions |

## The `Must` operators

| Operator | Compliant when the value... |
|---|---|
| `-Be v` | equals `v` |
| `-BeIn a, b` | is one of them |
| `-BeLike 'p*'` | matches a wildcard pattern, with at most one `*` |
| `-Match p`, `-MatchCase p` | matches an Azure match pattern (`#` a digit, `?` a letter, `.` any character; not a regular expression) |
| `-ContainText s` | contains the text |
| `-ContainKey k` | has the key, such as a tag name |
| `-BeInRange r, ...` | for `Caller IpAddress`: is in one of the IP ranges, or in a `String` parameter's |
| `-Exist` | is present |
| `-BeGreaterThan n`, `-BeGreaterOrEqual n`, `-BeLessThan n`, `-BeLessOrEqual n` | compares so |

| Switch | Does |
|---|---|
| `-Not` | Reverses the operator: `Must -Not -BeIn 'a', 'b'`. |
| `-IfPresent` | A missing field is compliant. In `Require` only; not in `Each`, `When` or with `-Exist`. |
| `-Strict` | A missing element field is a violation. In `Each` only. |

## Values

| Keyword | Takes |
|---|---|
| `Param Name` | A parameter's value: `Must -BeIn (Param AllowedLocations)`. `Param Name -Length` is its length. Write `(Param Name)`, never `Param(Name)`. |
| `Arm '[expression]'` | A raw ARM template expression, such as `Arm "[field('name')]"`. |

## Effects: one per policy

| Keyword | Takes |
|---|---|
| `Effect Deny` | `Audit`, `Deny` or `Disabled`, or `(Param Effect)`. |
| `DenyAction Delete` | Blocks deleting matching resources. `-CascadeBehavior Deny` also blocks deleting their resource group, with `Mode = 'Indexed'`. |
| `Manual -DefaultState Unknown` | Owners attest compliance: `Unknown`, `Compliant` or `NonCompliant`. |
| `Modify -Role 'Tag Contributor' { }` | Changes a non-compliant resource. `-Role` takes role names or IDs; `-ConflictEffect` is `Audit`, `Deny` or `Disabled`. Inside: `Field x \| AddOrReplace v`, `Tag x \| Add v` (only when missing), `Tag x \| Remove`; each takes `-Condition (Arm "[...]")`. |
| `AddOrReplace v`, `Add v`, `Remove` | The `Modify` operations, piped from `Field` or `Tag`. In `Append`, `Add v` adds the value to the request. |
| `Append { }` | Adds values to a create or update request: `Field x \| Add v`. |
| `AuditIfNotExists 'related/type' { }` | Audits a resource with no related resource that meets the `Require` blocks inside, whose fields are the related type's. `-Name`, `-ResourceGroupName`, `-ExistenceScope`, `-EvaluationDelay`. |
| `DeployIfNotExists 'related/type' -Role ... { }` | The same, and deploys a template. Needs `Deployment` inside. |
| `Deployment` | In `DeployIfNotExists`: `-TemplateFile ./template.json` (relative to the file) or `-Template @{ }`, and `-Parameters ([ordered]@{ name = value })`, checked against the template. `-Scope Subscription` needs `-Location`. |
| `KeyVaultSecret -VaultId ... -SecretName ...` | A secret for a `Deployment` parameter. |
| `Kubernetes @{ }` | For `Mode = 'Microsoft.Kubernetes.Data'`: a Gatekeeper template and what it applies to. |
| `AddToNetworkGroup -NetworkGroupId '...'` | For `Mode = 'Microsoft.Network.Data'`: adds the virtual networks `When` selects to a network group. |

Each effect keyword but `Effect` takes `-Effect (Param Effect)` to make the effect a parameter, so an assignment can choose `Disabled`, or `AuditIfNotExists` for a `DeployIfNotExists`.

## Initiatives

| Keyword | Takes |
|---|---|
| `PolicyDefinition 'name'` | A policy from this build, by its `Policy` name, or any definition with `-Id`: a built-in's GUID or a full ID. `-Parameters @{ effect = (Param Effect) }` passes values, by the member's JSON parameter names. `-ReferenceId`, `-Version`, `-Group`. |
| `DefinitionGroup 'name'` | A group, such as a compliance control: `-DisplayName`, `-Category`, `-Description`, `-AdditionalMetadataId`. |

## Commands

| Command | Does |
|---|---|
| `Build-Bylaw -Path <files or folder> -OutputPath <folder>` | Compiles. `-PassThru` without `-OutputPath` compiles in memory. `-Restricted`, `-WarningsAsErrors`, `-Format PlainJson\|Epac\|Bicep` (Bicep from 1.2.0). |
| `Test-Bylaw -Path <files or folder>` | Makes every check `Build-Bylaw` makes, writes nothing, and returns each problem as an object: `Severity`, `Code`, `Message`, `File`, `Line`, `Column`. `-Quiet` returns whether a build would succeed. `-Restricted`, `-WarningsAsErrors`. |
| `Test-BylawCompliance -Policy <built policy> -Resource <resources>` | Evaluates a policy against example resources, offline, one result each: `Compliant`, `NonCompliant`, `NotApplicable` or `Inconclusive`, with the reason and a trace. `-Parameters`, `-Related`, `-ResourceGroup`, `-Subscription`, and from 1.1.0 `-RequestContext` for `Caller`. In Pester, `Should -BeCompliantWith`, `-ViolatePolicy` and `-NotApplyTo`. In the releases after 0.12.0-beta. See [testing.md](testing.md). |
| `New-BylawTest -Path <files, folder or policy JSON>` | Writes a first Pester file of behaviour tests beside each `.bylaw.ps1` file or policy JSON file, as `<name>.Tests.ps1`, each test checked with `Test-BylawCompliance`. `-Force`, `-PassThru`, `-Restricted`. Bylaw 1.1.0 and later. See [testing.md](testing.md). |
| `ConvertTo-Bylaw -Path <json> [-OutputPath <folder>]` | Converts policy JSON to `.bylaw.ps1` files, each proved to compile back to the same policy. |
| `Get-BylawAlias '<type>' [-Name '*text*'] [-Modifiable]` | Lists the fields a type has, offline. |
| `Update-BylawAliasCache`, `Update-BylawRoleCache` | Refresh the aliases and roles from Azure. Need `Connect-AzAccount`. |
