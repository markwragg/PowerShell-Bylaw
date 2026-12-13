# Shared helpers for Bylaw tests. Dot-source from BeforeAll.

function Invoke-BylawTestScript {
    # Writes a .bylaw.ps1 file to TestDrive, runs it as a compile runspace does (from outside the
    # module, marked as compiling, so it doesn't build itself as a direct run would, ADR-0062), and
    # returns the policies and diagnostics collected by the front-end.
    param(
        [Parameter(Mandatory)] [string] $Script,
        [string] $FileName = 'test.bylaw.ps1'
    )
    $path = Join-Path $TestDrive $FileName
    Set-Content -Path $path -Value $Script -Encoding utf8NoBOM
    InModuleScope Bylaw { Reset-BylawFrontEnd -Compiling }
    $thrown = $null
    try {
        $null = & $path
    }
    catch {
        $thrown = $_
    }
    InModuleScope Bylaw -Parameters @{ Path = $path; Thrown = $thrown } {
        param($Path, $Thrown)
        [pscustomobject]@{
            Path        = $Path
            Policies    = @(Get-BylawCollectedPolicy)
            Initiatives = @(Get-BylawCollectedInitiative)
            Diagnostics = @(Get-BylawFrontEndDiagnostic)
            Codes       = @(Get-BylawFrontEndDiagnostic | ForEach-Object Code)
            Thrown      = $Thrown
        }
    }
}

function Invoke-BylawTestCompile {
    # Front-end plus compiler passes for a .bylaw.ps1 script. Returns the policy, all diagnostics,
    # the compiled policyRule as canonical JSON, and the EPAC emitter result (when it compiled).
    # Emitter diagnostics are in Emitted.Diagnostics, not Diagnostics. Uses the bundled snapshot
    # unless -SnapshotPath is given.
    param(
        [Parameter(Mandatory)] [string] $Script,
        [string] $SnapshotPath = (Join-Path $PSScriptRoot '../../src/Data/aliases.json'),
        [switch] $AllowUnknownAlias
    )
    $frontEnd = Invoke-BylawTestScript -Script $Script
    InModuleScope Bylaw -Parameters @{ FrontEnd = $frontEnd; SnapshotPath = $SnapshotPath; Allow = $AllowUnknownAlias.IsPresent } {
        param($FrontEnd, $SnapshotPath, $Allow)
        $snapshot = Get-BylawAliasSnapshot -Path $SnapshotPath
        $diagnostics = [System.Collections.Generic.List[object]]::new()
        $diagnostics.AddRange([object[]] @($FrontEnd.Diagnostics))
        $policy = $FrontEnd.Policies | Select-Object -First 1
        $ruleObject = $null
        $ruleJson = $null
        $emitted = $null
        if ($policy -and $FrontEnd.Diagnostics.Count -eq 0) {
            $diagnostics.AddRange([object[]] @(Invoke-BylawCompilerPass -Policy $policy -Snapshot $snapshot -AllowUnknownAlias:$Allow))
            if ($policy.Rule) {
                $ruleObject = ConvertTo-BylawPolicyRuleObject -Policy $policy
                $ruleJson = ConvertTo-BylawJson -InputObject $ruleObject
                $emitted = Invoke-BylawEmitter -Policy $policy -Format Epac
            }
        }
        [pscustomobject]@{
            Policy      = $policy
            Diagnostics = $diagnostics.ToArray()
            Codes       = @($diagnostics | ForEach-Object Code)
            Errors      = @($diagnostics | Where-Object { $_.Severity.ToString() -eq 'Error' } | ForEach-Object Code)
            RuleObject  = $ruleObject
            RuleJson    = $ruleJson
            Emitted     = $emitted
        }
    }
}

function Format-BylawTestCondition {
    # Compact text for a condition object, in the notation of the ADR-0004 truth table:
    # 'anyOf[exists:false, equals]', 'notEquals', 'count>0(where: ...)'.
    param([Parameter(Mandatory)] [System.Collections.IDictionary] $Condition)

    foreach ($kind in 'allOf', 'anyOf') {
        if ($Condition.Contains($kind)) {
            $children = foreach ($child in $Condition[$kind]) { Format-BylawTestCondition -Condition $child }
            return "$kind[$($children -join ', ')]"
        }
    }
    if ($Condition.Contains('count')) {
        $where = Format-BylawTestCondition -Condition $Condition['count']['where']
        return "count(where: $where)"
    }
    $operator = @($Condition.Keys | Where-Object { $_ -notin 'field', 'value' })[0]
    if ($operator -eq 'exists') {
        return "exists:$(([string] $Condition[$operator]).ToLowerInvariant())"
    }
    $operator
}

