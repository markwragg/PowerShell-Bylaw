# Initiative members by -Id, checked against the snapshot of the built-in policies, and
# PolicyDefinition -Id's completion (ADR-0058). The tests use a small snapshot of their own.

BeforeAll {
    $script:Module = Import-Module -Name (Join-Path $PSScriptRoot '../../../src/Bylaw.psd1') -Force -PassThru
    $PSDefaultParameterValues['Build-Bylaw:InformationAction'] = 'Ignore'

    $script:Tagging = '11111111-1111-4111-8111-111111111111'
    $script:Storage = '22222222-2222-4222-8222-222222222222'
    $script:Retired = '33333333-3333-4333-8333-333333333333'
    $script:Trial = '44444444-4444-4444-8444-444444444444'
    # The separator in a completion's tooltip.
    $script:Dot = [char] 0x00B7
    $snapshot = [ordered]@{
        schemaVersion = 1
        source        = 'Azure/azure-policy'
        commit        = 'abcdef0123456789abcdef0123456789abcdef01'
        policies      = [ordered]@{
            $Tagging = [ordered]@{
                displayName = 'Inherit a tag from the resource group'
                version     = '1.0.0'
                versions    = @('1.0.0')
                mode        = 'Indexed'
                effects     = @('Modify')
                parameters  = [ordered]@{ tagName = [ordered]@{ type = 'String' } }
            }
            $Storage = [ordered]@{
                displayName = 'Secure transfer to storage accounts should be enabled'
                version     = '2.1.0'
                versions    = @('2.1.0', '2.0.0', '1.0.0')
                mode        = 'Indexed'
                effects     = @('Audit', 'Deny', 'Disabled')
                parameters  = [ordered]@{
                    effect  = [ordered]@{ type = 'String'; defaultValue = 'Audit'; allowedValues = @('Audit', 'Deny', 'Disabled') }
                    minimum = [ordered]@{ type = 'Integer'; defaultValue = 1 }
                }
            }
            $Retired = [ordered]@{
                displayName = '[Deprecated]: Old storage check #> with a comment end'
                version     = '1.0.0'
                versions    = @('1.0.0')
                mode        = 'All'
                effects     = @('Audit')
                deprecated  = $true
                parameters  = [ordered]@{}
            }
            $Trial = [ordered]@{
                displayName = '[Preview]: Storage accounts should use a #> trial feature'
                version     = '1.0.0-preview'
                versions    = @('1.0.0-preview')
                mode        = 'All'
                effects     = @('Audit')
                preview     = $true
                parameters  = [ordered]@{}
            }
        }
    }
    $script:SnapshotPath = Join-Path $TestDrive 'builtins.json'
    $snapshot | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $SnapshotPath
    & $Module { param($Path) $script:BylawBuiltInSnapshotPath = $Path; $script:BylawBuiltInSnapshotCache = $null } $SnapshotPath

    function script:Invoke-BuiltInBuild {
        # Builds one initiative. Returns the error codes, the warnings, and the result's Information
        # when the build succeeds.
        param([string] $Body, [string] $Extra = '')
        $root = Join-Path $TestDrive ([guid]::NewGuid().ToString('n').Substring(0, 8))
        $null = New-Item -ItemType Directory -Force -Path (Join-Path $root '.git')
        $text = @"
Initiative 'storage-baseline' {
    Properties @{ DisplayName = 'Storage baseline'; Category = 'Storage' }
    $Extra
    $Body
}
"@
        [System.IO.File]::WriteAllText((Join-Path $root 'initiative.bylaw.ps1'), $text)
        $warnings = $null
        try {
            $results = @(Build-Bylaw -Path $root -PassThru -WarningVariable warnings -WarningAction SilentlyContinue)
            [pscustomobject]@{ Codes = @(); Warnings = @($warnings | ForEach-Object { "$_" }); Information = @($results | ForEach-Object { @($_.Information) }) }
        }
        catch {
            [pscustomobject]@{ Codes = @($_.Exception.Diagnostics | ForEach-Object Code); Warnings = @($warnings | ForEach-Object { "$_" }); Information = @() }
        }
    }

    function script:Get-IdCompletion {
        param([string] $Word)
        $text = "Initiative 'x' { PolicyDefinition -Id $Word"
        @((TabExpansion2 -inputScript $text -cursorColumn $text.Length).CompletionMatches)
    }
}

