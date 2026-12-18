# Testing policies

`Build-Bylaw` already rejects many mistakes: misspelled aliases, invalid operators, undeclared parameters and Azure's limits. A build that passes means the policy is valid, not that it does what you meant. Three kinds of test help with that:

| Test | Answers | Needs |
|---|---|---|
| [Snapshot](#snapshot-tests-did-the-output-change) | Did the compiled JSON change? | Pester |
| [Behaviour](#behaviour-tests-does-the-policy-do-what-you-meant) | Does the policy pass the resources it should, and catch the ones it should? | Pester 5 or later |
| [Sandbox](#sandbox-tests-does-azure-do-what-you-expect) | Does Azure do what you expect? | An Azure subscription |

## Snapshot tests: did the output change?

Commit the compiled JSON beside your sources, or in your EPAC `Definitions` folder, and have a Pester test fail when a build produces anything different. The output is deterministic, so any difference is a real change, and reviewing the JSON diff in a pull request shows what a change to a policy does to its rule.

```powershell
# tests/Policies.Tests.ps1
BeforeDiscovery {
    Import-Module Bylaw
    # -PassThru without -OutputPath compiles in memory and writes nothing.
    $script:Results = Build-Bylaw -Path "$PSScriptRoot/../policies" -PassThru -WarningAction SilentlyContinue |
        ForEach-Object { @{ Name = $_.Name; Json = $_.Json; Warnings = @($_.Warnings) } }
}

Describe '<Name>' -ForEach $Results {
    It 'matches the approved definition' {
        $approved = Get-ChildItem -Path "$PSScriptRoot/../Definitions" -Recurse -Filter "$Name.json" | Select-Object -First 1
        $approved | Should -Not -BeNullOrEmpty -Because "$Name needs an approved definition"
        $Json | Should -BeExactly ([System.IO.File]::ReadAllText($approved.FullName))
    }

    It 'compiles without warnings' {
        # Allow warnings you have accepted, e.g. BYL3041 for a policy that denies a whole resource type.
        @($Warnings | Where-Object { $_ -notmatch ' BYL3041: ' }) | Should -BeNullOrEmpty
    }
}
```

To approve a change, rebuild into the committed folder and review the diff:

```powershell
Build-Bylaw ./policies -OutputPath ./Definitions/policyDefinitions
git diff ./Definitions
```

Bylaw writes LF line endings. Add `*.json text eol=lf` to `.gitattributes`, so a Windows checkout doesn't convert the approved files to CRLF and fail the comparison.

A snapshot test catches regressions, but not a rule that is wrong from the start: a policy that compiles to exactly what you wrote passes, even when what you wrote isn't what you meant.

## Behaviour tests: does the policy do what you meant?

A behaviour test checks example resources against a built policy, without Azure. You write a resource that should comply and one that shouldn't, and the test says whether the policy agrees. It runs in seconds, so it can run on every change, beside your snapshot tests.

### A first test

Put the test beside the policy, as `storage-require-secure-transfer.Tests.ps1`:

```powershell
BeforeAll {
    Import-Module Bylaw -Force
    $policy = Build-Bylaw "$PSScriptRoot/storage-require-secure-transfer.bylaw.ps1" -PassThru
}

Describe 'A storage account' {
    It 'complies with HTTPS only and TLS 1.2' {
        @{
            type       = 'Microsoft.Storage/storageAccounts'
            name       = 'st1'
            properties = @{ supportsHttpsTrafficOnly = $true; minimumTlsVersion = 'TLS1_2' }
        } | Should -BeCompliantWith $policy
    }

    It 'is audited when it allows HTTP' {
        @{
            type       = 'Microsoft.Storage/storageAccounts'
            name       = 'st1'
            properties = @{ supportsHttpsTrafficOnly = $false; minimumTlsVersion = 'TLS1_2' }
        } | Should -ViolatePolicy $policy
    }
}
```

Run it with `Invoke-Pester`. You need Pester 5 or later, which PowerShell 7 doesn't include: install it with `Install-Module Pester -MinimumVersion 5.0 -Scope CurrentUser`. Bylaw itself doesn't need Pester, so installing Bylaw doesn't install it.

`Import-Module Bylaw -Force` goes in `BeforeAll`. There it runs after Pester has loaded, so Bylaw adds its assertions to `Should`. Without `-Force`, a Bylaw already imported in the session, such as from your profile, isn't imported again, and the assertions may be missing.

### Writing a first file with New-BylawTest

`New-BylawTest` writes a first file of tests for you, beside each `.bylaw.ps1` file, named as it is with `.Tests.ps1`:

```powershell
New-BylawTest ./policies/storage-require-secure-transfer.bylaw.ps1   # one file
New-BylawTest ./policies                                             # every file without tests
New-BylawTest ./definitions/deny-public-ip.json                      # a policy definition's JSON
```

A policy definition written as JSON, such as one from the portal or the Azure Landing Zones Library, gets tests too when you give its file: `deny-public-ip.json` gets `deny-public-ip.Tests.ps1`, whose tests read the JSON file as it is, with no build. A folder gives only its `.bylaw.ps1` files, as the JSON beside them is usually what they build. A policy set definition is refused: an initiative's behaviour is its policies'.

For each policy, it reads which fields the rule reads and the values its conditions suggest, and evaluates example resources with `Test-BylawCompliance` until it finds:

- a resource that complies;
- for each field, a change that makes the resource violate the policy, or puts it out of the policy's reach;
- for `AuditIfNotExists` and `DeployIfNotExists`, a related resource that satisfies the existence condition, and the changes to it that make the resource violate the policy.

For a `Modify` or `Append` policy, each violation it finds is tested with `Should -BeRemediatedBy` when the operations fix it (see [Remediation](#remediation)). When they leave the resource non-compliant, the test is marked TODO and fails, as that is usually a mistake in the operations: fix them, or, if it's intended, assert `Should -Not -BeRemediatedBy`. When Azure would deny the request, or `Test-BylawCompliance` can't apply an operation, the test is `Should -ViolatePolicy`, with a comment that says why.

Every test it writes has been checked, so the file passes as it is. It's a start, not a finished set: rename the tests for what they mean, change the values to ones that matter to you, and add the cases it couldn't find. Where it can't find a violation, such as one that needs more items in an array, it writes a test marked TODO, which fails until you fill it in. For a policy on the caller, it writes a `New-RequestContext` function beside the resource's, and changes the request as it changes the resource. When the policy reads `requestContext().apiVersion`, such as in a `Modify` operation's condition, the request's `apiVersion` is one the policy's comparisons of it take: a recent one, `2023-05-01`, when they take it, as `[greaterOrEquals(requestContext().apiVersion, '2019-04-01')]` does, and otherwise one beside a version they name. A comment names the policy's cut-offs. Change it to the version your deployments use: Bylaw doesn't know which API versions have which properties. 

For a policy `Test-BylawCompliance` can't decide, such as one with a `Manual` effect, a comment says why instead.  A test file that exists is left as it is; `-Force` replaces it, and `-PassThru` returns the text without writing anything.

In VS Code, the [Bylaw extension](https://marketplace.visualstudio.com/items?itemName=Bylaw.bylaw) does the same from **Bylaw: Create Behaviour Test**, on the command palette or a `.bylaw.ps1` file's right-click menu, and its `bylaw-test` snippets insert a test file or a single test.

### The assertions

| Assertion | Passes when |
|---|---|
| `Should -BeCompliantWith $policy` | The policy applies to the resource, and the resource complies. |
| `Should -ViolatePolicy $policy` | The policy applies to the resource, and the resource doesn't comply. |
| `Should -NotApplyTo $policy` | The policy doesn't apply to the resource: another type, a `When` that excludes it, or an assignment that sets the effect to `Disabled`. |
| `Should -BeRemediatedBy $policy` | A `Modify` or `Append` policy doesn't comply, and the resource it would produce does. See [Remediation](#remediation). |

Each takes the same parameters as [Test-BylawCompliance](../reference/Test-BylawCompliance.md): `-Parameters`, `-Related`, `-ResourceGroup`, `-Subscription`, `-RequestContext` and `-AliasCachePath`. They are explained below.

What "doesn't comply" means depends on the effect:

- **`Deny`:** Azure would deny the request.
- **`Audit`:** Azure would report the resource.
- **`DenyAction`:** Azure would deny a request to delete the resource, and report it as protected.
- **`Modify` and `Append`:** Azure would change the request. `Should -BeRemediatedBy` checks the resource it would produce. See [Remediation](#remediation).
- **`AuditIfNotExists` and `DeployIfNotExists`:** no related resource satisfies the existence condition. See [Related resources](#related-resources).

Whether a policy applies follows Azure's rules. For most effects, only the `type`, `name` and `kind` conditions decide it. A resource of another type isn't evaluated, so it is `NotApplicable`, not compliant. For `AuditIfNotExists` and `DeployIfNotExists`, the whole `if` decides.

### Example resources

A resource is in the shape Azure Resource Manager returns: `type`, `name`, and the `properties` the policy's aliases read, with `location`, `tags`, `kind` and `id` where the policy reads them. You only need the parts the policy reads.

You can write it as a hashtable, as above, or give JSON text, or an object from `ConvertFrom-Json`. The JSON view of a resource in the Azure portal is in this shape, and so is a resource from `Get-AzResource` with `-ExpandProperties`:

```powershell
$resource = Get-AzResource -ResourceId $id -ExpandProperties
$resource | Should -BeCompliantWith $policy
```

Without `-ExpandProperties`, `Get-AzResource` returns no properties, and Bylaw warns. The objects from commands such as `Get-AzStorageAccount` have property names of their own, not ARM's, so Bylaw refuses them, and the error says to use `Get-AzResource` instead.

A string that looks like a date, such as a tag's `2026-12-31T00:00:00.000Z`, is read as it is written from JSON text. `ConvertFrom-Json` turns it into a date, unless PowerShell 7.5 or later is given `-DateKind String`, and Bylaw reads that date as `2026-12-31T00:00:00Z`. So give a resource with such values as JSON text or a hashtable.

A test usually needs many resources that differ in one property. A function that returns a compliant resource, with some properties changed, keeps each test to the property it is about:

```powershell
BeforeAll {
    Import-Module Bylaw -Force
    $policy = Build-Bylaw "$PSScriptRoot/storage-require-secure-transfer.bylaw.ps1" -PassThru

    function New-StorageAccount {
        # A storage account that complies, with the properties given changed.
        param([hashtable] $Properties = @{})
        $settings = @{ supportsHttpsTrafficOnly = $true; minimumTlsVersion = 'TLS1_2' }
        foreach ($key in $Properties.Keys) { $settings[$key] = $Properties[$key] }
        @{ type = 'Microsoft.Storage/storageAccounts'; name = 'st1'; properties = $settings }
    }
}

Describe 'A storage account' {
    It 'is audited with TLS <Version>' -ForEach @(
        @{ Version = 'TLS1_0' }
        @{ Version = 'TLS1_1' }
    ) {
        New-StorageAccount -Properties @{ minimumTlsVersion = $Version } | Should -ViolatePolicy $policy
    }

    It 'is audited without a minimum TLS version' {
        $account = New-StorageAccount
        $account.properties.Remove('minimumTlsVersion')
        $account | Should -ViolatePolicy $policy
    }
}
```

Test the edge cases that policies most often get wrong:

- a property that is missing, which a `Require` treats as a violation unless the `Must` has `-IfPresent`;
- an empty array;
- a value in another case: Azure ignores case in most comparisons, and Bylaw's evaluator does too;
- a resource of another type, with `Should -NotApplyTo`.

### Parameters and effects

`-Parameters` gives the values an assignment would. A parameter you don't give takes its default:

```powershell
New-StorageAccount | Should -ViolatePolicy $policy -Parameters @{ AllowedTlsVersions = @('TLS1_3') }
New-StorageAccount -Properties @{ supportsHttpsTrafficOnly = $false } |
    Should -NotApplyTo $policy -Parameters @{ Effect = 'Disabled' }
```

A build of several policies returns one result for each. Pick the one to test with `Where-Object`:

```powershell
$results = Build-Bylaw ./policies -PassThru
$policy = $results | Where-Object Name -EQ 'storage-require-secure-transfer'
```

### When a test fails

A failed assertion shows the result, its reason, the rule in plain English, and a trace of every condition in the rule. The rule shows the value used for each parameter it reads. Each trace line has where the condition is in the rule, what it compares, the value it read from the resource, and whether it was true. This is for a storage account with TLS 1.0, tested with `Should -BeCompliantWith`:

```text
Expected 'st1' to comply with 'Storage accounts should use secure transfer', but it is NonCompliant. The if condition is true: Azure reports it as non-compliant.
Rule:
  If all of these are true:
    - type is 'Microsoft.Storage/storageAccounts'
    - any of these are true:
      - Microsoft.Storage/storageAccounts/supportsHttpsTrafficOnly isn't true
      - Microsoft.Storage/storageAccounts/minimumTlsVersion is none of the allowedTlsVersions parameter (["TLS1_2","TLS1_3"])
      - Microsoft.Storage/storageAccounts/allowBlobPublicAccess is true
  then Audit (the effect parameter).
Trace:
  True    if.allOf[0]: field 'type' equals 'Microsoft.Storage/storageAccounts', read 'Microsoft.Storage/storageAccounts'
  False   if.allOf[1].anyOf[0]: field 'Microsoft.Storage/storageAccounts/supportsHttpsTrafficOnly' notEquals true, read true
  True    if.allOf[1].anyOf[1]: field 'Microsoft.Storage/storageAccounts/minimumTlsVersion' notIn '[parameters(''allowedTlsVersions'')]', read 'TLS1_0'
  False   if.allOf[1].anyOf[2]: field 'Microsoft.Storage/storageAccounts/allowBlobPublicAccess' equals true, read missing
```

The trace is of the compiled rule, so a `Require` appears inverted: the rule finds a violation, and `True` marks the condition that found it. Here, `minimumTlsVersion` is `TLS1_0`, which isn't in the allowed list. `read missing` means the resource doesn't have the property.

To look at a result in a test, or outside Pester, call `Test-BylawCompliance`. It returns `Result`, `Applies`, `Effect`, `Reason`, `Summary` and `Trace`:

```powershell
$result = Test-BylawCompliance -Policy $policy -Resource (New-StorageAccount -Properties @{ minimumTlsVersion = 'TLS1_0' })
$result.Result   # NonCompliant
$result.Trace | Where-Object State -EQ 'True'
```

### Inconclusive results

Bylaw evaluates the policy with its own copy of Azure's rules. Where it can't be sure what Azure would do, it says so rather than guess: the result is `Inconclusive`, and the reason names what it couldn't evaluate. That happens for:

- an ARM function it doesn't cover yet, such as `utcNow()`;
- an alias with no known path in the alias snapshot (see [Newer aliases](#newer-aliases));
- values Azure would compare with an error, such as text with a number;
- a parameter with no value and no default;
- `resourceGroup()` or `subscription()` without `-ResourceGroup` or `-Subscription`;
- `requestContext()`, which `Caller` reads, without `-RequestContext`, or a claim read with `tryGet()` that the identity doesn't have (see [The request](#the-request));
- a `Manual` effect, whose compliance is set by attestation;
- an `AuditIfNotExists` or `DeployIfNotExists` policy without `-Related`.

An inconclusive result fails every assertion, with or without `-Not`, so a test never passes on a guess:

```text
Expected 'st1' to comply with 'the policy', but the evaluator couldn't decide: if.allOf[1], value '[utcNow()]' equals 'x': [utcNow()] uses utcNow(), which the evaluator doesn't cover yet.
An inconclusive result fails the assertion. To expect one, check (Test-BylawCompliance ...).Result instead.
```

### Newer aliases

To read a field, the evaluator needs the alias's path in a resource, such as `properties.minimumTlsVersion`. `Update-BylawAliasCache` writes the paths beside the alias snapshot, as `aliases.paths.json` beside `aliases.json`. The evaluator uses the same snapshot a build does: `-AliasCachePath`, then `aliasCache` in `bylaw.json`, then `~/.bylaw/aliases.json`, then the snapshot bundled with Bylaw. It looks for `bylaw.json` above the `.bylaw.ps1` file a `Build-Bylaw -PassThru` result came from, or above a policy JSON file, and otherwise above the current folder. So a project that refreshes its alias cache for a new alias can test policies that use it.

Give what's missing, such as `-ResourceGroup` or a parameter's value, or test that part of the policy in a sandbox.

### Related resources

An `AuditIfNotExists` or `DeployIfNotExists` policy checks for other resources, such as a virtual machine's extensions or a vault's diagnostic settings. Give those with `-Related`, in the same shape:

```powershell
$vault = @{
    type = 'Microsoft.KeyVault/vaults'; name = 'kv1'
    id   = '/subscriptions/0000/resourceGroups/rg/providers/Microsoft.KeyVault/vaults/kv1'
}
$setting = @{
    type       = 'Microsoft.Insights/diagnosticSettings'; name = 'to-workspace'
    id         = "$($vault.id)/providers/Microsoft.Insights/diagnosticSettings/to-workspace"
    properties = @{ workspaceId = $workspaceId; logs = @(@{ categoryGroup = 'allLogs'; enabled = $true }) }
}

$assignment = @{ WorkspaceId = $workspaceId }
$vault | Should -BeCompliantWith $policy -Related $setting -Parameters $assignment
$vault | Should -ViolatePolicy $policy -Related @() -Parameters $assignment
```

Bylaw looks only at the related resources Azure would look at:

- **Type:** resources of the policy's `details.type`.
- **Where:** a child type has to be under the resource, and an extension resource, such as a diagnostic setting, has to be on it. Any other type has to be in the same resource group, or in the subscription for an `existenceScope` of `Subscription`. That is checked when the resources have an `id`.
- **Name:** when the policy gives `details.name`, the resource has to have that name.

The resource complies when one of them satisfies the existence condition, or, when there is no existence condition, when one exists. Inside the existence condition, fields are the related resource's, and `field()` reads the evaluated resource's. Give `-Related @()` for a resource with none.

### Remediation

A `Modify` or `Append` policy changes the request rather than denying it. `Test-BylawCompliance` applies its operations to a copy of the resource, and returns it as `Remediated`, with each operation in `Operations`:

```powershell
$result = Test-BylawCompliance -Policy $policy -Resource $account
$result.Remediated.properties.minimumTlsVersion   # TLS1_2
$result.Operations                                # Applied then.details.operations[0]: addOrReplace properties.minimumTlsVersion, value TLS1_2
```

`Should -BeRemediatedBy` checks that the resource doesn't comply, and that the copy does when it is evaluated again with the same arguments. With `-Not`, it checks that the copy still doesn't comply, for a policy whose operations don't fix what its `if` tests:

```powershell
$account | Should -BeRemediatedBy $policy
$account | Should -Not -BeRemediatedBy $brokenPolicy
```

Each operation has a state:

- **`Applied`:** the operation changed the copy.
- **`Skipped`:** its `condition` is false, the field already has the value, there is nothing to remove, or another operation conflicts and the policy's `conflictEffect` is `audit`, so Azure applies none of them.
- **`Denied`:** Azure rejects the request. An `Append` would change a field that already has another value, or an `add` would, and the policy's `conflictEffect` is `deny`, the default. `Remediated` is `$null`.
- **`Unknown`:** neither Learn nor a sandbox recording says what Azure does, such as `add` through nested arrays where a member lacks the inner array, or an expression the evaluator doesn't cover. It is also how the evaluator reports a definition Azure refuses, such as `remove` on anything but a tag or a `conflictEffect` of `disabled`, with a reason that says so. `Remediated` is then `$null`, and the assertion fails with the operation and the reason.

Where Learn is silent, the evaluator does what Azure was measured to do, in a sandbox run recorded in [`modify-results.json`](https://github.com/markwragg/PowerShell-Bylaw/blob/main/tests/Conformance/modify-results.json). Every operation's `value` and `condition` read the resource as it was, not as an earlier operation changed it. `add` and `addOrReplace` on `x[*]` create a missing or empty array with the member, and on `x[*].property` they write nothing when there are no members.

The copy is the request as Azure would send it on, not the resource Azure would store, which can have properties Azure sets itself.

### Resource groups and subscriptions

A policy that reads `resourceGroup()` or `subscription()` needs them. Give them with `-ResourceGroup` and `-Subscription`, as hashtables in the same shape:

```powershell
$group = @{ name = 'rg-app'; location = 'westeurope'; tags = @{ CostCenter = '42' } }
$resource | Should -BeCompliantWith $policy -ResourceGroup $group
```

A tag the resource group doesn't have reads as an empty string, as it does in Azure.

### The request

A policy that tests the caller, with `Caller`, reads the request a resource is made in: the identity's claims and the client's IP address. They aren't part of the resource, so give them with `-RequestContext`, as a hashtable or JSON:

```powershell
$app = @{ identity = @{ idtyp = 'app'; appid = '11111111-1111-1111-1111-111111111111' } }
$group | Should -BeCompliantWith $policy -RequestContext $app -Parameters $assignment

@{ type = 'Microsoft.Storage/storageAccounts'; name = 'st1' } |
    Should -ViolatePolicy $policy -RequestContext @{ clientIpAddress = '192.0.2.1' }
```

`identity` holds the claims of the caller's token, by the names Azure reads, such as `appid`, `idtyp` and `oid`. A claim the token doesn't have is left out. `Caller` tests whether a claim is there before reading it, as Azure fails the evaluation of a missing claim and denies the request, so a test can leave one out to check what happens. A policy written as JSON that reads a missing claim with `tryGet()`, without that test, is `Inconclusive`. `clientIpAddress` is the address the request came from, IPv4 or IPv6.

Azure tests the caller only when a request is made, so a compliance scan never reports these policies. The tests are the way to check them without Azure.

### What behaviour tests can't tell you

- **The evaluator is a second implementation of Azure's rules.** Its answers are tested against answers recorded from Azure in a sandbox, and it says `Inconclusive` rather than guess, but it can still differ from Azure where neither has caught it.
- **It evaluates a resource, not a request.** A `Deny` policy in Azure sees the request to create or update a resource, which may not have every property the resource will have, such as one Azure sets later. Write example resources as the request would have them when that matters. A `DenyAction` policy is evaluated against the resource, as Azure evaluates it when the delete request is made; the tests can't check `-CascadeBehavior`, which acts on the resource group.
- **It doesn't deploy anything.** `DeployIfNotExists` reports whether it would deploy, not what the deployment would create. `Modify` and `Append` are applied to a copy of the resource, but an operation whose outcome neither Learn nor a sandbox recording gives is `Unknown`, not a guess.

The [examples](https://github.com/markwragg/PowerShell-Bylaw/tree/main/examples) include four behaviour test files to copy from, for `Deny` with arrays, parameters and `-IfPresent`, `DeployIfNotExists` with related resources, and a policy for every type.

## Sandbox tests: does Azure do what you expect?

The only full proof is Azure itself. In a test subscription:

1. Deploy the definitions, and assign them to a resource group with the effect set to `Audit`.
2. Create resources that should be compliant and resources that shouldn't, for each requirement and each edge case: a property that is missing, an array that is empty, a value in a different case.
3. Run `Start-AzPolicyComplianceScan -ResourceGroupName <group>`, then compare `Get-AzPolicyState` with what you expected.
4. For `Deny`, assign with `Deny` instead, and check that deploying a non-compliant resource fails with `RequestDisallowedByPolicy`.

Remove the resources and the assignment afterwards. The scripts in [build/](https://github.com/markwragg/PowerShell-Bylaw/tree/main/build), such as `build/verify-initiatives`, show this pattern: deploy, record what Azure did, and remove everything again.

Sandbox tests are slow and need Azure access, so they suit the rules that matter most, the patterns you're unsure of, and the parts of a policy a behaviour test finds inconclusive. A resource from the sandbox, read with `Get-AzResource -ExpandProperties`, makes a good example resource for a behaviour test, so what you learn there keeps being tested. The design of the behaviour tests is in [ADR-0038](../decisions/0038-policy-behaviour-tests.md).
