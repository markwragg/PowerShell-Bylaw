BeforeAll {
    Import-Module -Name (Join-Path $PSScriptRoot '../../../src/Bylaw.psd1') -Force
    . (Join-Path $PSScriptRoot '../../Helpers/BylawTestHelpers.ps1')

    function Get-Tree {
        param([string] $Text)
        InModuleScope Bylaw -Parameters @{ Text = $Text } {
            param($Text)
            ConvertFrom-BylawArmExpression -Text $Text
        }
    }

    function Invoke-ExpressionCompile {
        # A storage policy with the given Require or When statements.
        param([string] $Requirements, [string] $Extra = '', [string] $Effect = 'Deny')
        Invoke-BylawTestCompile -Script (Format-BylawTestPolicy -Requirements $Requirements -Extra $Extra -Effect $Effect)
    }

    function Get-Message {
        param([Parameter(Mandatory)] $Result, [Parameter(Mandatory)] [string] $Code)
        @($Result.Diagnostics | Where-Object Code -EQ $Code | ForEach-Object Message)
    }
}

AfterAll {
    Remove-Module -Name Bylaw -Force -ErrorAction SilentlyContinue
}

Describe 'ARM expression reader (#77)' {
    It 'reads calls, strings with quotes, numbers, literals, members and indexes' {
        $tree = Get-Tree "[if(greaterOrEquals(length(field('name')), 3), substring(field('name'), 0, 3), 'it''s')]"
        $tree.Kind | Should -Be 'Call'
        $tree.Name | Should -Be 'if'
        $tree.Arguments.Count | Should -Be 3
        $tree.Arguments[1].Name | Should -Be 'substring'
        $tree.Arguments[1].Arguments[1].Kind | Should -Be 'Number'
        $tree.Arguments[2].Value | Should -Be "it's"

        $access = Get-Tree "[requestContext().identity['http://schemas.microsoft.com/identity/claims/objectidentifier']]"
        $access.Kind | Should -Be 'Index'
        $access.Target.Kind | Should -Be 'Member'
        $access.Target.Name | Should -Be 'identity'
        $access.Index.Value | Should -Be 'http://schemas.microsoft.com/identity/claims/objectidentifier'

        (Get-Tree '[equals(true, null)]').Arguments.Kind | Should -Be @('Literal', 'Literal')
    }

    It 'gives up on <Case>' -ForEach @(
        @{ Case = 'text that isn''t an expression'; Text = 'plain' }
        @{ Case = 'an escaped literal'; Text = '[[not an expression]' }
        @{ Case = 'an unterminated string'; Text = "[concat('a]" }
        @{ Case = 'an unbalanced call'; Text = "[concat('a', 'b']" }
        @{ Case = 'a bare name'; Text = '[foo]' }
        @{ Case = 'text after the expression'; Text = "[field('a') field('b')]" }
    ) {
        Get-Tree $Text | Should -BeNullOrEmpty
    }
}

Describe 'Expressions that fail evaluation (#77)' {
    Context 'BYL3140: substring() without a length check' {
        It 'warns for substring() of a field' {
            $result = Invoke-ExpressionCompile -Requirements "Require 'r' { Arm `"[substring(field('name'), 0, 3)]`" | Must -Be 'abc' }"
            $result.Errors | Should -BeNullOrEmpty
            @(Get-Message $result 'BYL3140').Count | Should -Be 1
            @(Get-Message $result 'BYL3140')[0] | Should -BeLike "*substring() of a value that isn't a literal*Check the length first*"
        }

        It 'stays quiet for <Case>' -ForEach @(
            @{ Case = 'a guard with if() and length()'; Expression = "[if(greaterOrEquals(length(field('name')), 3), substring(field('name'), 0, 3), field('name'))]" }
            @{ Case = 'a literal'; Expression = "[substring('abcdef', 0, 3)]" }
        ) {
            $result = Invoke-ExpressionCompile -Requirements "Require 'r' { Arm `"$Expression`" | Must -Be 'abc' }"
            $result.Codes | Should -Not -Contain 'BYL3140'
        }

        It 'checks a Condition statement and a compared value too' {
            $requirements = "When { Condition @{ value = `"[substring(field('name'), 0, 2)]`"; equals = 'st' } }; Require 'r' { Field name | Must -Be (Arm `"[substring(field('location'), 0, 2)]`") }"
            @(Get-Message (Invoke-ExpressionCompile -Requirements $requirements) 'BYL3140').Count | Should -Be 2
        }
    }

    Context 'BYL3141: a compared value that is only tryGet()' {
        It 'warns when the value a field is compared with is tryGet()' {
            $result = Invoke-ExpressionCompile -Requirements "Require 'r' { Field name | Must -Be (Arm `"[tryGet(field('tags'), 'owner')]`") }"
            $result.Errors | Should -BeNullOrEmpty
            @(Get-Message $result 'BYL3141').Count | Should -Be 1
            @(Get-Message $result 'BYL3141')[0] | Should -BeLike '*is only tryGet()*coalesce(tryGet(...)*'
        }

        It 'stays quiet for tryGet() as the subject, or with a fallback' {
            $subject = "Require 'r' { Arm `"[tryGet(field('tags'), 'owner')]`" | Must -Be 'me' }"
            (Invoke-ExpressionCompile -Requirements $subject).Codes | Should -Not -Contain 'BYL3141'
            $fallback = "Require 'r' { Field name | Must -Be (Arm `"[coalesce(tryGet(field('tags'), 'owner'), '')]`") }"
            (Invoke-ExpressionCompile -Requirements $fallback).Codes | Should -Not -Contain 'BYL3141'
        }
    }

    Context 'BYL3142: a claim of requestContext().identity read directly' {
        It 'warns for <Case>' -ForEach @(
            @{ Case = 'an index'; Expression = "[requestContext().identity['http://schemas.microsoft.com/identity/claims/objectidentifier']]"; Claim = 'http://schemas.microsoft.com/identity/claims/objectidentifier' }
            @{ Case = 'a member'; Expression = '[requestContext().identity.appid]'; Claim = 'appid' }
        ) {
            $result = Invoke-ExpressionCompile -Requirements "Require 'r' { Arm `"$Expression`" | Must -Be 'x' }"
            @(Get-Message $result 'BYL3142').Count | Should -Be 1
            @(Get-Message $result 'BYL3142')[0] | Should -BeLike "*reads the claim '$Claim'*Use tryGet(requestContext().identity, '$Claim')*"
        }

        It 'stays quiet for tryGet(requestContext().identity, ...)' {
            $result = Invoke-ExpressionCompile -Requirements "Require 'r' { Arm `"[tryGet(requestContext().identity, 'appid')]`" | Must -Be 'x' }"
            $result.Codes | Should -Not -Contain 'BYL3142'
        }
    }

    It 'warns once for an expression that Require''s inversion copies into a guard' {
        $result = Invoke-ExpressionCompile -Requirements "Require 'r' { Field name | Must -Be (Arm `"[substring(field('location'), 0, 2)]`") -IfPresent }"
        @(Get-Message $result 'BYL3140').Count | Should -Be 1
    }
}
