# Getting started

Bylaw is a PowerShell module for writing Azure Policy in a Pester-style language. You describe what a *compliant* resource looks like, and Bylaw compiles that into Azure Policy definition JSON, for any tool that deploys policy definitions, including [Enterprise Policy as Code (EPAC)](https://github.com/Azure/enterprise-azure-policy-as-code).

## Install

Bylaw needs PowerShell 7.2 or later, on Windows, Linux or macOS. Compiling needs no Azure modules and no Azure connection. Install it from the PowerShell Gallery:

```powershell
Install-PSResource -Name Bylaw
```

!!! tip "Using VS Code? Install the Bylaw extension"
    The [Bylaw extension](https://marketplace.visualstudio.com/items?itemName=Bylaw.bylaw) shows errors and warnings in your `.bylaw.ps1` files as you save them, previews the JSON each one compiles to, converts existing policy JSON to Bylaw, and adds snippets and keyword highlighting. It uses the Bylaw module you just installed. Install it from the Visual Studio Marketplace, or run `code --install-extension Bylaw.bylaw`.

## Write a policy

A policy is a `.bylaw.ps1` file. Save this as `policies/storage-require-tls12.bylaw.ps1`:

```powershell
Policy 'storage-require-tls12' {

    Properties @{
        DisplayName = 'Storage accounts should require TLS 1.2'
        Category    = 'Storage'
        Version     = '1.0.0'
        Mode        = 'Indexed'
    }

    Resource 'Microsoft.Storage/storageAccounts' {
        Require 'TLS 1.2 or later' {
            Field minimumTlsVersion | Must -Be 'TLS1_2'
        }
    }

    Effect Deny
}
```

It says what a compliant storage account has. Bylaw works out the `if` condition that finds the accounts breaking it, and checks `minimumTlsVersion` against Azure's aliases.

## Build it

```powershell
Build-Bylaw -Path ./policies -OutputPath ./out
```

That writes `out/storage-require-tls12.json`, a policy definition you can deploy with EPAC, Bicep, Terraform, the Azure CLI or `New-AzPolicyDefinition`. [Building](guide/building.md) covers the output formats, `bylaw.json` settings and refreshing the alias snapshot.

!!! warning "Compiling a policy file runs it"
    A `.bylaw.ps1` file is a PowerShell script, and `Build-Bylaw` runs it with your permissions. Each file runs in its own runspace, but that is not a security sandbox. Don't build files you don't trust. To build files you don't control, such as a pull request's, use `Build-Bylaw -Restricted`, which runs only Bylaw's keywords: see [Bylaw in a pipeline](guide/building.md#bylaw-in-a-pipeline).

## With an AI agent

Bylaw has an Agent Skill that teaches an AI agent to write Bylaw files, and to check each one with `Build-Bylaw -Restricted` and fix what it reports before finishing. In Claude Code:

```text
/plugin marketplace add markwragg/PowerShell-Bylaw
/plugin install bylaw@bylaw
```

For other agents that read [Agent Skills](https://agentskills.io), download [bylaw-skill.zip](bylaw-skill.zip), the skill for this version, and unzip it into the agent's skills folder. [Writing Bylaw with AI](guide/ai.md) shows a real session, from the request to the compiled JSON.

## Already have policies?

`ConvertTo-Bylaw` turns existing policy definition JSON into Bylaw files, and proves each one compiles back to the same rule. See [Converting existing policies](guide/converting.md). To keep them as JSON, `Test-Bylaw -IncludeJson` makes the same checks on them as on Bylaw files: see [Checking policy JSON](guide/building.md#checking-policy-json).

## Next steps

These pages describe the version of Bylaw shown at the top of the page; choose another there.

- **[Guide](guide/writing-policies.md)**: writing policies, operators and missing fields, counts, effects, initiatives, converting existing policies, building and testing.
- **[Reference](reference/Build-Bylaw.md)**: the commands, every keyword, and every diagnostic code with what it means and how to fix it.
- **[Compatibility](compatibility.md)**: what 1.0 promises not to break, and what a minor release may change.
- **[Decisions](decisions/index.md)**: the architecture decision records, with the reasoning behind the language and the compiler.
- **[Policy gallery](https://bylaw.cloud/gallery/)**: Azure's built-in policies, Community Policy, the Azure Landing Zones Library and AzPolicyFactory, each beside the bylaw `ConvertTo-Bylaw` writes for it.
