function Policy {
    <#
    .SYNOPSIS
        Declares one Azure Policy definition.

    .DESCRIPTION
        A top-level block of a .bylaw.ps1 file, like Initiative. The scriptblock describes the
        compliant state of a resource using the inner keywords (Properties, Parameter, Resource,
        When, Require, Each, AnyOf, AllOf, Field, Element, Tag, ResourceGroupTag, Caller, Must,
        Effect, Modify, AddOrReplace, Add, Remove, Append, DenyAction, Manual, AuditIfNotExists,
        DeployIfNotExists, Deployment, Count, Current, Param, Arm), which exist only while the
        block runs.

        Errors inside the block are recorded as diagnostics with file, line and keyword, and are
        reported together by Build-Bylaw.

        Running a .bylaw.ps1 file directly, such as ./storage.bylaw.ps1 or F5 in an editor, builds
        it (ADR-0062). The file's first Policy or Initiative builds the whole file as Build-Bylaw
        would, with the nearest bylaw.json, and returns one JSON string per policy and initiative,
        writing nothing. Errors throw the build's error. The checks that need the rest of the
        project are left out, as with Test-Bylaw -Partial. A build passes a file no arguments, so a
        run given any fails with BYL5014. A Policy at the prompt or in a Pester test collects as
        before.

    .PARAMETER Name
        The definition name. It is the definition's identity and output file name, so renaming it
        creates a new definition. 1 to 64 characters, without < > * % & : \ ? . + / " | or control
        characters, and not starting or ending with a space (ADR-0010).

    .PARAMETER Body
        The policy description.

    .EXAMPLE
        Policy 'storage-deny-public-network-access' {
            Properties @{ DisplayName = 'Storage accounts should disable public network access' }
            Resource 'Microsoft.Storage/storageAccounts' {
                Require 'Public network access is disabled' {
                    Field publicNetworkAccess | Must -Be 'Disabled'
                }
            }
            Effect Deny
        }

    .EXAMPLE
        ./policies/storage-deny-public-network-access.bylaw.ps1

        Builds the file and returns the JSON of each policy and initiative in it, without writing
        any files.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory, Position = 0)]
        [string] $Name,

        [Parameter(Mandatory, Position = 1)]
        [scriptblock] $Body
    )

    $location = [BylawSourceLocation]::FromInvocation($MyInvocation, 'Policy')

    # Run from a .bylaw.ps1 file outside a build: build the file and return its JSON (ADR-0062).
    $run = Get-BylawDirectRun
    if ($null -ne $run) {
        Invoke-BylawDirectRun -Run $run -Location $location
        return
    }

    $outer = Get-BylawCurrentFrame
    if ($null -ne $outer) {
        $what = if ($outer.Keyword -eq 'Policy') { 'another Policy' } else { $outer.Keyword }
        Add-BylawDiagnostic -Severity Error -Code 'BYL1003' -Location $location -Message (
            "Policy '$Name' is nested inside $what. Each Policy must be at the top level of the file."
        )
        return
    }

    $policy = [BylawPolicy]::new($Name)
    $policy.Location = $location
    $frame = Enter-BylawFrame -Keyword 'Policy' -Node $policy
    # Set when an error stops the body: nothing after it ran, so what is missing isn't reported.
    $stopped = $false
    try {
        Invoke-BylawPolicyBody -Body $Body
    }
    catch {
        $stopped = $true
        Add-BylawDiagnostic -Severity Error -Code 'BYL1014' -Location (ConvertTo-BylawLocation -ErrorRecord $_) -Message (
            "Policy '$Name' stopped because of an error: $($_.Exception.Message) Nothing after this line in the policy was read, so fix this first."
        )
    }
    finally {
        Exit-BylawFrame -Frame $frame
    }

    # A Resource or Effect that was written but rejected already has its own diagnostic, so only
    # report the ones that are absent from the source. After an error stopped the body, they may be
    # in the lines that didn't run, and BYL1014 already says to fix that first.
    if (-not $stopped -and -not $frame.Singletons.ContainsKey('Resource')) {
        Add-BylawDiagnostic -Severity Error -Code 'BYL1005' -Location $location -Message (
            "Policy '$Name' has no Resource block. Use Resource '<type>' { ... } or Resource * { ... }."
        )
    }
    if (-not $stopped -and -not ($script:BylawEffectKeywordNames | Where-Object { $frame.Singletons.ContainsKey($_) })) {
        Add-BylawDiagnostic -Severity Error -Code 'BYL1006' -Location $location -Message (
            "Policy '$Name' has no Effect. Add for example: Effect Deny, Effect (Param Effect), a Modify or Append block, DenyAction Delete, Manual, or AuditIfNotExists or DeployIfNotExists ... { }."
        )
    }

    $script:BylawCollectedPolicies.Add($policy)
}
