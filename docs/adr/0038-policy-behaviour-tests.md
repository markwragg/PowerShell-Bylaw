---
status: accepted
date: 2026-12-08
decision-makers: Bylaw maintainers
---

# Policies are tested against example resources with a local evaluator

## Context and Problem Statement

`Build-Bylaw` checks that a policy is valid: aliases exist, operators and parameters fit, and Azure's limits hold. It can't check that a policy means what its author intended. A policy that compiles to exactly what was written passes every check, even when what was written is wrong. For example, an NSG policy whose `AnyOf` held an `AllOf` of "no management port" and "no internet source" denied every internet rule on any port, and every management-port rule from any source, when the intent was rules that are both.

Today the only ways to test behaviour are snapshot tests, which catch changes but not mistakes, and deploying to a sandbox subscription, which is slow and needs Azure access (README, Testing policies). Pester users expect to write `It 'denies SSH from the internet'` with an example resource and run it locally. How can a policy be tested against example resources without Azure?

## Decision Drivers

* Tests read like the rest of Bylaw: Pester, with example resources and plain assertions.
* No Azure connection, no deployment and no cost, so tests run on every change.
* The evaluator gives the answer Azure would, or says it can't: a wrong "compliant" is worse than no answer.
* Its agreement with Azure is checked against Azure, as the missing-field behaviour was (ADR-0004).

## Considered Options

* A local evaluator in Bylaw, with Pester assertions
* Sandbox tests only, with helper commands to deploy, scan and clean up
* An external policy engine

## Decision Outcome

Chosen option: "A local evaluator in Bylaw, with Pester assertions", because it is the only option that runs on every change and reads like a Pester test. Sandbox tests stay the final proof, and verify the evaluator itself.

Reviewed on 2026-12-08, which settled the questions the SPEC listed before acceptance: the command is `Test-BylawCompliance`; the alias paths ship in a data file of their own, read only by the evaluator; an inconclusive result fails a Pester assertion; the ARM functions below come first; and Modify, Append and the IfNotExists effects report whether remediation would be triggered. PSRule for Azure was checked again (see An external policy engine). Accepted on 2026-12-08.

### Writing a test

```powershell
Describe 'nsg-inbound-ports-deny' {
    BeforeAll {
        $policy = Build-Bylaw ./policies/nsg-inbound-ports-deny.bylaw.ps1 -PassThru
    }

    It 'denies SSH from the internet' {
        $nsg = @{
            type       = 'Microsoft.Network/networkSecurityGroups'
            name       = 'nsg-test'
            properties = @{
                securityRules = @(
                    @{ properties = @{ direction = 'Inbound'; access = 'Allow'; sourceAddressPrefix = 'Internet'; destinationPortRange = '22' } }
                )
            }
        }
        $nsg | Should -ViolatePolicy $policy
    }

    It 'allows SSH from the corporate network' {
        $nsg.properties.securityRules[0].properties.sourceAddressPrefix = '10.0.0.0/8'
        $nsg | Should -BeCompliantWith $policy
    }
}
```

* An example resource is a hashtable or JSON in the shape Azure Resource Manager returns: `type`, `name`, `location`, `tags`, `kind` and `properties`. That's what `Get-AzResource -ExpandProperties` and the portal's JSON view show, so a real resource can be copied into a test.
* **`Test-BylawCompliance -Policy <result or JSON> -Resource <resource> [-Parameters @{...}]`** evaluates one resource and returns whether the policy applies to it, its result, `Compliant`, `NonCompliant` or `Inconclusive`, and a trace: each condition with the value it read and its result, so a failing test shows why. `-Parameters` gives assignment values; otherwise each parameter's default is used. A policy that doesn't apply gives `NotApplicable`, added on 2026-12-08 when the command was built, with `Applies` false, so `Should -NotApplyTo` has a result to check; whether a policy applies follows Microsoft's documented applicability logic.
  * Named on 2026-12-08. `Test-Bylaw` (ADR-0061) checks files, so `Test-BylawPolicy` beside it would read as the same check on one policy. `Invoke-BylawTest` would suggest a runner for a set of tests, which is Pester's job here. `Test-BylawCompliance` says what it answers: whether a resource complies.
