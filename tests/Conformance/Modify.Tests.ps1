# Modify and Append as Azure applied them (ADR-0069): each case build/verify-modify recorded in a
# sandbox, applied by Test-BylawCompliance to the same request, must leave what Azure stored, or be
# denied where Azure denied it. A case the evaluator reports as Unknown fails, so a recorded answer
# is never left undecided.

BeforeDiscovery {
    $recording = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'modify-results.json') -Raw | ConvertFrom-Json -AsHashtable
    $script:Recorded = @(foreach ($case in $recording.cases) { @{ Case = $case } })
}

BeforeAll {
    Set-StrictMode -Version Latest
    Import-Module -Name (Join-Path $PSScriptRoot '../../src/Bylaw.psd1') -Force
    $script:Storage = 'Microsoft.Storage/storageAccounts'

    function script:Invoke-RecordedCase([hashtable] $Case) {
        # The recorded request as the resource, and the case's then under an if that always holds.
        # A case on a blob service is the request to the service; a refused one has no request.
        if ($Case['Target'] -eq 'blobServices') {
            $type = "$Storage/blobServices"
            $resource = @{ type = $type; name = 'st1/default'; properties = $Case.Request.properties }
        }
        else {
            $type = $Storage
            $request = if ($Case.ContainsKey('Request')) { $Case.Request } else { @{ tags = @{}; properties = @{} } }
            $resource = @{ type = $Storage; name = 'st1'; location = 'uksouth'; tags = $request.tags; properties = $request.properties }
        }
        $policy = @{ properties = @{ mode = 'All'; policyRule = @{ if = @{ field = 'type'; equals = $type }; then = $Case.Then } } }
        # The request's API version, which an operation condition can read, as the requests were sent.
        Test-BylawCompliance -Policy $policy -Resource $resource -RequestContext @{ apiVersion = '2023-05-01' }
    }

    function script:Get-StoredShape([AllowNull()] [object] $Resource) {
        # What the cases change, in one shape for Azure's resource and the evaluator's copy: a
        # missing array is an empty one, as Azure returns it.
        $properties = if ($null -ne $Resource -and $Resource['properties']) { $Resource['properties'] } else { @{} }
        $acls = if ($properties['networkAcls']) { $properties['networkAcls'] } else { @{} }
        $tags = [ordered]@{}
        if ($null -ne $Resource -and $Resource['tags']) {
            foreach ($key in @($Resource['tags'].Keys | Sort-Object)) { $tags[$key.ToLowerInvariant()] = $Resource['tags'][$key] }
        }
        [ordered]@{ tags = $tags; ipRules = @(if ($acls['ipRules']) { $acls['ipRules'] | ForEach-Object { [ordered]@{ value = $_['value']; action = $_['action'] } } }) } | ConvertTo-Json -Depth 10 -Compress
    }
}

AfterAll {
    Remove-Module -Name Bylaw -Force -ErrorAction SilentlyContinue
}

Describe 'Modify and Append, as recorded in Azure' {
    It '<Case.Name>: <Case.Asks>' -ForEach $Recorded {
        $result = Invoke-RecordedCase -Case $Case
        $result.Result | Should -Be 'NonCompliant'
        if ($Case.ContainsKey('Rejected')) {
            # Azure refused the definition, so it never acts: the evaluator says so, and leaves no copy.
            $result.Remediated | Should -BeNullOrEmpty
            @($result.Operations | Where-Object { $_.Reason -match 'Azure refuses a definition' }).Count | Should -BeGreaterThan 0 -Because "Azure refused it: $($Case.Rejected.error.message)"
            return
        }
        $states = @($result.Operations | ForEach-Object { $_.State })
        $states | Should -Not -Contain 'Unknown' -Because (($result.Operations | ForEach-Object { "$_" }) -join '; ')
        if ($Case.Status -ge 300) {
            $states | Should -Contain 'Denied' -Because "Azure denied the request: $($Case.Error.error.code)"
            $result.Remediated | Should -BeNullOrEmpty
        }
        elseif ($Case['Target'] -eq 'blobServices') {
            $states | Should -Not -Contain 'Denied'
            # The rules' fields that the cases write, in one shape.
            $shape = {
                param($Rules)
                @(foreach ($rule in @($Rules)) { [ordered]@{ allowedMethods = @($rule['allowedMethods']); allowedOrigins = @($rule['allowedOrigins']); maxAgeInSeconds = [int] $rule['maxAgeInSeconds'] } }) | ConvertTo-Json -Depth 5 -Compress
            }
            (& $shape $result.Remediated['properties']['cors']['corsRules']) | Should -Be (& $shape $Case.Stored.corsRules)
        }
        else {
            $states | Should -Not -Contain 'Denied'
            $stored = @{ tags = $Case.Stored.tags; properties = @{ networkAcls = @{ ipRules = $Case.Stored.ipRules } } }
            Get-StoredShape -Resource $result.Remediated | Should -Be (Get-StoredShape -Resource $stored)
            foreach ($name in 'minimumTlsVersion', 'supportsHttpsTrafficOnly') {
                # Azure fills in a default when the request leaves one out, so only a value the
                # request gave, or an operation wrote, is compared.
                $value = $result.Remediated['properties'][$name]
                if ($null -ne $value) { "$value" | Should -Be "$($Case.Stored[$name])" -Because $name }
            }
        }
    }
}
