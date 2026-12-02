function Field {
    <#
    .SYNOPSIS
        A field reference, resolved to a full alias at compile time. Pipe it to Must, or inside
        Modify to an operation.

    .DESCRIPTION
        A short name such as minimumTlsVersion is resolved against the aliases of the Resource
        type, so it becomes Microsoft.Storage/storageAccounts/minimumTlsVersion. Reserved fields
        need no alias: name, fullName, kind, type, location, id, identity.type,
        identity.userAssignedIdentities, extendedLocation and its name and type, and tags,
        including tags['name']. Inside Each, names
        are relative to the element. In a -Where inside Each or a field count, -Resource names a
        field of the resource instead. A name not in the alias snapshot fails the build with the
        closest match, unless -AllowUnknownAlias is used.

    .EXAMPLE
        Field minimumTlsVersion | Must -Be 'TLS1_2'

    .EXAMPLE
        Field location | Must -BeIn (Param AllowedLocations)

    .EXAMPLE
        Field properties.newPreviewSetting -AllowUnknownAlias | Must -Be 'Enabled'

    .EXAMPLE
        Count logs[*] -Where {
            Field retentionPolicy.enabled | Must -Not -Be 'true'
            Field storageAccountId -Resource | Must -Not -Exist
        } | Must -BeGreaterOrEqual 1
    #>
    [CmdletBinding()]
    param(
        # The field: a short alias name, a full alias, or a reserved field such as location.
        [Parameter(Mandatory, Position = 0)]
        [string] $Name,

        # Accept an alias that is not in the alias snapshot (ADR-0008).
        [switch] $AllowUnknownAlias,

        # In a -Where inside Each or a field count: a field of the resource, not of the element
        # (ADR-0032).
        [switch] $Resource
    )

    $location = [BylawSourceLocation]::FromInvocation($MyInvocation, 'Field')
    $frame = Test-BylawParent -Keyword 'Field' -Allowed 'When', 'Require', 'Each', 'AnyOf', 'AllOf', 'Where', 'Modify', 'Append' -Location $location
    if ($null -eq $frame) {
        return
    }
    if ($Resource -and -not (Test-BylawResourceFieldContext)) {
        Add-BylawDiagnostic -Severity Error -Code 'BYL1065' -Location $location -Message (
            "Field '$Name' -Resource: -Resource is only for a -Where inside Each or a field count, where field names are relative to the element. Elsewhere, leave it out: fields there already refer to the resource. In an Each body, use Count -Where instead."
        )
        return
    }

    $field = [BylawFieldRef]::new($Name)
    $field.Location = $location
    $field.AllowUnknownAlias = $AllowUnknownAlias.IsPresent
    $field.Resource = $Resource.IsPresent
    $frame.PendingFields.Add($field)
    $field
}

function Test-BylawResourceFieldContext {
    # Field -Resource is for a -Where whose field names are relative to an element: one inside
    # Each or a field count (ADR-0032). Elsewhere fields already name the resource, and in an
    # Each body they are requirements, with guards, which -Resource doesn't cover.
    if ((Get-BylawConditionContext) -ne 'Where') {
        return $false
    }
    foreach ($node in Get-BylawEnclosingCount) {
        if ($node -is [BylawEach] -or ($node -is [BylawCount] -and $node.IsFieldCount())) {
            return $true
        }
    }
    $false
}

function Element {
    <#
    .SYNOPSIS
        The current element of a primitive array inside Each. Pipe it to Must.

    .DESCRIPTION
        Use Element when the array holds plain values, such as strings, rather than objects with
        fields. It also works in a field count's -Where.

    .EXAMPLE
        Each permissions.keys[*] {
            Element | Must -Not -Be 'purge'
        }
    #>
    [CmdletBinding()]
    param()

    $location = [BylawSourceLocation]::FromInvocation($MyInvocation, 'Element')
    $frame = Test-BylawParent -Keyword 'Element' -Allowed 'Each', 'AnyOf', 'AllOf', 'Where' -Location $location
    if ($null -eq $frame) {
        return
    }
    if (-not (Test-BylawConditionContext -Keyword 'Element' -Allowed 'Each', 'Where' -Location $location)) {
        return
    }
    # In Count -Where, Element is the element of a field count; a value count has members, which
    # are Current (ADR-0032).
    if ((Get-BylawConditionContext) -eq 'Where' -and -not (@(Get-BylawEnclosingCount -WhereOnly)[0]).IsFieldCount()) {
        Add-BylawDiagnostic -Severity Error -Code 'BYL1002' -Location $location -Message (
            "'Element' is the element of an array, so it only applies in a field count. In a value count, use Current for the member being counted."
        )
        return
    }

    $field = [BylawFieldRef]::new()
    $field.Kind = [BylawFieldKind]::Element
    $field.Location = $location
    $frame.PendingFields.Add($field)
    $field
}
