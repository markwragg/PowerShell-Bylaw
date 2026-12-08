# Checking what a policy does

A clean build says the policy is valid. It doesn't say the policy does what was asked. `Test-BylawCompliance` evaluates a built policy against an example resource, offline, and says whether the resource complies. In a Pester test, `Should -BeCompliantWith`, `Should -ViolatePolicy` and `Should -NotApplyTo` do the same.

They're in the Bylaw releases after 0.12.0-beta. Check first:

```powershell
pwsh -NoProfile -Command "Get-Command Test-BylawCompliance -Module Bylaw"
```

If it isn't there, skip these checks and tell the user that a later Bylaw can check behaviour.

## A quick check while you write

For each policy, write one resource that should comply and one that shouldn't, for each `Require`. Put the check in a script outside the project, such as `check.ps1` in a temporary folder:

```powershell
$policy = Build-Bylaw ./policies/storage-require-tls.bylaw.ps1 -PassThru
$good = @{ type = 'Microsoft.Storage/storageAccounts'; name = 'st1'; properties = @{ minimumTlsVersion = 'TLS1_2' } }
$bad = @{ type = 'Microsoft.Storage/storageAccounts'; name = 'st1'; properties = @{ minimumTlsVersion = 'TLS1_0' } }
$good, $bad | Test-BylawCompliance -Policy $policy | Format-List Resource, Result, Reason
```

Run it with `pwsh -NoProfile -File <path>/check.ps1` from the project's folder, and check that the results are what the request asked for.

Expect `Compliant` for the good resource and `NonCompliant` for the bad one. If either is wrong, the policy is wrong. Read the result's `Trace`, which lists each condition of the compiled rule with the value it read, and fix the `.bylaw.ps1` file, not the example.

A resource is in the shape Azure Resource Manager returns it: `type`, `name`, `properties` with the fields the aliases read, and `location`, `tags`, `kind` or `id` where the policy reads them. `Get-BylawAlias '<type>' -Name '<field>'` doesn't give the path, so take it from the alias: `Microsoft.Storage/storageAccounts/minimumTlsVersion` is `properties.minimumTlsVersion`, and `networkAcls.ipRules[*].value` is `properties.networkAcls.ipRules`, a list of objects with `value`.

Also check these cases, which policies most often get wrong:

- a property that is missing: a violation in `Require` unless the `Must` has `-IfPresent`;
- an empty array, inside `Each` or `Count`;
- a resource of another type, or one `When` excludes, which should be `NotApplicable`.

## Results

| Result | Means |
|---|---|
| `Compliant` | The policy applies, and the resource complies. |
| `NonCompliant` | The policy applies, and Azure would deny, audit or remediate the resource, or, for an `IfNotExists` effect, deploy or report the related resource. |
| `NotApplicable` | Another type, excluded by `When`, or the effect is `Disabled`. |
| `Inconclusive` | The evaluator can't tell what Azure would do. `Reason` names why. |

`Inconclusive` isn't a failure of the policy. It means something is missing or not covered:

- **A missing value:** a parameter with no default and no `-Parameters`, `resourceGroup()` without `-ResourceGroup`, or `subscription()` without `-Subscription`. Give it.
- **An IfNotExists policy without `-Related`:** give the related resources, or `-Related @()` for none.
- **An ARM function or alias the evaluator doesn't cover:** say so to the user. Don't change the policy to make the evaluator decide.

## Options

- `-Parameters @{ Name = value }`: an assignment's values. A parameter not given takes its default.
- `-Related <resources>`: for `AuditIfNotExists` and `DeployIfNotExists`, the resources that exist beside it, such as diagnostic settings. Give them `id`s: a child or extension resource's id is under its parent's, as `<vault id>/providers/Microsoft.Insights/diagnosticSettings/<name>`.
- `-ResourceGroup @{ name; location; tags }` and `-Subscription @{ subscriptionId; displayName }`: for `resourceGroup()` and `subscription()`.

## Tests the project keeps

If the project has `*.Tests.ps1` files beside its policies, or the user asks for tests, write them in the same way. Follow the project's existing tests. Otherwise put one beside the policy, named after it:

```powershell
# storage-require-tls.Tests.ps1
BeforeAll {
    Import-Module Bylaw -Force
    $script:Policy = Build-Bylaw "$PSScriptRoot/storage-require-tls.bylaw.ps1" -PassThru

    function script:New-StorageAccount {
        # A storage account that complies, with the properties given changed.
        param([hashtable] $Properties = @{})
        $settings = @{ minimumTlsVersion = 'TLS1_2' }
        foreach ($key in $Properties.Keys) { $settings[$key] = $Properties[$key] }
        @{ type = 'Microsoft.Storage/storageAccounts'; name = 'st1'; properties = $settings }
    }
}

Describe 'A storage account' {
    It 'complies with TLS 1.2' {
        New-StorageAccount | Should -BeCompliantWith $Policy
    }

    It 'is denied with TLS <Version>' -ForEach @(@{ Version = 'TLS1_0' }, @{ Version = 'TLS1_1' }) {
        New-StorageAccount -Properties @{ minimumTlsVersion = $Version } | Should -ViolatePolicy $Policy
    }

    It 'is denied without a minimum TLS version' {
        $account = New-StorageAccount
        $account.properties.Remove('minimumTlsVersion')
        $account | Should -ViolatePolicy $Policy
    }

    It 'doesn''t apply to other types' {
        @{ type = 'Microsoft.KeyVault/vaults'; name = 'kv1'; properties = @{} } | Should -NotApplyTo $Policy
    }
}
```

Run them with `pwsh -NoProfile -Command "Invoke-Pester ./policies"`. They need Pester 5 or later; if `Get-Module Pester -ListAvailable` shows only an older one, ask the user before installing it. `Import-Module Bylaw -Force` belongs in `BeforeAll`, after Pester has loaded, so the `Should` assertions are added. An `Inconclusive` result fails every assertion.

Test files aren't policy files, so they can use loops and functions: restricted mode is for `.bylaw.ps1` files.
