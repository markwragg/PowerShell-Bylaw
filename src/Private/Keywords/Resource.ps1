function Resource {
    <#
    .SYNOPSIS
        Scopes the policy to a resource type and sets the alias resolution context.
        Resource * means no type condition. Every policy has one; the { } block after it is optional.

    .DESCRIPTION
        Resource emits a type condition, and short field names inside it are resolved against
        that type's aliases. With Resource *, the policy applies to every resource type, and fields
        are reserved fields such as location or tags, or full aliases. Without a block, every
        resource of the type is selected, as with AuditIfNotExists and DeployIfNotExists, whose
        conditions are in their own block.

    .EXAMPLE
        Resource 'Microsoft.Storage/storageAccounts' {
            Require 'TLS 1.2 or later' {
                Field minimumTlsVersion | Must -Be 'TLS1_2'
            }
        }

    .EXAMPLE
        Resource * {
            Require 'An allowed location' {
                Field location | Must -BeIn (Param AllowedLocations)
            }
        }

    .EXAMPLE
        Resource 'Microsoft.KeyVault/vaults'

        Every key vault, with no { } block and so no requirements: for an AuditIfNotExists or
        DeployIfNotExists policy, whose conditions are in its own block.
    #>
    [CmdletBinding()]
    param(
        # The resource type, e.g. Microsoft.Storage/storageAccounts, or * for every type. Under
        # Mode = 'Microsoft.Kubernetes.Data', one or both cluster types (ADR-0051).
        [Parameter(Mandatory, Position = 0)]
        [string[]] $Type,

        # Optional: without it, every resource of the type is selected (ADR-0002).
        [Parameter(Position = 1)]
        [scriptblock] $Body
    )

    $location = [BylawSourceLocation]::FromInvocation($MyInvocation, 'Resource')
    $parent = Test-BylawParent -Keyword 'Resource' -Allowed 'Policy' -Location $location
    if ($null -eq $parent -or -not (Test-BylawSingleton -Frame $parent -Keyword 'Resource' -Location $location)) {
        return
    }
    $types = @($Type)
    foreach ($one in $types) {
        if (($one -ne '*' -or $types.Count -gt 1) -and $one -notmatch '^[A-Za-z0-9.]+/[A-Za-z0-9./]+$') {
            Add-BylawDiagnostic -Severity Error -Code 'BYL1021' -Location $location -Message (
                "Resource type '$one' is not a valid type such as 'Microsoft.Storage/storageAccounts'. Use Resource * for no type condition."
            )
            return
        }
    }

    $scope = [BylawResourceScope]::new($types[0])
    if ($types.Count -gt 1) {
        # Several types are checked against the mode in validation (ADR-0051, BYL3161, BYL3162).
        $scope.Types = [string[]] $types
    }
    $scope.Location = $location
    $parent.Node.Resource = $scope

    if ($null -eq $Body) {
        return
    }

    $frame = Enter-BylawFrame -Keyword 'Resource' -Node $scope
    try {
        Invoke-BylawBlock -Body $Body
    }
    finally {
        Exit-BylawFrame -Frame $frame
    }
}
