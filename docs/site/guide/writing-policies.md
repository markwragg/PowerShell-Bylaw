# Writing policies

A file can hold any number of `Policy` blocks. Bylaw finds every `*.bylaw.ps1` file under the path you give it.

| Keyword | Purpose |
|---|---|
| `Policy 'name' { }` | One policy definition. The name becomes the definition's `name` and its file name, so renaming it creates a new definition. Any name Azure accepts that is also a safe file name works, such as `Deny-Storage-minTLS` (ADR-0010); lowercase with hyphens is the suggested style for new policies. Names are unique across a build, ignoring case. |
| `Properties @{ }` | `DisplayName`, `Description`, `Category`, `Version`, `PolicyVersion`, `Mode`, `Preview`, `Deprecated`, `Metadata`. EPAC output needs `Category` and `Version`. `Version` is `metadata.version`; `PolicyVersion` is the top-level `version` of Azure's custom policy versioning, which is in preview, and only plain JSON output writes it. `Mode` is `All` (the default) or `Indexed`. Unknown keys fail the build. |
| `Parameter Name` | A policy parameter, with `-Type`, `-AllowedValues`, `-Default`, `-DisplayName`, `-Description`, `-JsonName`, `-Metadata`, `-Schema`. The JSON name is the name with its first letter lower-cased, so `AllowedLocations` is emitted as `allowedLocations`; `-JsonName` sets it exactly. For a long declaration, give the options as a hashtable after the name, one per line: `Parameter AllowedLocations @{ Type = 'Array'; Default = 'uksouth' }`. See [Parameters](#parameters). |
| `Resource 'type' { }` | The resource type the rule applies to, and the type short field names resolve against. `Resource *` applies to every type; use standard fields such as `location`, or full aliases. Every policy has a `Resource`, but the `{ }` after it is optional: `Resource 'type'` on its own, with no requirements, selects every resource of the type, as an `AuditIfNotExists` or `DeployIfNotExists` policy often does. For several types, see [Policies on several types](#policies-on-several-types). |
| `When { }` | Conditions that decide whether the policy applies. Written and emitted as is. |
| `Require 'description' { }` | A requirement a compliant resource meets. All `Require` blocks must hold, and so must all `Must` statements inside one. |
| `Each path[*] { }` | A condition on every element of an array, or with `-Where { }` on the elements it chooses. Can be nested. A missing or empty array passes. See [Array properties](array-properties.md#every-element-each). |
| `AnyOf { }` | Alternatives: holds when any statement inside it holds. Works in `When`, `Require` and `Each`. |
| `Field name` | A field: a short name, a standard field (`name`, `type`, `location`, `tags`, ...), or a full alias. `-AllowUnknownAlias` accepts an alias missing from the snapshot. |
| `Element` | The element itself, inside `Each` over an array of plain values, or in a field count's `-Where`. |
| `Must` | An assertion about the `Field`, `Tag`, `Element` or `Count` piped into it. See the operators below. |
| `Effect` | `Audit`, `Deny` or `Disabled`, or `(Param Effect)`. The other effects have their own keywords, in place of `Effect`. |
| `Param Name` | A parameter's value, for example `Must -BeIn (Param AllowedLocations)`. `Param Name -Length` is the number of members of an `Array` parameter (or characters of a `String`), `[length(parameters('name'))]`. Write `Param Name` or `(Param Name)`, not `Param(Name)`: at the start of a block, PowerShell reads `param(` as a parameter declaration. |

??? note "More keywords: tags, counts, other effects, initiatives and raw conditions"

    | Keyword | Purpose |
    |---|---|
    | `AllOf { }` | Inside `AnyOf`, one alternative made of several statements that must all hold. |
    | `Tag name` | A tag field, `tags['name']`. `Tag (Param TagName)` takes the name from a parameter. |
    | `ResourceGroupTag name` | The resource group's value for a tag, for example `Tag CostCenter \| Must -Be (ResourceGroupTag CostCenter)`. |
    | `Caller name` | A claim of the identity making the request, for example `Caller AppId \| Must -BeIn (Param AllowedClientAppIds)`. See [Operators](operators.md#the-caller). |
    | `Count path[*]`, `Count -Value list` | The number of array elements, or list members, that match `-Where`, piped to `Must`. See [Array properties](array-properties.md#how-many-count). |
    | `Current [name]` | Inside `Count -Where`: the element or member being counted. |
    | `Condition @{ }` | A raw policy condition, for what Bylaw's keywords can't express. In `Require` and `Each` it needs `-Violation` or `-Compliant`. See [Raw conditions](raw-conditions.md#raw-conditions). |
    | `Modify -Role ... { }` | The `modify` effect: what to change on a non-compliant resource. See [Modify](effects.md#modify). |
    | `... \| AddOrReplace v` | Inside `Modify`: sets the piped field or tag to `v`. |
    | `... \| Add v` | Inside `Modify`: sets the piped field or tag to `v` only if it has no value. Inside `Append`: adds `v` to the request. |
    | `... \| Remove` | Inside `Modify`: removes the piped tag. Only tags can be removed. |
    | `Append { }` | The `append` effect: values to add to a create or update request. See [Append, DenyAction and Manual](effects.md#append-denyaction-and-manual). |
    | `DenyAction Delete` | The `denyAction` effect: blocks deleting matching resources. |
    | `Manual` | The `manual` effect: owners attest compliance. |
    | `AuditIfNotExists ... { }` | The `auditIfNotExists` effect: audits a resource with no related resource in the compliant state. See [Related resources](effects.md#related-resources-auditifnotexists-and-deployifnotexists). |
    | `DeployIfNotExists ... -Role ... { }` | The `deployIfNotExists` effect: the same, and deploys a template to fix it. |
    | `Deployment` | Inside `DeployIfNotExists`: the template to deploy, and the values passed to it. |
    | `KeyVaultSecret` | A Key Vault secret passed to a template parameter in `Deployment -Parameters`, read when the template is deployed. |
    | `Initiative 'name' { }` | An initiative (policy set definition), alongside `Policy`. It takes `Properties`, `Parameter`, `PolicyDefinition` and `DefinitionGroup`. See [Initiatives](initiatives.md#initiatives). |
    | `PolicyDefinition 'name'`, `PolicyDefinition -Id ...` | Inside `Initiative`: a policy it includes, from this build by name, or any definition by ID. |
    | `DefinitionGroup 'name'` | Inside `Initiative`: a policy definition group, such as a regulatory compliance control. |
    | `Arm '[...]'` | A raw ARM template expression, for anything else. |

Statements combine with AND. For alternatives, use `AnyOf`. Here a storage account is acceptable if public network access is disabled, or its firewall denies by default:

```powershell
Require 'Not open to every network' {
    AnyOf {
        Field publicNetworkAccess | Must -Be 'Disabled'
        Field networkAcls.defaultAction | Must -Be 'Deny'
    }
}
```

For a requirement on some elements of an array, such as the inbound rules that allow traffic, use `Each -Where` rather than `AnyOf`. [Array properties](array-properties.md) covers `Each`, `Each -Where` and `Count` in full: nested arrays, arrays of plain values, and what happens when an array is missing or empty.

Keywords other than `Policy` and `Initiative` exist only inside those blocks, so they don't clash with commands of the same name, and calling them elsewhere gives a clear error. `Must` was chosen over `Should` so Bylaw and Pester can be used in the same session.

### Completion in your editor

With Bylaw imported, pressing Tab (or Ctrl+Space in VS Code) completes keyword arguments from what the file says, without running it (ADR-0057):

- `Resource '`, and the related type of `AuditIfNotExists` and `DeployIfNotExists`: resource types from the alias snapshot.
- `Field`, `Each` and `Count`: the fields of the type in context. Inside `Each` and a field count's `-Where`, these are the element's fields; inside an existence condition, the related type's; and in `Modify` and `Append`, every `Resource` block's. `Each` and `Count` offer the arrays.
- `Effect`, `Manual -DefaultState`, `DenyAction`, `-CascadeBehavior`, `-ConflictEffect`, `-ExistenceScope` and `Parameter -Type`: the values each takes.
- `-Role`: built-in role names. `Param`: the parameters the policy declares.
- `Get-BylawAlias` and `Update-BylawAliasCache`: resource types, and namespaces for `-Namespace`.

Completion needs Bylaw imported in the session the editor completes in. Running a file is what loads a module automatically, and the editor doesn't run the file. In VS Code, that session is the PowerShell Extension's, whose terminal is named "PowerShell Extension"; if it isn't open, run **PowerShell: Show Extension Terminal** from the command palette. Run `Import-Module Bylaw` there, or have it imported in every session from the profile the extension loads:

```powershell
# In the PowerShell Extension terminal: open its profile, usually Microsoft.VSCode_profile.ps1
code $PROFILE
# Add this line to it, save, then run PowerShell: Restart Session
Import-Module Bylaw
```

The extension loads profiles unless `powershell.enableProfileLoading` is off. Completion reads your alias cache, or the bundled snapshot, not a `bylaw.json` `aliasCache`. It can't tell the type when it is a variable, such as `Resource $type`, and it doesn't complete parameter names such as `-BeIn`, or keys and values inside a hashtable. On PowerShell 7.7 and later, where it has nothing to offer, it offers nothing; earlier versions offer file names there.

## Policies on several types

When the same rule applies to several types, name them all in one `Resource`. A short field name then resolves to the alias that every type has. Here `licenseType`, `imagePublisher` and `imageOffer` are `Microsoft.Compute/licenseType` and so on, which virtual machines and scale sets both have:

```powershell
Resource 'Microsoft.Compute/virtualMachines', 'Microsoft.Compute/virtualMachineScaleSets' {
    When {
        Field imagePublisher | Must -Be 'MicrosoftWindowsServer'
        Field imageOffer | Must -Be 'WindowsServer'
    }
    Require 'Azure Hybrid Benefit' {
        Field licenseType | Must -Be 'Windows_Server'
    }
}
```

A name that isn't an alias of every type, or is a different alias on each, is an error, BYL2021, which says what it is on each type. Use the full alias, which then applies only to that type's resources, or a block for each type.

When the types keep the property in different places, write a `Resource` block for each. A resource is non-compliant when it matches a block and fails that block's requirements, so each block reads as a policy of its own, sharing one effect:

```powershell
Resource 'Microsoft.Compute/virtualMachines' {
    Require 'Encryption at host' {
        Field securityProfile.encryptionAtHost | Must -Be $true
    }
}

Resource 'Microsoft.Compute/virtualMachineScaleSets' {
    Require 'Encryption at host' {
        Field virtualMachineProfile.securityProfile.encryptionAtHost | Must -Be $true
    }
}
```

The blocks compile to an `anyOf` with a branch for each. `Resource *` can't be used with other blocks, since its branch already matches every resource. Fields in the effect itself, such as a `Modify` operation's, resolve against every type of every block, by the same rule as several types in one `Resource`.

## Parameters

A parameter with one or two options fits on one line. When it has more, give them as a hashtable after the name, one option per line. Bylaw files don't use backtick line continuation.

```powershell
Parameter Effect -AllowedValues Audit, Deny, Disabled -Default Deny

Parameter AllowedValues @{
    Type        = 'Array'
    Default     = 'Public', 'Private', 'Confidential', 'Restricted'
    DisplayName = 'Allowed values'
    Description = 'Allowed classifications'
}
```

The keys are the option names: `Type`, `AllowedValues`, `Default`, `DisplayName`, `Description`, `JsonName`, `Metadata` and `Schema`. An unknown key fails the build, and so does mixing the hashtable with `-Type` and the other options. The name can also go inside the hashtable as `Name`, as in `Parameter @{ Name = 'AllowedValues'; ... }`. When `Type` is left out, it is inferred from `Default` or `AllowedValues`.

A parameter's name in the JSON is its name with the first letter lower-cased, matching built-in policies: `Effect` becomes `effect`, and `AllowedLocations` becomes `allowedLocations` (ADR-0018). Only the first letter changes, so a name that starts with an acronym, such as `VMSku`, becomes `vMSku`, which Bylaw reports as Information (BYL3037). To emit a name exactly as written, set `JsonName` to it as well: `Parameter VMSku @{ Type = 'String'; JsonName = 'VMSku' }`. `JsonName` is emitted as given, so it can also be any other name, such as `vmSku`. `Param` refers to a parameter by the name you declared, not its JSON name.

`Schema` is a [JSON Schema](https://learn.microsoft.com/azure/governance/policy/concepts/definition-structure-parameters) that Azure checks an `Object` parameter's value against when the policy is assigned. Give it as `[ordered]@{ }` to keep its keys in the order you write them: a plain `@{ }` has them sorted, as for `Metadata`, which Azure doesn't mind, but which may read less naturally. Azure documents it only for `Object` parameters, so on any other type it is a warning (BYL3036).

```powershell
Parameter MaintenanceWindow @{
    Type   = 'Object'
    Schema = [ordered]@{
        type       = 'object'
        required   = @('schedule')
        properties = [ordered]@{
            schedule = [ordered]@{ type = 'string'; enum = @('Daily', 'Weekly') }
        }
    }
}
```

## PowerShell in policy files

A `.bylaw.ps1` file is a PowerShell script, so variables, loops, `if`, functions and data files can decide what the keywords are given and how many times they run. It all happens at build time: the output is the same plain JSON a hand-written file would give. Here one loop generates a policy per service, and another adds each one to an initiative:

```powershell
$services = @(
    @{ Name = 'key-vault'; DisplayName = 'Key Vault'; Type = 'Microsoft.KeyVault/vaults' }
    @{ Name = 'sql-server'; DisplayName = 'Azure SQL Database'; Type = 'Microsoft.Sql/servers' }
)

foreach ($service in $services) {
    Policy "public-network-access-$($service.Name)" {
        Properties @{
            DisplayName = "$($service.DisplayName) should disable public network access"
            Category    = 'Network'
            Version     = '1.0.0'
            Mode        = 'Indexed'
        }
        Parameter Effect -AllowedValues Audit, Deny, Disabled -Default Deny
        Resource $service.Type {
            Require 'Public network access is disabled' {
                Field publicNetworkAccess | Must -Be 'Disabled'
            }
        }
        Effect (Param Effect)
    }
}

Initiative 'public-network-access' {
    Properties @{ DisplayName = 'Services should disable public network access'; Category = 'Network'; Version = '1.0.0' }
    Parameter Effect -AllowedValues Audit, Deny, Disabled -Default Audit
    foreach ($service in $services) {
        PolicyDefinition "public-network-access-$($service.Name)" -Parameters @{ effect = Param Effect }
    }
}
```

Loop over arrays, not the keys of a plain hashtable, so the output is the same every build (ADR-0009). Each file runs in a fresh runspace (ADR-0014): to share a function between files, dot-source a `.ps1` file, which `Build-Bylaw` doesn't compile on its own. [examples/](https://github.com/markwragg/PowerShell-Bylaw/blob/main/examples/README.md#powershell-in-a-policy-file) has the full version of this, policies generated from a `.psd1` data file, and a helper function that uses `if` to write each tag's requirement.
