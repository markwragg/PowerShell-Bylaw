BeforeDiscovery {
    $repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
    $binaryExtensions = @('.png', '.jpg', '.jpeg', '.gif', '.ico', '.zip', '.nupkg')

    # Tracked and untracked-but-not-ignored files, so new files are checked before they are committed.
    $relativePaths = @(git -C $repoRoot ls-files --cached --others --exclude-standard)
    $script:textFiles = foreach ($relative in $relativePaths) {
        $fullPath = Join-Path $repoRoot $relative
        if ((Test-Path $fullPath -PathType Leaf) -and ([System.IO.Path]::GetExtension($relative) -notin $binaryExtensions)) {
            @{ Path = $relative; FullPath = $fullPath }
        }
    }
    $script:powerShellFiles = @($textFiles | Where-Object { $_.Path -match '\.ps(m|d)?1$' })
    $script:markdownFiles = @($textFiles | Where-Object { $_.Path -match '\.md$' })
    $script:sourceFiles = @($powerShellFiles | Where-Object { $_.Path -like 'src/*' })
}

Describe 'Bylaw classes in type names' {
    # PowerShell caches type names such as List[BylawDiagnostic] per process. When Bylaw's classes
    # are defined again (after PowerShell flushes its script cache, or on re-import), those
    # cached names keep pointing at the old classes, and Build-Bylaw fails with errors such as
    # 'Cannot find an overload for "Add"'. Use List[object] and [object[]] instead (ADR-0006).
    It '<Path> does not use a Bylaw class inside a generic or array type' -ForEach $sourceFiles {
        $text = [System.IO.File]::ReadAllText($FullPath)
        $found = @([regex]::Matches($text, '\[[\w.]+\[[^\]]*Bylaw\w+[^\]]*\]\]|Bylaw\w+\[\]') | ForEach-Object Value)
        $found | Should -BeNullOrEmpty
    }
}

Describe 'ForEach-Object in src' {
    # ForEach-Object with a member name, such as ForEach-Object Name, treats reading the member as
    # an action, so under -WhatIf, which Build-Bylaw and ConvertTo-Bylaw support, it prints
    # 'What if: Performing the operation "Retrieve the value for property ..."' for each item. A
    # script block, ForEach-Object { $_.Name }, doesn't.
    It '<Path> uses a script block, not a member name' -ForEach $sourceFiles {
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($FullPath, [ref] $null, [ref] $null)
        $found = @($ast.FindAll({
                    param($node)
                    $node -is [System.Management.Automation.Language.CommandAst] -and
                    $node.GetCommandName() -in 'ForEach-Object', 'foreach', '%' -and
                    $node.CommandElements.Count -ge 2 -and
                    $node.CommandElements[1] -is [System.Management.Automation.Language.StringConstantExpressionAst]
                }, $true) | ForEach-Object { "line $($_.Extent.StartLineNumber): $($_.Extent.Text)" })
        $found | Should -BeNullOrEmpty
    }
}

Describe 'Function names in src' {
    # Every file is loaded into one module scope (ADR-0006), so a second function with the same name
    # silently replaces the first, whichever loads last.
    It 'defines each function once' {
        $definitions = foreach ($file in $sourceFiles) {
            $ast = [System.Management.Automation.Language.Parser]::ParseFile($file.FullPath, [ref] $null, [ref] $null)
            foreach ($function in $ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) {
                # Class constructors and methods are members, not functions.
                $inClass = $false
                for ($parent = $function.Parent; $parent; $parent = $parent.Parent) {
                    if ($parent -is [System.Management.Automation.Language.TypeDefinitionAst]) { $inClass = $true; break }
                }
                if (-not $inClass) {
                    [pscustomobject]@{ Name = $function.Name; Where = "$($file.Path):$($function.Extent.StartLineNumber)" }
                }
            }
        }
        $repeated = @($definitions | Group-Object Name | Where-Object Count -GT 1 | ForEach-Object { "$($_.Name) ($($_.Group.Where -join ', '))" })
        $repeated | Should -BeNullOrEmpty
    }
}
Describe 'Repository text files' {
    It '<Path> uses LF line endings' -ForEach $textFiles {
        $bytes = [System.IO.File]::ReadAllBytes($FullPath)
        $bytes -contains 13 | Should -BeFalse -Because 'all text is stored with LF (ADR-0009)'
    }

    It '<Path> has no UTF-8 BOM' -ForEach $textFiles {
        $bytes = [System.IO.File]::ReadAllBytes($FullPath)
        $hasBom = $bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF
        $hasBom | Should -BeFalse
    }
}

