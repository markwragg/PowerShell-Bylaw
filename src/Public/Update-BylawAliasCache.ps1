function Update-BylawAliasCache {
    <#
    .SYNOPSIS
        Writes your alias cache: a fresh Azure Policy alias snapshot, which Bylaw then validates
        field names against in place of the snapshot bundled with the module.

    .DESCRIPTION
        Reads alias metadata with Get-AzPolicyAlias -ListAvailable (read-only) and writes a Bylaw
        alias snapshot. Resource types with no aliases, such as Microsoft.Resources/subscriptions and
        resourceGroups, are included with none, so policies can target them; API endpoints with no
        aliases, such as .../operations and .../checkNameAvailability, are left out.
        Requires Az.Resources and a signed-in context (Connect-AzAccount). Compiling policies never
        needs Az; it uses the snapshot offline (ADR-0008).

        By default the alias cache is $HOME/.bylaw/aliases.json, which Build-Bylaw, ConvertTo-Bylaw
        and Get-BylawAlias use in preference to the bundled snapshot. -OutputPath writes it
        elsewhere, such as beside your policies, for -AliasCachePath or aliasCache in bylaw.json.

    .PARAMETER OutputPath
        Where to write the alias cache. Defaults to $HOME/.bylaw/aliases.json.

    .PARAMETER ResourceType
        Only include these resource types, e.g. 'Microsoft.Storage/storageAccounts'. The cache
        records what it covers, so Bylaw uses it for these types and the bundled snapshot for every
        other (ADR-0008).

    .PARAMETER Namespace
        Only include these resource provider namespaces, e.g. 'Microsoft.Storage'. The cache records
        what it covers, so Bylaw uses it for these namespaces and the bundled snapshot for every
        other (ADR-0008).

    .PARAMETER PassThru
        Return a summary object (path, type count, alias count).

    .EXAMPLE
        Connect-AzAccount
        Update-BylawAliasCache

    .EXAMPLE
        Update-BylawAliasCache -ResourceType 'Microsoft.Storage/storageAccounts' -OutputPath ./aliases.json
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Position = 0)]
        [string] $OutputPath = (Get-BylawUserAliasCachePath),
        [string[]] $ResourceType,
        [string[]] $Namespace,
        [switch] $PassThru
    )

    Assert-BylawAzContext

    # With no filter, every type is included. Otherwise a type is included when its namespace is in
    # -Namespace or its full name is in -ResourceType.
    $comparer = [System.StringComparer]::OrdinalIgnoreCase
    $wantedTypes = [System.Collections.Generic.HashSet[string]]::new([string[]] @($ResourceType | Where-Object { $_ }), $comparer)
    $wantedNamespaces = [System.Collections.Generic.HashSet[string]]::new([string[]] @($Namespace | Where-Object { $_ }), $comparer)
    $filtered = $wantedTypes.Count -gt 0 -or $wantedNamespaces.Count -gt 0

    $queryNamespaces = [System.Collections.Generic.HashSet[string]]::new($wantedNamespaces, $comparer)
    foreach ($type in $wantedTypes) {
        $null = $queryNamespaces.Add($type.Split('/')[0])
    }
    $providers = if ($filtered) {
        foreach ($name in $queryNamespaces) {
            # NamespaceMatch is a loose match (it also returns e.g. Microsoft.StorageSync for
            # Microsoft.Storage), so the exact filter is applied below.
            Get-BylawAzPolicyAlias -NamespaceMatch $name
        }
    }
    else {
        Get-BylawAzPolicyAlias
    }

    $types = @{}
    $aliasCount = 0
    foreach ($provider in $providers) {
        $typeName = "$($provider.Namespace)/$($provider.ResourceType)"
        if ($filtered -and -not ($wantedNamespaces.Contains($provider.Namespace) -or $wantedTypes.Contains($typeName))) {
            continue
        }
        # A type with no aliases, such as Microsoft.Resources/subscriptions, is kept with none, so
        # Resource and Type accept it; API endpoints such as .../operations are left out (ADR-0008).
        if (-not $provider.Aliases -and (Test-BylawAliasEndpointType -ResourceType ([string] $provider.ResourceType))) {
            continue
        }

        $aliases = @{}
        foreach ($alias in @($provider.Aliases | Where-Object { $null -ne $_ })) {
            $entry = [ordered]@{}
            $metadata = $alias.DefaultMetadata
            # An alias can be Modifiable only on the paths of some API versions, with no default
            # metadata, as Microsoft.MachineLearningServices/workspaces/computes/disableLocalAuth
            # is. Azure accepts Modify on such an alias, measured in a sandbox (ADR-0024).
            $paths = if ($alias.PSObject.Properties['Paths']) { @($alias.Paths | Where-Object { $null -ne $_ }) } else { @() }
            $pathMetadata = @($paths | ForEach-Object { if ($_.PSObject.Properties['Metadata']) { $_.Metadata } } | Where-Object { $null -ne $_ })
            if (($metadata -and [string] $metadata.Attributes -match 'Modifiable') -or @($pathMetadata | Where-Object { [string] $_.Attributes -match 'Modifiable' }).Count) {
                $entry['modifiable'] = $true
            }
            $dataType = if ($metadata) { [string] $metadata.Type } else { '' }
            if (-not $dataType -or $dataType -eq 'NotSpecified') {
                # Without a default type, the paths' type, when they all agree.
                $pathTypes = @($pathMetadata | ForEach-Object { [string] $_.Type } | Where-Object { $_ -and $_ -ne 'NotSpecified' } | Sort-Object -Unique)
                $dataType = if ($pathTypes.Count -eq 1) { $pathTypes[0] } else { '' }
            }
            if ($dataType -and $dataType -ne 'NotSpecified') {
                $entry['type'] = $dataType
            }
            $aliases[$alias.Name] = $entry
            $aliasCount++
        }
        $types[$typeName] = [ordered]@{ aliases = $aliases }
    }

    if ($types.Count -eq 0) {
        throw [System.InvalidOperationException]::new('Get-AzPolicyAlias returned no resource types for the requested types or namespaces. Nothing was written.')
    }

    $snapshot = [ordered]@{
        schemaVersion = $script:BylawAliasSnapshotSchemaVersion
        generatedAt   = [datetime]::UtcNow.ToString('yyyy-MM-ddTHH:mm:ssZ', [cultureinfo]::InvariantCulture)
    }
    # A limited cache says what it covers, so Bylaw uses it for that and the bundled snapshot for
    # the rest (ADR-0008). A complete one says nothing, and is used on its own.
    if ($filtered) {
        $covers = [ordered]@{}
        if ($wantedNamespaces.Count -gt 0) {
            $names = [string[]] @($wantedNamespaces)
            [array]::Sort($names, [System.StringComparer]::Ordinal)
            $covers['namespaces'] = $names
        }
        if ($wantedTypes.Count -gt 0) {
            $names = [string[]] @($wantedTypes)
            [array]::Sort($names, [System.StringComparer]::Ordinal)
            $covers['resourceTypes'] = $names
        }
        $snapshot['covers'] = $covers
    }
    $snapshot['types'] = $types

    if ($PSCmdlet.ShouldProcess($OutputPath, "Write alias snapshot ($($types.Count) types, $aliasCount aliases)")) {
        Write-BylawJsonFile -Path $OutputPath -InputObject $snapshot -Confirm:$false
        Write-Verbose "Wrote $($types.Count) resource types and $aliasCount aliases to $OutputPath."
    }

    if ($PassThru) {
        [pscustomobject]@{
            Path       = [System.IO.Path]::GetFullPath($OutputPath)
            TypeCount  = $types.Count
            AliasCount = $aliasCount
        }
    }
}
