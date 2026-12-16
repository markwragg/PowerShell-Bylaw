# Converting existing policies

`ConvertTo-Bylaw` turns existing policy definitions and initiatives into `.bylaw.ps1` files. It reads EPAC definitions, plain `{ name, properties }` JSON, or a `properties` object on its own, from `.json` and `.jsonc` files, folders of them, or the pipeline:

```powershell
ConvertTo-Bylaw -Path ./Definitions -OutputPath ./policies
```

Every file is **proven before it is written**: it is compiled in the input's format (EPAC when the input has a `$schema`, plain JSON otherwise) and compared with the input by meaning, not text ([ADR-0041](../decisions/0041-semantic-comparison.md)). A file that can't be proven equivalent isn't written. For example, [storage-deny-public-network-access.json](https://github.com/markwragg/PowerShell-Bylaw/blob/main/examples/storage/storage-deny-public-network-access.json) converts to:

```powershell
# Converted from storage-deny-public-network-access.json by ConvertTo-Bylaw.
Policy 'storage-deny-public-network-access' {

    Properties @{
        DisplayName = 'Storage accounts should disable public network access'
        Description = 'Denies storage accounts that allow public network access or allow-all IP rules.'
        Version     = '1.0.0'
        Category    = 'Storage'
        Mode        = 'All'
    }

    Resource 'Microsoft.Storage/storageAccounts' {

        When {
            Field kind | Must -BeIn @('StorageV2', 'BlockBlobStorage')
        }

        Require 'publicNetworkAccess is Disabled' {
            Field publicNetworkAccess | Must -Be 'Disabled'
        }

        Require 'networkAcls.ipRules and value are as required' {
            Each 'networkAcls.ipRules[*]' {
                Field value | Must -Not -Be '0.0.0.0/0'
            }
        }
    }

    Effect Deny
}
```

