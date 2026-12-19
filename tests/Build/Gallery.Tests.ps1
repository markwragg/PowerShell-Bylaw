# The conversion gallery's generator (ADR-0050), on a small source of its own: a definition that
# converts, one that doesn't, an initiative, a placeholder, a policy in a mode for built-in
# definitions only, a left-out folder, and text that would be markup if it weren't encoded. Its
# policies' behaviour tests are written and run, as the ALZ library's are.

BeforeAll {
    Set-StrictMode -Version Latest
    $script:RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
    . (Join-Path $RepoRoot 'build/Docs.ps1')
    . (Join-Path $RepoRoot 'build/gallery/Gallery.ps1')

    $script:SourceRoot = Join-Path $TestDrive 'source'
    $definitions = Join-Path $SourceRoot 'defs'
    $null = New-Item -ItemType Directory -Path (Join-Path $definitions 'excluded') -Force
    function script:Write-Definition([string] $Name, [string] $Json) {
        Set-Content -LiteralPath (Join-Path $definitions $Name) -Value $Json -Encoding utf8NoBOM
    }
    $rule = '"policyRule": { "if": { "allOf": [ { "field": "type", "equals": "Microsoft.Storage/storageAccounts" }, { "field": "Microsoft.Storage/storageAccounts/minimumTlsVersion", "notEquals": "TLS1_2" } ] }, "then": { "effect": "Deny" } }'
    Write-Definition 'tls.json' "{ `"name`": `"fixture-tls`", `"properties`": { `"displayName`": `"Fixture TLS`", `"description`": `"Requires TLS 1.2.`", `"mode`": `"Indexed`", `"metadata`": { `"category`": `"Storage`", `"version`": `"1.0.0`" }, $rule } }"
    Write-Definition 'markup.json' "{ `"name`": `"fixture-markup`", `"properties`": { `"displayName`": `"<script>alert(1)</script> & co`", `"description`": `"<img src=x onerror=alert(2)>`", `"mode`": `"Indexed`", `"metadata`": { `"category`": `"Storage`", `"version`": `"1.0.0`" }, $rule } }"
    # A resource provider mode Bylaw doesn't have yet, so it doesn't convert.
    Write-Definition 'example-data.json' '{ "name": "fixture-example-data", "properties": { "displayName": "Fixture example data", "description": "A resource provider mode Bylaw doesn''t have.", "mode": "Microsoft.Example.Data", "metadata": { "category": "Example", "version": "1.0.0" }, "policyRule": { "if": { "field": "type", "equals": "Microsoft.Example.Data/things" }, "then": { "effect": "Audit" } } } }'
    # A mode Azure allows only in built-in definitions, so it is left out (ADR-0051).
    Write-Definition 'keyvault-data.json' '{ "name": "fixture-keyvault-data", "properties": { "displayName": "Fixture Key Vault data", "description": "A resource provider mode for built-in definitions only.", "mode": "Microsoft.KeyVault.Data", "metadata": { "category": "Key Vault", "version": "1.0.0" }, "policyRule": { "if": { "field": "type", "equals": "Microsoft.KeyVault.Data/vaults/certificates" }, "then": { "effect": "Audit" } } } }'
    # A parameter type Azure doesn't have, as in Community Policy's App Configuration soft delete policy.
    Write-Definition 'minvalue.json' '{ "name": "fixture-minvalue", "properties": { "displayName": "Fixture minValue", "description": "An ARM template parameter key.", "mode": "Indexed", "metadata": { "category": "Storage", "version": "1.0.0", "deprecated": true }, "parameters": { "days": { "type": "String", "minValue": 1, "maxValue": 365 } }, "policyRule": { "if": { "allOf": [ { "field": "type", "equals": "Microsoft.Storage/storageAccounts" }, { "field": "Microsoft.Storage/storageAccounts/minimumTlsVersion", "notEquals": "[parameters(''days'')]" } ] }, "then": { "effect": "Deny" } } } }'
    Write-Definition 'int.json' '{ "name": "fixture-int", "properties": { "displayName": "Fixture int", "description": "An ARM template type.", "mode": "Indexed", "metadata": { "category": "Storage", "version": "1.0.0" }, "parameters": { "days": { "type": "int" } }, "policyRule": { "if": { "allOf": [ { "field": "type", "equals": "Microsoft.Storage/storageAccounts" }, { "field": "Microsoft.Storage/storageAccounts/minimumTlsVersion", "notEquals": "[parameters(''days'')]" } ] }, "then": { "effect": "Deny" } } } }'
    Write-Definition 'placeholder.json' '{ "name": "fixture-placeholder", "properties": { "displayName": "Fixture placeholder", "description": "Never matches.", "metadata": { "category": "Regulatory Compliance", "version": "1.0.0" }, "policyRule": { "if": { "allOf": [ { "field": "type", "in": [ "Microsoft.Resources/subscriptions" ] }, { "value": "false", "equals": "true" } ] }, "then": { "effect": "audit" } } } }'
    Write-Definition 'excluded/copy.json' "{ `"name`": `"fixture-copy`", `"properties`": { `"displayName`": `"Fixture copy`", `"description`": `"Left out.`", `"mode`": `"Indexed`", `"metadata`": { `"category`": `"Storage`", `"version`": `"1.0.0`" }, $rule } }"
    Write-Definition 'set.json' '{ "name": "fixture-set", "properties": { "displayName": "Fixture set", "description": "An initiative.", "metadata": { "category": "Storage", "version": "1.0.0" }, "policyDefinitions": [ { "policyDefinitionReferenceId": "tls", "policyDefinitionId": "/providers/Microsoft.Management/managementGroups/contoso/providers/Microsoft.Authorization/policyDefinitions/fixture-tls" } ] } }'
    Set-Content -LiteralPath (Join-Path $SourceRoot 'THIRD-PARTY-NOTICES.md') -Value "# Notices`n`n## Licence`n`nMIT License`n`nCopyright (c) Fixture" -Encoding utf8NoBOM

    $sources = Join-Path $TestDrive 'sources.psd1'
    Set-Content -LiteralPath $sources -Encoding utf8NoBOM -Value @"
