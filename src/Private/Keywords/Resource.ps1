function Resource {
    <#
    .SYNOPSIS
        Scopes the policy to one or more resource types and sets the alias resolution context.
        Resource * means no type condition. Every policy has at least one; the { } block after it
        is optional.

    .DESCRIPTION
        Resource emits a type condition, and short field names inside it are resolved against
        that type's aliases. With several types, the condition is type in [ ... ], and a short name
        must resolve to the same alias on every type. With Resource *, the policy applies to every
        resource type, and fields are reserved fields such as location or tags, or full aliases.
        Without a block, every resource of the type is selected, as with AuditIfNotExists and
        DeployIfNotExists, whose conditions are in their own block.

        A policy can have several Resource blocks, each with its own When and Require, for types
        whose conditions differ. A resource is non-compliant when it violates any block that
        matches it. Resource * is used on its own (ADR-0055).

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

    .EXAMPLE
        Resource 'Microsoft.Compute/virtualMachines', 'Microsoft.Compute/virtualMachineScaleSets' {
            Require 'Windows Server licence' {
                Field licenseType | Must -Be 'Windows_Server'
            }
        }

        Both types, with a short name that is the same alias on each.

    .EXAMPLE
        Resource 'Microsoft.Compute/virtualMachines' {
            Require 'Encryption at host' {
                Field securityProfile.encryptionAtHost | Must -Be $true
            }
        }
        Resource 'Microsoft.Compute/virtualMachineScaleSets' {
            Require 'Encryption at host' {
                Field virtualMachineProfile.securityProfile.encryptionAtHost | Must -Be $true
            }
        }

        Two blocks, each with the property where its own type keeps it.
    #>
    [CmdletBinding()]
    param(
        # The resource type, e.g. Microsoft.Storage/storageAccounts, several types, or * for every
        # type. Under Mode = 'Microsoft.Kubernetes.Data', one or both cluster types (ADR-0051).
        [Parameter(Mandatory, Position = 0)]
        [string[]] $Type,

        # Optional: without it, every resource of the type is selected (ADR-0002).
        [Parameter(Position = 1)]
        [scriptblock] $Body
    )

    $location = [BylawSourceLocation]::FromInvocation($MyInvocation, 'Resource')
    $parent = Test-BylawParent -Keyword 'Resource' -Allowed 'Policy' -Location $location
    if ($null -eq $parent) {
        return
    }
    # Recorded, not limited to one: Policy reports a missing Resource (BYL1005) only when none
    # was written, even one rejected below.
    if (-not $parent.Singletons.ContainsKey('Resource')) {
        $parent.Singletons['Resource'] = $location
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
    $seen = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($one in $types) {
        if (-not $seen.Add($one)) {
            Add-BylawDiagnostic -Severity Error -Code 'BYL1071' -Location $location -Message (
                "Resource names '$one' more than once. Name each type once."
            )
            return
        }
    }

    # A policy can have several Resource blocks, compiled as an anyOf of one branch each, but
    # Resource * only on its own: a branch with no type condition makes the others redundant
    # (ADR-0055).
    $policy = $parent.Node
    $anyType = $types[0] -eq '*'
    if ($null -ne $policy.Resource -and ($anyType -or @($policy.Resources | Where-Object { $_.IsAnyType() }).Count -gt 0)) {
        Add-BylawDiagnostic -Severity Error -Code 'BYL1070' -Location $location -Message (
            "Resource * can't be used with another Resource block (first at line $($policy.Resource.Location.Line)). Resource * already applies to every type: " +
            'put the conditions in one Resource *, with a type condition in When, or name the types in each block.'
        )
        return
    }

    $scope = [BylawResourceScope]::new($types[0])
    if ($types.Count -gt 1) {
        # Emitted as type in [ ... ]; a short name must resolve the same on each type (ADR-0055).
        $scope.Types = [string[]] $types
    }
    $scope.Location = $location
    if ($null -eq $policy.Resource) {
        $policy.Resource = $scope
    }
    $policy.Resources.Add($scope)

    if ($null -eq $Body) {
        return
    }
    $scope.BodyText = ($Body.ToString() -replace '\s+', ' ').Trim()

    $frame = Enter-BylawFrame -Keyword 'Resource' -Node $scope
    try {
        Invoke-BylawBlock -Body $Body
    }
    finally {
        Exit-BylawFrame -Frame $frame
    }
}