* **`Should -BeCompliantWith`** and **`Should -ViolatePolicy`** are registered with `Add-ShouldOperator` when Pester is loaded, and show the trace on failure. Since 2026-12-16 the result also has a `Summary`, the rule in plain English with the parameter values used, which a failed assertion shows before the trace. **`Should -NotApplyTo`** checks the type condition and `When`.
* **An inconclusive result fails each assertion**, with a message naming what the evaluator couldn't evaluate, such as the ARM expression, and the trace. It doesn't pass, since a wrong "compliant" is worse than no answer, and it isn't marked inconclusive or skipped in Pester, which a CI summary shows only as a count that is easy to miss. A test that expects it can call `Test-BylawCompliance` and check `Result` is `Inconclusive`.

### What the evaluator covers first

* The `if` condition of policies built by Bylaw, or of any policy JSON: `allOf`, `anyOf`, `not`, every field operator, value conditions, `count` over fields and values with `where` and `current()`, and `[*]` fields, with Azure's documented and verified behaviour for missing fields, case and types.
* Reserved fields: `name`, `fullName`, `type`, `location`, `kind`, `id`, `tags`, `identity.*` and `extendedLocation.*`.
* ARM expressions: `parameters()`, `field()`, `current()`, `concat()`, `length()`, `empty()`, `equals()`, `not()`, `and()`, `or()`, `if()`, `toLower()` and `toUpper()`, and `resourceGroup()` and `subscription()` from optional `-ResourceGroup` and `-Subscription` hashtables. Anything else makes the result **inconclusive**, with the expression in the trace, never a guess.
* The result for the effect: Audit and Deny report compliant or not; Disabled reports that the policy doesn't apply. For Modify and Append, the result is whether remediation would be triggered; the operations aren't applied, so a test can't check the resource they would produce (see Later). AuditIfNotExists and DeployIfNotExists need the related resources too, so `-Related` takes them, and the existence condition is evaluated against each; the result is whether the related resource is missing, and so whether a deployment would be triggered, not what the deployment would create. Confirmed on 2026-12-08. Built on 2026-12-08: the related resources considered are those Azure would query, by type, scope and name, and within the existence condition `field()` reads the evaluated resource, which the conformance suite confirmed against Azure on 2026-12-08. Built on 2026-12-09: DenyAction reports compliant or not, as Deny does, for the request to delete the resource; and `-RequestContext` gives `requestContext()` the request a resource is made in, for a policy on the caller (ADR-0044), with `contains`, `tryGet`, `split`, `coalesce` and `ipRangeContains`. Built on 2026-12-09, from Learn and not yet recorded in Azure: `indexOf`, `lastIndexOf` and `string`, which the Azure Landing Zones Library's Deny-APIM-TLS uses; the conformance suite has cases for the next recording. Built on 2026-12-17, from Learn: `less`, `lessOrEquals`, `greater` and `greaterOrEquals`, of two numbers or two strings, compared ordinally, for a Modify operation's condition on `requestContext().apiVersion` (ADR-0069).

### Alias paths

Reading a field from a resource needs each alias's path in the resource JSON, such as `properties.minimumTlsVersion` for `Microsoft.Storage/storageAccounts/minimumTlsVersion`. The alias snapshot stores alias names and flags, not paths. A path that differs by API version uses the default path, as Azure does for resources without an explicit version. An alias with no path makes the result inconclusive.

Decided on 2026-12-08: the paths ship in a data file of their own beside the alias snapshot, not in it, named as the snapshot is with `.paths.json` in place of `.json`: `src/Data/aliases.paths.json` for the bundled `aliases.json`. Like the snapshot, it groups aliases by resource type, so a limited cache's paths are used over the bundled ones as its snapshot is (ADR-0008).

* **Only the evaluator reads it.** Every build loads the alias snapshot, and the paths would add about 11 MB to it, uncompressed, that no build uses. Kept apart, a build loads nothing more than it does today, and `Test-BylawCompliance` reads the paths the first time it runs in a session. Measured on 2026-12-08: a paths file of 80,000 aliases takes 0.8 seconds to read the first time, and importing the module takes no longer.
* **The download grows by about 0.56 MB**, the gzipped size measured from azure-policy-evaluator's data, since the PowerShell Gallery package is compressed.
* **The snapshot's format doesn't change.** It was to gain each alias's type and attributes, read-only, required or conditional (#78), in a version 2. Checked against `Get-AzPolicyAlias` on 2026-12-08: the attributes Azure reports are only `None` and `Modifiable`, and the snapshot already keeps `modifiable` and each alias's type, when Azure gives one, in version 1. So there is nothing for a version 2 to carry, and read-only, required and conditional fields need another source, if one exists. Azure gives a default path for every alias it was checked on: 747 of 747 in `Microsoft.Storage`.
* **`Update-BylawAliasCache` and the data refresh write both** from the same `Get-AzPolicyAlias` call, so they always come from the same aliases. A user's own snapshot, from `aliasCache` in `bylaw.json`, gets a paths file beside it, found by name; without one, the evaluator uses the bundled paths, and an alias missing from them makes the result inconclusive.

