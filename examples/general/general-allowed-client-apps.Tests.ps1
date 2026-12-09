# Behaviour tests for general-allowed-client-apps.bylaw.ps1 (ADR-0038, ADR-0044): a policy on the
# identity making the request, which isn't part of the resource, so each test gives the request with
# -RequestContext. Its identity is the token's claims, as Azure reads them.

BeforeAll {
    # In your own project: Import-Module Bylaw -Force. The examples use this repository's source.
    Import-Module (Join-Path $PSScriptRoot '../../src/Bylaw.psd1') -Force

    $script:Policy = Build-Bylaw (Join-Path $PSScriptRoot 'general-allowed-client-apps.bylaw.ps1') -PassThru
    $script:Parameters = @{ allowedClientAppIds = @('11111111-1111-1111-1111-111111111111') }
    $script:Group = @{ type = 'Microsoft.Resources/resourceGroups'; name = 'rg-test'; location = 'uksouth' }

    function script:New-Request {
        # A request made with an app's token, or a person's with -Type user.
        param([string] $AppId = '11111111-1111-1111-1111-111111111111', [string] $Type = 'app')
        @{ identity = @{ idtyp = $Type; appid = $AppId } }
    }
}

Describe 'A request to create or change a resource' {
    It 'is allowed from an approved application' {
        $Group | Should -BeCompliantWith $Policy -Parameters $Parameters -RequestContext (New-Request)
    }

    It 'is denied from an application that isn''t approved' {
        $Group | Should -ViolatePolicy $Policy -Parameters $Parameters -RequestContext (New-Request -AppId '22222222-2222-2222-2222-222222222222')
    }

    It 'is denied from an application whose token has no app ID' {
        $request = New-Request
        $request.identity.Remove('appid')
        $Group | Should -ViolatePolicy $Policy -Parameters $Parameters -RequestContext $request
    }

    It 'is allowed from a person, whatever app they use' {
        $Group | Should -BeCompliantWith $Policy -Parameters $Parameters -RequestContext (New-Request -Type 'user' -AppId '22222222-2222-2222-2222-222222222222')
    }

    It 'is allowed from a token with no identity type, which Caller Type can''t call an app' {
        $Group | Should -BeCompliantWith $Policy -Parameters $Parameters -RequestContext @{ identity = @{ appid = '22222222-2222-2222-2222-222222222222' } }
    }

    It 'can''t be decided without the request, as Azure tests it only when it is made' {
        $result = Test-BylawCompliance -Policy $Policy -Resource $Group -Parameters $Parameters
        $result.Result | Should -Be 'Inconclusive'
        $result.Reason | Should -BeLike '*-RequestContext*'
    }
}
