---
name: bylaw
description: Write, fix and convert Azure Policy definitions and initiatives with Bylaw, a PowerShell module whose .bylaw.ps1 files compile to Azure Policy JSON. Use when asked to write or change an Azure Policy in a repository that has .bylaw.ps1 files or a bylaw.json, when asked to use Bylaw, or to convert Azure Policy JSON to Bylaw.
license: MIT
compatibility: Needs PowerShell 7.2 or later (pwsh) and the Bylaw module, from Install-PSResource -Name Bylaw.
---

# Writing Azure Policy with Bylaw

A `.bylaw.ps1` file describes what a compliant resource looks like. `Build-Bylaw` compiles it, offline, to Azure Policy definition JSON, and writes the `if` that finds the resources that break it. You never write the violation yourself.

## Before you write

1. Check that Bylaw is installed: `pwsh -NoProfile -Command "Get-Module Bylaw -ListAvailable"`. If it isn't, ask the user before installing it with `Install-PSResource -Name Bylaw`.
2. Look at the project's existing `.bylaw.ps1` files and its `bylaw.json`, if it has them, and follow them: the folder, the naming, `Properties`, and how they take the effect as a parameter.
3. If a built-in policy does something similar, start from it: see [references/converting.md](references/converting.md).

## The loop: write, build, fix

Do this for every file you write or change, and don't finish until the build is clean.

1. **Write the file** as `<name>.bylaw.ps1`, where `<name>` is the `Policy` name, lowercase with hyphens. Use only Bylaw's keywords and values: strings, numbers, `$true`, `$false`, hashtables and arrays. No loops, functions, `if` or other commands, which restricted mode refuses.
2. **Build it in restricted mode**, in memory, with warnings as errors:

   ```powershell
   pwsh -NoProfile -Command "Build-Bylaw -Path ./policies/storage-require-tls.bylaw.ps1 -Restricted -WarningsAsErrors -PassThru | Out-Null"
   ```

   `-PassThru` without `-OutputPath` writes nothing. Each problem is printed with its file, line, a BYL code and a link that explains it.
3. **Fix every error and warning**, then build again. Read the message: most say exactly what to write, such as the alias you meant. Don't silence a warning with `-AllowUnknownAlias` or a `# bylaw-suppress` comment unless the user agrees. Information lines don't fail the build, but read them.
4. **Check that it does what was asked**, with an example resource that should comply and one that shouldn't, for each `Require`: see [references/testing.md](references/testing.md). A clean build means the policy is valid, not that it catches the right resources. If a result is wrong, fix the policy and go back to step 2. If the project keeps `*.Tests.ps1` files beside its policies, add or update the policy's tests, and run them. For a new policy, start its tests with `New-BylawTest`.
5. When the files are clean, **build the project the way it normally builds**: the whole folder, with its `bylaw.json` and `-OutputPath`, which also checks names across files and initiative members. Existing files may use PowerShell, such as loops, so leave out `-Restricted` there if the project does.

## What to get right

- **`Require` is the compliant state.** `Field minimumTlsVersion | Must -Be 'TLS1_2'` means "must be TLS 1.2". `When` decides which resources the policy applies to, and is emitted as written.
- **Fields are Azure Policy aliases.** Under `Resource '<type>'`, give the short name. Find it offline with `pwsh -NoProfile -Command "Get-BylawAlias 'Microsoft.Storage/storageAccounts' -Name '*tls*'"`. Under `Resource *`, use standard fields such as `location`, `tags` and `type`, or full aliases.
- **A missing field is a violation in `Require`.** Add `-IfPresent` when the property is optional. Inside `Each`, a missing element field passes unless you add `-Strict`.
- **Arrays:** `Each path[*] { }` for every element, `Each path[*] -Where { } { }` for the elements that match, `Count path[*] -Where { } | Must ...` for how many. A `[*]` field outside these is an error.
- **Choose the effect from what the request asks for.** A request to configure, set, enable or enforce a property on the resource, such as "Configure apps to only be accessible over HTTPS", wants `Modify`, which fixes the resource. One to deploy, install or configure a related resource, such as an extension, a diagnostic setting or a child's configuration, wants `DeployIfNotExists`. Only check a related resource with `AuditIfNotExists`, and a property with `Audit` or `Deny`, when the request asks for an audit, a check or a block. See the Modify and DeployIfNotExists patterns.
- **One effect per policy:** `Effect Audit|Deny|Disabled`, or one of the effect keywords. For an assignable `Audit` or `Deny` effect, declare `Parameter Effect -AllowedValues Audit, Deny, Disabled -Default Audit` and write `Effect (Param Effect)`. An effect keyword such as `Modify` takes `-Effect (Param Effect)`, with its own allowed values, as the patterns show.
- **`Param Name`** reads a parameter; write `(Param Name)` when it is an argument. Never `Param(Name)`.
- **Azure match patterns aren't regular expressions:** `#` is a digit, `?` a letter, `.` any character.

## References

- [references/keywords.md](references/keywords.md): every keyword, what it takes and where it goes, and the `Must` operators.
- [references/patterns.md](references/patterns.md): whole files for the common kinds of policy: deny a setting, allowed values, tags, arrays, Modify, DeployIfNotExists and an initiative.
- [references/converting.md](references/converting.md): starting from a built-in or an existing policy with `ConvertTo-Bylaw`.
- [references/testing.md](references/testing.md): checking what a policy does with `Test-BylawCompliance` and example resources, the request a `Caller` policy reads, and writing Pester tests the project keeps, starting from `New-BylawTest`.
- The full language reference for the installed version is on the documentation site: `https://bylaw.cloud/<major.minor>/` for Bylaw `<major.minor>`, such as `https://bylaw.cloud/0.12/`, with every diagnostic explained under Reference.
