# Bylaw

[<img src="bylaw-logo.png" align="right" width="100">](https://www.powershellgallery.com/packages/bylaw)

[![CI](https://github.com/markwragg/PowerShell-Bylaw/actions/workflows/ci.yml/badge.svg)](https://github.com/markwragg/PowerShell-Bylaw/actions/workflows/ci.yml)
![coverage](https://img.shields.io/badge/coverage-90%25-brightgreen.svg)
[![PowerShell Gallery Version](https://img.shields.io/powershellgallery/v/bylaw?label=PS%20Gallery)](https://www.powershellgallery.com/packages/bylaw)
[![PowerShell Gallery Downloads](https://img.shields.io/badge/dynamic/xml?url=https%3A%2F%2Fwww.powershellgallery.com%2Fapi%2Fv2%2FFindPackagesById()%3Fid%3D%27Bylaw%27&query=sum(%2F%2F*%5Blocal-name()%3D%27VersionDownloadCount%27%5D)&label=downloads&color=D3D3D3)](https://www.powershellgallery.com/packages/bylaw)

Bylaw is a PowerShell module for writing Azure Policy in a Pester-style language. You describe what a *compliant* resource looks like, and Bylaw compiles that into Azure Policy definition JSON, for any tool that deploys policy definitions, including [Enterprise Policy as Code (EPAC)](https://github.com/Azure/enterprise-azure-policy-as-code).

A simple example:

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

What Bylaw gives you over writing Azure Policy JSON by hand:

- **You write what must be true.** Bylaw works out the `if` condition that finds resources breaking it, including the negations and missing properties.
- **Short field names, checked when you build.** `minimumTlsVersion` becomes `Microsoft.Storage/storageAccounts/minimumTlsVersion`, and a misspelling fails the build instead of producing a policy that never matches.
- **Checks across the whole definition.** Arrays, remediation, related resources and initiatives are checked against the rule and the policies they use.
- **The same input always gives the same files**, so a diff shows only real changes.
- **Rules on who makes a request.** `Caller` tests the identity or IP address a request comes from, with the behaviour Azure doesn't document handled for you: a missing claim, the effects Azure accepts, and mixed IP families.
- **Behaviour tests, without Azure.** `Test-BylawCompliance` and Pester assertions check what a policy does with an example resource, including what `Modify` and `Append` would change, and `New-BylawTest` writes the tests for you. The answers are checked against Azure's, recorded in a sandbox.
- **Existing policies convert.** `ConvertTo-Bylaw` turns your current JSON into Bylaw files, and proves each one matches. Or keep them as JSON: `Test-Bylaw -IncludeJson` makes the same checks on them.

Bylaw only compiles. Deploy the output with EPAC, or any other tool that takes policy definition files.

> [!WARNING]
> **Compiling a policy file runs it.** A `.bylaw.ps1` file is a PowerShell script, and `Build-Bylaw` runs it with your permissions. Each file runs in its own runspace, but that is not a security sandbox. Don't build files you don't trust. To build files you don't control, such as a pull request's, use `Build-Bylaw -Restricted`, which runs only Bylaw's keywords: see [Bylaw in a pipeline](#bylaw-in-a-pipeline).

## Status

Bylaw 1.0 was released on 9 December 2026. Its keywords, commands and settings are stable, and [Compatibility](https://bylaw.cloud/latest/compatibility/) says what 1.x promises not to break. It covers every Azure Policy effect, field and value counts, initiatives, and behaviour tests of what a policy does.

## Install

Bylaw needs PowerShell 7.2 or later, on Windows, Linux or macOS. Compiling needs no Azure modules and no Azure connection.

Install it from the PowerShell Gallery:

```powershell
Install-PSResource -Name Bylaw
```

Or build it from source:

```powershell
git clone https://github.com/markwragg/PowerShell-Bylaw.git
Set-Location PowerShell-Bylaw
./build/build.ps1 -Task Package
Import-Module ./out/Bylaw/Bylaw.psd1
```

To build policies in CI, read [Bylaw in a pipeline](#bylaw-in-a-pipeline) first.

### With an AI agent

Bylaw has an Agent Skill that teaches an AI agent to write Bylaw files, and to check each one with `Build-Bylaw -Restricted` and fix what it reports before finishing. In Claude Code:

```text
/plugin marketplace add markwragg/PowerShell-Bylaw
/plugin install bylaw@bylaw
```

Other agents that read [Agent Skills](https://agentskills.io) can use it too: download [bylaw-skill.zip](https://bylaw.cloud/latest/bylaw-skill.zip) and unzip it into the agent's skills folder. The skill is in [skills/bylaw](skills/bylaw/SKILL.md), and [Writing Bylaw with AI](https://bylaw.cloud/latest/guide/ai/) shows a real session, from the request to the compiled JSON.

## Quick start

Save the example above as `policies/storage-tls.bylaw.ps1`, then compile everything under `policies`:

```powershell
Build-Bylaw ./policies -OutputPath ./definitions
```

```text
Built 1 policy from policies into definitions: 1 written, 0 unchanged, in 1.2s.
```

This writes `definitions/storage-require-tls12.json`. Its rule finds the storage accounts that break the requirement, including accounts that don't set `minimumTlsVersion` at all:

```json
"policyRule": {
  "if": {
    "allOf": [
      { "field": "type", "equals": "Microsoft.Storage/storageAccounts" },
      { "field": "Microsoft.Storage/storageAccounts/minimumTlsVersion", "notEquals": "TLS1_2" }
    ]
  },
  "then": { "effect": "Deny" }
}
```

The file is a plain policy definition, in the layout Azure publishes built-in definitions in, so `New-AzPolicyDefinition`, the Azure CLI, Bicep, Terraform and the portal can all deploy it.

<details>
<summary>The whole file</summary>

```json
{
  "name": "storage-require-tls12",
  "properties": {
    "displayName": "Storage accounts should require TLS 1.2",
    "mode": "Indexed",
    "metadata": {
      "version": "1.0.0",
      "category": "Storage"
    },
    "policyRule": {
      "if": {
        "allOf": [
          {
            "field": "type",
            "equals": "Microsoft.Storage/storageAccounts"
          },
          {
            "field": "Microsoft.Storage/storageAccounts/minimumTlsVersion",
            "notEquals": "TLS1_2"
          }
        ]
      },
      "then": {
        "effect": "Deny"
      }
    }
  }
}
```

</details>

If something is wrong, the build writes nothing and reports each problem with its file, line and a link to a page that explains how to fix it:

```text
policies/storage-tls.bylaw.ps1:12 [Field] BYL2001
  Field 'minimumTlsVersoin' of 'Microsoft.Storage/storageAccounts' is not in the alias snapshot. Did you mean 'minimumTlsVersion'? Use Field <name> -AllowUnknownAlias if the alias is newer than the snapshot, or refresh it with Update-BylawAliasCache.
  See https://bylaw.cloud/1.4/reference/Diagnostics-BYL2xxx/#byl2001

Build-Bylaw: Build failed with 1 error, shown above.
```

To see what one file compiles to, run it, as you would a Pester test file, or press F5 in VS Code:

```powershell
./policies/storage-tls.bylaw.ps1
```

This builds the file as `Build-Bylaw` would, with the settings in your `bylaw.json`, and returns the JSON of each policy and initiative in it, without writing anything. A file with a mistake shows the same errors as the build. Only that file is built, so the checks that need the rest of the project, such as an initiative member in another file, wait for `Build-Bylaw`.

### Enterprise Policy as Code (EPAC)

For an [EPAC](https://github.com/Azure/enterprise-azure-policy-as-code) project, set the format once in a `bylaw.json` file at the root of your policies (see [bylaw.json](https://bylaw.cloud/latest/guide/building/#bylawjson)), or add `-Format Epac` to a build:

```json
{
  "format": "Epac"
}
```

EPAC files have a `$schema`, and Bylaw generates what EPAC's schema requires. A literal effect becomes an `effect` parameter, so `Effect Deny` allows `Audit`, `Deny` and `Disabled`, with `Deny` as the default, and every parameter gets a display name. EPAC also needs `Category` and `Version` in `Properties`.

To mark the definitions Bylaw built, so they can be told apart in Azure, add `"provenance": true` to `bylaw.json`. Every definition gets `"generatedBy": "bylaw"` in its metadata. That changes every definition once, so EPAC redeploys them all the first time.

<details>
<summary>The EPAC file</summary>

```json
{
  "$schema": "https://raw.githubusercontent.com/Azure/enterprise-azure-policy-as-code/main/Schemas/policy-definition-schema.json",
  "name": "storage-require-tls12",
  "properties": {
    "displayName": "Storage accounts should require TLS 1.2",
    "mode": "Indexed",
    "metadata": {
      "version": "1.0.0",
      "category": "Storage"
    },
    "parameters": {
      "effect": {
        "type": "String",
        "metadata": {
          "displayName": "Effect",
          "description": "Enable or disable the execution of the policy"
        },
        "allowedValues": [
          "Audit",
          "Deny",
          "Disabled"
        ],
        "defaultValue": "Deny"
      }
    },
    "policyRule": {
      "if": {
        "allOf": [
          {
            "field": "type",
            "equals": "Microsoft.Storage/storageAccounts"
          },
          {
            "field": "Microsoft.Storage/storageAccounts/minimumTlsVersion",
            "notEquals": "TLS1_2"
          }
        ]
      },
      "then": {
        "effect": "[parameters('effect')]"
      }
    }
  }
}
```

</details>

### Bylaw in a pipeline

Compiling a policy file runs it, so a pull request that changes one runs code in the pipeline that builds it. To build policy as code safely:

- **Build without Azure credentials**, and deploy in a separate stage that only reads the build's output.
- **Commit the compiled JSON** next to the source, and review its diff. The same input always gives the same output.
- **Use `-Restricted`** on pull requests, and wherever the files aren't yours. It compiles only files made of Bylaw's keywords and literals, checking each before any of it runs, and reads template files only from inside the project. A file that uses anything else, such as a loop, a function or another command, fails with BYL1068 and doesn't run. `"restricted": true` in `bylaw.json` turns it on for every build.

```powershell
Build-Bylaw ./policies -OutputPath ./definitions -Restricted
```

Files `ConvertTo-Bylaw` writes always pass. [Building](https://bylaw.cloud/latest/guide/building/#bylaw-in-a-pipeline) says what restricted mode allows.

## Next steps

- **See a bigger example:** [Before and after](#before-and-after) shows a policy with several requirements, and what Bylaw turns it into.
- **Write your own:** [Writing policies](https://bylaw.cloud/latest/guide/writing-policies/) lists the keywords, and [Operators](https://bylaw.cloud/latest/guide/operators/#operators) what `Must` can check.
- **Test them:** [Testing policies](https://bylaw.cloud/latest/guide/testing/) shows how to check what a policy does with example resources, and how `New-BylawTest` writes the tests.
- **Bring your existing policies:** [Converting existing policies](https://bylaw.cloud/latest/guide/converting/), or check them as they are with [Test-Bylaw](https://bylaw.cloud/latest/guide/building/#checking-policy-json).
- **Browse more:** [examples/](examples/README.md) has policies for every effect, counts and initiatives, each with the JSON it compiles to, and most with behaviour tests.
- **Look something up:** the [documentation site](https://bylaw.cloud/latest/) has the [guide](#guide), help for every command and keyword, and a page for every diagnostic code, for each version of Bylaw.

## Before and after

A storage policy with two requirements: public network access must be disabled, and no IP rule may allow every address. It applies only to two kinds of storage account.

**You write:**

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

<details>
<summary><b>Bylaw produces</b> (the full JSON)</summary>

```json
{
  "name": "storage-deny-public-network-access",
  "properties": {
    "displayName": "Storage accounts should disable public network access",
    "mode": "All",
    "description": "Denies storage accounts that allow public network access or allow-all IP rules.",
    "metadata": {
      "version": "1.0.0",
      "category": "Storage"
    },
    "parameters": {
      "effect": {
        "type": "String",
        "allowedValues": [
          "Audit",
          "Deny",
          "Disabled"
        ],
        "defaultValue": "Deny"
      }
    },
    "policyRule": {
      "if": {
        "allOf": [
          {
            "field": "type",
            "equals": "Microsoft.Storage/storageAccounts"
          },
          {
            "field": "kind",
            "in": [
              "StorageV2",
              "BlockBlobStorage"
            ]
          },
          {
            "anyOf": [
              {
                "field": "Microsoft.Storage/storageAccounts/publicNetworkAccess",
                "notEquals": "Disabled"
              },
              {
                "count": {
                  "field": "Microsoft.Storage/storageAccounts/networkAcls.ipRules[*]",
                  "where": {
                    "field": "Microsoft.Storage/storageAccounts/networkAcls.ipRules[*].value",
                    "equals": "0.0.0.0/0"
                  }
                },
                "greater": 0
              }
            ]
          }
        ]
      },
      "then": {
        "effect": "[parameters('effect')]"
      }
    }
  }
}
```

</details>

What the compiler did:

- `Must -Be 'Disabled'` became its violation, `notEquals`. The two `Require` blocks must both hold, so a resource violates the policy if *either* fails: an `anyOf` of the two violations.
- `Each` became a `count` of the elements that break the condition, and `Must -Not -Be` became `equals`.
- Short field names became full aliases. `kind` and `type` are standard fields, so they stay as written.
- `When` narrows the resources the policy applies to. It is not inverted.

[examples/](examples/README.md) has thirty-four policies and three initiatives, each with the JSON it compiles to, and behaviour tests beside most of them: tag inheritance with `Modify`, every other effect, counts, initiatives built from those policies, and files that use PowerShell to generate requirements and whole policies (see [PowerShell in policy files](https://bylaw.cloud/latest/guide/writing-policies/#powershell-in-policy-files)).

## Guide

The guide is on the [documentation site](https://bylaw.cloud/latest/), with the reference for every command, keyword and diagnostic, for each version of Bylaw:

- [Writing policies](https://bylaw.cloud/latest/guide/writing-policies/)
- [Operators and missing fields](https://bylaw.cloud/latest/guide/operators/)
- [Array properties](https://bylaw.cloud/latest/guide/array-properties/)
- [Raw conditions](https://bylaw.cloud/latest/guide/raw-conditions/)
- [Effects](https://bylaw.cloud/latest/guide/effects/)
- [Initiatives](https://bylaw.cloud/latest/guide/initiatives/)
- [Converting existing policies](https://bylaw.cloud/latest/guide/converting/)
- [Building](https://bylaw.cloud/latest/guide/building/)
- [Testing policies](https://bylaw.cloud/latest/guide/testing/)

## Development

```powershell
./build/build.ps1 -Task Bootstrap                 # install the pinned Pester and PSScriptAnalyzer versions
./build/build.ps1                                 # analyze and test
./build/build.ps1 -Task Package                   # build out/Bylaw
./build/build.ps1 -Task UpdateGolden              # regenerate the expected JSON after an intended output change
./build/build.ps1 -Task Test -Coverage            # test, writing code coverage to out/coverage.xml
./build/build.ps1 -Task Test -ExcludeTag Alz      # everything but the ALZ test, about 3 minutes quicker; -Tag Alz runs only it
./build/build.ps1 -Task Docs                      # generate the wiki pages into out/wiki
./build/build.ps1 -Task Site                      # build the documentation site into out/site-src/site, after pip install -r build/requirements-site.txt
./build/build.ps1 -Task Gallery                   # build the conversion gallery into out/gallery; -GallerySource alz for the quick part
./build/build.ps1 -Task Lint                      # run azure-policy-linter over the examples and the ALZ round trip, into out/lint; needs .NET 8 or later
./build/build.ps1 -Task Lint -UpdateLintBaseline  # accept the current Error findings into build/lint/baseline.json
./build/gallery/Sync-GallerySources.ps1          # pin the gallery's sources at their latest commits, if they've moved (weekly in CI, as a pull request)
./build/alz/Get-AlzCoverage.ps1                   # convert the pinned ALZ copy, writing out/alz-coverage.md
./build/alz/Get-AlzCoverage.ps1 -UpdateBaseline   # record results in tests/Alz/baseline.json and tests/Alz/converted
./build/alz/Update-AlzSnapshot.ps1 -Commit <sha>  # pin another ALZ commit, then update the baseline
./build/alz/Sync-AlzSnapshot.ps1                  # pin ALZ's latest commit if it has moved, and update everything (weekly in CI, as a pull request)
./build/data/Sync-BylawData.ps1                   # add Azure's new roles and aliases to src/Data, after Connect-AzAccount; -AllowRemoval also applies removals (weekly in CI, as a pull request)
```

Releases are driven by [CHANGELOG.md](CHANGELOG.md): add your changes under a `## !Deploy` heading, optionally with a version such as `## !Deploy 0.2.0`, and when it reaches `main` the build publishes to the PowerShell Gallery, dates the changelog and creates a GitHub release. Every build of `main` also updates the coverage badge ([ADR-0036](docs/adr/0036-release-process.md)), publishes the command and keyword reference to the [wiki](https://github.com/markwragg/PowerShell-Bylaw/wiki) ([ADR-0037](docs/adr/0037-wiki-documentation.md)), and deploys the documentation site as `dev`. A release also deploys its minor version of the site as `latest` ([ADR-0048](docs/adr/0048-documentation-site.md)).

The tests include golden files: [examples/](examples/), [tests/Golden/](tests/Golden/) and [tests/GoldenPlainJson/](tests/GoldenPlainJson/) hold each policy source next to the exact JSON it must compile to. [tests/Golden/GoldenRoots.psd1](tests/Golden/GoldenRoots.psd1) lists the folders and the format each is built in.

To find your way around the code, start with [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md). Design decisions are recorded as ADRs in [docs/adr/](docs/adr/), and the original specification is [docs/SPEC.md](docs/SPEC.md).

## Licence

[MIT](LICENSE)
