# Caller identity verification

A developer-only tool behind [ADR-0044](../../docs/adr/0044-caller-identity.md). It is not part of the Bylaw module and is never shipped (ADR-0007).

Learn doesn't say how Azure Policy evaluates `requestContext().identity` when a claim is missing, which claim names it accepts, or which effects it accepts with one, and what it does say about effects is wrong. This script measures them in a sandbox subscription, with IP filtering, `requestContext().clientIpAddress`, too.

## How it measures

Compliance scans of an identity condition are `NotApplicable`, so the script measures at request time instead. Each case is a Deny definition whose rule is `type == routeTables AND name == rt-<case> AND <condition under test>`, assigned to a resource group. Creating `rt-<case>` is **denied** when the condition is true, and **allowed** when it is false. The DenyAction cases do the same for deleting a route table that exists before the assignment, and the Modify control adds a tag to the one it creates.

The script first decodes the caller's own ARM token, so present claims are compared against their real values. It then probes which claim names Azure accepts, and which effects it accepts with an identity condition, literal and in a parameter, by creating a definition for each and deleting it at once: Azure rejects either when the definition is created. `-SkipClaimProbe` uses the claim names measured on 2026-12-06 instead.

With `-ServicePrincipal`, it also creates a temporary app registration with a secret that expires the next day, gives it Network Contributor on the resource group, and measures the `app-*` cases with its token, called directly, so your Az context is left alone. It deletes the app registration at the end, even if the run fails, and removes it from the deleted items.

Assignments reach Resource Manager's instances at different times, so the script waits for a control case, with no identity condition, to be denied 3 times in a row, a minute apart. It then measures twice, 10 minutes apart. A case whose passes disagree wasn't active for the first: on 2026-12-06 several were allowed in the first pass and denied in the second, after the control had been denied 3 times, so the second pass decides.

## What it creates

All free, and removed at the end unless `-KeepResources` is given:

* a resource group, `rg-bylaw-verify-caller`, and route tables in it;
* a Deny, DenyAction or Modify definition per case, `bylaw-caller-<case>`, at subscription scope, each assigned to the resource group; the Modify assignment's managed identity gets Tag Contributor on the resource group;
* while probing, one definition at a time, `bylaw-caller-probe` and `bylaw-caller-effect-probe`, deleted straight away;
* with `-ServicePrincipal`, an app registration, `bylaw-caller-verify-<time>`, and its service principal, which gets Network Contributor on the resource group.

## Running it

```powershell
Connect-AzAccount   # then select the sandbox subscription
./build/verify-caller-identity/Invoke-CallerIdentityVerification.ps1
./build/verify-caller-identity/Invoke-CallerIdentityVerification.ps1 -Case 'missing-*'   # some cases, and the controls
./build/verify-caller-identity/Invoke-CallerIdentityVerification.ps1 -ServicePrincipal -SkipClaimProbe
```

It needs PowerShell 7.2 or later and Az.Accounts only: every call is `Invoke-AzRestMethod`, or a REST call with a token Az.Accounts gives, so Azure's own error messages are recorded. `-ServicePrincipal` needs permission to create an app registration, and the Modify control needs permission to assign roles on the resource group. A run takes 20 to 45 minutes, mostly waiting for the assignments. Results go to `out/`, which is ignored by git: they hold the claim names in your token, but not their values.

`-MissingClaim` names a claim Azure accepts that your requests don't have. It defaults to `xms_mirid`, a managed identity's resource ID, which a user never has. A claim missing from the token by one name can reach policy by another: `amr` is there as `http://schemas.microsoft.com/claims/authnmethodsreferences`. The `missing-exists-*` cases show whether the claim is really missing.

## Results

Measured on 2026-12-06 in `uksouth`, in four runs: as a user signed in to Az PowerShell, then with a temporary service principal, then the effect probe and the list forms, then what `Audit` and `AuditAction` record. For those, the script waits `-ActivityLogDelayMinutes` after the passes and reads the resource group's activity log for policy events naming each case's assignment. ADR-0044 records the results and what Bylaw does about them.
