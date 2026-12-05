# The Agent Skill's evaluation, build/eval (Milestone 11), without calling a model: the sample, the
# request an agent is given, the agent's arguments, and the scoring, which must count a correct
# answer as correct, and a wrong one as wrong.

BeforeDiscovery {
    . (Join-Path $PSScriptRoot '../../build/eval/SkillEvaluation.ps1')
    $script:SampleCases = @(Get-EvaluationCase | ForEach-Object { @{ Name = $_.Name; DisplayName = $_.DisplayName } })
}

BeforeAll {
    $script:RepositoryRoot = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
    $script:Module = Import-Module -Name (Join-Path $RepositoryRoot 'src/Bylaw.psd1') -Force -PassThru
    . (Join-Path $RepositoryRoot 'build/eval/SkillEvaluation.ps1')
    $script:Cases = @(Get-EvaluationCase)
    $script:Data = Join-Path $RepositoryRoot 'src/Data'

    function script:Get-Answer([string] $Name) {
        # A built-in's own conversion, in a folder of its own, as an agent's answer would be.
        $folder = Join-Path $TestDrive "answer-$Name"
        $null = New-Item -ItemType Directory -Path $folder -Force
        $null = ConvertTo-Bylaw -Path (Join-Path $RepositoryRoot "build/eval/sample/$Name.json") -OutputPath $folder -AliasCachePath (Join-Path $Data 'aliases.json') -InformationAction Ignore -WarningAction SilentlyContinue
        $folder
    }
}

AfterAll {
    Remove-Module -Name Bylaw -Force -ErrorAction SilentlyContinue
}

Describe 'The sample' {
    It 'has 30 to 50 built-ins, spread across the kinds of effect, with their licence' {
        $Cases.Count | Should -BeGreaterOrEqual 30
        $Cases.Count | Should -BeLessOrEqual 50
        @($Cases | Select-Object -ExpandProperty Kind -Unique).Count | Should -BeGreaterOrEqual 6
        Join-Path $RepositoryRoot 'build/eval/sample/LICENCE' | Should -Exist
    }

    It 'has each built-in''s definition, named by its GUID, with a description to ask for' {
        foreach ($case in $Cases) {
            $case.Definition['name'] | Should -BeExactly $case.Name
            ([string] $case.Definition['properties']['description']).Length | Should -BeGreaterOrEqual 60
        }
    }
}

Describe 'The request and the agent''s arguments' {
    It 'asks for the built-in by its display name and description, without naming it' {
        $case = $Cases[0]
        $prompt = Get-EvaluationPrompt -Definition $case.Definition
        $prompt | Should -Match ([regex]::Escape($case.Definition['properties']['displayName']))
        $prompt | Should -Match ([regex]::Escape(([string] $case.Definition['properties']['description']).Substring(0, 40)))
        $prompt | Should -Not -Match $case.Name
        $prompt | Should -Match 'Bylaw'
    }

    It 'loads the skill only in the arm with it, and keeps the web and the user''s settings out of both' {
        $with = Get-EvaluationAgentArgument -Prompt 'x' -WithSkill
        $without = Get-EvaluationAgentArgument -Prompt 'x'
        $with | Should -Contain '--plugin-dir'
        $with[[array]::IndexOf($with, '--plugin-dir') + 1] | Should -Be $RepositoryRoot
        $without | Should -Not -Contain '--plugin-dir'
        foreach ($arguments in $with, $without) {
            $arguments[0..1] | Should -Be @('-p', 'x')
            $arguments[[array]::IndexOf($arguments, '--setting-sources') + 1] | Should -Be 'project'
            $disallowed = [array]::IndexOf($arguments, '--disallowedTools')
            $arguments[($disallowed + 1)..($disallowed + 3)] | Should -Be @('WebFetch', 'WebSearch', 'Agent')
        }
    }
}

