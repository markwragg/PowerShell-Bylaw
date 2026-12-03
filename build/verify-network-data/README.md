# Microsoft.Network.Data verification

A developer-only tool for [#152](https://github.com/markwragg/PowerShell-Bylaw/issues/152) and [ADR-0056](../../docs/adr/0056-network-data-mode.md). It is not part of the Bylaw module and is never shipped. Bylaw itself never deploys anything ([ADR-0007](../../docs/adr/0007-compile-only.md)).

Azure Virtual Network Manager uses policies in the `Microsoft.Network.Data` mode to add virtual networks to a network group, with the `addToNetworkGroup` effect. Learn documents the policy's shape, but not what else the mode allows. Azure checks a definition's mode, effect, details and fields when the definition is created, so this script asks Azure directly, and then checks that Azure accepts what Bylaw builds.

## What it creates

* A resource group, `rg-bylaw-verify-nwdata` by default, with a network manager scoped to the subscription for connectivity, and one empty network group. The network manager manages no virtual networks. Azure checks that whoever creates an `addToNetworkGroup` definition can join the group it names, so the group must exist.
* One policy definition per case, at subscription scope, from raw JSON. Each is deleted as soon as Azure has accepted it. Nothing is assigned.
* Two definitions built by Bylaw from [network-avnm-production-group](../../examples/network/network-avnm-production-group.bylaw.ps1), in plain JSON and EPAC, with `-Restricted`, pointed at the real network group. They're deleted the same way.

`-Action Remove` deletes the resource group, the network manager and group, and any definition left behind.

## Requirements

* PowerShell 7.2 or later, Az.Accounts and Az.Resources.
* `Connect-AzAccount` already run, with rights to create resource groups, network managers and policy definitions in the sandbox subscription.

## Usage

```powershell
$verify = @{ SubscriptionId = '<sandbox subscription id>' }

./Invoke-NetworkDataVerification.ps1 -Action Deploy @verify -WhatIf   # preview
./Invoke-NetworkDataVerification.ps1 -Action Deploy @verify
./Invoke-NetworkDataVerification.ps1 -Action Remove @verify
```

`Deploy` writes `network-data-results.md` and `network-data-results.json` to `out/` (or `-OutputPath`), which is not committed. Each row has the case, the outcome recorded below, the outcome now, and Azure's message for a rejection.

## Results on 2026-12-03 (policy API 2023-04-01)

All 34 cases came out as recorded here.

| Question | Azure on a custom definition |
|---|---|
| Effects | Accepts `addToNetworkGroup`, in any casing, and `disabled`, with or without `details`. Rejects `audit`, `deny` and `modify` (`InvalidPolicyRuleDataEffect`: "The supported effects are 'addToNetworkGroup'"). |
| The effect in another mode | Rejects `addToNetworkGroup` under `All` and `Indexed` (`InvalidPolicyRuleEffect`). |
| `details` | Required, with exactly `networkGroupId` (`InvalidPolicyRuleEffectDetails`). |
| `networkGroupId` | Must match `^/subscriptions/<guid>/resourceGroups/<name>/providers/Microsoft.Network/networkManagers/<name>/networkGroups/<name>$`, ignoring case, so `[parameters('...')]` is rejected. The group must exist and the caller must be able to join it (`LinkedAuthorizationFailed` for one that doesn't exist). |
| Fields | Accepts `id`, `name`, `location` and `tags`, as `tags`, `tags.name` and `tags['name']`, besides `type`. Rejects `fullName`, `kind` and `identity.type` (`InvalidPolicyAliasFormat`: "must be one of 'id, name, type, location, tags'"), and every alias (`InvalidPolicyDataAlias`: "The supported aliases are ''"). |
| Value conditions | Accepts `resourceGroup()` and value counts. |
| Resource types | Doesn't check the type: subnets, network security groups and storage accounts are all accepted. A network group holds virtual networks or subnets. |
| Effect parameter | Doesn't check its allowed values or default: `addToNetworkGroup` and `Audit`, with `Audit` as the default, is accepted. |
| What Bylaw builds | Accepts the example in both formats. |

So Bylaw allows the mode only with `AddToNetworkGroup`, checks the network group ID's form, refuses a parameter for it, allows only the five fields, and reports an effect parameter that allows anything but `addToNetworkGroup` and `Disabled`: Azure accepts such a definition, but the mode supports no other effect. What an assignment that chooses `Audit` does wasn't measured.
