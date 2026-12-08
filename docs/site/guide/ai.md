# Writing Bylaw with AI

An AI agent can write Bylaw for you, and Bylaw is a good language for it to write in. Every file can be checked offline, in seconds, with `Build-Bylaw`, and each mistake comes back as a diagnostic that says where it is and what to write instead. Bylaw's Agent Skill teaches an agent the language, and makes it build every file and fix what the build reports before it finishes.

## Install the skill

In Claude Code:

```text
/plugin marketplace add markwragg/PowerShell-Bylaw
/plugin install bylaw@bylaw
```

The skill is in the [repository](https://github.com/markwragg/PowerShell-Bylaw/tree/main/skills/bylaw), and Claude Code updates it from there. Other agents that read [Agent Skills](https://agentskills.io) can use it too: download [bylaw-skill.zip](../bylaw-skill.zip), the skill for this version, and unzip it into the agent's skills folder. An agent without skills can read [llms.txt](../llms.txt), a map of this site, and [llms-full.txt](../llms-full.txt), the whole language on one page.

The agent needs PowerShell 7.2 or later and Bylaw installed where it runs: `Install-PSResource -Name Bylaw -Prerelease`.

## What the skill tells the agent

- **Before writing:** check that Bylaw is installed, follow the project's existing `.bylaw.ps1` files and `bylaw.json`, and start from a similar built-in policy where there is one.
- **The loop:** write the file with only Bylaw's keywords and values, then build it, in memory:

    ```powershell
    Build-Bylaw -Path ./policies/my-policy.bylaw.ps1 -Restricted -WarningsAsErrors -PassThru
    ```

    Then fix every error and warning, and build again until it is clean. Finally, build the project the way it normally builds, which also checks names across files and initiative members.
- **What to get right:** `Require` describes the compliant state, fields are aliases found with `Get-BylawAlias`, a missing field fails a `Require` unless `-IfPresent`, arrays use `Each` and `Count`, and a policy has one effect, chosen from what the request asks for: `Modify` or `DeployIfNotExists` to configure something, `Audit` or `Deny` to check or block it.

It loads more when it needs it: a cheat sheet of every keyword and `Must` operator, whole files for the common kinds of policy, and how to convert a built-in with `ConvertTo-Bylaw`. Restricted mode matters here: the agent's file may only use Bylaw's keywords and values, so building it can't run anything else ([ADR-0047](../decisions/0047-restricted-mode.md)).

## A real session

This is one session with Claude Code and the skill, on Claude Sonnet, recorded on 2026-12-05. It is shown as it happened, apart from the file paths.

### The request

> Write an Azure Policy with Bylaw that denies network security groups with a rule that allows RDP (port 3389) inbound from the internet. Save it as a .bylaw.ps1 file in the current folder, and make sure it builds.

### The first draft

The agent loaded the skill and read its patterns. The arrays pattern says that security rules can also be created on their own, outside the security group, so its first draft had two policies: one for network security groups, and one for rules created as resources of their own.

```powershell
Policy 'nsg-deny-rdp-from-internet' {

    Properties @{
        DisplayName = 'Network security groups should not allow inbound RDP from the internet'
        Description = 'Denies network security groups with a rule that allows inbound RDP (port 3389) from the internet.'
        Category    = 'Network'
        Version     = '1.0.0'
        Mode        = 'Indexed'
    }

    Parameter Effect -AllowedValues Audit, Deny, Disabled -Default Deny

    Resource 'Microsoft.Network/networkSecurityGroups' {
        Require 'No rule allows inbound RDP from the internet' {
            Each securityRules[*] -Where {
                Field direction | Must -Be 'Inbound'
                Field access | Must -Be 'Allow'
                Field protocol | Must -BeIn 'Tcp', '*'
                AnyOf {
                    Field sourceAddressPrefix | Must -BeIn '*', 'Internet', '0.0.0.0/0', 'Any'
                    Count sourceAddressPrefixes[*] -Where {
                        Element | Must -BeIn '*', 'Internet', '0.0.0.0/0', 'Any'
                    } | Must -BeGreater 0
                }
            } {
                Field destinationPortRange | Must -Not -BeIn '3389', '*' -IfPresent
                Each destinationPortRanges[*] {
                    Element | Must -Not -BeIn '3389', '*'
                }
            }
        }
    }

    Effect (Param Effect)
}

Policy 'nsg-deny-rdp-from-internet-rules' {

    Properties @{
        DisplayName = 'Network security group rules should not allow inbound RDP from the internet'
        Description = 'Denies network security group rules that allow inbound RDP (port 3389) from the internet.'
        Category    = 'Network'
        Version     = '1.0.0'
        Mode        = 'All'
    }

    Parameter Effect -AllowedValues Audit, Deny, Disabled -Default Deny

    Resource 'Microsoft.Network/networkSecurityGroups/securityRules' {
        When {
            Field direction | Must -Be 'Inbound'
            Field access | Must -Be 'Allow'
            Field protocol | Must -BeIn 'Tcp', '*'
            AnyOf {
                Field sourceAddressPrefix | Must -BeIn '*', 'Internet', '0.0.0.0/0', 'Any'
                Count sourceAddressPrefixes[*] -Where {
                    Element | Must -BeIn '*', 'Internet', '0.0.0.0/0', 'Any'
                } | Must -BeGreater 0
            }
        }
        Require 'The rule does not allow inbound RDP' {
            Field destinationPortRange | Must -Not -BeIn '3389', '*' -IfPresent
            Each destinationPortRanges[*] {
                Element | Must -Not -BeIn '3389', '*'
            }
        }
    }

    Effect (Param Effect)
}
```

### The first build

It built the file with `Build-Bylaw -Restricted -WarningsAsErrors -PassThru`, and got four errors:

```text
nsg-deny-rdp-from-internet.bylaw.ps1:23 [Must] BYL1014
  Policy 'nsg-deny-rdp-from-internet' stopped because of an error: Parameter cannot be processed because the parameter name 'BeGreater' is ambiguous. Possible matches include: -BeGreaterThan -BeGreaterOrEqual.
  See https://bylaw.cloud/0.11/reference/Diagnostics-BYL1xxx/#byl1014

nsg-deny-rdp-from-internet.bylaw.ps1:1 [Policy] BYL1006
  Policy 'nsg-deny-rdp-from-internet' has no Effect. Add for example: Effect Deny, Effect (Param Effect), a Modify or Append block, DenyAction Delete, Manual, or AuditIfNotExists or DeployIfNotExists ... { }.
  See https://bylaw.cloud/0.11/reference/Diagnostics-BYL1xxx/#byl1006

nsg-deny-rdp-from-internet.bylaw.ps1:58 [Must] BYL1014
  Policy 'nsg-deny-rdp-from-internet-rules' stopped because of an error: Parameter cannot be processed because the parameter name 'BeGreater' is ambiguous. Possible matches include: -BeGreaterThan -BeGreaterOrEqual.
  See https://bylaw.cloud/0.11/reference/Diagnostics-BYL1xxx/#byl1014

nsg-deny-rdp-from-internet.bylaw.ps1:37 [Policy] BYL1006
  Policy 'nsg-deny-rdp-from-internet-rules' has no Effect. Add for example: Effect Deny, Effect (Param Effect), a Modify or Append block, DenyAction Delete, Manual, or AuditIfNotExists or DeployIfNotExists ... { }.
  See https://bylaw.cloud/0.11/reference/Diagnostics-BYL1xxx/#byl1006

Build-Bylaw: Build failed with 4 errors, shown above.
```

`Must -BeGreater` isn't an operator: PowerShell matches the start of a parameter name, and `BeGreater` starts two of them ([BYL1014](../reference/Diagnostics-BYL1xxx.md#byl1014)). Each policy stopped at that line, before it reached `Effect`, so the BYL1006 errors follow from the first one. From Bylaw 0.12, a policy stopped by an error no longer reports what it seems to be missing, so this build shows only the two BYL1014 errors, each ending "Nothing after this line in the policy was read, so fix this first." The agent changed both to `-BeGreaterThan`.

### The second build

```text
nsg-deny-rdp-from-internet.bylaw.ps1:26 [Must] BYL1010
  -IfPresent is not needed inside Each: element fields are already lenient. Use -Strict to make a missing element field a violation.
  See https://bylaw.cloud/0.11/reference/Diagnostics-BYL1xxx/#byl1010

Build-Bylaw: Build failed with 1 error, shown above.
```

Inside `Each`, a missing element field already passes, so `-IfPresent` there is an error ([BYL1010](../reference/Diagnostics-BYL1xxx.md#byl1010)). The agent removed it from line 26, and kept the one in the second policy, which isn't inside `Each`.

### The third build

```text
Compiled 2 policies from nsg-deny-rdp-from-internet.bylaw.ps1, in 2.5s.
```

The final file is the first draft with three lines changed:

```diff
-                    } | Must -BeGreater 0
+                    } | Must -BeGreaterThan 0
-                Field destinationPortRange | Must -Not -BeIn '3389', '*' -IfPresent
+                Field destinationPortRange | Must -Not -BeIn '3389', '*'
-                } | Must -BeGreater 0
+                } | Must -BeGreaterThan 0
```

The session took 11 turns. The agent finished by saying what it hadn't done, which is worth reading in any session:

> I didn't deploy it or test it against real resources. I only checked that it compiles.
>
> The port check matches `3389` and `*` exactly. A range such as `3380-3400` that happens to include 3389 is not caught.

### The compiled JSON

The first policy compiles to this, as plain JSON (`Build-Bylaw -Format PlainJson`). Bylaw wrote the `count` that finds the security groups breaking the requirement, from the `Each -Where` that describes the compliant state.

??? example "nsg-deny-rdp-from-internet.json"

    ```json
    {
      "name": "nsg-deny-rdp-from-internet",
      "properties": {
        "displayName": "Network security groups should not allow inbound RDP from the internet",
        "mode": "Indexed",
        "description": "Denies network security groups with a rule that allows inbound RDP (port 3389) from the internet.",
        "metadata": {
          "version": "1.0.0",
          "category": "Network"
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
                "equals": "Microsoft.Network/networkSecurityGroups"
              },
              {
                "count": {
                  "field": "Microsoft.Network/networkSecurityGroups/securityRules[*]",
                  "where": {
                    "allOf": [
                      {
                        "field": "Microsoft.Network/networkSecurityGroups/securityRules[*].direction",
                        "equals": "Inbound"
                      },
                      {
                        "field": "Microsoft.Network/networkSecurityGroups/securityRules[*].access",
                        "equals": "Allow"
                      },
                      {
                        "field": "Microsoft.Network/networkSecurityGroups/securityRules[*].protocol",
                        "in": [
                          "Tcp",
                          "*"
                        ]
                      },
                      {
                        "anyOf": [
                          {
                            "field": "Microsoft.Network/networkSecurityGroups/securityRules[*].sourceAddressPrefix",
                            "in": [
                              "*",
                              "Internet",
                              "0.0.0.0/0",
                              "Any"
                            ]
                          },
                          {
                            "count": {
                              "field": "Microsoft.Network/networkSecurityGroups/securityRules[*].sourceAddressPrefixes[*]",
                              "where": {
                                "field": "Microsoft.Network/networkSecurityGroups/securityRules[*].sourceAddressPrefixes[*]",
                                "in": [
                                  "*",
                                  "Internet",
                                  "0.0.0.0/0",
                                  "Any"
                                ]
                              }
                            },
                            "greater": 0
                          }
                        ]
                      },
                      {
                        "anyOf": [
                          {
                            "field": "Microsoft.Network/networkSecurityGroups/securityRules[*].destinationPortRange",
                            "in": [
                              "3389",
                              "*"
                            ]
                          },
                          {
                            "count": {
                              "field": "Microsoft.Network/networkSecurityGroups/securityRules[*].destinationPortRanges[*]",
                              "where": {
                                "field": "Microsoft.Network/networkSecurityGroups/securityRules[*].destinationPortRanges[*]",
                                "in": [
                                  "3389",
                                  "*"
                                ]
                              }
                            },
                            "greater": 0
                          }
                        ]
                      }
                    ]
                  }
                },
                "greater": 0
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

## How well it works

Bylaw measures the skill with an evaluation: an agent is asked for each of 40 built-in Azure policies by its display name and description, with the skill and without it, and the rule the agent's file compiles to is compared with the built-in's by meaning. The [evaluation's README](https://github.com/markwragg/PowerShell-Bylaw/blob/main/build/eval/README.md) says how it works and how to run it.

The first full run, on 2026-12-08 with Bylaw 0.12.0 and Claude Code's default model:

| | With the skill | Without it |
|---|---|---|
| Compiled cleanly, in restricted mode | 40 of 40 | 40 of 40 |
| The same rule as the built-in, as scored | 11 of 40 | 12 of 40 |
| Right or defensible, read by hand | 22 of 40 | 23 of 40 |
| Turns per policy, on average | 9.7 | 12.9 |
| Time per policy, on average | 1.5 minutes | 2.6 minutes |
| Cost per policy, on average | $0.29 | $0.43 |

The scored figure is low because it asks for Microsoft's exact rule, and most built-ins test something their description doesn't say: Event Hub's policy also checks the namespace's network rule set, and the Azure Backup policy leaves out Databricks and OpenShift machines. Read by hand, each miss was put in one of five classes:

- **Unstated (14 with the skill, 15 without):** the built-in tests something its name and description don't mention, so no agent could be expected to write it.
- **Equivalent (8 each):** the agent's rule behaves the same in Azure, but the scorer can't prove it, most often a boolean setting tested with `Must -Be $true`.
- **A fair reading (3 each):** the request reads either way, such as whether "Webapp slots" includes function app slots.
- **No rule asked for (1 each):** the request is only a compliance control's ID.
- **A mistake (3 with the skill, 1 without):** the request says it and the agent got it wrong. All four were the effect: a request to configure a setting written as `Audit` or `AuditIfNotExists`, where the built-in fixes it with `Modify` or `DeployIfNotExists`.

So where the request says what to test, agents got 22 of 25 right with the skill, and 23 of 24 without. The skill didn't make agents more accurate, since without it they still had Bylaw's help and diagnostics; it got them there in a quarter fewer turns, at about two thirds of the cost. Its three mistakes came from its own advice, which only gave `Audit` and `Deny` as an assignable effect. It now says to choose the effect from what the request asks for, and with that change, all 12 of the sample's "Configure" built-ins were written with the right effect, against 9 of 12 before.

Treat these figures as a trend, not a pass mark: the sample is small, and the classes are one reviewer's judgement.

## Reviewing what an agent writes

A file that builds is valid, not necessarily right. Before you deploy one:

- **Read the `Require` blocks as sentences.** They say what a compliant resource has, so they read as the policy's intent: the first draft above says "no inbound Allow rule from the internet has port 3389".
- **Read the compiled JSON's diff** in the pull request, as you would any policy change. Build in a pipeline without Azure credentials, in restricted mode ([Bylaw in a pipeline](building.md#bylaw-in-a-pipeline)).
- **Ask the agent what it left out.** The session above doesn't catch port ranges such as `3380-3400`. Testing whether a range contains a port takes an ARM expression in a value condition, as some built-ins do ([Raw conditions](raw-conditions.md) and `Arm`), so whether it is worth it is your call.
- **Assign it with `Audit` first,** and look at what it reports, before you change it to `Deny`.
