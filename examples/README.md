# Examples

Each `*.bylaw.ps1` file has the policy and initiative definitions it compiles to beside it, as plain definition JSON, the default format. To build them all:

```powershell
Build-Bylaw ./examples -OutputPath ./out
```

[bylaw.json](bylaw.json) sets the scope the initiatives' members are deployed at, which plain JSON needs to give each member a full ID. For EPAC files instead, add `-Format Epac`.

The JSON files are also the golden files for the tests: `tests/Golden/Golden.Tests.ps1` checks that the build reproduces them byte for byte, and that they have the plain definition structure.

| Example | Shows |
|---|---|
| [storage-deny-public-network-access](storage/storage-deny-public-network-access.bylaw.ps1) | The example from the specification: `When`, two `Require` blocks, `Each` over objects, an effect parameter |
| [storage-require-secure-transfer](storage/storage-require-secure-transfer.bylaw.ps1) | Several `Must` statements in one `Require`, an array parameter with allowed values, `-Not` with `-IfPresent` |
| [storage-require-baseline](storage/storage-require-baseline.bylaw.ps1) | A PowerShell loop that generates one `Require` block per setting: see [PowerShell in a policy file](#powershell-in-a-policy-file) for more |
| [key-vault-require-recovery](key-vault/key-vault-require-recovery.bylaw.ps1) | A comparison with a parameter value, `-IfPresent`, and a literal effect (Bylaw generates the effect parameter) |
| [key-vault-deny-purge-permission](key-vault/key-vault-deny-purge-permission.bylaw.ps1) | Nested `Each`, and `Element` for arrays of plain values |
| [network-deny-inbound-from-internet](network/network-deny-inbound-from-internet.bylaw.ps1) | `Each -Where`: a requirement on the inbound rules that allow traffic, not on every rule, and a second policy for rules created on their own |
| [compute-linux-vm-standards](compute/compute-linux-vm-standards.bylaw.ps1) | `When` to narrow the resources, by a field that's in the request to create them, `-BeIn` with a parameter, `-BeLike` |
| [general-allowed-locations](general/general-allowed-locations.bylaw.ps1) | `Resource *` for every resource type, with `location` |
| [general-require-tag](general/general-require-tag.bylaw.ps1) | `Resource *` with `-ContainKey` and a parameter value |
| [tags-inherit-from-resource-group](tags/tags-inherit-from-resource-group.bylaw.ps1) | `Modify` with `AddOrReplace`: keep a tag in step with the resource group, as the built-in policy does |
| [tags-inherit-if-missing](tags/tags-inherit-if-missing.bylaw.ps1) | `Modify` with `Add`: add the resource group's tag only where it is missing |
| [storage-set-minimum-tls](storage/storage-set-minimum-tls.bylaw.ps1) | `Modify` on an alias, with `-ConflictEffect Audit`, `-Condition` and an effect parameter |
| [storage-append-secure-transfer](storage/storage-append-secure-transfer.bylaw.ps1) | `Append`, with a `Require` that checks the added field |
| [storage-protect-from-deletion](storage/storage-protect-from-deletion.bylaw.ps1) | `DenyAction Delete` with `-CascadeBehavior`, on resources selected by a tag in `When` |
| [general-allowed-client-apps](general/general-allowed-client-apps.bylaw.ps1) | `Caller`: who makes the request, with `Caller Type` in `When` and `Caller AppId` against an array parameter |
| [storage-delete-from-trusted-network](storage/storage-delete-from-trusted-network.bylaw.ps1) | `Caller IpAddress` with `-BeInRange`, IPv4 and IPv6 ranges together, and `DenyAction Delete` |
| [general-attest-access-review](general/general-attest-access-review.bylaw.ps1) | `Manual` with `-DefaultState`, for a control that people attest |
| [compute-audit-antimalware](compute/compute-audit-antimalware.bylaw.ps1) | `AuditIfNotExists` on a VM extension, and the full alias for a field named like a reserved one |
| [key-vault-deploy-diagnostics](key-vault/key-vault-deploy-diagnostics.bylaw.ps1) | `DeployIfNotExists` with a template file in [key-vault/templates](key-vault/templates/), roles by ID, and an effect parameter that allows `AuditIfNotExists` |
| [general-name-matches-a-pattern](general/general-name-matches-a-pattern.bylaw.ps1) | A value count over a parameter, with `Current` as the value each name is compared with |
| [network-limit-inbound-allow-rules](network/network-limit-inbound-allow-rules.bylaw.ps1) | A field count with `-Where`, compared with an `Integer` parameter |
| [network-avnm-production-group](network/network-avnm-production-group.bylaw.ps1) | `AddToNetworkGroup`, for `Mode = 'Microsoft.Network.Data'`: Virtual Network Manager adds the virtual networks `When` selects to a network group |
| [kubernetes-block-host-namespace](kubernetes/kubernetes-block-host-namespace.bylaw.ps1) | `Kubernetes` with a constraint template at a public URL, for `Mode = 'Microsoft.Kubernetes.Data'`, on both cluster types |
| [storage-baseline](initiatives/storage-baseline.bylaw.ps1) | An initiative of storage policies from other files, with one `Effect` passed to all of them, and a member that needs no parameters |
| [tagging-baseline](initiatives/tagging-baseline.bylaw.ps1) | An initiative that passes its own parameter to a policy, includes one policy twice with different reference IDs, and includes a built-in policy by its GUID with `-Version`, its options in a hashtable |

Template files live in `templates` folders. They are inputs, not golden files.

Each `.bylaw.ps1` file is named after the policy or initiative it defines, so its JSON file has the same name beside it. A file that generates several is named after the prefix they share.

## Laying out your own project

The examples keep each policy's JSON beside its source so you can read the two together. Your own project needn't. A build writes everything under `-OutputPath`, in folders that mirror the sources, so a project usually keeps the sources and the compiled definitions apart:

```text
bylaw.json
policies/
  storage/
    storage-tls.bylaw.ps1
    storage-tls.Tests.ps1
definitions/
  policies/
    storage/
      storage-tls.json
  initiatives/
```

```powershell
Build-Bylaw ./policies -OutputPath ./definitions/policies -InitiativeOutputPath ./definitions/initiatives
```

- **Tests** stay beside the policy they test, and find it with `$PSScriptRoot`, as these examples' tests do.
- **`bylaw.json`** is at the root, where a build finds it from any folder below. It can set `initiativeOutputPath`, so the build needs only `-OutputPath`.
- **The compiled definitions** are committed, so a pull request's diff shows what a change does to each one. That folder is what you deploy from.

The [Pipelines](https://bylaw.cloud/latest/guide/pipelines/) guide builds and deploys a project laid out this way.
## Behaviour tests

Each example policy has a `*.Tests.ps1` file beside it, which tests what the policy does: example resources, in the shape Azure Resource Manager returns them, checked against the built policy with Pester (ADR-0038). They run without Azure, as part of the repository's tests, or on their own with `Invoke-Pester ./examples`. Pester 5 or later is needed. The [Testing policies](https://bylaw.cloud/latest/guide/testing/) guide explains how to write them.

```powershell
BeforeAll {
    Import-Module Bylaw -Force
    $policy = Build-Bylaw ./storage-require-secure-transfer.bylaw.ps1 -PassThru
}

It 'is audited when it allows HTTP' {
    @{ type = 'Microsoft.Storage/storageAccounts'; name = 'st1'; properties = @{ supportsHttpsTrafficOnly = $false; minimumTlsVersion = 'TLS1_2' } } |
        Should -ViolatePolicy $policy
}
```

`Import-Module Bylaw -Force` comes after Pester has loaded, so Bylaw adds its assertions to Pester: `Should -BeCompliantWith`, `Should -ViolatePolicy` and `Should -NotApplyTo`. A failed assertion shows each condition with the value it read. A result the evaluator can't decide, such as for an ARM function it doesn't cover yet, fails the assertion and names what it couldn't evaluate. The examples import this repository's source in place of `Import-Module Bylaw`.

| Tests | Show |
|---|---|
| [network-deny-inbound-from-internet](network/network-deny-inbound-from-internet.Tests.ps1) | Each assertion, rules that are and aren't selected by `-Where`, an assignment's effect, and the second policy's rules |
| [storage-require-secure-transfer](storage/storage-require-secure-transfer.Tests.ps1) | `-Parameters` for an assignment's values, a missing field with and without `-IfPresent`, and reading the trace |
| [key-vault-deploy-diagnostics](key-vault/key-vault-deploy-diagnostics.Tests.ps1) | `-Related` for a `DeployIfNotExists` policy: diagnostic settings that do and don't satisfy it, on this vault and another |
| [general-name-matches-a-pattern](general/general-name-matches-a-pattern.Tests.ps1) | A policy for every resource type, and a value count over the assignment's patterns |
| [compute-audit-antimalware](compute/compute-audit-antimalware.Tests.ps1) | `-Related` for an `AuditIfNotExists` policy: no extensions, the wrong one, one that failed to provision |
| [tags-inherit-from-resource-group](tags/tags-inherit-from-resource-group.Tests.ps1) | `-ResourceGroup` for `resourceGroup()`, a `Modify` policy, and a `When` on something other than the type, which makes a resource compliant rather than out of scope |
| [allowed-skus](powershell/allowed-skus.Tests.ps1) | Tests for policies built from a data file, driven by the same data |
| [key-vault-deny-purge-permission](key-vault/key-vault-deny-purge-permission.Tests.ps1) | `Each` inside `Each`, over each access policy's permission lists |
| [general-allowed-client-apps](general/general-allowed-client-apps.Tests.ps1) | `-RequestContext` for a policy on the caller: approved and other apps, a token without a claim, and people |
| [storage-delete-from-trusted-network](storage/storage-delete-from-trusted-network.Tests.ps1) | A `DenyAction` policy, and `-RequestContext` with the client's IPv4 and IPv6 addresses, at the edges of each range |

The examples without tests are those whose result the evaluator can't decide, so a test could only check that it is `Inconclusive`:

- A `Manual` policy, whose compliance is set by attestation: [general-attest-access-review](general/general-attest-access-review.bylaw.ps1).
- Resource provider modes: [kubernetes-block-host-namespace](kubernetes/kubernetes-block-host-namespace.bylaw.ps1) and [network-avnm-production-group](network/network-avnm-production-group.bylaw.ps1).

The initiatives in `initiatives/` have no tests of their own: the evaluator tests one policy at a time, and their policies are tested beside them.

## PowerShell in a policy file

A `.bylaw.ps1` file is a PowerShell script: `Build-Bylaw` runs it, and the keywords record what it describes. So anything PowerShell can do can decide what the keywords are given, or how many times they run: variables, loops, `if`, functions, data files. It all happens at build time. The output is the same plain JSON a hand-written file would give, and Azure never sees the PowerShell.

| Example | Shows |
|---|---|
| [storage-require-baseline](storage/storage-require-baseline.bylaw.ps1) | A `foreach` loop inside `Resource` that generates one `Require` block per setting from an array of hashtables |
| [public-network-access](powershell/public-network-access.bylaw.ps1) | A `foreach` loop around `Policy` that generates a whole policy per service from a table, names and properties built with string interpolation, and a second loop that adds each one to an `Initiative` |
| [allowed-skus](powershell/allowed-skus.bylaw.ps1) | Policies generated from a data file, [allowed-skus.psd1](powershell/allowed-skus.psd1), read with `Import-PowerShellDataFile` from `$PSScriptRoot`: adding a resource type is a change to the data, not the policy file |
| [require-tag](powershell/require-tag.bylaw.ps1) | A helper function, `Add-TagRequirement`, dot-sourced from [tag-rules.ps1](powershell/tag-rules.ps1), that uses `if` to write the right `Require` for each tag, and an `if` that adds a `When` only for tags with exempt resource types |

A few things to keep in mind:

- **Keep the output stable.** Recompiling unchanged files gives byte-identical JSON (ADR-0009), as long as the script decides the same things each time. Loop over arrays, or `[ordered]` hashtables, rather than the keys of a plain hashtable, whose order PowerShell doesn't fix. Avoid values that change between runs, such as `Get-Date` or `New-Guid`.
- **Prefer data in the repository to live lookups.** A file can call any command, but one that reads Azure, such as `Get-AzVM`, makes the build depend on who runs it and when. Commit the data instead, as `allowed-skus.psd1` is.
- **Each file runs on its own.** Every `.bylaw.ps1` file is compiled in a fresh runspace (ADR-0014), so a variable or function from one file isn't visible in another. Share code by dot-sourcing a `.ps1` file, as `require-tag.bylaw.ps1` does: `Build-Bylaw` compiles only `*.bylaw.ps1` files, so a helper is never built on its own.
- **Names come from the data.** A generated policy's name is its identity in Azure (ADR-0010), so build it from something stable, such as a short key in the table, not from a display name you might reword.

## Converting them back

Every JSON file here also converts back to Bylaw with `ConvertTo-Bylaw`, proven equivalent, and `tests/RoundTrip/RoundTrip.Tests.ps1` checks that it does. Comparing a converted file with its source shows what the conversion gives you and what to tidy by hand:

```powershell
ConvertTo-Bylaw -Path ./examples -OutputPath ./out/converted
```

- `Require` blocks are named after what they test, since the JSON has no descriptions.
- [key-vault-deploy-diagnostics](key-vault/key-vault-deploy-diagnostics.bylaw.ps1) comes back with its template written to `templates/key-vault-deploy-diagnostics.json`, and its roles as GUIDs, as the source has them.
- The initiatives come back with a member's options in a hashtable, one per line, where an ID makes the line too long.

`tests/Golden/` has more cases, written to cover the compiler rather than as policies to use: every operator in its strict, negated and `-IfPresent` forms, `-Strict` inside `Each`, `AnyOf` and `AllOf` in `When` and `Require`, values from parameters and ARM expressions, tags and value conditions, every `Modify` operation and option, the other effects with their options (`effects/`), the count patterns of the Azure Landing Zones Library (`count/`), raw conditions with `Condition` (`conditions/`), and initiatives (`initiatives/`). `tests/GoldenPlainJson/` has the same kind of cases built with `-Format PlainJson`.

After an intended change to the compiler's output, regenerate the golden files and review the diff:

```powershell
./build/build.ps1 -Task UpdateGolden
```