Describe 'The scoring' {
    It 'counts <DisplayName>''s own conversion as the same rule' -ForEach $SampleCases {
        $definition = ($Cases | Where-Object Name -EQ $Name).Definition
        $score = Measure-EvaluationAnswer -Expected $definition -Folder (Get-Answer $Name) -Module $Module
        $score.Compiled | Should -BeTrue
        $score.SameRule | Should -BeTrue -Because ($score.Differences -join '; ')
        $score.SameEffect | Should -BeTrue
        $score.SameMode | Should -BeTrue
    }

    It 'counts a literal effect, in place of a parameter with that default, as the same' {
        $case = $Cases | Where-Object Kind -EQ 'AuditOrDeny' | Select-Object -First 1
        $folder = Get-Answer $case.Name
        $file = Get-ChildItem -Path $folder -Filter '*.bylaw.ps1' | Select-Object -First 1
        $default = [string] $case.Definition['properties']['parameters']['effect']['defaultValue']
        # The declaration, on one line or as a hashtable over several, goes, and the effect is the default.
        $text = (Get-Content -LiteralPath $file.FullName -Raw) -replace '(?ms)^[ \t]*Parameter Effect @\{.*?^[ \t]*\}[ \t]*\r?$', '' -replace '(?m)^[ \t]*Parameter Effect\b.*$', '' -replace 'Effect \(Param Effect\)', "Effect $default"
        $text | Should -Not -Match 'Param Effect'
        Set-Content -LiteralPath $file.FullName -Value $text
        $score = Measure-EvaluationAnswer -Expected $case.Definition -Folder $folder -Module $Module
        $score.SameRule | Should -BeTrue -Because ($score.Differences -join '; ')
        $score.SameEffect | Should -BeTrue
    }

    It 'counts a changed condition as a different rule' {
        $answer = @"
Policy 'wrong' {
    Properties @{ DisplayName = 'Wrong'; Mode = 'Indexed' }
    Resource 'Microsoft.Storage/storageAccounts' {
        Require 'TLS' {
            Field minimumTlsVersion | Must -Be 'TLS1_0'
        }
    }
    Effect Audit
}
"@
        $folder = Join-Path $TestDrive 'wrong'
        $null = New-Item -ItemType Directory -Path $folder -Force
        Set-Content -LiteralPath (Join-Path $folder 'wrong.bylaw.ps1') -Value $answer
        $case = $Cases | Where-Object Kind -EQ 'AuditOrDeny' | Select-Object -First 1
        $score = Measure-EvaluationAnswer -Expected $case.Definition -Folder $folder -Module $Module
        $score.Compiled | Should -BeTrue
        $score.Restricted | Should -BeTrue
        $score.SameRule | Should -BeFalse
    }

    It 'reports a folder with no answer, and a file that doesn''t compile' {
        $empty = Join-Path $TestDrive 'empty'
        $null = New-Item -ItemType Directory -Path $empty -Force
        (Measure-EvaluationAnswer -Expected $Cases[0].Definition -Folder $empty -Module $Module).Result | Should -Be 'NoAnswer'
        $broken = Join-Path $TestDrive 'broken'
        $null = New-Item -ItemType Directory -Path $broken -Force
        Set-Content -LiteralPath (Join-Path $broken 'broken.bylaw.ps1') -Value "Policy 'broken' { Resource 'Microsoft.Storage/storageAccounts' { Require 'x' { Field nonsenseField | Must -Be 1 } }; Effect Audit }"
        $score = Measure-EvaluationAnswer -Expected $Cases[0].Definition -Folder $broken -Module $Module
        $score.Result | Should -Be 'DidNotCompile'
        $score.Compiled | Should -BeFalse
    }
}

Describe 'A run that stopped' {
    It 'is <Case>' -ForEach @(
        @{ Case = 'no output'; Output = ''; Stopped = $true }
        @{ Case = 'output that isn''t JSON, such as a sign-in error'; Output = 'Invalid API key - Please run /login'; Stopped = $true }
        @{ Case = 'an error result'; Output = '{"type":"result","subtype":"error_during_execution","is_error":true,"result":""}'; Stopped = $true }
        @{ Case = 'a usage limit, even reported as success'; Output = '{"type":"result","subtype":"success","is_error":false,"result":"Claude AI usage limit reached|1765000000"}'; Stopped = $true }
    ) {
        Get-EvaluationStop -Output $Output | Should -Not -BeNullOrEmpty
    }

    It 'isn''t <Case>, which is an answer to score' -ForEach @(
        @{ Case = 'a finished run'; Output = '{"type":"result","subtype":"success","is_error":false,"result":"Wrote storage.bylaw.ps1, and it builds.","num_turns":7}' }
        @{ Case = 'a run out of turns'; Output = '{"type":"result","subtype":"error_max_turns","is_error":true,"result":""}' }
        @{ Case = 'a run out of budget'; Output = '{"type":"result","subtype":"error_max_budget_usd","is_error":true,"result":""}' }
        @{ Case = 'a long answer that mentions a rate limit'; Output = ('{"type":"result","subtype":"success","is_error":false,"result":"' + ('The policy denies storage accounts. ' * 10) + 'It is not about a rate limit."}') }
    ) {
        Get-EvaluationStop -Output $Output | Should -BeNullOrEmpty
    }
}

Describe 'The summary' {
    It 'gives each arm''s figure, by kind, and each case, leaving out runs that stopped' {
        $results = @(
            [pscustomobject]@{ Name = 'b'; DisplayName = 'B'; Kind = 'Modify'; Arm = 'WithSkill'; Stopped = 'The agent stopped: usage limit'; SameRule = $false; SameEffect = $false; SameMode = $false; Compiled = $false; Restricted = $false; Warnings = 0; Result = 'NoAnswer'; Differences = @(); Error = $null; Turns = 1; CostUsd = 0 }
            [pscustomobject]@{ Name = 'a'; DisplayName = 'A'; Kind = 'Modify'; Arm = 'WithSkill'; Stopped = $null; SameRule = $true; SameEffect = $true; SameMode = $true; Compiled = $true; Restricted = $true; Warnings = 0; Result = 'Equivalent'; Differences = @(); Error = $null; Turns = 5; CostUsd = 0.5 }
            [pscustomobject]@{ Name = 'a'; DisplayName = 'A'; Kind = 'Modify'; Arm = 'WithoutSkill'; Stopped = $null; SameRule = $false; SameEffect = $true; SameMode = $true; Compiled = $false; Restricted = $false; Warnings = 0; Result = 'DidNotCompile'; Differences = @(); Error = 'BYL2001 | x'; Turns = 9; CostUsd = 0.25 }
        )
        $summary = Format-EvaluationSummary -Results $results -Run @{ Date = '2026-12-05'; BylawVersion = '0.11.0'; Commit = 'abc'; Model = 'm' }
        $summary | Should -Match '\| WithSkill \| \*\*1 of 1\*\* \| 1 of 1 \| 1 of 1 \| 1 of 1 \| 1 \|'
        $summary | Should -Match '\| B \| Modify \| WithSkill \| Stopped \|'
        $summary | Should -Match '\| WithoutSkill \| \*\*0 of 1\*\* \|'
        $summary | Should -Match '\| Modify \| 1 of 1 \| 0 of 1 \|'
        $summary | Should -Match 'BYL2001 \\\| x'
    }
}
