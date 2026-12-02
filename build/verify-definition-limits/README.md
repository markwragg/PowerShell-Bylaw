# Definition limit verification

A developer-only tool for [#118](https://github.com/markwragg/PowerShell-Bylaw/issues/118). It is not part of the Bylaw module and is never shipped. Bylaw itself never deploys anything ([ADR-0007](../../docs/adr/0007-compile-only.md)).

Some built-in definitions go over limits that Learn documents and Bylaw enforces. This script asks Azure whether it applies them to a custom definition:

* **BYL3002:** a display name over 128 characters, on a policy and an initiative.
* **BYL3003:** a description over 512 characters, on a policy and an initiative.
* **BYL3007:** a metadata value over 1,024 characters, as a string or an object, and the size of the whole `metadata`.
* **BYL3064:** Modify on an alias marked Modifiable by default, on one marked Modifiable only on some API versions' paths, and on one marked Modifiable nowhere.

Each limit has a control case just inside it, which must be accepted for a rejection outside it to mean anything.

## What it creates

Policy and initiative definitions at subscription scope, from raw JSON, since Bylaw refuses to build them. Every name starts with `bylaw-verify-limits`. Nothing is assigned. Definitions cost nothing.

## Requirements

* PowerShell 7.2 or later, and Az.Accounts.
* `Connect-AzAccount` already run, with rights to create policy definitions in the sandbox subscription (for example Resource Policy Contributor).

## Usage

```powershell
$verify = @{ SubscriptionId = '<sandbox subscription id>' }

./Invoke-DefinitionLimitVerification.ps1 -Action Deploy @verify -WhatIf   # preview
./Invoke-DefinitionLimitVerification.ps1 -Action Deploy @verify
./Invoke-DefinitionLimitVerification.ps1 -Action Remove @verify
```

`Deploy` writes `limit-results.md` and `limit-results.json` to `out/` (or `-OutputPath`), which is not committed. Each row has the case, whether Azure accepted it, the lengths Azure stored, and Azure's message for a rejection.

## Results on 2026-12-02 (API 2023-04-01)

| Check | Azure on a custom definition | Bylaw |
|---|---|---|
| BYL3002 | Rejects a display name over 128 characters, on a policy or an initiative: "allowed maximum length: '128'". | Stays an error. |
| BYL3003 | Rejects a description over 512 characters, on a policy or an initiative. | Stays an error. |
| BYL3007 | Accepts a metadata value of 1,025 or 4,096 characters, as a string or an object. Rejects the whole `metadata` over 65,536 bytes (`PolicyEntityMetadataTooLarge`), counting two bytes per character of its JSON: 32,768 characters is accepted, 32,769 isn't. | Checks the whole metadata against 32,768 characters, not each value against 1,024. |
| BYL3064 | Accepts Modify on `Microsoft.MachineLearningServices/workspaces/computes/disableLocalAuth`, which is Modifiable on its paths but has no default metadata. Rejects it on `Microsoft.Storage/storageAccounts/primaryEndpoints.blob`, which is Modifiable nowhere (`InvalidPolicyRuleModifyDetails`). | Stays an error. `Update-BylawAliasCache` now reads Modifiable from the paths too. |

So the built-ins over the display name and description limits are allowed them because they're built-in, and `ConvertTo-Bylaw` is right to report them as breaking a check (BYL6013).