AfterAll {
    Remove-Module -Name Bylaw -Force -ErrorAction SilentlyContinue
}

Describe 'Members by -Id, against the snapshot of the built-in policies (ADR-0058)' {
    It 'accepts a built-in member whose parameters fit, by GUID or by full ID' {
        $result = Invoke-BuiltInBuild -Extra 'Parameter Effect -AllowedValues Audit, Deny -Default Audit' -Body @"
PolicyDefinition -Id $Tagging -ReferenceId Tag -Parameters @{ tagName = 'CostCenter' }
PolicyDefinition -Id '/providers/Microsoft.Authorization/policyDefinitions/$Storage' -ReferenceId Https -Version '2.*.*' -Parameters @{ effect = Param Effect }
"@
        $result.Codes | Should -BeNullOrEmpty
        $result.Warnings | Should -BeNullOrEmpty
    }

    It 'warns, BYL3134, that <Case>' -ForEach @(
        @{ Case = 'a name isn''t a parameter'; Body = "PolicyDefinition -Id 11111111-1111-4111-8111-111111111111 -ReferenceId Tag -Parameters @{ tagName = 'x'; tagNmae = 'y' }"; Like = "*passes 'tagNmae', which is not a parameter of built-in policy 'Inherit a tag from the resource group' (11111111-1111-4111-8111-111111111111). Its parameters: tagName.*" }
        @{ Case = 'a parameter without a default isn''t passed'; Body = "PolicyDefinition -Id 11111111-1111-4111-8111-111111111111 -ReferenceId Tag"; Like = "*doesn't pass 'tagName'*" }
        @{ Case = 'a literal isn''t allowed'; Body = "PolicyDefinition -Id 22222222-2222-4222-8222-222222222222 -ReferenceId Https -Parameters @{ effect = 'Modify' }"; Like = '*passes "Modify" to ''effect'', which allows only*' }
        @{ Case = 'a literal is of the wrong type'; Body = "PolicyDefinition -Id 22222222-2222-4222-8222-222222222222 -ReferenceId Https -Parameters @{ minimum = 'one' }"; Like = "*to 'minimum', which is of type Integer*" }
        @{ Case = '-Version matches none of its versions'; Body = "PolicyDefinition -Id 22222222-2222-4222-8222-222222222222 -ReferenceId Https -Version '3.*.*'"; Like = '*asks for version 3.`*.`*, but built-in policy*has versions 2.1.0, 2.0.0, 1.0.0*' }
    ) {
        $result = Invoke-BuiltInBuild -Body $Body
        $result.Codes | Should -BeNullOrEmpty -Because 'a stale snapshot must not fail a correct build'
        $warning = @($result.Warnings | Where-Object { $_ -like '*BYL3134*' })
        $warning.Count | Should -Be 1
        $warning[0] | Should -BeLike $Like
        $warning[0] | Should -BeLike '*snapshot of the built-in policies at Azure/azure-policy abcdef0*'
    }

    It 'warns, BYL3134, when an initiative parameter of another type is passed' {
        $result = Invoke-BuiltInBuild -Extra 'Parameter Minimum -Type String -Default x' -Body "PolicyDefinition -Id $Storage -ReferenceId Https -Parameters @{ minimum = Param Minimum }"
        @($result.Warnings | Where-Object { $_ -like '*BYL3134*of type String*' }).Count | Should -Be 1
    }

    It 'doesn''t check the parameters of a member pinned to an older version than the snapshot''s' {
        $result = Invoke-BuiltInBuild -Body "PolicyDefinition -Id $Storage -ReferenceId Https -Version '1.*.*' -Parameters @{ removedSince = 1 }"
        $result.Codes | Should -BeNullOrEmpty
        $result.Warnings | Should -BeNullOrEmpty
    }

    It 'warns, BYL3131, about a built-in the snapshot doesn''t have, and nothing more' {
        $result = Invoke-BuiltInBuild -Body "PolicyDefinition -Id 55555555-5555-4555-8555-555555555555 -ReferenceId New -Parameters @{ anything = 1 }"
        $result.Codes | Should -BeNullOrEmpty
        $result.Warnings.Count | Should -Be 1
        $result.Warnings[0] | Should -BeLike "*BYL3131*isn't in Bylaw's snapshot*at Azure/azure-policy abcdef0*"
    }

    It 'doesn''t check a definition at a management group or subscription, a custom one' {
        $body = @"
PolicyDefinition -Id '/providers/Microsoft.Management/managementGroups/contoso/providers/Microsoft.Authorization/policyDefinitions/$Tagging' -ReferenceId Mg
PolicyDefinition -Id '/subscriptions/00000000-0000-0000-0000-000000000000/providers/Microsoft.Authorization/policyDefinitions/custom' -ReferenceId Sub
"@
        $result = Invoke-BuiltInBuild -Body $body
        $result.Codes | Should -BeNullOrEmpty
        $result.Warnings | Should -BeNullOrEmpty
    }

    It 'warns, BYL3132, about a deprecated built-in, and gives Information, BYL3133, about a preview one' {
        $result = Invoke-BuiltInBuild -Body "PolicyDefinition -Id $Retired -ReferenceId Old; PolicyDefinition -Id $Trial -ReferenceId Trial"
        $result.Warnings.Count | Should -Be 1
        $result.Warnings[0] | Should -BeLike '*BYL3132*is deprecated*'
        $information = @($result.Information | Where-Object Code -EQ 'BYL3133')
        $information.Count | Should -Be 1
        "$($information[0].Severity)" | Should -Be 'Information'
    }

    It 'reads the snapshot only when an initiative has a built-in member' {
        & $Module { $script:BylawBuiltInSnapshotCache = $null }
        $null = Invoke-BuiltInBuild -Body "PolicyDefinition -Id '/subscriptions/00000000-0000-0000-0000-000000000000/providers/Microsoft.Authorization/policyDefinitions/custom' -ReferenceId Sub"
        & $Module { $script:BylawBuiltInSnapshotCache } | Should -BeNullOrEmpty
        $null = Invoke-BuiltInBuild -Body "PolicyDefinition -Id $Tagging -ReferenceId Tag -Parameters @{ tagName = 'x' }"
        & $Module { $script:BylawBuiltInSnapshotCache } | Should -Not -BeNullOrEmpty
    }

    It 'checks against the bundled snapshot by default, which has every built-in it is given' {
        $bundled = Join-Path (Split-Path $Module.Path) 'Data/builtins.json'
        $document = [System.IO.File]::ReadAllText($bundled) | ConvertFrom-Json -AsHashtable -Depth 100
        $document['policies'].Count | Should -BeGreaterThan 3000
        $document['policies']['404c3081-a854-4457-ae30-26a93ef643f9']['parameters'].Keys | Should -Contain 'effect'
    }
}

