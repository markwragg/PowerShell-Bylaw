# The azure-policy-linter check (#76): which files it lints, what fails it, and its report. The
# linter itself isn't run here: findings are made up in the shape it reports them.

BeforeAll {
    Set-StrictMode -Version Latest
    $script:RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
    . (Join-Path $RepoRoot 'build/lint/PolicyLint.ps1')

    function script:New-Finding {
        param([string] $Rule, [string] $Severity = 'Warning', [string] $File = 'a.json', [string] $Set = 'Examples', [string] $Path = 'properties.policyRule.if')
        [pscustomobject]@{ Set = $Set; File = $File; Rule = $Rule; Severity = $Severity; Path = $Path; Line = 7; Message = "About $Rule." }
    }
}

Describe 'azure-policy-linter check' {
    Context 'the examples it lints' {
        It 'lints only the compiled policy definitions, not initiatives, templates or bylaw.json' {
            $files = @(Get-PolicyLintExampleFile -RepositoryRoot $RepoRoot)
            $files.Count | Should -BeGreaterThan 10
            $relative = $files | ForEach-Object { [System.IO.Path]::GetRelativePath($RepoRoot, $_.FullName).Replace('\', '/') }
            $relative | Should -Contain 'examples/storage/storage-require-secure-transfer.json'
            @($relative | Where-Object { $_ -match '/templates/' }) | Should -BeNullOrEmpty
            @($relative | Where-Object { $_ -like '*/bylaw.json' }) | Should -BeNullOrEmpty
            foreach ($file in $files) {
                $json = Get-Content -Path $file.FullName -Raw | ConvertFrom-Json -AsHashtable
                $properties = if ($json.ContainsKey('properties')) { $json['properties'] } else { $json }
                $properties.ContainsKey('policyRule') | Should -BeTrue -Because "$($file.Name) should be a policy definition"
            }
        }
    }

    Context 'what fails it' {
        It 'fails on a structural rule, which Bylaw writes, whatever its severity' -ForEach @(
            @{ Rule = 'implicit-array-enumeration' }
            @{ Rule = 'unnecessary-quantifier-wrapper' }
            @{ Rule = 'nested-same-type-quantifiers-should-be-flattened' }
            @{ Rule = 'type-condition-first-in-allof' }
        ) {
            $failures = @(Get-PolicyLintFailure -Findings @(New-Finding -Rule $Rule -Severity 'Informational'))
            $failures.Count | Should -Be 1
            $failures[0].Reason | Should -Be 'Structural rule'
        }

        It 'fails on an Error that isn''t in the baseline, and not on one that is' {
            $new = New-Finding -Rule 'resource-type-not-evaluated-by-policy' -Severity 'Error' -File 'new.json'
            $known = New-Finding -Rule 'resource-type-not-evaluated-by-policy' -Severity 'Error' -File 'known.json'
            $accepted = @(Get-PolicyLintKey -Finding $known)
            $failures = @(Get-PolicyLintFailure -Findings @($new, $known) -Accepted $accepted)
            $failures.Count | Should -Be 1
            $failures[0].Reason | Should -Be 'New Error'
            $failures[0].Finding.File | Should -Be 'new.json'
        }

        It 'keys the baseline by set, file, rule and JSON path, not by line' {
            $finding = New-Finding -Rule 'r' -Severity 'Error' -File 'x.json' -Set 'ALZ built' -Path 'properties.mode'
            Get-PolicyLintKey -Finding $finding | Should -Be 'ALZ built|x.json|r|properties.mode'
        }

        It 'only reports warnings and informational findings' {
            $findings = @(
                New-Finding -Rule 'hard-coded-policy-enforcement-effect'
                New-Finding -Rule 'optional-field-alias' -Severity 'Informational'
            )
            @(Get-PolicyLintFailure -Findings $findings) | Should -BeNullOrEmpty
        }

        It 'has a committed baseline for the pinned linter' {
            $baseline = Get-Content -Path (Join-Path $RepoRoot 'build/lint/baseline.json') -Raw | ConvertFrom-Json
            $baseline.linter | Should -Be $script:PolicyLinterVersion
        }
    }

    Context 'the report' {
        It 'lists the failures, then the findings per rule, with the ALZ originals beside what Bylaw builds' {
            $findings = @(
                New-Finding -Rule 'optional-field-alias' -Severity 'Informational' -Set 'ALZ built'
                New-Finding -Rule 'optional-field-alias' -Severity 'Informational' -Set 'ALZ built' -File 'b.json'
                New-Finding -Rule 'implicit-array-enumeration' -Severity 'Informational'
            )
            $original = @(
                New-Finding -Rule 'optional-field-alias' -Severity 'Informational' -Set 'ALZ originals'
                New-Finding -Rule 'implicit-array-enumeration' -Severity 'Informational' -Set 'ALZ originals'
            )
            $failures = @(Get-PolicyLintFailure -Findings $findings)
            $report = Format-PolicyLintReport -Findings $findings -Failures $failures -Original $original -FileCounts @{ 'Examples' = 1; 'ALZ built' = 2 }
            # Contains, not -BeLike: a backtick escapes the next character in a wildcard.
            foreach ($expected in @(
                    '## Failures (1)'
                    '- **Structural rule:** `a.json` line 7, `implicit-array-enumeration` at `properties.policyRule.if`'
                    '## ALZ built (2 files, 2 findings)'
                    '| optional-field-alias | Informational | 2 | 1 |'
                    '| implicit-array-enumeration | Informational | 0 | 1 |'
                    '## Examples (1 files, 1 findings)'
                    '| implicit-array-enumeration | Informational | 1 |'
                )) {
                $report.Contains($expected) | Should -BeTrue -Because "the report should contain: $expected"
            }
            $report.IndexOf('## Failures') | Should -BeLessThan $report.IndexOf('## ALZ built')
        }

        It 'says when nothing failed' {
            Format-PolicyLintReport -Findings @() -Failures @() -FileCounts @{ 'Examples' = 0 } | Should -BeLike '*No failures.*'
        }
    }
}
