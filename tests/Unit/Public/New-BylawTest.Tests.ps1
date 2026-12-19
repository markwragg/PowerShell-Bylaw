# New-BylawTest (ADR-0063): behaviour tests written from a policy. What it writes must be true of
# this version of Bylaw: for every example policy, the tests it writes pass with Pester, except the
# ones it marks TODO, which fail until they are filled in.

BeforeDiscovery {
    $script:Examples = @(Get-ChildItem -Path (Join-Path $PSScriptRoot '../../../examples') -Recurse -Filter '*.bylaw.ps1' |
            Where-Object { $_.Directory.Name -ne 'initiatives' } |
            ForEach-Object { @{ Name = $_.Name -replace '\.bylaw\.ps1$', '' } })
}

BeforeAll {
    Set-StrictMode -Version Latest
    . (Join-Path $PSScriptRoot '../../Helpers/BylawTestHelpers.ps1')
    $script:RepositoryRoot = (Resolve-Path (Join-Path $PSScriptRoot '../../..')).Path
    $script:ModulePath = Join-Path $RepositoryRoot 'src/Bylaw.psd1'
    Import-Module -Name $ModulePath -Force

    $script:Clean = @(
        "Policy 'clean' {"
        "    Properties @{ DisplayName = 'Clean'; Mode = 'Indexed' }"
        "    Resource 'Microsoft.Storage/storageAccounts' {"
        "        Require 'r' { Field publicNetworkAccess | Must -Be 'Disabled' }"
        '    }'
        '    Effect Deny'
        '}'
    ) -join "`n"

    function script:New-Project([hashtable] $Files) {
        # A folder of files, in a repository of its own, so no bylaw.json above it is found.
        $root = Join-Path $TestDrive ([guid]::NewGuid().ToString('n'))
        $null = New-Item -ItemType Directory -Path (Join-Path $root '.git') -Force
        foreach ($name in $Files.Keys) {
            Set-Content -LiteralPath (Join-Path $root $name) -Value $Files[$name] -Encoding utf8NoBOM
        }
        $root
    }
}

AfterAll {
    Remove-Module -Name Bylaw -Force -ErrorAction SilentlyContinue
}