function Get-BylawLeakedKeyword {
    # A Bylaw keyword function still visible outside Policy: defined by Bylaw or by no module.
    # Reads the function: drive so it never auto-loads other modules.
    param([Parameter(Mandatory)] [string] $Name)

    Get-Item -LiteralPath "function:$Name" -ErrorAction SilentlyContinue |
        Where-Object { -not $_.ModuleName -or $_.ModuleName -eq 'Bylaw' }
}

function Format-BylawTestPolicy {
    # Wraps requirement/When text in a minimal valid policy, so tests can focus on one keyword.
    param(
        [string] $Requirements = "Require 'r' { Field publicNetworkAccess | Must -Be 'Disabled' }",
        [string] $Extra = '',
        [string] $Type = 'Microsoft.Storage/storageAccounts',
        [string] $Properties = "DisplayName = 'Test policy'",
        [string] $Effect = 'Deny'
    )
    @"
Policy 'test-policy' {
    Properties @{ $Properties }
    $Extra
    Resource '$Type' {
        $Requirements
    }
    Effect $Effect
}
"@
}

function Invoke-BylawTestPester {
    # Runs the Pester files in a folder in another PowerShell process, the one running these tests,
    # with this Pester, as a user would run behaviour tests. Returns each test's @{ File, its path; Name;
    # Result; Message }. A process of its own, since Pester can't run inside a test it is running.
    param([Parameter(Mandatory)] [string] $Path)

    $runner = Join-Path $TestDrive 'run-pester.ps1'
    Set-Content -LiteralPath $runner -Encoding utf8NoBOM -Value @'
param([string] $Path, [string] $PesterVersion)
$ProgressPreference = 'SilentlyContinue'
Import-Module -Name Pester -RequiredVersion $PesterVersion -Force
$run = Invoke-Pester -Path $Path -PassThru -Output None
$tests = foreach ($test in $run.Tests) {
    $message = if ($test.ErrorRecord) { "$($test.ErrorRecord[0].Exception.Message)" } else { '' }
    [ordered]@{ File = $test.ScriptBlock.File; Name = $test.ExpandedPath; Result = "$($test.Result)"; Message = $message }
}
# A file that fails before its tests run, such as in BeforeAll, has a container error instead.
$containers = foreach ($container in $run.Containers) {
    if ($container.Result -eq 'Failed' -and $container.ErrorRecord) {
        [ordered]@{ File = "$($container.Item)"; Name = '(file)'; Result = 'Failed'; Message = "$($container.ErrorRecord[0].Exception.Message)" }
    }
}
'BYLAW-TESTS:' + (ConvertTo-Json -InputObject @(@($tests) + @($containers)) -Depth 4 -Compress)
'@
    $pester = (Get-Module -Name Pester | Sort-Object -Property Version -Descending | Select-Object -First 1).Version
    $output = & (Get-Process -Id $PID).Path -NoProfile -NonInteractive -File $runner -Path $Path -PesterVersion $pester 2>&1
    $line = @($output | ForEach-Object { "$_" } | Where-Object { $_.StartsWith('BYLAW-TESTS:') }) | Select-Object -Last 1
    if (-not $line) {
        throw "The Pester run in $Path wrote no results:`n$($output -join "`n")"
    }
    @($line.Substring('BYLAW-TESTS:'.Length) | ConvertFrom-Json -AsHashtable | ForEach-Object { $_ })
}

function Compare-BylawTestBicepBuild {
    # Compiles a Bicep build's files with the Bicep CLI, in one call, and compares each resource's
    # properties, as the deployment gives them to Azure, with the plain JSON for the same policy
    # (ADR-0064). Bicep is a Build-Bylaw -Format Bicep -OutputPath result list; PlainJson maps each
    # name to its plain JSON text. A member from the build has its module's ID in Bicep and the
    # definition scope's in plain JSON, so both are left out. Returns one line per problem.
    param(
        [Parameter(Mandatory)] [object[]] $Bicep,
        [Parameter(Mandatory)] [System.Collections.IDictionary] $PlainJson,
        [Parameter(Mandatory)] [string] $OutputPath,
        [Parameter(Mandatory)] [string] $DefinitionScope
    )

    $deployed = {
        # Bicep's [[ escape removed, and json() evaluated, as the deployment does. A key ARM reserves,
        # such as copy in a deployment template, is written [string('copy')], which the deployment
        # evaluates back to the key.
        param($Value)
        if ($Value -is [string]) {
            if ($Value.StartsWith('[[') -and $Value.EndsWith(']')) {
                return $Value.Substring(1)
            }
            if ($Value -match "^\[json\('(.*)'\)\]$") {
                return [double]::Parse($Matches[1], [cultureinfo]::InvariantCulture)
            }
            return $Value
        }
        if ($Value -is [System.Collections.IDictionary]) {
            $copy = [ordered]@{}
            foreach ($key in $Value.Keys) {
                $name = if ($key -match "^\[string\('(.*)'\)\]$") { $Matches[1].Replace("''", "'") } else { $key }
                $copy[$name] = & $deployed $Value[$key]
            }
            return $copy
        }
        if ($Value -is [System.Collections.IList]) {
            return , [object[]] @(foreach ($item in $Value) { & $deployed $item })
        }
        $Value
    }

    $sorted = {
        param($Value)
        if ($Value -is [System.Collections.IDictionary]) {
            $copy = [ordered]@{}
            foreach ($key in @($Value.Keys | Sort-Object -CaseSensitive)) {
                $copy[$key] = & $sorted $Value[$key]
            }
            return $copy
        }
        if ($Value -is [System.Collections.IList]) {
            return , [object[]] @(foreach ($item in $Value) { & $sorted $item })
        }
        $Value
    }

    $diagnostics = @(& bicep build --pattern "$($OutputPath.Replace('\', '/'))/**/*.bicep" 2>&1 | ForEach-Object { "$_" } | Where-Object { $_ -match '\) : (Warning|Error) ' })
    foreach ($diagnostic in $diagnostics) {
        "bicep build: $diagnostic"
    }
    foreach ($result in $Bicep) {
        $templateFile = [System.IO.Path]::ChangeExtension($result.OutputFile, '.json')
        if (-not (Test-Path -LiteralPath $templateFile)) {
            "$($result.Name): not compiled"
            continue
        }
        $resources = (Get-Content -LiteralPath $templateFile -Raw | ConvertFrom-Json -AsHashtable -Depth 200).resources
        $symbol = if ($result.Kind -eq 'Initiative') { 'initiative' } else { 'policy' }
        $resource = if ($resources -is [System.Collections.IDictionary]) { $resources[$symbol] } else { $resources | Where-Object type -Like 'Microsoft.Authorization/*' | Select-Object -First 1 }
        $actual = & $deployed $resource.properties
        $expected = ($PlainJson[$result.Name] | ConvertFrom-Json -AsHashtable -Depth 200).properties
        if ($result.Kind -eq 'Initiative') {
            foreach ($member in @($actual.policyDefinitions) + @($expected.policyDefinitions)) {
                if ($member.policyDefinitionId -like "*reference('def_*" -or $member.policyDefinitionId -like "$DefinitionScope/*") {
                    $member.policyDefinitionId = '<from the build>'
                }
            }
        }
        # Keys sorted on both sides: PowerShell 7.2's ConvertFrom-Json -AsHashtable doesn't keep their
        # order, and Azure doesn't depend on it.
        $a = & $sorted $actual | ConvertTo-Json -Depth 100 -Compress
        $e = & $sorted $expected | ConvertTo-Json -Depth 100 -Compress
        if ($a -cne $e) {
            $index = 0
            while ($index -lt $a.Length -and $index -lt $e.Length -and $a[$index] -ceq $e[$index]) {
                $index++
            }
            $from = [Math]::Max(0, $index - 60)
            "$($result.Name): deploys ...$($a.Substring($from, [Math]::Min(160, $a.Length - $from))) where plain JSON has ...$($e.Substring($from, [Math]::Min(160, $e.Length - $from)))"
        }
    }
}