Describe 'Completing PolicyDefinition -Id (ADR-0058)' {
    It 'offers built-ins whose display name contains the word, as the GUID with the name in a comment' {
        $results = @(Get-IdCompletion -Word 'transfer')
        $results.Count | Should -Be 1
        $results[0].CompletionText | Should -Be "'$Storage' <# Secure transfer to storage accounts should be enabled #>"
        $results[0].ListItemText | Should -Be 'Secure transfer to storage accounts should be enabled'
        $results[0].ToolTip | Should -BeLike "*$Storage $Dot version 2.1.0 $Dot Audit, Deny, Disabled"
    }

    It 'offers a built-in by the start of its GUID, keeping a double quote' {
        $results = @(Get-IdCompletion -Word '"1111')
        $results.Count | Should -Be 1
        $results[0].CompletionText | Should -BeLike """$Tagging"" <# Inherit a tag*"
    }

    It 'leaves out deprecated built-ins, and keeps a #> in a name from ending the comment' {
        $results = @(Get-IdCompletion -Word 'storage')
        @($results | ForEach-Object ListItemText) | Should -Not -Contain '[Deprecated]: Old storage check #> with a comment end'
        $trial = $results | Where-Object ListItemText -Like '*trial*'
        $trial.CompletionText | Should -BeLike '*use a # > trial feature #>'
        $trial.ToolTip | Should -BeLike "*$Dot preview"
        # The completion parses as the ID and a comment.
        $errors = $null
        $null = [System.Management.Automation.Language.Parser]::ParseInput("PolicyDefinition -Id $($trial.CompletionText) -ReferenceId T", [ref] $null, [ref] $errors)
        $errors | Should -BeNullOrEmpty
    }
}
