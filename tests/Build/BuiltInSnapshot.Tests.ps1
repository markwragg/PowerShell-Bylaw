# The snapshot of the built-in policies, src/Data/builtins.json (ADR-0058): taken from the gallery's
# pinned commit, in its format, and written by build/data/BuiltInSnapshot.ps1 as the checks read it.

BeforeAll {
    $script:RepositoryRoot = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
    . (Join-Path $RepositoryRoot 'build/data/BuiltInSnapshot.ps1')
    $script:SnapshotPath = Join-Path $RepositoryRoot 'src/Data/builtins.json'
    $script:Text = [System.IO.File]::ReadAllText($SnapshotPath)
    $script:Snapshot = $Text | ConvertFrom-Json -AsHashtable -Depth 100
    $script:BuiltInSource = @((Import-PowerShellDataFile -Path (Join-Path $RepositoryRoot 'build/gallery/sources.psd1')).Sources | Where-Object Name -EQ 'builtin')[0]
}

Describe 'The snapshot of the built-in policies' {
    It 'is from the commit the gallery pins, so the two never disagree' {
        $Snapshot['schemaVersion'] | Should -Be 1
        $Snapshot['source'] | Should -Be $BuiltInSource.Repository
        $Snapshot['commit'] | Should -Be $BuiltInSource.Commit -Because 'moving the gallery''s pin regenerates the snapshot: ./build/data/Update-BuiltInSnapshot.ps1'
    }

    It 'has every public cloud built-in policy, with what the checks and completion read' {
        $Snapshot['policies'].Count | Should -BeGreaterThan 3000
        # The first 200 by name, sorted, since PowerShell 7.2 reads JSON into an unordered Hashtable
        # whose order changes with each process's string hashing.
        $names = [string[]] @($Snapshot['policies'].Keys)
        [System.Array]::Sort($names, [System.StringComparer]::Ordinal)
        foreach ($name in @($names | Select-Object -First 200)) {
            $policy = $Snapshot['policies'][$name]
            # A GUID, but for one name Azure itself gives a built-in: 'Transparent Data Encryption on
            # SQL databases should be enabled' is 17k78e20-..., with a 'k' (checked 2026-12-08).
            $name | Should -Match '^([0-9a-f]{8}|17k78e20)-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
            $policy['displayName'] | Should -Not -BeNullOrEmpty
            $policy['version'] | Should -Match '^\d+\.\d+\.\d+'
            @($policy['versions']) | Should -Contain $policy['version']
            $policy['parameters'] | Should -BeOfType [System.Collections.IDictionary]
            $policy.Contains('policyRule') | Should -BeFalse
        }
    }

    It 'has one policy per line, sorted by name, so a refresh''s diff shows the policies that changed' {
        $Text | Should -Not -Match "`r"
        $lines = @($Text.Split("`n") | Where-Object { $_ -match '^    "' })
        $lines.Count | Should -Be $Snapshot['policies'].Count
        $names = [string[]] @($lines | ForEach-Object { ($_ -split '"')[1] })
        $sorted = [string[]] $names.Clone()
        [System.Array]::Sort($sorted, [System.StringComparer]::Ordinal)
        $names | Should -Be $sorted
        ConvertTo-BuiltInSnapshotText -Source $Snapshot['source'] -Commit $Snapshot['commit'] -Policies $Snapshot['policies'] | Should -BeExactly $Text
    }

    It 'has the entry the generator writes for <Name>, a built-in in the evaluation''s sample' -ForEach @(
        Get-ChildItem -Path (Join-Path $PSScriptRoot '../../build/eval/sample') -Filter '*.json' | Select-Object -First 5 | ForEach-Object { @{ Name = $_.BaseName; Path = $_.FullName } }
    ) {
        $definition = [System.IO.File]::ReadAllText($Path) | ConvertFrom-Json -AsHashtable -Depth 100
        $expected = ConvertTo-Json -InputObject (ConvertTo-BuiltInSnapshotEntry -Definition $definition) -Depth 20 -Compress
        $line = @($Text.Split("`n") | Where-Object { $_.StartsWith("    ""$Name"": ") })[0]
        $line.Substring("    ""$Name"": ".Length).TrimEnd(',') | Should -BeExactly $expected
    }
}

