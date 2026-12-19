# The conformance suite (ADR-0038): Test-BylawCompliance's answers compared with Azure's, as the
# sandbox scripts recorded them. The cases are in Cases.ps1, and
# build/verify-conformance/Invoke-ConformanceVerification.ps1 records them in azure-results.json.
# A case not yet recorded, or whose rule changed since, is skipped until it is recorded again.

BeforeDiscovery {
    . (Join-Path $PSScriptRoot 'Cases.ps1')
    $script:Cases = @(Get-BylawConformanceCase)

    $recordingPath = Join-Path $PSScriptRoot 'azure-results.json'
    $script:Recorded = if (Test-Path $recordingPath) { Get-Content $recordingPath -Raw | ConvertFrom-Json -AsHashtable } else { $null }
    $script:RecordedCases = foreach ($case in $script:Cases) {
        $entry = if ($script:Recorded -and $script:Recorded.cases.ContainsKey($case.Id)) { $script:Recorded.cases[$case.Id] } else { $null }
        $skip = if (-not $entry) {
            'Azure has not recorded it: run build/verify-conformance/Invoke-ConformanceVerification.ps1.'
        }
        elseif ($entry.rule -ne (Get-BylawConformanceRule -Case $case)) {
            'its rule changed after Azure recorded it: record it again.'
        }
        elseif ($entry.result -notin 'Compliant', 'NonCompliant', 'NotApplicable', 'Rejected', 'Error') {
            "Azure recorded it as $($entry.result)."
        }
        # A definition Azure refuses, or whose evaluation fails, has no answer, so the evaluator can't give one either.
        $expected = if (-not $entry) { $null } elseif ($entry.result -in 'Rejected', 'Error') { 'Inconclusive' } else { $entry.result }
        @{ Case = $case; Expected = $expected; Skip = $skip }
    }

    # Measured earlier for ADR-0004 and ADR-0025, on a route table made as that script describes. Its
    # output folder isn't committed, so a copy of its results is kept here.
    $missingFieldPath = Join-Path $PSScriptRoot 'missing-field-results.json'
    $script:MissingField = @((Get-Content $missingFieldPath -Raw | ConvertFrom-Json -AsHashtable).cases | Where-Object { $_.Kind -in 'field', 'value' })
}

BeforeAll {
    Import-Module -Name (Join-Path $PSScriptRoot '../../src/Bylaw.psd1') -Force
    . (Join-Path $PSScriptRoot 'Cases.ps1')

    function Invoke-ConformanceCase {
        param([Parameter(Mandatory)] [pscustomobject] $Case, [Parameter(Mandatory)] [hashtable] $World)
        $policy = @{ properties = @{ mode = 'All'; policyRule = (Get-BylawConformanceRule -Case $Case | ConvertFrom-Json -AsHashtable) } }
        $resource = $World.Resources[$Case.Fixture]
        Test-BylawCompliance -Policy $policy -Resource $resource -ResourceGroup $World.ResourceGroup -Subscription $World.Subscription -Related $World.Related
    }
}

Describe 'The conformance cases' {
    It 'have unique ids' {
        $ids = @($Cases | ForEach-Object { $_.Id })
        @($ids | Select-Object -Unique).Count | Should -Be $ids.Count
    }

    It '<Case.Id> evaluates against the fixtures as defined' -ForEach @($Cases | ForEach-Object { @{ Case = $_ } }) {
        $result = Invoke-ConformanceCase -Case $Case -World (Get-BylawConformanceStandIn)
        $result.Result | Should -BeIn 'Compliant', 'NonCompliant', 'NotApplicable', 'Inconclusive'
        if (-not $Case.Inconclusive) {
            $result.Result | Should -Not -Be 'Inconclusive' -Because $result.Reason
        }
    }
}

Describe 'Test-BylawCompliance against Azure' {
    BeforeAll {
        # Read as the module reads JSON: in the file's key order, which string() of an object shows,
        # and with Azure's dates as strings. ConvertFrom-Json -AsHashtable on PowerShell 7.2 gives a
        # Hashtable, whose key order changes from one process to the next.
        $text = Get-Content (Join-Path $PSScriptRoot 'azure-results.json') -Raw -ErrorAction SilentlyContinue
        $recording = if ($text) { & (Get-Module Bylaw) { param($Json) ConvertFrom-BylawJson -Json $Json } $text }
        $script:World = if ($recording) {
            @{ Resources = $recording.resources; Related = @($recording.related); ResourceGroup = $recording.resourceGroup; Subscription = $recording.subscription }
        }
    }

    It '<Case.Id> is <Expected>, as in Azure' -ForEach $RecordedCases {
        if ($Skip) {
            Set-ItResult -Skipped -Because $Skip
            return
        }
        $result = Invoke-ConformanceCase -Case $Case -World $script:World
        if ($result.Result -eq 'Inconclusive' -and $Case.Inconclusive -and $Expected -ne 'Inconclusive') {
            Set-ItResult -Skipped -Because "the evaluator can't tell, and Azure says $Expected. $($Case.Inconclusive)"
            return
        }
        $result.Result | Should -Be $Expected -Because "$($Case.Note) $($result.Reason)"
    }
}

Describe 'Test-BylawCompliance against Azure, on missing fields' {
    BeforeAll {
        # The route table and resource group build/verify-missing-field deploys.
        $tags = @{ bylawPresent = 'abc'; bylawEmpty = '' }
        $script:RouteTable = @{
            id         = '/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-bylaw-verify/providers/Microsoft.Network/routeTables/rt-bylaw-verify'
            name       = 'rt-bylaw-verify'
            type       = 'Microsoft.Network/routeTables'
            location   = 'uksouth'
            tags       = $tags
            properties = @{ disableBgpRoutePropagation = $false; routes = @(@{ name = 'bylaw-route'; properties = @{ addressPrefix = '10.0.0.0/24'; nextHopType = 'VnetLocal' } }) }
        }
        $script:Group = @{ name = 'rg-bylaw-verify'; location = 'uksouth'; tags = $tags }
    }

    It '<Kind> <Subject> <Operator> <Value> is <Result>' -ForEach $MissingField {
        $condition = @{ $Kind = $Subject; $Operator = $Value }
        $rule = @{ if = @{ allOf = @(@{ field = 'type'; equals = 'Microsoft.Network/routeTables' }, @{ field = 'name'; equals = 'rt-bylaw-verify' }, $condition) }; then = @{ effect = 'audit' } }
        # Azure reports an error where the evaluator can't tell. ($Result is the recording's.)
        $expected = switch ($Result) { 'true' { 'NonCompliant' } 'false' { 'Compliant' } 'Error' { 'Inconclusive' } }
        $evaluated = Test-BylawCompliance -Policy @{ properties = @{ mode = 'All'; policyRule = $rule } } -Resource $script:RouteTable -ResourceGroup $script:Group
        $evaluated.Result | Should -Be $expected -Because $evaluated.Reason
    }
}
