# Building

```powershell
Build-Bylaw [[-Path] <string[]>] [[-OutputPath] <string>] [-InitiativeOutputPath <string>]
            [-Format <Epac|PlainJson>] [-DefinitionScope <string>] [-PassThru]
            [-SettingsPath <string>] [-AliasCachePath <string>] [-RoleCachePath <string>]
            [-AllowUnknownAlias] [-ThrottleLimit <int>] [-WarningsAsErrors] [-Restricted] [-WhatIf]
```

- **Formats:** `PlainJson`, the default, writes `{ "name", "properties" }`, the layout Azure publishes built-in definitions in, for `New-AzPolicyDefinition`, the Azure CLI, Bicep, Terraform or the portal. It emits the policy as written: a literal effect stays literal, nothing is generated, and `Category` and `Version` are optional. `Epac` writes EPAC policy definition files with a `$schema`, and generates what EPAC requires: an `effect` parameter for a literal effect, and parameter display names. EPAC also needs `Category` and `Version` in `Properties`. The policy rule is the same in both, apart from the effect. `-Format` chooses for one build, and `format` in `bylaw.json` for every build.
- **Output layout:** one file per policy or initiative, named after it, in a folder structure that mirrors the sources. Initiatives go to `-InitiativeOutputPath` when it is set. Files whose content hasn't changed aren't rewritten. With `"fileSuffix": true` in `bylaw.json`, policies are named `<name>.policy.json` and initiatives `<name>.initiative.json`.
- **All or nothing:** every file is compiled and every error reported. If anything fails, nothing is written.
- **No deletion:** Bylaw never deletes output. It warns about JSON files in the output folders that the build didn't produce, so you can remove policies and initiatives you've deleted. Deployment template files are inputs, so they're never reported.
- **Isolation:** each file is compiled in a fresh runspace, so variables and functions can't leak between files. Several files compile at once; `-ThrottleLimit` sets how many, and `-ThrottleLimit 1` compiles one at a time. Files that change environment variables or other process-wide state should be built with `-ThrottleLimit 1`.
- **Unique names:** policy and initiative names must be unique across a build, ignoring case.
- **Errors, warnings and information:** an error fails the build, and nothing is written. A warning is shown, and the build goes on: something is probably wrong, or doesn't do what it seems to. Information is something worth knowing that isn't likely to be wrong, such as a description that repeats the display name. It is hidden unless you ask for it with `-InformationAction Continue`, and the summary line says how many there are.
- **`-PassThru`** returns a result for each policy and initiative, with its `Kind`, `Name`, source, output file, JSON, warnings and information.
- **`-Restricted`** compiles only files made of Bylaw's keywords and literals, for pipelines that build files they can't trust. See [Bylaw in a pipeline](#bylaw-in-a-pipeline).

## Checking without building

```powershell
Test-Bylaw [[-Path] <string[]>] [-Quiet] [-Partial] [-Restricted] [-WarningsAsErrors]
           [-IncludeSuppressed] [-Format <Epac|PlainJson>] [-DefinitionScope <string>]
           [-SettingsPath <string>] [-AliasCachePath <string>] [-RoleCachePath <string>]
           [-AllowUnknownAlias] [-ThrottleLimit <int>]
```

`Test-Bylaw` makes every check `Build-Bylaw` makes, with the same code, but writes nothing and doesn't stop at the first failure (ADR-0061). It returns each problem as an object: errors, warnings and information alike, from every file, ordered by file and line.

```powershell
Test-Bylaw ./policies
```

```text
Severity Code    Line Message
-------- ----    ---- -------
Error    BYL2001    5 Field 'publicNetworkAccez' of 'Microsoft.Storage/storageAccounts' is not in the alias snapshot. …
Warning  BYL3029    3 Parameter 'Spare' is declared but never used.
```

- **Each object** has `Severity`, `Code`, `Message`, `File`, `Line`, `Column`, `Keyword` and `HelpUri`. `Line` and `Column` start at 1, and are 0 when they aren't known. It prints as the line the console shows for it, and `ConvertTo-Json` gives flat JSON.
- **`-Quiet`** returns `$true` when a build of the same files would succeed, and `$false` when it would fail: on an error, or, with `-WarningsAsErrors` or `warningsAsErrors` in `bylaw.json`, on a warning.

  ```powershell
  if (-not (Test-Bylaw ./policies -Quiet -WarningsAsErrors)) { throw 'Fix the policies first.' }
  ```

- **`-Partial`** checks some of a project's files, such as the one an editor has just saved. It leaves out the checks that need the rest of the project: an initiative's member by name that isn't in the build (BYL3120), and a policy whose partner, checking the other way, would be in another file (BYL3145, BYL3146). A full check makes them.
- **`-IncludeSuppressed`** also returns what a suppression hid, with `Suppressed` set and its reason.
- **In a pull request,** each problem can become an annotation on the changed line, in a GitHub Actions step:

  ```powershell
  Test-Bylaw ./policies -Restricted | ForEach-Object {
      $level = @{ Error = 'error'; Warning = 'warning'; Information = 'notice' }[$_.Severity]
      "::$level file=$($_.File),line=$($_.Line),col=$($_.Column)::$($_.Code) $($_.Message)"
  }
  ```

Checking a file runs it, as building it does, so use `-Restricted` for files you don't control.

## Aliases

Bylaw checks field names against an alias snapshot, offline: every resource type's aliases at one point in time. The **bundled snapshot** ships with the module, so most policies need nothing more. For types or aliases Azure has added since, write a fresh snapshot from Azure, your **alias cache**, which builds then use instead. This needs `Az.Resources` and a signed-in account, and only reads alias metadata:

```powershell
Connect-AzAccount
Update-BylawAliasCache
```

That writes `~/.bylaw/aliases.json`, which Bylaw then uses by default. To refresh only some providers, use `-Namespace 'Microsoft.Storage', 'Microsoft.KeyVault'`, or only some types with `-ResourceType`: the cache records what it covers, and Bylaw uses it for those and the bundled snapshot for everything else. A refresh without them covers every type, and replaces the bundled snapshot. To keep the alias cache with your policies, write it with `-OutputPath` and point `aliasCache` in `bylaw.json` at it.

The snapshot used is the first of: `-AliasCachePath`, `aliasCache` in `bylaw.json`, the alias cache at `~/.bylaw/aliases.json`, and the bundled snapshot.

To find a field's name, search the snapshot with `Get-BylawAlias`, which works offline too:

```powershell
Get-BylawAlias Microsoft.Storage/storageAccounts *tls*
```

```text
ResourceType                      Field             Modifiable Alias
------------                      -----             ---------- -----
Microsoft.Storage/storageAccounts minimumTlsVersion       True Microsoft.Storage/storageAccounts/minimumTlsVersion
```

`Field` is the name to use under `Resource 'Microsoft.Storage/storageAccounts'`, and `Modifiable` says whether `Modify` can change it. The type takes wildcards, such as `'Microsoft.KeyVault/*'`, and `-Modifiable` lists only the fields `Modify` can change. It reads `-AliasCachePath`, `~/.bylaw/aliases.json` or the bundled snapshot, in that order; it doesn't read `bylaw.json`.

## Roles

`Modify -Role` and `DeployIfNotExists -Role` take built-in role names, such as `'Security Admin'`, which Bylaw turns into role definition IDs using a role map, offline. The bundled map has every [built-in role](https://learn.microsoft.com/azure/role-based-access-control/built-in-roles) as of its generation date. For roles Azure has added since, refresh it from Azure, which only reads role definitions:

```powershell
Update-BylawRoleCache
```

That writes `~/.bylaw/roles.json`. Built-in role IDs are the same in every tenant, so the map can be shared. Custom roles aren't in it; give them by GUID or full role definition ID.

The map used is the first of: `-RoleCachePath`, `roleCache` in `bylaw.json`, `~/.bylaw/roles.json`, the bundled map.

## `bylaw.json`

An optional settings file. Bylaw looks for it from `-Path` upwards, stopping at the repository root, or uses `-SettingsPath`.

```json
{
  "$schema": "https://bylaw.cloud/latest/schemas/bylaw.json",
  "languageVersion": "1.0",
  "format": "Epac",
  "aliasCache": "./aliases.json",
  "roleCache": "./roles.json",
  "initiativeOutputPath": "./Definitions/policySetDefinitions",
  "definitionScope": "/providers/Microsoft.Management/managementGroups/contoso",
  "suppress": { "BYL3029": "Parameters are kept for assignments that set them." },
  "warningsAsErrors": true,
  "restricted": true,
  "provenance": true,
  "fileSuffix": true
}
```

`languageVersion` pins the language's behaviour, so upgrading Bylaw never changes the output of existing policies by surprise. It defaults to `1.0`. `format` is `PlainJson`, the default, or `Epac`, for every build that uses the file. Paths are relative to `bylaw.json`. `definitionScope` is a management group or subscription ID. `suppress` and `warningsAsErrors` are described in [Suppressing a diagnostic](#suppressing-a-diagnostic), and `restricted` in [Bylaw in a pipeline](#bylaw-in-a-pipeline). `provenance` writes `"generatedBy": "bylaw"` in the metadata of every definition, so definitions Bylaw built can be told apart in Azure. The value never changes, so it adds no noise to diffs, but turning it on changes every definition once, and EPAC, which compares metadata, redeploys them all. It is off by default. `fileSuffix` names output files `<name>.policy.json` and `<name>.initiative.json` rather than `<name>.json`, so policies and initiatives can be told apart in a shared folder, and an editor can match each to its schema by name. Only files named that way are then reported as output the build didn't produce (BYL5030), so other JSON in the folder is left alone. It is off by default; when you turn it on, every output file is renamed, so delete the old `<name>.json` files, which aren't reported. Command-line parameters take precedence over these settings, and unknown keys fail the build.

`$schema` points an editor at the file's JSON schema, which describes each setting and checks its value as you type. Bylaw ignores it. Without `$schema` in the file, VS Code can match every `bylaw.json` by name, from your settings:

```json
"json.schemas": [
  { "fileMatch": ["bylaw.json"], "url": "https://bylaw.cloud/latest/schemas/bylaw.json" },
  { "fileMatch": ["*.policy.json"], "url": "https://bylaw.cloud/latest/schemas/policy.json" },
  { "fileMatch": ["*.initiative.json"], "url": "https://bylaw.cloud/latest/schemas/initiative.json" }
]
```

The other two match compiled output, in plain JSON with `"fileSuffix": true`. Hover over a key in a compiled file to see what it is and which keyword wrote it. The schemas describe what Bylaw writes, which is stricter than what Azure accepts: operators and effects in Learn's casing, for example. EPAC output doesn't need them, since each file names EPAC's schema in `$schema`.

`latest` is the schema for the newest release. For the one that matches an older release, use its version in the address, such as `https://bylaw.cloud/0.12/schemas/bylaw.json`.

## Suppressing a diagnostic

When you've read a warning and the policy is as you intended, suppress it, so it isn't shown on every build. Say why, where a reviewer will read it:

```powershell
Policy 'deny-public-ip' {
    Properties @{ DisplayName = 'Public IP addresses are not allowed' }

    # bylaw-suppress BYL3041: denies every public IP address, by design
    Resource 'Microsoft.Network/publicIPAddresses'

    Effect Deny
}
```

- **Where:** at the end of the line the diagnostic points to, or on its own line directly above it. It suppresses only that line, so the same warning elsewhere is still shown. For a diagnostic about a whole policy that points at its first line, such as BYL3145, put it above `Policy`.
- **What:** one or more codes, separated by commas, then a colon and the reason, which is required. Warnings and Information can be suppressed. An error never can: it is something Azure rejects or Bylaw can't compile.
- **For a whole project:** `"suppress": { "BYL3029": "reason" }` in `bylaw.json`, for a warning the team has decided doesn't apply anywhere.
- **What you see:** suppressed diagnostics aren't shown, and the summary line says how many there were. `-PassThru` results list them in `Suppressed`, with their reasons. A comment that suppressed nothing is reported as Information (BYL5051), so stale ones can be removed.
- **The opposite:** `-WarningsAsErrors`, or `"warningsAsErrors": true` in `bylaw.json`, fails the build when a warning that isn't suppressed remains, as an error does, so nothing is written. Information never fails it. Use it in a pipeline that wants a clean build to mean no warnings.

## Bylaw in a pipeline

Compiling a policy file runs it. A `.bylaw.ps1` file is a PowerShell script, and `Build-Bylaw` runs it with your permissions: each file has its own runspace, but that isn't a security sandbox. So a pull request that changes a policy file runs code in the pipeline that builds it. To build policy as code safely:

- **Build in a stage with no Azure credentials**, and deploy in a separate stage that only reads the build's output.
- **Commit the compiled JSON** next to the source, and review its diff. The same input always gives the same output, so CI can rebuild and fail when the committed JSON differs.
- **Use `-Restricted`** on pull requests, and in any stage that builds files the pipeline's author doesn't control:

```powershell
Build-Bylaw ./policies -OutputPath ./definitions -Restricted
```

Restricted mode compiles only files made of Bylaw's keywords, called by name, and values: numbers, strings that don't expand, `$true`, `$false` and `$null`, hashtables, `[ordered]` hashtables, arrays, variables assigned those, keyword calls in parentheses such as `(Param Effect)`, and script blocks holding the same. Each file is checked before any of it runs. Anything else, such as a function, a loop, an `if`, another command, a method call, an operator or a string that expands a variable, fails the build with BYL1068 at its line, and the file doesn't run. Files that `ConvertTo-Bylaw` writes always pass, as do most policies written by hand.

In restricted mode, `Deployment -TemplateFile` and `Kubernetes -TemplateFile` and `-MutationFile` read only files under the project root: the folder holding `bylaw.json`, or the folder being built when there isn't one. A path through `..`, an absolute path, or a link to somewhere else is refused. Hashtables, arrays and script blocks can be nested 64 deep (BYL1069).

`"restricted": true` in `bylaw.json` turns it on for every build of the project. Nothing in a file or in `bylaw.json` turns it off when `-Restricted` is given, so the pipeline decides, not the pull request.

Restricted mode limits what a policy file can do, not Bylaw itself, which still runs with your permissions, so the first two points still apply. Files that need PowerShell's loops, helpers or data files, as in the [examples](https://github.com/markwragg/PowerShell-Bylaw/tree/main/examples/powershell), can be built without `-Restricted`, in a stage you trust. See [ADR-0047](../decisions/0047-restricted-mode.md), and [Pipelines](pipelines.md) for a complete pipeline for GitHub Actions and Azure DevOps.