Describe 'README and guide' {
    BeforeAll {
        $repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
        # The README and the guide pages on the documentation site (ADR-0048), which used to be
        # sections of the README.
        $guide = @(Get-ChildItem -Path (Join-Path $repoRoot 'docs/site/guide') -Filter '*.md' -File | Sort-Object Name | ForEach-Object { [System.IO.File]::ReadAllText($_.FullName) })
        $readme = (@([System.IO.File]::ReadAllText((Join-Path $repoRoot 'README.md'))) + $guide) -join "`n"

        $script:readmePowerShell = @([regex]::Matches($readme, '(?ms)^```powershell\n(.*?)^```') | ForEach-Object { $_.Groups[1].Value })
        $script:readmeJson = @([regex]::Matches($readme, '(?ms)^```json\n(.*?)^```') | ForEach-Object { $_.Groups[1].Value })
        $script:storageSource = [System.IO.File]::ReadAllText((Join-Path $repoRoot 'examples/storage/storage-deny-public-network-access.bylaw.ps1'))
        $script:storageGolden = [System.IO.File]::ReadAllText((Join-Path $repoRoot 'examples/storage/storage-deny-public-network-access.json'))
    }

    It 'shows the storage example exactly as it is in examples/' {
        $block = @($readmePowerShell | Where-Object { $_ -match "^Policy 'storage-deny-public-network-access'" })
        $block.Count | Should -Be 1
        $storageSource.Contains($block[0]) | Should -BeTrue -Because 'the before and after in README.md must match examples/storage/storage-deny-public-network-access.bylaw.ps1'
    }

    It 'shows the storage output exactly as the golden file' {
        $block = @($readmeJson | Where-Object { $_ -match '"name": "storage-deny-public-network-access"' })
        $block.Count | Should -Be 1
        $block[0] | Should -BeExactly $storageGolden -Because 'the before and after in README.md must match the golden file'
    }

    It 'shows the policy rule the quick start example compiles to' {
        $source = @($readmePowerShell | Where-Object { $_ -match "^Policy 'storage-require-tls12'" })
        $source.Count | Should -Be 1
        $shown = @($readmeJson | Where-Object { $_ -match '^"policyRule"' -and -not $_.Contains('"details"') })
        $shown.Count | Should -Be 1

        Import-Module -Name (Join-Path $repoRoot 'src/Bylaw.psd1') -Force
        try {
            $file = Join-Path $TestDrive 'readme-quick-start.bylaw.ps1'
            Set-Content -LiteralPath $file -Value $source[0] -Encoding utf8NoBOM
            $compiled = Build-Bylaw -Path $file -PassThru -WarningAction SilentlyContinue -InformationAction Ignore
            $epac = Build-Bylaw -Path $file -PassThru -Format Epac -WarningAction SilentlyContinue -InformationAction Ignore
        }
        finally {
            Remove-Module -Name Bylaw -Force -ErrorAction SilentlyContinue
        }
        $rule = ($compiled.Json | ConvertFrom-Json -AsHashtable)['properties']['policyRule'] | ConvertTo-Json -Depth 50 -Compress
        $readmeRule = ("{$($shown[0])}" | ConvertFrom-Json -AsHashtable)['policyRule'] | ConvertTo-Json -Depth 50 -Compress
        $rule | Should -BeExactly $readmeRule -Because 'the quick start in README.md must show what its example compiles to'
        # The whole files, collapsed below it, are exactly the build's output in each format.
        $files = @($readmeJson | Where-Object { $_ -match '"name": "storage-require-tls12"' })
        @($files | Where-Object { -not $_.Contains('$schema') }) | Should -BeExactly @($compiled.Json) -Because 'the plain JSON file is the default build'
        @($files | Where-Object { $_.Contains('$schema') }) | Should -BeExactly @($epac.Json) -Because 'the EPAC file is the -Format Epac build'
    }

    It 'shows the policy rule the Modify example compiles to, which is the rule of examples/tags' {
        $source = @($readmePowerShell | Where-Object { $_ -match "^Policy 'tags-inherit-from-resource-group'" })
        $source.Count | Should -Be 1
        $shown = @($readmeJson | Where-Object { $_ -match '^"policyRule"' -and $_.Contains('"details"') })
        $shown.Count | Should -Be 1

        Import-Module -Name (Join-Path $repoRoot 'src/Bylaw.psd1') -Force
        try {
            $file = Join-Path $TestDrive 'readme-modify.bylaw.ps1'
            Set-Content -LiteralPath $file -Value $source[0] -Encoding utf8NoBOM
            $compiled = Build-Bylaw -Path $file -PassThru -WarningAction SilentlyContinue -InformationAction Ignore
        }
        finally {
            Remove-Module -Name Bylaw -Force -ErrorAction SilentlyContinue
        }
        $toRule = { param([string] $Json) ($Json | ConvertFrom-Json -AsHashtable)['properties']['policyRule'] | ConvertTo-Json -Depth 50 -Compress }
        $readmeRule = ("{$($shown[0])}" | ConvertFrom-Json -AsHashtable)['policyRule'] | ConvertTo-Json -Depth 50 -Compress
        & $toRule $compiled.Json | Should -BeExactly $readmeRule -Because 'the JSON in the guide''s Effects page must be what its Modify example compiles to'
        $golden = [System.IO.File]::ReadAllText((Join-Path $repoRoot 'examples/tags/tags-inherit-from-resource-group.json'))
        & $toRule $golden | Should -BeExactly $readmeRule -Because 'the guide''s Modify example must have the same rule as examples/tags/tags-inherit-from-resource-group.bylaw.ps1'
    }
}

Describe 'No backtick line continuation' {
    It '<Path> has no line continuations' -ForEach $powerShellFiles {
        $tokens = $null
        $errors = $null
        $null = [System.Management.Automation.Language.Parser]::ParseFile($FullPath, [ref] $tokens, [ref] $errors)
        $continuations = @($tokens | Where-Object Kind -EQ 'LineContinuation')
        $lines = ($continuations | ForEach-Object { $_.Extent.StartLineNumber }) -join ', '
        $continuations.Count | Should -Be 0 -Because "backtick line continuation is banned (found on line(s) $lines)"
    }

    It '<Path> has no line continuations in PowerShell code blocks' -ForEach $markdownFiles {
        $text = [System.IO.File]::ReadAllText($FullPath)
        $blocks = [regex]::Matches($text, '(?ms)^```(?:powershell|pwsh|ps1|ps)\s*\n(.*?)^```')
        $offenders = foreach ($block in $blocks) {
            $tokens = $null
            $errors = $null
            $null = [System.Management.Automation.Language.Parser]::ParseInput($block.Groups[1].Value, [ref] $tokens, [ref] $errors)
            $tokens | Where-Object Kind -EQ 'LineContinuation'
        }
        @($offenders).Count | Should -Be 0 -Because 'backtick line continuation is banned in docs and examples too'
    }
}