The same mapping is already used by [azure-policy-evaluator](https://github.com/JanneMattila/azure-policy-evaluator) (MIT), checked 2026-11-30: its generator script takes `DefaultPath` for each alias from `Get-AzPolicyAlias -ListAvailable` and skips aliases without one, giving about 65,000 aliases, an 11 MB CSV or 0.56 MB gzipped. That gives an idea of how much the snapshot will grow. It ignores version-specific paths, as planned here. Unlike the plan here, an alias it can't find is read as a raw JSON path, which finds nothing, so the field counts as missing instead of making the result inconclusive.

### Keeping it honest

* A conformance suite of example resources and expected results, one case per operator, missing-field case, count form and expression, runs with the unit tests.
* A sandbox script, like `build/verify-missing-field`, deploys the same cases to Azure, assigns the policies with Audit, and records Azure's compliance results. The suite's expected results come from that run, not from reading the documentation, and are re-run when the evaluator changes.

### Consequences

* Good, because policy authors can test behaviour on every change, in the Pester style Bylaw already uses.
* Good, because a failing test shows which condition gave which result.
* Good, because the evaluator works on any policy JSON, so it can also test policies not written in Bylaw, such as built-ins and the Azure Landing Zones Library.
* Bad, because the evaluator is a second implementation of Azure's semantics, which can drift from Azure. The sandbox conformance runs and "inconclusive" for anything unsupported limit the risk, but don't remove it.
* Bad, because the module grows by the alias paths, about 0.56 MB to download, though builds don't load them.

### Confirmation

The conformance suite passes, and its expected results match a recorded sandbox run. The README's Testing policies section is updated with behaviour tests.

## Pros and Cons of the Options

### A local evaluator in Bylaw, with Pester assertions

* Good, because tests are fast, free and run anywhere.
* Bad, because its correctness depends on matching Azure, which needs its own verification.

### Sandbox tests only, with helper commands to deploy, scan and clean up

* Good, because Azure is the real evaluator, so there's nothing to drift.
* Bad, because a compliance scan takes minutes, needs a subscription and credentials, and can't run on every change or in a fork's pull request.

### An external policy engine

* Good, because someone else maintains the semantics.
* Bad, because the nearest candidate, PSRule for Azure, converts policy assignments into its own rules in a preview feature, so it would need assignments rather than definitions, cover what its converter supports, and add a dependency whose results Bylaw can't explain in a trace. Checked again on 2026-12-08, against version 1.47.0 (December 2025) and the v1.48.0 pre-release: "policy as rules" is still marked experimental. It converts assignments, exported from Azure with `Connect-AzAccount`, not definitions. It evaluates expanded Bicep and ARM templates, not example resources. It skips data-plane modes and `Disabled` policies. Its documentation says nothing of the conditions, `count`, missing fields or ARM functions it covers, and it has no per-condition trace. Nothing there changes the decision.
* Bad, because the other candidate, [azure-policy-evaluator](https://github.com/JanneMattila/azure-policy-evaluator) (`ape`), checked 2026-11-30, gives wrong answers where this ADR needs "inconclusive". A missing property makes every condition false, whatever the operator, where Azure makes `notEquals` and `exists: false` true (ADR-0004). A `[*]` field outside a `count` holds when any element matches, where Azure needs every element to (ADR-0041). Of the template functions, only `parameters()` is implemented, and only string, int and bool values are compared. It is also a .NET 9 CLI with no releases or library API, which Bylaw would have to ship per platform and whose console output it would have to parse. Its README calls it experimental, and its last commit was in January 2025. Its alias-path approach matches this ADR's (see Alias paths). Its samples could seed conformance cases, but their expected results would still need a sandbox run.

## Later

* Applying Modify and Append operations, to test the remediated resource against the rule.
* Generating example resources from a policy's conditions, to cover each branch.