Describe 'New-BylawTest, for the examples' {
    BeforeAll {
        # Each example's tests, written to TestDrive with its policy's path in full, run at once.
        $script:Folder = Join-Path $TestDrive 'scaffold'
        $null = New-Item -ItemType Directory -Path $Folder -Force
        $script:Texts = @{}
        $files = Get-ChildItem -Path (Join-Path $RepositoryRoot 'examples') -Recurse -Filter '*.bylaw.ps1' | Where-Object { $_.Directory.Name -ne 'initiatives' }
        foreach ($file in $files) {
            $name = $file.Name -replace '\.bylaw\.ps1$', ''
            $written = New-BylawTest -Path $file.FullName -PassThru -ModulePath $ModulePath
            $Texts[$name] = $written.Text
            $text = $written.Text.Replace("(Join-Path `$PSScriptRoot '", "(Join-Path '$($file.DirectoryName.Replace("'", "''"))' '")
            # The examples' module, by its path from this folder rather than theirs.
            $text = [regex]::Replace($text, "Import-Module \(Join-Path \`$PSScriptRoot '[^']*'\) -Force", "Import-Module '$($ModulePath.Replace("'", "''"))' -Force")
            Set-Content -LiteralPath (Join-Path $Folder "$name.Tests.ps1") -Value $text -Encoding utf8NoBOM -NoNewline
        }
        $script:Run = @(Invoke-BylawTestPester -Path $Folder)
    }

    It '<Name> has tests, or says why it can''t' -ForEach $Examples {
        $text = $Texts[$Name]
        $text | Should -Match "It '|# Test-BylawCompliance can't say"
        $text | Should -Match 'Build-Bylaw \(Join-Path \$PSScriptRoot '
        # The examples import this repository's source, by its path from the test.
        $text | Should -Match "Import-Module \(Join-Path \`$PSScriptRoot '\.\./\.\./src/Bylaw\.psd1'\) -Force"
    }

    It '<Name>''s tests pass, but for those marked TODO' -ForEach $Examples {
        $file = Join-Path $Folder "$Name.Tests.ps1"
        $tests = @($Run | Where-Object { $_.File -eq $file })
        if ($Texts[$Name] -match "It '") {
            $tests.Count | Should -BeGreaterThan 0 -Because "$Name's tests should run"
        }
        foreach ($test in $tests) {
            if ($test.Name -match 'TODO') {
                $test.Result | Should -Be 'Failed' -Because 'a TODO test fails until it is filled in'
            }
            else {
                $test.Result | Should -Be 'Passed' -Because "$($test.Name) failed: $($test.Message)"
            }
        }
    }

    It 'finds the violations and exemptions of storage-deny-public-network-access' {
        $text = $Texts['storage-deny-public-network-access']
        $names = @([regex]::Matches($text, "It '([^']*(?:''[^']*)*)'") | ForEach-Object { $_.Groups[1].Value.Replace("''", "'") })
        $names | Should -Be @(
            'complies'
            'is denied when publicNetworkAccess is Enabled'
            'is denied when networkAcls.ipRules[*].value is 0.0.0.0/0'
            "isn't checked when kind is other-value"
        )
        $text | Should -Match "kind\s+= 'StorageV2'"
        $text | Should -Match "\`$resource\.properties\.networkAcls\.ipRules\[0\]\.value = '0\.0\.0\.0/0'"
    }

    It 'tests an AuditIfNotExists policy with and without its related resource' {
        $text = $Texts['compute-audit-antimalware']
        $text | Should -Match 'function script:New-VirtualMachine'
        $text | Should -Match 'function script:New-Extension'
        $text | Should -Match "It 'complies with an extension' \{"
        $text | Should -Match 'New-VirtualMachine \| Should -ViolatePolicy \$Policy -Related @\(\)'
        $text | Should -Match "It 'isn''t checked when storageProfile\.osDisk\.osType is other-value'"
    }

    It 'gives the request of storage-set-minimum-tls a recent API version its operation''s condition takes, and tests the remediation' {
        $text = $Texts['storage-set-minimum-tls']
        $text | Should -Match "@\{ apiVersion = '2023-05-01' \}"
        ($text -replace '\s*\n\s*#\s*', ' ') | Should -Match "New-RequestContext \{ The request it is made in\. The policy's conditions take API versions from 2019-04-01 on, and this is a recent one: change it"
        $text | Should -Match 'Should -BeRemediatedBy \$Policy'
        $text | Should -Not -Match 'Should -ViolatePolicy'
    }

    It 'gives the parameters with no default a value, and the resource group a policy reads' {
        $text = $Texts['tags-inherit-if-missing']
        $text | Should -Match '\$script:Parameters = @\{ tagName = ''example'' \}'
        $text | Should -Match '\$script:ResourceGroup = '
        $text | Should -Match 'Should -BeCompliantWith \$Policy -Parameters \$Parameters -ResourceGroup \$ResourceGroup'
    }

    It 'says why for a policy Test-BylawCompliance can''t decide' {
        $Texts['general-attest-access-review'] | Should -Match '# The effect is Manual'
    }

    It 'tests a DenyAction policy with what it protects from deletion' {
        $Texts['storage-protect-from-deletion'] | Should -Match "It 'can''t be deleted when the protection tag is locked'"
    }

    It 'varies the request a policy on the caller reads (ADR-0044)' {
        $text = $Texts['general-allowed-client-apps']
        $text | Should -Match 'function script:New-RequestContext \{'
        $text | Should -Match "@\{ identity = @\{ idtyp = 'app'; appid = 'example' \} \}"
        $text | Should -Match 'Should -BeCompliantWith \$Policy -Parameters \$Parameters -RequestContext \(New-RequestContext\)'
        $text | Should -Match "\`$request.identity.appid = 'other-value'"
        $text | Should -Match 'Should -ViolatePolicy \$Policy -Parameters \$Parameters -RequestContext \$request'
        $Texts['storage-delete-from-trusted-network'] | Should -Match "clientIpAddress = '203.0.113.1'"
    }

    It 'tests a Modify or Append policy''s violations by what remediation makes of them (ADR-0069)' {
        $text = $Texts['tags-inherit-if-missing']
        $text | Should -Match "It 'is modified when the example tag is missing'"
        $text | Should -Match '\$resource \| Should -BeRemediatedBy \$Policy -Parameters \$Parameters -ResourceGroup \$ResourceGroup'
        $Texts['tags-inherit-from-resource-group'] | Should -Match 'Should -BeRemediatedBy \$Policy'
        # Azure denies an Append that would change a value, so that is tested as a violation.
        $append = $Texts['storage-append-secure-transfer']
        $append | Should -Match "# It isn't remediated: then\.details\[0\]"
        $append | Should -Not -Match 'BeRemediatedBy'
    }

    It 'picks each policy from a file with several' {
        $text = $Texts['allowed-skus']
        $text | Should -Match '\$script:Results = Build-Bylaw'
        ([regex]::Matches($text, '\$script:Policy = \$Results \| Where-Object Name -EQ ')).Count | Should -Be 3
    }
}

Describe 'New-BylawTest' {
    It 'writes a .Tests.ps1 file beside the policy''s, importing Bylaw by name' {
        $root = New-Project @{ 'clean.bylaw.ps1' = $Clean }
        New-BylawTest -Path (Join-Path $root 'clean.bylaw.ps1') 6>$null
        $written = Join-Path $root 'clean.Tests.ps1'
        $written | Should -Exist
        $text = Get-Content -LiteralPath $written -Raw
        $text | Should -Match 'Import-Module Bylaw -Force'
        $text | Should -Match "It 'is denied when publicNetworkAccess is Enabled'"
    }

    It 'writes tests that parse for text and paths with curly quotes, which PowerShell also reads as single quotes' {
        $quote = [char] 0x2019
        # In the source, each curly quote is doubled, as ' is.
        $policy = $Clean.Replace("DisplayName = 'Clean'", "DisplayName = 'Doesn$quote$($quote)t allow it'").Replace("Must -Be 'Disabled'", "Must -Be 'Off$quote$quote'")
        $root = New-Project @{}
        $folder = Join-Path $root "Mark$($quote)s policies"
        $null = New-Item -ItemType Directory -Path $folder
        Set-Content -LiteralPath (Join-Path $folder 'clean.bylaw.ps1') -Value $policy -Encoding utf8NoBOM
        $text = New-BylawTest -Path (Join-Path $folder 'clean.bylaw.ps1') -PassThru 6>$null | ForEach-Object Text
        $errors = $null
        $null = [System.Management.Automation.Language.Parser]::ParseInput($text, [ref] $null, [ref] $errors)
        @($errors).Count | Should -Be 0 -Because (@($errors) -join '; ')
        $text | Should -Match "Off$quote$quote"
    }

    It 'writes a file for each .bylaw.ps1 file in a folder' {
        $root = New-Project @{ 'a.bylaw.ps1' = $Clean; 'b.bylaw.ps1' = $Clean.Replace("'clean'", "'other'") }
        New-BylawTest -Path $root 6>$null
        Join-Path $root 'a.Tests.ps1' | Should -Exist
        Join-Path $root 'b.Tests.ps1' | Should -Exist
    }

    It 'leaves a test file that exists, with a warning, and replaces it with -Force' {
        $root = New-Project @{ 'clean.bylaw.ps1' = $Clean; 'clean.Tests.ps1' = '# mine' }
        $file = Join-Path $root 'clean.Tests.ps1'
        New-BylawTest -Path $root -WarningVariable warned -WarningAction SilentlyContinue 6>$null
        Get-Content -LiteralPath $file -Raw | Should -Match '^# mine'
        "$warned" | Should -Match 'exists, so it''s left as it is\. -Force replaces it\.'
        New-BylawTest -Path $root -Force 6>$null
        Get-Content -LiteralPath $file -Raw | Should -Match 'New-BylawTest'
    }

    It 'writes nothing with -WhatIf' {
        $root = New-Project @{ 'clean.bylaw.ps1' = $Clean }
        New-BylawTest -Path $root -WhatIf 6>$null
        Join-Path $root 'clean.Tests.ps1' | Should -Not -Exist
    }

    It 'returns the text, and writes nothing, with -PassThru' {
        $root = New-Project @{ 'clean.bylaw.ps1' = $Clean }
        $result = New-BylawTest -Path (Join-Path $root 'clean.bylaw.ps1') -PassThru
        $result.PSObject.TypeNames | Should -Contain 'Bylaw.TestFile'
        $result.Path | Should -Be (Join-Path $root 'clean.Tests.ps1')
        $result.SourceFile | Should -Be (Join-Path $root 'clean.bylaw.ps1')
        $result.Text | Should -Match "Describe 'Clean'"
        Join-Path $root 'clean.Tests.ps1' | Should -Not -Exist
    }

    It 'imports a module by its path from the test, with -ModulePath' {
        $root = New-Project @{ 'clean.bylaw.ps1' = $Clean }
        $null = New-Item -ItemType Directory -Path (Join-Path $root 'src') -Force
        $text = (New-BylawTest -Path (Join-Path $root 'clean.bylaw.ps1') -PassThru -ModulePath (Join-Path $root 'src/Bylaw.psd1')).Text
        $text | Should -Match "Import-Module \(Join-Path \`$PSScriptRoot 'src/Bylaw\.psd1'\) -Force"
    }

    It 'builds the project for a file with an initiative whose members are in other files' {
        $root = New-Project @{
            'clean.bylaw.ps1' = $Clean
            'set.bylaw.ps1'   = $Clean.Replace("'clean'", "'second'") + "`nInitiative 'set' {`n    Properties @{ DisplayName = 'Set' }`n    PolicyDefinition 'clean'`n}"
            'bylaw.json'      = '{ "languageVersion": "1.0", "definitionScope": "/providers/Microsoft.Management/managementGroups/contoso" }'
        }
        New-BylawTest -Path (Join-Path $root 'set.bylaw.ps1') -ModulePath (Join-Path $PSScriptRoot '../../../src/Bylaw.psd1') -ErrorAction Stop 6>$null
        $written = Join-Path $root 'set.Tests.ps1'
        $text = Get-Content -LiteralPath $written -Raw
        $text | Should -Match ([regex]::Escape("`$script:Results = Build-Bylaw `$PSScriptRoot -PassThru | Where-Object { [System.IO.Path]::GetFullPath(`$_.SourceFile) -eq (Join-Path `$PSScriptRoot 'set.bylaw.ps1') }"))
        $text | Should -Match "Where-Object Name -EQ 'second'"
        $run = @(Invoke-BylawTestPester -Path $written)
        $run.Count | Should -BeGreaterThan 1
        @($run | Where-Object Result -NE 'Passed') | Should -BeNullOrEmpty -Because 'the tests build the project, as the file doesn''t build alone'
    }

    It 'builds the project, with a scope, in the tests for a folder''s file whose initiative''s members are in other files' {
        $root = New-Project @{ 'bylaw.json' = '{ "languageVersion": "1.0", "format": "PlainJson" }' }
        $folder = New-Item -ItemType Directory -Path (Join-Path $root 'policies')
        Set-Content -LiteralPath (Join-Path $folder 'clean.bylaw.ps1') -Value $Clean -Encoding utf8NoBOM
        Set-Content -LiteralPath (Join-Path $folder 'set.bylaw.ps1') -Value ($Clean.Replace("'clean'", "'second'") + "`nInitiative 'set' {`n    Properties @{ DisplayName = 'Set' }`n    PolicyDefinition 'clean'`n}") -Encoding utf8NoBOM
        New-BylawTest -Path $folder -ModulePath (Join-Path $PSScriptRoot '../../../src/Bylaw.psd1') -ErrorAction Stop 6>$null
        Get-Content -LiteralPath (Join-Path $folder 'clean.Tests.ps1') -Raw | Should -Match ([regex]::Escape("Build-Bylaw (Join-Path `$PSScriptRoot 'clean.bylaw.ps1') -PassThru`n")) -Because 'a file with no initiative builds alone'
        $written = Join-Path $folder 'set.Tests.ps1'
        Get-Content -LiteralPath $written -Raw | Should -Match ([regex]::Escape("Build-Bylaw (Join-Path `$PSScriptRoot '..') -PassThru -DefinitionScope '/providers/Microsoft.Management/managementGroups/bylaw-tests' | Where-Object"))
        $run = @(Invoke-BylawTestPester -Path $written)
        $run.Count | Should -BeGreaterThan 1
        @($run | Where-Object Result -NE 'Passed') | Should -BeNullOrEmpty
    }

    It 'gives a plain JSON initiative''s members a scope when nothing sets one, and the tests pass' {
        $root = New-Project @{
            'set.bylaw.ps1' = $Clean + "`nInitiative 'set' {`n    Properties @{ DisplayName = 'Set' }`n    PolicyDefinition 'clean'`n}"
            'bylaw.json'    = '{ "languageVersion": "1.0", "format": "PlainJson" }'
        }
        New-BylawTest -Path (Join-Path $root 'set.bylaw.ps1') -ModulePath (Join-Path $PSScriptRoot '../../../src/Bylaw.psd1') -ErrorAction Stop 6>$null
        $written = Join-Path $root 'set.Tests.ps1'
        Get-Content -LiteralPath $written -Raw | Should -Match "-PassThru -DefinitionScope '/providers/Microsoft\.Management/managementGroups/bylaw-tests'"
        $run = @(Invoke-BylawTestPester -Path $written)
        $run.Count | Should -BeGreaterThan 1
        @($run | Where-Object Result -NE 'Passed') | Should -BeNullOrEmpty
    }

    It 'gives no scope when bylaw.json sets one' {
        $root = New-Project @{
            'set.bylaw.ps1' = $Clean + "`nInitiative 'set' {`n    Properties @{ DisplayName = 'Set' }`n    PolicyDefinition 'clean'`n}"
            'bylaw.json'    = '{ "languageVersion": "1.0", "format": "PlainJson", "definitionScope": "/providers/Microsoft.Management/managementGroups/contoso" }'
        }
        (New-BylawTest -Path (Join-Path $root 'set.bylaw.ps1') -PassThru).Text | Should -Not -Match '-DefinitionScope'
    }

    It 'refuses a file with only an initiative' {
        $root = New-Project @{ 'set.bylaw.ps1' = "Initiative 'set' {`n    Properties @{ DisplayName = 'Set' }`n    PolicyDefinition -Id '/providers/Microsoft.Authorization/policyDefinitions/404c3081-a854-4457-ae30-26a93ef643f9' -ReferenceId 'secure-transfer'`n}" }
        { New-BylawTest -Path (Join-Path $root 'set.bylaw.ps1') -PassThru -ErrorAction Stop } | Should -Throw '*has no policies to test*'
    }

    It 'writes tests for a policy definition''s JSON file, which read the file, and pass' {
        $root = New-Project @{}
        Copy-Item -LiteralPath (Join-Path $PSScriptRoot '../../../examples/storage/storage-deny-public-network-access.json') -Destination (Join-Path $root 'public.json')
        New-BylawTest -Path (Join-Path $root 'public.json') -ModulePath (Join-Path $PSScriptRoot '../../../src/Bylaw.psd1') 6>$null
        $written = Join-Path $root 'public.Tests.ps1'
        $written | Should -Exist
        Get-Content -LiteralPath $written -Raw | Should -Match "\`$script:Policy = Join-Path \`$PSScriptRoot 'public\.json'"
        $run = @(Invoke-BylawTestPester -Path $written)
        $run.Count | Should -BeGreaterThan 1
        @($run | Where-Object Result -NE 'Passed') | Should -BeNullOrEmpty
    }

    It 'marks TODO a Modify policy whose operations leave the resource non-compliant, and that test fails' {
        $policy = @(
            "Policy 'wrong-tls' {"
            "    Properties @{ DisplayName = 'Wrong TLS'; Mode = 'Indexed' }"
            "    Resource 'Microsoft.Storage/storageAccounts' {"
            "        Require 'TLS 1.2' { Field minimumTlsVersion | Must -Be 'TLS1_2' }"
            '    }'
            "    Modify -Role 'Storage Account Contributor' {"
            "        Field minimumTlsVersion | AddOrReplace 'TLS1_1'"
            '    }'
            '}'
        ) -join "`n"
        $root = New-Project @{ 'wrong-tls.bylaw.ps1' = $policy }
        $summary = (New-BylawTest -Path (Join-Path $root 'wrong-tls.bylaw.ps1') -ModulePath (Join-Path $PSScriptRoot '../../../src/Bylaw.psd1') 6>&1 | Out-String)
        $written = Join-Path $root 'wrong-tls.Tests.ps1'
        $text = Get-Content -LiteralPath $written -Raw
        $text | Should -Match "It 'is modified when minimumTlsVersion is [^']+, TODO: it is still non-compliant once remediated'"
        $summary | Should -Match '\(\d+ marked TODO\)'
        $text | Should -Match "# TODO: the policy's operations leave it non-compliant"
        $run = @(Invoke-BylawTestPester -Path $written)
        @($run | Where-Object Name -Match 'TODO' | Where-Object Result -EQ 'Failed').Count | Should -BeGreaterThan 0
        @($run | Where-Object Name -NotMatch 'TODO' | Where-Object Result -NE 'Passed') | Should -BeNullOrEmpty
    }

    It 'finds a related resource whose name is a parameter, and whose fields are worked out from the resource''s, and the tests pass' {
        # As ALZ's Deploy-Vm-autoShutdown and Deploy-Diagnostics-*: the related resource is named by a
        # parameter, and its existence condition compares a field with the resource group's id and
        # the resource's name.
        $policy = @'
{ "properties": { "displayName": "Deploy a shutdown schedule", "mode": "Indexed",
  "parameters": { "scheduleName": { "type": "String", "defaultValue": "shutdown-schedule" } },
  "policyRule": { "if": { "field": "type", "equals": "Microsoft.Compute/virtualMachines" },
    "then": { "effect": "deployIfNotExists", "details": {
      "type": "Microsoft.DevTestLab/schedules", "name": "[parameters('scheduleName')]",
      "roleDefinitionIds": [ "/providers/Microsoft.Authorization/roleDefinitions/9980e02c-c2be-4d73-94e8-173b1dc7cf3c" ],
      "existenceCondition": { "allOf": [
        { "field": "Microsoft.DevTestLab/schedules/taskType", "equals": "ComputeVmShutdownTask" },
        { "field": "Microsoft.DevTestLab/schedules/targetResourceId", "equals": "[concat(resourceGroup().id, '/providers/Microsoft.Compute/virtualMachines/', field('name'))]" } ] },
      "deployment": { "properties": { "mode": "incremental", "template": { "$schema": "https://schema.management.azure.com/schemas/2019-04-01/deploymentTemplate.json#", "contentVersion": "1.0.0.0", "resources": [] } } } } } } } }
'@
        $root = New-Project @{ 'shutdown.json' = $policy }
        New-BylawTest -Path (Join-Path $root 'shutdown.json') -ModulePath (Join-Path $PSScriptRoot '../../../src/Bylaw.psd1') 6>$null
        $written = Join-Path $root 'shutdown.Tests.ps1'
        $text = Get-Content -LiteralPath $written -Raw
        $text | Should -Not -Match 'TODO'
        $text | Should -Match "id\s+= '/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-example'" -Because 'resourceGroup().id needs the resource group''s id'
        $text | Should -Match "name\s+= 'shutdown-schedule'" -Because 'the related resource has the name the parameter gives'
        $text | Should -Match "targetResourceId = '/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-example/providers/Microsoft\.Compute/virtualMachines/example'"
        $text | Should -Match "It 'needs a deployment when its schedule''s targetResourceId is other-value'"
        $run = @(Invoke-BylawTestPester -Path $written)
        $run.Count | Should -BeGreaterThan 2
        @($run | Where-Object Result -NE 'Passed') | Should -BeNullOrEmpty
    }

    It 'works out a related type given by an expression, for the resource' {
        # As Community Policy's DSC extension policies: a virtual machine's or an Arc machine's
        # extension, by the resource's type.
        $policy = @'
{ "properties": { "displayName": "Deploy an extension", "mode": "Indexed",
  "policyRule": { "if": { "field": "type", "in": [ "Microsoft.Compute/virtualMachines", "Microsoft.HybridCompute/machines" ] },
    "then": { "effect": "auditIfNotExists", "details": {
      "type": "[if(equals(tolower(field('type')), 'microsoft.compute/virtualmachines'), 'Microsoft.Compute/virtualMachines/extensions', 'Microsoft.HybridCompute/machines/extensions')]",
      "name": "DSC",
      "existenceCondition": { "field": "Microsoft.Compute/virtualMachines/extensions/publisher", "equals": "Microsoft.Powershell" } } } } } }
'@
        $root = New-Project @{ 'dsc.json' = $policy }
        New-BylawTest -Path (Join-Path $root 'dsc.json') -ModulePath (Join-Path $PSScriptRoot '../../../src/Bylaw.psd1') 6>$null
        $written = Join-Path $root 'dsc.Tests.ps1'
        $text = Get-Content -LiteralPath $written -Raw
        $text | Should -Match 'function script:New-Extension \{'
        $text | Should -Match "type\s+= 'Microsoft\.Compute/virtualMachines/extensions'"
        $text | Should -Not -Match 'TODO'
        $run = @(Invoke-BylawTestPester -Path $written)
        $run.Count | Should -BeGreaterThan 1
        @($run | Where-Object Result -NE 'Passed') | Should -BeNullOrEmpty
    }

    It 'tries a field with many values with its first ones, and one none of them match' {
        $values = 1..40 | ForEach-Object { "publisher$_" }
        $subject = InModuleScope Bylaw -Parameters @{ Values = $values } {
            param($Values)
            $leaves = [System.Collections.Generic.List[hashtable]]::new()
            foreach ($value in $Values) { $leaves.Add(@{ Field = 'Microsoft.Compute/imagePublisher'; Operator = 'equals'; Value = $value; Currents = @{} }) }
            New-BylawScaffoldSubject -Type 'Microsoft.Compute/virtualMachines' -Leaves $leaves -Parameters @{} -AliasPaths @{ 'Microsoft.Compute/virtualMachines' = @{ 'Microsoft.Compute/imagePublisher' = 'properties.storageProfile.imageReference.publisher' } }
        }
        $tried = @($subject.Fields[0].Values)
        $tried.Count | Should -Be 17 -Because 'a field is tried with 16 values and left out'
        $tried[0] | Should -Be 'publisher1'
        $tried | Should -Contain 'other-value'
    }

    It 'sets a field of a list''s items where the list''s item was a value' {
        $resource = InModuleScope Bylaw {
            $resource = [ordered]@{ properties = [ordered]@{ logs = [object[]] @('false') } }
            $path = @(@{ Name = 'properties'; Array = $false }, @{ Name = 'logs'; Array = $true }, @{ Name = 'enabled'; Array = $false })
            Set-BylawScaffoldField -Resource $resource -Path $path -Value $true
            $resource
        }
        $resource.properties.logs.Count | Should -Be 1
        $resource.properties.logs[0].enabled | Should -BeTrue
    }

    It 'writes tests Pester can run for a policy whose display name has an angle bracket' {
        $policy = @'
{ "properties": { "displayName": "API Management policies should use <base /> first", "mode": "All",
  "policyRule": { "if": { "allOf": [ { "field": "type", "equals": "Microsoft.Storage/storageAccounts" }, { "field": "Microsoft.Storage/storageAccounts/allowBlobPublicAccess", "equals": true } ] },
    "then": { "effect": "deny" } } } }
'@
        $root = New-Project @{ 'base.json' = $policy }
        New-BylawTest -Path (Join-Path $root 'base.json') -ModulePath (Join-Path $PSScriptRoot '../../../src/Bylaw.psd1') 6>$null
        $written = Join-Path $root 'base.Tests.ps1'
        Get-Content -LiteralPath $written -Raw | Should -Match "Describe 'API Management policies should use ``<base />"
        $run = @(Invoke-BylawTestPester -Path $written)
        $run.Count | Should -BeGreaterThan 1
        @($run | Where-Object Result -NE 'Passed') | Should -BeNullOrEmpty
        $run[0].Name | Should -BeLike 'API Management policies should use <base /> first.*'
    }

    It 'takes a policy definition without its properties object, named by its file' {
        $root = New-Project @{ 'bare.json' = '{ "mode": "All", "policyRule": { "if": { "field": "type", "equals": "Microsoft.Storage/storageAccounts" }, "then": { "effect": "deny" } } }' }
        $result = New-BylawTest -Path (Join-Path $root 'bare.json') -PassThru
        $result.Path | Should -Be (Join-Path $root 'bare.Tests.ps1')
        $result.Text | Should -Match "Describe 'bare'"
    }

    # ConvertFrom-Json reads '2026-12-31T00:00:00.000Z' as a DateTime, and the tests then had
    # tags = @{ expires = 12/31/2026 00:00:00 }, which isn't PowerShell.
    It 'writes tests that parse, and pass, for a policy that compares text that looks like a date, in <File>' -ForEach @(
        @{
            File   = 'expiry.bylaw.ps1'
            Source = @(
                "Policy 'expiry' {"
                "    Properties @{ DisplayName = 'The expires tag is the agreed date'; Mode = 'Indexed' }"
                "    Resource 'Microsoft.Storage/storageAccounts' {"
                "        Require 'r' { Tag expires | Must -Be '2026-12-31T00:00:00.000Z' }"
                '    }'
                '    Effect Audit'
                '}'
            ) -join "`n"
        }
        @{
            File   = 'expiry.json'
            Source = '{ "properties": { "displayName": "The expires tag is the agreed date", "mode": "Indexed", "policyRule": { "if": { "allOf": [ { "field": "type", "equals": "Microsoft.Storage/storageAccounts" }, { "field": "tags[''expires'']", "notEquals": "2026-12-31T00:00:00.000Z" } ] }, "then": { "effect": "audit" } } } }'
        }
    ) {
        $root = New-Project @{ $File = $Source }
        $source = Join-Path $root $File
        $text = (New-BylawTest -Path $source -PassThru -ModulePath $ModulePath).Text
        $errors = $null
        $null = [System.Management.Automation.Language.Parser]::ParseInput($text, [ref] $null, [ref] $errors)
        @($errors).Count | Should -Be 0 -Because (@($errors) -join '; ')
        $text | Should -Match "expires\s+= '2026-12-31T00:00:00\.000Z'" -Because 'the text is written as it is in the policy'

        New-BylawTest -Path $source -ModulePath $ModulePath 6>$null
        $run = @(Invoke-BylawTestPester -Path (Join-Path $root 'expiry.Tests.ps1'))
        $run.Count | Should -BeGreaterThan 1
        @($run | Where-Object Result -NE 'Passed') | Should -BeNullOrEmpty
    }

    It 'refuses <Because>' -ForEach @(
        @{ Json = '{ "properties": { "policyDefinitions": [] } }'; Message = '*is an initiative (a policy set definition), so it has no policies to test*'; Because = 'a policy set definition''s JSON file' }
        @{ Json = '{ "properties": { "displayName": "x" } }'; Message = "*isn't a policy definition: it has no policyRule.*"; Because = 'JSON that isn''t a policy definition' }
        @{ Json = '{ nope'; Message = "*isn't JSON*"; Because = 'a file that isn''t JSON' }
    ) {
        $root = New-Project @{ 'x.json' = $Json }
        { New-BylawTest -Path (Join-Path $root 'x.json') -PassThru -ErrorAction Stop } | Should -Throw $Message
    }

    It 'writes tests for a folder''s .bylaw.ps1 files, and not the JSON beside them' {
        $root = New-Project @{ 'clean.bylaw.ps1' = $Clean; 'other.json' = '{ "properties": { "mode": "All", "policyRule": { "if": { "field": "type", "equals": "x" }, "then": { "effect": "deny" } } } }' }
        $results = @(New-BylawTest -Path $root -PassThru)
        $results.Count | Should -Be 1
        $results[0].SourceFile | Should -BeLike '*clean.bylaw.ps1'
    }

    It 'says a file that doesn''t build has no tests, with its errors' {
        $root = New-Project @{ 'a.bylaw.ps1' = $Clean.Replace('publicNetworkAccess', 'publicNetworkAccez') }
        { New-BylawTest -Path (Join-Path $root 'a.bylaw.ps1') -PassThru -ErrorAction Stop } | Should -Throw "*doesn't build, so there are no tests to write*BYL2001*"
    }

    It 'says when a path doesn''t exist' {
        { New-BylawTest -Path (Join-Path $TestDrive 'nothing-here') -ErrorAction Stop 6>$null } | Should -Throw '*No file or folder at*'
    }
}

Describe 'New-BylawTest''s helpers' {
    It 'names a helper for its type: <Type>' -ForEach @(
        @{ Type = 'Microsoft.Storage/storageAccounts'; Expected = 'New-StorageAccount' }
        @{ Type = 'Microsoft.Authorization/policies'; Expected = 'New-Policy' }
        @{ Type = 'Microsoft.Network/publicIPAddresses'; Expected = 'New-PublicIPAddress' }
        @{ Type = 'Microsoft.Network/networkSecurityGroups/securityRules'; Expected = 'New-SecurityRule' }
        @{ Type = "Microsoft.Compute/[if(x,'a','b/extensions')]"; Expected = 'New-Extension' }
        @{ Type = "[')]"; Expected = 'New-Resource' }
    ) {
        InModuleScope Bylaw -Parameters @{ Type = $Type } { param($Type) Get-BylawScaffoldFunctionName -Type $Type } | Should -BeExactly $Expected
    }

    It 'gives a noun its article' {
        InModuleScope Bylaw { Get-BylawScaffoldNoun -Type 'Microsoft.Compute/virtualMachines/extensions' -Article -Capital } | Should -BeExactly 'An extension'
        InModuleScope Bylaw { Get-BylawScaffoldNoun -Type 'Microsoft.Storage/storageAccounts' -Article } | Should -BeExactly 'a storage account'
    }

    It 'works out a field made with concat' {
        InModuleScope Bylaw { Resolve-BylawScaffoldField -Field "[concat('tags[', parameters('tagName'), ']')]" -Parameters @{ tagName = 'costCenter' } } | Should -BeExactly 'tags[costCenter]'
        InModuleScope Bylaw { Resolve-BylawScaffoldField -Field "[concat('tags[', field('name'), ']')]" -Parameters @{} } | Should -BeNullOrEmpty
    }

    It 'gives the request the API version <Expected> (<Source>) for <Because>' -ForEach @(
        @{ Rule = @{ then = @{ details = @{ operations = @(@{ condition = "[greaterOrEquals(requestContext().apiVersion, '2019-04-01')]" }) } } }; Expected = '2023-05-01'; Source = 'Recent'; Conditions = 'from 2019-04-01 on'; Because = 'greaterOrEquals, which a recent version meets' }
        @{ Rule = @{ then = @{ details = @{ operations = @(@{ condition = "[greater(requestContext().apiVersion, '2019-04-01')]" }) } } }; Expected = '2023-05-01'; Source = 'Recent'; Conditions = 'after 2019-04-01'; Because = 'greater' }
        @{ Rule = @{ then = @{ details = @{ operations = @(@{ condition = "[lessOrEquals('2020-01-01', requestContext().apiVersion)]" }) } } }; Expected = '2023-05-01'; Source = 'Recent'; Conditions = 'from 2020-01-01 on'; Because = 'the version on the left' }
        @{ Rule = @{ if = @{ value = '[requestContext().apiVersion]'; greaterOrEquals = '2022-09-01' } }; Expected = '2023-05-01'; Source = 'Recent'; Conditions = 'from 2022-09-01 on'; Because = 'a value condition' }
        @{ Rule = @{ then = @{ details = @{ operations = @(@{ condition = "[less(requestContext().apiVersion, '2019-04-01')]" }) } } }; Expected = '2019-03-31'; Source = 'Policy'; Conditions = 'before 2019-04-01'; Because = 'less, the day before the cut-off' }
        @{ Rule = @{ then = @{ details = @{ operations = @(@{ condition = "[greaterOrEquals(requestContext().apiVersion, '2024-02-01')]" }) } } }; Expected = '2024-02-01'; Source = 'Policy'; Conditions = 'from 2024-02-01 on'; Because = 'a cut-off after the recent version' }
        @{ Rule = @{ then = @{ details = @{ operations = @(@{ condition = "[lessOrEquals(requestContext().apiVersion, parameters('maximum'))]" }) } } }; Expected = '2021-06-01'; Source = 'Policy'; Conditions = 'up to 2021-06-01'; Because = 'a parameter' }
        @{ Rule = @{ then = @{ details = @{ operations = @(@{ condition = "[less(requestContext().apiVersion, '2019-04-01')]" }, @{ condition = "[greaterOrEquals(requestContext().apiVersion, '2019-04-01')]" }) } } }; Expected = '2019-04-01'; Source = 'Some'; Conditions = 'before 2019-04-01 and from 2019-04-01 on'; Because = 'conditions no version meets, one named that meets the most' }
        @{ Rule = @{ then = @{ details = @{ operations = @(@{ value = "[requestContext().apiVersion]" }) } } }; Expected = '2023-05-01'; Source = 'Placeholder'; Conditions = ''; Because = 'no comparison' }
    ) {
        $version = InModuleScope Bylaw -Parameters @{ Rule = $Rule } { param($Rule) Get-BylawScaffoldApiVersion -Rule $Rule -Parameters @{ maximum = '2021-06-01' } }
        $version.Version | Should -BeExactly $Expected
        $version.Source | Should -BeExactly $Source
        $version.Conditions | Should -BeExactly $Conditions
    }

    It 'writes a value as PowerShell' {
        InModuleScope Bylaw { ConvertTo-BylawScaffoldLiteral -Value ([ordered]@{ a = 'it''s'; 'b c' = $true; d = @(1, 2); e = @{} }) } | Should -BeExactly "@{ a = 'it''s'; 'b c' = `$true; d = @(1, 2); e = @{} }"
    }

    It 'gives a policy that reads subscription() a subscription, and a type a parameter gives an example type' -ForEach @(
        @{
            Rule     = @{
                if   = @{
                    allOf = @(
                        @{ field = 'type'; equals = 'Microsoft.Storage/storageAccounts' }
                        @{ field = 'Microsoft.Storage/storageAccounts/minimumTlsVersion'; notEquals = '[subscription().tenantId]' }
                    )
                }
                then = @{ effect = 'Deny' }
            }
            Patterns = @('\$script:Subscription = ', "It 'is denied when minimumTlsVersion is other-value'", 'Should -BeCompliantWith \$Policy -Parameters \$Parameters -Subscription \$Subscription')
        }
        @{
            Rule     = @{
                if   = @{
                    allOf = @(
                        @{ field = 'type'; equals = "[parameters('resourceType')]" }
                        @{ field = 'name'; like = "[parameters('resourceName')]" }
                    )
                }
                then = @{ effect = 'DenyAction'; details = @{ actionNames = @('delete') } }
            }
            Patterns = @("resourceType = 'Microsoft.Storage/storageAccounts'", "It 'can''t be deleted when name is example'")
        }
    ) {
        $text = InModuleScope Bylaw -Parameters @{ Rule = $Rule } {
            param($Rule)
            $parameters = @{ resourceType = @{ type = 'String' }; resourceName = @{ type = 'String' } }
            $json = @{ name = 'example'; properties = @{ mode = 'All'; parameters = $parameters; policyRule = $Rule } } | ConvertTo-Json -Depth 20
            $policy = [pscustomobject]@{ PSTypeName = 'Bylaw.BuildResult'; Kind = 'Policy'; Name = 'example'; Json = $json; SourceFile = (Join-Path $TestDrive 'example.json') }
            (Get-BylawScaffoldDescribe -Policy $policy -AliasPaths $null -Single) -join "`n"
        }
        foreach ($pattern in $Patterns) { $text | Should -Match $pattern }
    }

    It 'tries a value outside a parameter whose default is an empty list' {
        $candidates = @(InModuleScope Bylaw {
                Get-BylawScaffoldCandidate -Leaf @{ Field = 'name'; Operator = 'notIn'; Value = "[parameters('allowed')]"; Currents = @{} } -Parameters @{ allowed = @() }
            })
        $candidates | Should -Be @('other-value')
    }

    It 'picks an address in <Range>, and one outside it' -ForEach @(
        @{ Range = '203.0.113.0/24'; Expected = @('203.0.113.1', '203.0.114.0') }
        @{ Range = '198.51.100.10-198.51.100.20'; Expected = @('198.51.100.11', '198.51.100.21') }
        @{ Range = '10.0.0.5'; Expected = @('10.0.0.5', '10.0.0.6') }
        @{ Range = '255.255.255.255'; Expected = @('255.255.255.255', '255.255.255.254') }
        @{ Range = '0.0.0.0/0'; Expected = @('0.0.0.1') }
        @{ Range = '2001:db8::/32'; Expected = @('2001:db8::1', '2001:db9::') }
        @{ Range = 'not a range'; Expected = @() }
    ) {
        $addresses = @(InModuleScope Bylaw -Parameters @{ Range = $Range } { param($Range) Get-BylawScaffoldAddress -Range $Range })
        $addresses | Should -Be $Expected
    }
}
