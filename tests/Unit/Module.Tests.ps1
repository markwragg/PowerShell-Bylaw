BeforeAll {
    $script:manifestPath = Join-Path $PSScriptRoot '../../src/Bylaw.psd1'
}

Describe 'Bylaw module manifest' {
    It 'is a valid module manifest' {
        { Test-ModuleManifest -Path $manifestPath -ErrorAction Stop } | Should -Not -Throw
    }

    It 'requires PowerShell 7.2 or later on Core' {
        $manifest = Import-PowerShellDataFile -Path $manifestPath
        $manifest.PowerShellVersion | Should -Be '7.2'
        $manifest.CompatiblePSEditions | Should -Be @('Core')
    }

    It 'does not use wildcard exports' {
        $manifest = Import-PowerShellDataFile -Path $manifestPath
        foreach ($key in 'FunctionsToExport', 'CmdletsToExport', 'VariablesToExport', 'AliasesToExport') {
            $manifest[$key] | Should -Not -Contain '*' -Because "$key must list commands explicitly (ADR-0005)"
        }
    }
}

Describe 'Bylaw module import' {
    BeforeAll {
        $script:module = Import-Module -Name $manifestPath -Force -PassThru
    }

    AfterAll {
        Remove-Module -Name Bylaw -Force -ErrorAction SilentlyContinue
    }

    It 'imports without errors' {
        $module | Should -Not -BeNullOrEmpty
        $module.Name | Should -Be 'Bylaw'
    }

    It 'exports only the commands listed in the manifest' {
        $manifest = Import-PowerShellDataFile -Path $manifestPath
        $exported = @($module.ExportedCommands.Keys | Sort-Object)
        $expected = @($manifest.FunctionsToExport | Sort-Object)
        $exported | Should -Be $expected
    }

    It 'gives a position only to the parameters each command and keyword declares one for' {
        # A function that declares no position makes every parameter positional, in order, so a
        # form nobody designed, such as Must 'a' 'b', would become part of the 1.0 surface. Each
        # declares its positions, or turns positional binding off.
        $names = @($module.ExportedCommands.Keys) + @(& $module { $script:BylawKeywordNames }) | Select-Object -Unique
        $implicit = foreach ($name in $names) {
            $function = & $module { param($Name) Get-Command -Name $Name -CommandType Function } $name
            $ast = $function.ScriptBlock.Ast
            $declared = @($ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.NamedAttributeArgumentAst] -and $node.ArgumentName -in 'Position', 'PositionalBinding' }, $true)).Count
            $positional = @($function.ParameterSets | ForEach-Object { $_.Parameters | Where-Object Position -GE 0 })
            if ($declared -eq 0 -and $positional.Count -gt 0) {
                "$name ($(@($positional.Name | Select-Object -Unique) -join ', '))"
            }
        }
        $implicit | Should -BeNullOrEmpty
    }
}