Describe 'Comparing two snapshots' {
    It 'finds the policies added, removed, changed and newly deprecated' {
        $old = @{
            a = @{ displayName = 'A'; version = '1.0.0' }
            b = @{ displayName = 'B'; version = '1.0.0' }
            c = @{ displayName = 'C'; version = '1.0.0' }
        }
        $new = @{
            a = @{ displayName = 'A'; version = '1.0.0' }
            c = @{ displayName = 'C'; version = '1.1.0'; deprecated = $true }
            d = @{ displayName = 'D'; version = '1.0.0'; deprecated = $true }
        }
        $change = Compare-BuiltInSnapshot -Old $old -New $new
        $change.Added | Should -Be @('d')
        $change.Removed | Should -Be @('b')
        $change.Changed | Should -Be @('c')
        $change.Deprecated | Should -Be @('c', 'd')
    }
}

Describe 'A built-in''s entry' {
    It 'takes its effects from a literal, or from its effect parameter''s allowed values' {
        $literal = @{ name = 'x'; properties = @{ displayName = 'X'; version = '1.0.0'; versions = @('1.0.0'); mode = 'All'; policyRule = @{ then = @{ effect = 'deny' } } } }
        (ConvertTo-BuiltInSnapshotEntry -Definition $literal)['effects'] | Should -Be @('Deny')
        $parameter = @{ name = 'y'; properties = @{
                displayName = 'Y'; version = '2.0.0'; versions = @('2.0.0', '1.0.0'); mode = 'Indexed'
                metadata = @{ preview = $true }
                parameters = @{ Effect = @{ type = 'String'; allowedValues = @('audit', 'Disabled'); defaultValue = 'audit' } }
                policyRule = @{ then = @{ effect = "[parameters('effect')]" } }
            }
        }
        $entry = ConvertTo-BuiltInSnapshotEntry -Definition $parameter
        $entry['effects'] | Should -Be @('Audit', 'Disabled')
        $entry['preview'] | Should -BeTrue
        $entry.Contains('deprecated') | Should -BeFalse
        $entry['versions'] | Should -Be @('2.0.0', '1.0.0')
        $entry['parameters']['Effect']['defaultValue'] | Should -Be 'audit'
    }

    It 'is the same whatever order its keys were parsed in, as PowerShell 7.2''s unordered hashtables give' {
        $ordered = [ordered]@{
            displayName = 'W'; version = '1.0.0'; versions = @('1.0.0'); mode = 'All'; effects = @('Audit')
            parameters = [ordered]@{
                b = [ordered]@{ type = 'Object'; defaultValue = [ordered]@{ y = 1; x = 2 } }
                a = [ordered]@{ type = 'String'; allowedValues = @('one', 'two'); defaultValue = 'one' }
            }
        }
        $unordered = @{
            parameters = @{
                a = @{ defaultValue = 'one'; allowedValues = @('one', 'two'); type = 'String' }
                b = @{ defaultValue = @{ x = 2; y = 1 }; type = 'Object' }
            }
            effects = @('Audit'); mode = 'All'; versions = @('1.0.0'); version = '1.0.0'; displayName = 'W'
        }
        $expected = '{"displayName":"W","version":"1.0.0","versions":["1.0.0"],"mode":"All","effects":["Audit"],"parameters":{"a":{"type":"String","defaultValue":"one","allowedValues":["one","two"]},"b":{"type":"Object","defaultValue":{"x":2,"y":1}}}}'
        ConvertTo-Json -InputObject (ConvertTo-BuiltInSnapshotOrder -Entry $ordered) -Depth 20 -Compress | Should -BeExactly $expected
        ConvertTo-Json -InputObject (ConvertTo-BuiltInSnapshotOrder -Entry $unordered) -Depth 20 -Compress | Should -BeExactly $expected
    }

    It 'keeps a one-version list as a list' {
        $one = @{ name = 'z'; properties = @{ displayName = 'Z'; version = '1.0.0'; versions = @('1.0.0'); mode = 'All' } }
        ConvertTo-Json -InputObject (ConvertTo-BuiltInSnapshotEntry -Definition $one) -Compress | Should -Match '"versions":\["1\.0\.0"\]'
    }
}
