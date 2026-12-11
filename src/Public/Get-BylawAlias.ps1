function Get-BylawAlias {
    <#
    .SYNOPSIS
        Lists the Azure Policy aliases in the alias snapshot, offline.

    .DESCRIPTION
        Searches the alias snapshot that Build-Bylaw checks field names against, so you can find the
        name to give Field without signing in to Azure. Each result has the resource type, the name
        to use with Field under Resource '<type>', whether Modify can change it, and the full alias.

        The snapshot used is the first of: -AliasCachePath, the user cache ($HOME/.bylaw/aliases.json)
        and the snapshot bundled with the module. Refresh it with Update-BylawAliasCache for types or
        aliases Azure has added since.

        A resource type given without wildcards that isn't in the snapshot is an error, with the
        closest type when one is close. A type that is in the snapshot but has no aliases, such as
        Microsoft.Resources/subscriptions, returns nothing.

    .PARAMETER ResourceType
        The resource types to list, such as 'Microsoft.Storage/storageAccounts'. Wildcards are
        allowed, such as 'Microsoft.KeyVault/*', and case is ignored. Defaults to every type.

    .PARAMETER Name
        Only aliases whose Field name or full alias matches one of these, such as '*tls*'. Wildcards
        are allowed, and case is ignored.

    .PARAMETER Modifiable
        Only aliases that Modify can change (ADR-0024).

    .PARAMETER AliasCachePath
        The alias snapshot to read, instead of the user cache or the bundled snapshot.

    .EXAMPLE
        Get-BylawAlias Microsoft.Storage/storageAccounts -Name *tls*

        Finds the alias for a storage account's minimum TLS version: Field minimumTlsVersion.

    .EXAMPLE
        Get-BylawAlias Microsoft.Storage/storageAccounts -Modifiable

        Lists the storage account fields that Modify can change.

    .EXAMPLE
        Get-BylawAlias 'Microsoft.KeyVault/*' -Name *publicNetworkAccess*

        Searches every Key Vault type at once.
    #>
    [CmdletBinding()]
    [OutputType('Bylaw.Alias')]
    param(
        [Parameter(Position = 0, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [SupportsWildcards()]
        [ValidateNotNullOrEmpty()]
        [string[]] $ResourceType = '*',

        [Parameter(Position = 1)]
        [SupportsWildcards()]
        [ValidateNotNullOrEmpty()]
        [string[]] $Name = '*',

        [switch] $Modifiable,

        [string] $AliasCachePath
    )

    begin {
        $snapshot = Get-BylawAliasSnapshot -Path (Resolve-BylawAliasSnapshotPath -AliasCachePath $AliasCachePath)
        $typeNames = $snapshot.GetTypeNames()
        $options = [System.Management.Automation.WildcardOptions]::IgnoreCase
        # [*] in a name is an array's elements, as Field writes it, not a wildcard set: escaped, so
        # 'securityRules[*].access' finds that field and 'securityRules[*].*' each of its siblings.
        $namePatterns = @($Name | ForEach-Object { [System.Management.Automation.WildcardPattern]::new($_.Replace('[*]', '`[`*`]'), $options) })
        # A type matched by more than one -ResourceType, or piped twice, is listed once.
        $listed = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    }

    process {
        foreach ($typePattern in $ResourceType) {
            if (-not [System.Management.Automation.WildcardPattern]::ContainsWildcardCharacters($typePattern)) {
                $canonical = $snapshot.GetTypeName($typePattern)
                if (-not $canonical) {
                    $closest = Get-BylawClosestMatch -Value $typePattern -Candidates $typeNames
                    $hint = if ($closest) { " Did you mean '$closest'?" } else { '' }
                    $message = "Resource type '$typePattern' is not in the alias snapshot ($($snapshot.Description)).$hint Check the spelling, or refresh the snapshot with Update-BylawAliasCache."
                    Write-Error -Message $message -Category ObjectNotFound -TargetObject $typePattern -ErrorId 'BylawResourceTypeNotFound'
                    continue
                }
                $types = @($canonical)
            }
            else {
                $pattern = [System.Management.Automation.WildcardPattern]::new($typePattern, $options)
                $types = @($typeNames | Where-Object { $pattern.IsMatch($_) })
            }

            foreach ($type in $types) {
                if (-not $listed.Add($type)) {
                    continue
                }
                $prefix = "$type/"
                $aliases = @($snapshot.GetAliases($type).Values) | Sort-Object -Culture ([cultureinfo]::InvariantCulture)
                foreach ($alias in $aliases) {
                    $isModifiable = $snapshot.IsModifiable($alias)
                    if ($Modifiable -and -not $isModifiable) {
                        continue
                    }
                    # The name Field takes under Resource '<type>'. An alias not prefixed with its
                    # type, such as Microsoft.Compute/imagePublisher, is given in full (ADR-0008).
                    $field = if ($alias.StartsWith($prefix, [System.StringComparison]::OrdinalIgnoreCase)) { $alias.Substring($prefix.Length) } else { $alias }
                    $matched = $false
                    foreach ($namePattern in $namePatterns) {
                        if ($namePattern.IsMatch($field) -or $namePattern.IsMatch($alias)) {
                            $matched = $true
                            break
                        }
                    }
                    if (-not $matched) {
                        continue
                    }
                    [pscustomobject]@{
                        PSTypeName   = 'Bylaw.Alias'
                        ResourceType = $type
                        Field        = $field
                        Modifiable   = $isModifiable
                        Alias        = $alias
                    }
                }
            }
        }
    }
}