@{ Sources = @( @{ Name = 'fixture'; Title = 'Fixture source'; Repository = 'example/fixture'; Commit = '0123456789abcdef0123456789abcdef01234567'; Path = '$($SourceRoot.Replace("'", "''"))'; Folders = @('defs'); Layout = 'Files'; Exclude = @('/excluded/'); Url = 'https://example.test/{path}'; Tests = `$true } ) }
"@
    $script:Out = Join-Path $TestDrive 'gallery'
    $script:Summary = @(New-GallerySite -RepositoryRoot $RepoRoot -OutputPath $Out -CachePath (Join-Path $TestDrive 'cache') -SourcesPath $sources -InformationAction Ignore)
    $script:Index = Get-Content -Raw (Join-Path $Out 'index.json') | ConvertFrom-Json
    function script:Get-Entry([string] $Title) {
        $record = @($Index.entries | Where-Object t -EQ $Title)[0]
        [System.IO.File]::ReadAllText((Join-Path $Out "$($record.p)index.html"))
    }
}

AfterAll {
    Remove-Module -Name Bylaw -Force -ErrorAction SilentlyContinue
}

Describe 'New-GallerySite' {
    It 'converts what it shows, and counts what it leaves out' {
        $Summary.Count | Should -Be 1
        $Summary[0].Converted | Should -Be 3 -Because 'both policies and the initiative convert'
        $Summary[0].Failed | Should -Be 3 -Because 'the int and minValue fixtures break a check or Azure, and example data has a mode Bylaw doesn''t have yet'
        $Summary[0].Initiatives | Should -Be 1
        $Summary[0].LeftOut.Path | Should -Be 1
        $Summary[0].LeftOut.Placeholder | Should -Be 1
        $Summary[0].LeftOut.BuiltInOnly | Should -Be 1
        @($Index.entries).Count | Should -Be 6
        $Index.entries.t | Should -Not -Contain 'Fixture placeholder'
        $Index.entries.t | Should -Not -Contain 'Fixture Key Vault data' -Because 'Azure allows its mode only in built-in definitions'
        $Index.entries.t | Should -Not -Contain 'Fixture copy'
    }

    It 'records each entry for the search and filters' {
        $tls = @($Index.entries | Where-Object t -EQ 'Fixture TLS')[0]
        $tls.s | Should -Be 'fixture'
        $tls.k | Should -Be 'Policy'
        $tls.c | Should -Be 'Storage'
        $tls.e | Should -Be @('Deny')
        $tls.r | Should -Be 'Converted'
        $tls.p | Should -Be 'fixture/fixture-tls/'
        $tls.g | Should -Be @('tls')
    }

    It 'lists the protection goals and presets for the index''s filters (#203)' {
        $Index.goals.id | Should -Contain 'tls'
        @($Index.goals | Where-Object id -EQ 'tls')[0].label | Should -Be 'TLS and HTTPS'
        $preset = @($Index.presets | Where-Object id -EQ 'require-tls')[0]
        $preset.goal | Should -Be 'tls'
        $preset.effects | Should -Contain 'Deny'
        @($Index.entries | Where-Object t -EQ 'Fixture example data')[0].g | Should -BeNullOrEmpty -Because 'it names no goal'
    }

    It 'shows an entry''s protection goals, each linking to the index filtered by it (#203)' {
        Get-Entry 'Fixture TLS' | Should -Match '<a class="badge goal" href="\.\./\.\./\?goal=tls">TLS and HTTPS</a>'
        Get-Entry 'Fixture example data' | Should -Not -Match 'class="badge goal"'
    }

    It 'shows a converted definition''s JSON beside its bylaw, and links its source' {
        $page = Get-Entry 'Fixture TLS'
        $page | Should -Match 'Azure Policy JSON'
        $page | Should -Match '<strong>Bylaw</strong>'
        $page | Should -Match '<span class="k">Must</span>'
        $page | Should -Match 'href="https://example.test/defs/tls.json"'
        $page | Should -Match 'Converted by Bylaw \d+\.\d+\.\d+'
    }

    It 'shows a converted definition''s JSON and the Bicep Bylaw builds from it in tabs, JSON first (ADR-0064)' {
        $page = Get-Entry 'Fixture TLS'
        $page | Should -Match '<input type="radio" name="view" id="view-json" checked><input type="radio" name="view" id="view-bicep">'
        $page | Should -Match '<label for="view-json">Azure Policy JSON</label><label for="view-bicep">Bicep, built by Bylaw</label>'
        $page | Should -Match '<span class="view-bicep">fixture-tls\.bicep &middot; \d+ lines</span>'
        $page | Should -Match '<pre class="view-bicep"><code><span class="c">// Generated by Bylaw from fixture-tls\.bylaw\.ps1\.'
        $page | Should -Match '<span class="s">&#39;Microsoft\.Authorization/policyDefinitions@2025-11-01&#39;</span>'
        $initiative = Get-Entry 'Fixture set'
        $initiative | Should -Match '<span class="s">&#39;Microsoft\.Authorization/policySetDefinitions@2025-11-01&#39;</span>'
    }

    It 'shows only the JSON of a definition that doesn''t convert' {
        $page = Get-Entry 'Fixture example data'
        $page | Should -Match 'Azure Policy JSON'
        $page | Should -Not -Match 'view-bicep'
    }

    It 'shows why a definition doesn''t convert, with the diagnostic''s link' {
        $page = Get-Entry 'Fixture example data'
        $page | Should -Match "Doesn&#39;t convert yet|Doesn't convert yet"
        $page | Should -Match '<a href="https://bylaw\.cloud/[^"]+#byl6002">BYL6002</a>'
        $page | Should -Not -Match '<strong>Bylaw</strong>'
    }

    It 'says a definition that breaks a Bylaw check breaks it, rather than that it doesn''t convert yet' {
        $page = Get-Entry 'Fixture int'
        $page | Should -Match 'Breaks a Bylaw check'
        $page | Should -Match 'breaks a Bylaw check, so <code>ConvertTo-Bylaw</code> can&#39;t convert it as it is|breaks a Bylaw check, so <code>ConvertTo-Bylaw</code> can''t convert it as it is'
        $page | Should -Match '<a href="https://bylaw\.cloud/[^"]+#byl6013">BYL6013</a>'
        $page | Should -Not -Match "Doesn&#39;t convert yet|Doesn't convert yet"
    }

    It 'links the check a definition breaks, and says where in the JSON (#129)' {
        $page = Get-Entry 'Fixture int'
        $page | Should -Match '<a href="https://bylaw\.cloud/[^"]+/Diagnostics-BYL1xxx/#byl1015">BYL1015</a> at properties\.parameters\.days\.type: '
    }

    It 'groups a check definitions break by the check, not where in the JSON (#129)' {
        $first = [pscustomobject]@{ Code = 'BYL6013'; Message = "The definition breaks a Bylaw check, so ConvertTo-Bylaw can't convert it as it is: BYL1015 at properties.parameters.days.type: Parameter 'days' has unknown type 'int'. Did you mean Integer?" }
        $second = [pscustomobject]@{ Code = 'BYL6013'; Message = "The definition breaks a Bylaw check, so ConvertTo-Bylaw can't convert it as it is: BYL1015 at properties.parameters['a b'].type: Parameter 'a b' has unknown type 'bool'. Did you mean Boolean?" }
        Get-GalleryFailureReason -Diagnostic $first | Should -Be "BYL6013: BYL1015: Parameter '...' has unknown type '...'."
        Get-GalleryFailureReason -Diagnostic $second | Should -Be (Get-GalleryFailureReason -Diagnostic $first)
    }

    It 'says Azure rejects a definition with a parameter key Azure doesn''t have (#103)' {
        $page = Get-Entry 'Fixture minValue'
        $page | Should -Match 'Azure rejects it'
        $page | Should -Match '<a href="https://bylaw\.cloud/[^"]+#byl6014">BYL6014</a>'
        $page | Should -Not -Match "Doesn&#39;t convert yet|Doesn't convert yet|Breaks a Bylaw check"
    }

    It 'links an initiative''s members to their entries' {
        Get-Entry 'Fixture set' | Should -Match '<a href="\.\./\.\./fixture/fixture-tls/">Fixture TLS</a>'
    }

    It 'encodes text from definitions, so none of it is markup' {
        $page = Get-Entry '<script>alert(1)</script> & co'
        $page | Should -Not -Match '<script>alert'
        $page | Should -Not -Match '<img src=x'
        $page | Should -Match '&lt;script&gt;alert\(1\)&lt;/script&gt; &amp; co'
    }

    It 'loads only its own script and style, under a content security policy' {
        foreach ($file in Get-ChildItem -Path $Out -Recurse -Filter '*.html') {
            $html = [System.IO.File]::ReadAllText($file.FullName)
            $html | Should -Match "Content-Security-Policy"" content=""default-src 'none'; script-src 'self'" -Because $file.FullName
            $html | Should -Not -Match '<script>' -Because "$($file.FullName) has no inline script"
            $html | Should -Not -Match '<style' -Because "$($file.FullName) has no inline style"
            $html | Should -Not -Match ' style="' -Because "$($file.FullName) has no inline style"
        }
    }

    It 'shows a policy''s behaviour tests: each one, how it ran, and the Pester file' {
        $page = Get-Entry 'Fixture TLS'
        $page | Should -Match '<span class="badge status-converted">&#10003; \d+ behaviour tests pass</span>'
        $page | Should -Match '<h2>What it does</h2>'
        $page | Should -Match '<tr><td>complies</td><td>Compliant</td><td><span class="pass">&#10003; Passes</span></td></tr>'
        $page | Should -Match '<tr><td>is denied when minimumTlsVersion is [^<]+</td><td>Non-compliant</td><td><span class="pass">'
        $page | Should -Match 'The Pester file <code>New-BylawTest</code> wrote &middot; tls\.Tests\.ps1'
        $page | Should -Match '<span class="k">Import-Module</span> Bylaw' -Because 'the file shown imports Bylaw by name, as a user''s would'
        $page | Should -Match 'New-BylawTest \./tls\.json; Invoke-Pester'
        @($Index.entries | Where-Object t -EQ 'Fixture TLS')[0].x | Should -Be 'Passed'
    }

    It 'shows no behaviour tests for an initiative' {
        Get-Entry 'Fixture set' | Should -Not -Match 'What it does|behaviour test'
        @($Index.entries | Where-Object t -EQ 'Fixture set')[0].x | Should -BeNullOrEmpty
    }

    It 'encodes the behaviour tests'' text from definitions' {
        $page = Get-Entry '<script>alert(1)</script> & co'
        $page | Should -Match '<h2>What it does</h2>'
        $page | Should -Not -Match '<script>alert'
    }

    It 'counts the policies whose behaviour tests pass on the coverage page, and links them with the deprecated ones' {
        $coverage = [System.IO.File]::ReadAllText((Join-Path $Out 'coverage/index.html'))
        $coverage | Should -Match '<h2>Behaviour tests</h2>'
        $coverage | Should -Match 'writes behaviour tests for <strong>\d+ of 5</strong> policies from Fixture source, and they pass \(\d+ of the 4 that aren''t deprecated\)\.'
        $coverage | Should -Match 'href="\.\./\?source=fixture&amp;tests=Passed&amp;deprecated=show"'
    }

    It 'has a coverage page, category pages, notices and the index''s files' {
        $coverage = [System.IO.File]::ReadAllText((Join-Path $Out 'coverage/index.html'))
        $coverage | Should -Match '<td>Fixture source</td><td>5</td><td>1</td>'
        $coverage | Should -Match 'BYL6002'
        $coverage | Should -Match '1 placeholders whose rule can never match'
        $coverage | Should -Match '1 policies in a mode Azure allows only in built-in definitions'
        $coverage | Should -Match '<tr><td><a href="\.\./\?goal=tls">TLS and HTTPS</a></td><td>\d+</td></tr>'
        $coverage | Should -Match '\d+ have none'
        Test-Path (Join-Path $Out 'categories/storage/index.html') | Should -BeTrue
        [System.IO.File]::ReadAllText((Join-Path $Out 'notices/index.html')) | Should -Match 'Copyright \(c\) Fixture'
        foreach ($file in 'index.html', 'gallery.js', 'gallery.css', 'bylaw-logo.png') {
            Test-Path (Join-Path $Out $file) | Should -BeTrue -Because $file
        }
    }
}

Describe 'Get-GallerySourceRoot' {
    It 'uses a remote source''s finished download, without downloading it again' {
        $source = @{ Name = 'remote'; Repository = 'example/remote'; Commit = 'abcdef0123456789abcdef0123456789abcdef01'; Folders = @('defs') }
        $cache = Join-Path $TestDrive 'remote-cache'
        $folder = Join-Path $cache 'remote-abcdef012345'
        $null = New-Item -ItemType Directory -Path $folder -Force
        Set-Content -LiteralPath (Join-Path $folder '.complete') -Value ''
        Get-GallerySourceRoot -Source $source -RepositoryRoot $RepoRoot -CachePath $cache | Should -Be $folder
    }

    It 'uses a source in this repository where it is' {
        Get-GallerySourceRoot -Source @{ Name = 'alz'; Path = 'tests/Alz' } -RepositoryRoot $RepoRoot -CachePath $TestDrive | Should -Be (Join-Path $RepoRoot 'tests/Alz')
    }
}

Describe 'The gallery''s sources' {
    It 'pins the ALZ source at the commit of the copy in tests/Alz, so its links show what it shows' {
        $alz = @(Get-GallerySourceList -Path (Join-Path $RepoRoot 'build/gallery/sources.psd1') | Where-Object { $_.Name -eq 'alz' })[0]
        $copy = Get-Content -Raw (Join-Path $RepoRoot 'tests/Alz/snapshot.json') | ConvertFrom-Json
        $alz.Commit | Should -Be $copy.commit
        $alz.Url | Should -BeLike "*/blob/$($copy.commit)/*"
    }
}

Describe 'Test-GalleryPlaceholder' {
    It 'finds a rule that can never match: <Case>' -ForEach @(
        @{ Case = 'inside allOf'; Rule = @{ allOf = @(@{ field = 'type'; equals = 'x' }, @{ value = 'false'; equals = 'true' }) }; Expected = $true }
        @{ Case = 'a real value condition'; Rule = @{ value = '[field(''x'')]'; equals = 'true' }; Expected = $false }
        @{ Case = 'an ordinary rule'; Rule = @{ field = 'type'; equals = 'x' }; Expected = $false }
    ) {
        Test-GalleryPlaceholder -Node $Rule | Should -Be $Expected
    }
}

Describe 'Get-GalleryTestCase' {
    It 'reads each test, the result it expects, and whether it is one to fill in' {
        $text = @'
Describe 'x' {
    BeforeAll {
        function script:New-VirtualMachine {
            # A virtual machine the policy applies to.
            @{ type = 'Microsoft.Compute/virtualMachines' }
        }

        function script:New-Schedule {
            # TODO: a schedule that satisfies the existence condition. Bylaw couldn't find one.
            @{ type = 'Microsoft.DevTestLab/schedules' }
        }
    }

    It 'complies with a schedule' {
        New-VirtualMachine | Should -BeCompliantWith $Policy -Related (New-Schedule)
    }

    It 'needs a deployment without a schedule' {
        New-VirtualMachine | Should -ViolatePolicy $Policy -Related @()
    }

    It 'doesn''t apply to a virtual network' {
        @{ type = 'Microsoft.Network/virtualNetworks' } | Should -NotApplyTo $Policy
    }

    It 'is denied when TODO' {
        # TODO: change what makes the virtual machine break the policy.
        New-VirtualMachine | Should -ViolatePolicy $Policy
    }
}
'@
        $cases = @(Get-GalleryTestCase -Text $text)
        $cases.Name | Should -Be @('complies with a schedule', 'needs a deployment without a schedule', 'doesn''t apply to a virtual network', 'is denied when TODO')
        $cases.Expects | Should -Be @('Compliant', 'NonCompliant', 'NotApplicable', 'NonCompliant')
        $cases.Todo | Should -Be @($true, $false, $false, $true) -Because 'a test that uses a resource New-BylawTest couldn''t find is one to fill in too'
    }

    It 'reads a remediation test of a Modify or Append policy, and one that remediation doesn''t fix' {
        $text = @'
Describe 'x' {
    It 'is fixed when minimumTlsVersion is TLS1_0' {
        $r | Should -BeRemediatedBy $Policy
    }

    It 'is not fixed when kind is Storage' {
        $r | Should -Not -BeRemediatedBy $Policy
    }
}
'@
        $cases = @(Get-GalleryTestCase -Text $text)
        $cases.Expects | Should -Be @('Remediated', 'NotRemediated')
        $cases.Todo | Should -Be @($false, $false)
    }

    It 'reads a name as Pester shows it, with its quotes undoubled and its angle brackets unescaped' {
        $curly = [char] 0x2019
        $text = "Describe 'x' {`n    It 'is denied when it isn$curly$curly" + 't ''''public'''' and uses `<base />' + "' {`n        `$r | Should -ViolatePolicy `$Policy`n    }`n}"
        $cases = @(Get-GalleryTestCase -Text $text)
        $cases.Name | Should -Be ("is denied when it isn$curly" + 't ''public'' and uses <base />')
    }
}

Describe 'Get-GalleryTestSection' {
    It 'shows a test that fails, with its message, and says so' {
        $cases = @(
            [pscustomobject]@{ Name = 'complies'; Expects = 'Compliant'; Todo = $false; Result = 'Passed'; Message = '' }
            [pscustomobject]@{ Name = 'is <b>denied</b>'; Expects = 'NonCompliant'; Todo = $false; Result = 'Failed'; Message = 'Expected "it" & more' }
        )
        $tests = [pscustomobject]@{ Status = 'Failed'; Reason = ''; Text = "It 'x' {}"; FileName = 'x.Tests.ps1'; Passed = 1; Todo = 0; Failed = 1; Cases = $cases }
        $html = Get-GalleryTestSection -Tests $tests -SourceName 'x.json'
        $html | Should -Match 'some of them fail when they run, which is a bug in Bylaw'
        $html | Should -Match '<td>is &lt;b&gt;denied&lt;/b&gt;</td>'
        $html | Should -Match '<span class="fail" title="Expected &quot;it&quot; &amp; more">&#10007; Failed</span>'
        Get-GalleryTestBadge -Tests $tests | Should -Match '1 of 2 behaviour tests fail'
    }

    It 'shows a test to fill in as one, not as a failure' {
        $cases = @([pscustomobject]@{ Name = 'complies'; Expects = 'Compliant'; Todo = $true; Result = 'Failed'; Message = 'no example' })
        $tests = [pscustomobject]@{ Status = 'Passed'; Reason = ''; Text = "It 'x' {}"; FileName = 'x.Tests.ps1'; Passed = 1; Todo = 1; Failed = 0; Cases = $cases }
        $html = Get-GalleryTestSection -Tests $tests -SourceName 'x.json'
        $html | Should -Match '<span class="todo">To fill in: no example found</span>'
        $html | Should -Match 'It fails until someone writes one'
    }

    It 'says why a policy has no tests' {
        $tests = [pscustomobject]@{ Status = 'None'; Reason = "Test-BylawCompliance can't say whether a vault complies."; Text = ''; FileName = ''; Cases = @(); Passed = 0; Todo = 0; Failed = 0 }
        $html = Get-GalleryTestSection -Tests $tests -SourceName 'x.json'
        $html | Should -Match 'wrote no behaviour tests for this policy\. Test-BylawCompliance can&#39;t say'
        $html | Should -Not -Match '<details>'
        Get-GalleryTestBadge -Tests $tests | Should -Be '<span class="badge">No behaviour tests</span>'
    }
}