- **The violation becomes `Require` blocks.** The conditions before it are `When`, and each alternative of the violation is a `Require`, inverted back into the compliant state, with the missing-field handling recognised so `-IfPresent` and `-Strict` come back where they were. JSON has no descriptions, so a `Require` is named after what it tests: rename them to say what they require.
- **Effects** come back as their keywords, with their details: `Modify`, `Append`, `DenyAction`, `Manual`, `AuditIfNotExists` and `DeployIfNotExists`, with roles by name where the role map has them. EPAC's generated effect parameter becomes the literal effect, as above, since the EPAC build generates it again. An EPAC input that leaves out what the EPAC build always writes, such as the effect parameter's `metadata`, a parameter's display name, or an effect parameter for a literal effect, is proved with those added where it has none, and BYL6019 lists them. A `DeployIfNotExists` template is written beside the file, as `templates/<name>.json`.
- **Initiatives** become `Initiative` files. EPAC members referenced by name are written by name, built-in policies by GUID, and any other ID in full. The exception is an ID whose scope is a token your deployment replaces, such as `{policyLocationResourceId}/providers/Microsoft.Authorization/policyDefinitions/<name>`. That member is written by name, and BYL6017 says to build it with the token as `definitionScope`, which gives back the same ID.
- **A related type picked by the resource's type**, such as Community Policy's DSC policies' `[if(equals(tolower(field('type')), 'microsoft.compute/virtualmachines'), ...)]`, is split, because `AuditIfNotExists` and `DeployIfNotExists` take the related type written out. One file holds a `Policy` for each type, named `<name>-<type>`, with that type's related type, and an `Initiative` with the definition's name that assigns them all with the same parameters. Each is proved against a definition derived from the input, and BYL6018 says what changed: assign the initiative in place of the policy, and in plain JSON, build it with a `definitionScope`. It splits only when the `if` tests the type with `equals` or `in`, and the type alone decides the expression; otherwise it's BYL6002, with the reason ([ADR-0068](../decisions/0068-splitting-related-type-expressions.md)).
- **What Bylaw's keywords can't express** is written with `Condition` ([Raw conditions](raw-conditions.md#raw-conditions)), and the result's status is `EscapeHatch` rather than `Converted`, with a warning (BYL6005). Check those statements, and replace them as the language grows.
- **What it can't convert** is reported as an error, with a `BYL6xxx` code and the reason, and nothing is written for it; the other definitions still convert. Use `-ErrorAction Stop` to stop at the first.
- **Names:** a definition without a name, such as a `properties` file, is named after its file, with a warning (BYL6008). See [A definition without a name](#a-definition-without-a-name) for one on the pipeline.
- **Mode:** a policy without a `mode` is converted as `Mode = 'Indexed'`, which is what Azure treats a missing mode as, with a warning (BYL6012). `New-AzPolicyDefinition` is the exception: it deploys a definition without a mode as `All`. Fields Azure sets, `policyType` and `versions`, are ignored.
- **Empty lists:** a parameter's empty `allowedValues` and a deployment's empty `parameters` are left out, as they have no effect.
- **Build warnings:** when a converted file compiles with a warning, such as a location check under `Mode = 'All'`, conversion reports it as BYL6009, with the warning's own code and line, so `Build-Bylaw` holds no surprises.
- **Aliases:** fields are shortened against the alias snapshot where they resolve back. A type or alias the snapshot lacks is written in full, and the file then builds only with `-AllowUnknownAlias` (BYL6007): run `Update-BylawAliasCache` first for short names everywhere.
- **Existing files** are left as they are, with a warning (BYL6006), unless `-Force` is given. `-WhatIf` writes nothing, `-Verbose` lists the files written, and without `-OutputPath`, or with `-PassThru`, each result is returned: `Name`, `Source`, `Status`, `Partial`, `Script`, `Templates`, `OutputFile` and `Diagnostics`.

## A rule on its own

To see how one rule reads in Bylaw, give `ConvertTo-Bylaw` the rule alone, `{ "if": ..., "then": ... }`, without wrapping it in a definition:

```powershell
'{
    "if": {
        "allOf": [
            { "value": "[resourceGroup().name]", "like": "*netrg" },
            { "field": "type", "notLike": "Microsoft.Network/*" }
        ]
    },
    "then": { "effect": "deny" }
}' | ConvertTo-Bylaw | Select-Object -ExpandProperty Script
```

It converts to the part of a file a rule is, its `Resource` block and effect, and nothing that wasn't in the input:

```powershell
Resource * {

    When {
        Arm '[resourceGroup().name]' | Must -BeLike '*netrg'
    }

    Require 'type is like Microsoft.Network/*' {
        Field type | Must -BeLike 'Microsoft.Network/*'
    }
}

Effect Deny
```

- **It is proved** as a whole definition is. Bylaw wraps the rule in a definition with stand-ins (a name, `Mode = 'All'`, and a declaration for each parameter the rule uses), converts and proves that, and returns only the rule's part. A parameter is written as `Param <Name>`, as in a full definition.
- **It is returned, not written.** It isn't a file `Build-Bylaw` can build, so even with `-OutputPath` it is returned rather than written, with a warning (BYL6015). The result's `Partial` property is `$true`.
- **Only when given directly:** piped, as text or an object, or named in `-Path`. A rule found in a folder, such as Community Policy's `azurepolicy.rules.json`, is still skipped, since the `azurepolicy.json` beside it converts as a whole.
- **Wrapped in `policyRule`:** a piped rule wrapped only in `policyRule`, as Microsoft Learn's examples often are, converts the same way: `{ "policyRule": { "if": ..., "then": ... } }`, or the same inside `properties`, with no other keys.

## A definition without a name

Microsoft Learn's examples often have no name. Piped, a definition like that has no file to be named after, so it fails with BYL6002, unless it's only a wrapped rule, which converts as [a rule on its own](#a-rule-on-its-own). To convert it to a whole file, give it a name with `-Name`:

```powershell
Get-Content ./learn-example.json -Raw | ConvertTo-Bylaw -Name 'allowed-locations' -OutputPath ./policies
```

- **It names one definition.** With more than one input, `ConvertTo-Bylaw` stops before converting anything.
- **It only fills a gap.** A definition with a name of its own fails with BYL6002: the name is its identity in Azure.
- **It is the display name too, when there's none** (BYL6016), since Bylaw requires one. Change `DisplayName` to describe what the policy requires.
- **A missing mode** is still converted as `Mode = 'Indexed'`, with a warning (BYL6012).

## Coverage

The test suite converts a pinned copy of the [Azure Landing Zones Library](https://github.com/Azure/Azure-Landing-Zones-Library), at `3ac1ed6` (2026-11-21), and fails if any definition converts worse than its recorded baseline ([ADR-0042](../decisions/0042-alz-coverage.md)). Every conversion is proven:

- 149 of 149 policy definitions converted (1 with `Condition`)
- 44 of 44 initiatives converted

`Condition` holds what Bylaw's keywords can't express yet. Every conversion is committed in [tests/Alz/converted](https://github.com/markwragg/PowerShell-Bylaw/tree/main/tests/Alz/converted), so you can read what real ALZ policies look like in Bylaw. `./build/alz/Get-AlzCoverage.ps1` writes the full report to `out/alz-coverage.md`.
