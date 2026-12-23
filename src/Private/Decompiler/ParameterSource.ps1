# The decompiler (ADR-0039): Properties and Parameter statements, from the definition's
# properties and parameters.

function ConvertTo-BylawParameterSpec {
    # A parameter from JSON: its JSON name, the DSL name it is written as, and its options.
    param([Parameter(Mandatory)] [string] $JsonName, [AllowNull()] [object] $Data)

    $metadata = Get-BylawDictionaryValue -Dictionary $Data -Key 'metadata'
    $other = [ordered]@{}
    if ($metadata -is [System.Collections.IDictionary]) {
        foreach ($key in $metadata.PSBase.Keys) {
            if ([string] $key -notin 'displayName', 'description') {
                $other[[string] $key] = $metadata[$key]
            }
        }
    }
    # A DSL name is a letter, then letters, digits and underscores; the JSON name is the DSL name
    # with its first letter lower-cased (ADR-0018), or JsonName when that wouldn't give it back.
    $dsl = $JsonName -replace '[^A-Za-z0-9_]', '_'
    if ($dsl -notmatch '^[A-Za-z]') {
        $dsl = "P$dsl"
    }
    $dsl = $dsl.Substring(0, 1).ToUpperInvariant() + $dsl.Substring(1)
    $roundTrips = ($dsl.Substring(0, 1).ToLowerInvariant() + $dsl.Substring(1)) -ceq $JsonName
    $hasDefault = $Data -is [System.Collections.IDictionary] -and $null -ne (@($Data.PSBase.Keys) | Where-Object { [string] $_ -eq 'defaultValue' })
    [pscustomobject]@{
        JsonName      = $JsonName
        DslName       = $dsl
        NeedsJsonName = -not $roundTrips
        Type          = [string] (Get-BylawDictionaryValue -Dictionary $Data -Key 'type')
        AllowedValues = Get-BylawDictionaryValue -Dictionary $Data -Key 'allowedValues'
        HasDefault    = [bool] $hasDefault
        Default       = Get-BylawDictionaryValue -Dictionary $Data -Key 'defaultValue'
        DisplayName   = Get-BylawDictionaryValue -Dictionary $metadata -Key 'displayName'
        Description   = Get-BylawDictionaryValue -Dictionary $metadata -Key 'description'
        Metadata      = $other
        Schema        = Get-BylawDictionaryValue -Dictionary $Data -Key 'schema'
    }
}

function Test-BylawGeneratedEffectParameter {
    # True for the parameter EPAC output gets for a literal effect (ADR-0023): effect, a String
    # allowing exactly the given effects, defaulting to one of them, with Bylaw's display name and
    # description and nothing else.
    param([Parameter(Mandatory)] [object] $Spec, [Parameter(Mandatory)] [string[]] $Allowed)

    $values = @($Spec.AllowedValues)
    $Spec.JsonName -ceq 'effect' -and $Spec.Type -eq 'String' -and $Spec.HasDefault -and
    $Spec.Default -in $Allowed -and
    ($values -join '|') -ceq ($Allowed -join '|') -and
    $Spec.DisplayName -ceq 'Effect' -and $Spec.Description -ceq $script:BylawEffectDescription -and $Spec.Metadata.PSBase.Count -eq 0
}

function Get-BylawPropertiesSource {
    # The Properties block.
    param([Parameter(Mandatory)] [System.Collections.IDictionary] $Properties)

    $entries = [ordered]@{}
    foreach ($key in 'displayName', 'description') {
        $value = Get-BylawDictionaryValue -Dictionary $Properties -Key $key
        if ($null -ne $value) {
            $entries[$key.Substring(0, 1).ToUpperInvariant() + $key.Substring(1)] = $value
        }
    }
    $metadata = Get-BylawDictionaryValue -Dictionary $Properties -Key 'metadata'
    $other = [ordered]@{}
    if ($metadata -is [System.Collections.IDictionary]) {
        foreach ($key in $metadata.PSBase.Keys) {
            $lower = ([string] $key).ToLowerInvariant()
            switch ($lower) {
                # Properties takes a string Category and Version and a boolean Preview and
                # Deprecated. A value of another type, such as the "preview": "true" of some
                # built-ins, stays in Metadata as it is (ADR-0016).
                { $_ -in 'category', 'version' -and $metadata[$key] -is [string] } { $entries[(Get-Culture).TextInfo.ToTitleCase($lower)] = $metadata[$key]; break }
                { $_ -in 'preview', 'deprecated' -and $metadata[$key] -is [bool] } { $entries[(Get-Culture).TextInfo.ToTitleCase($lower)] = $metadata[$key]; break }
                { $_ -in 'category', 'version', 'preview', 'deprecated' } { $other[[string] $key] = $metadata[$key]; break }
                default {
                    if ($lower -notin $script:BylawIgnoredMetadataKeys) {
                        $other[[string] $key] = $metadata[$key]
                    }
                }
            }
        }
    }
    $policyVersion = Get-BylawDictionaryValue -Dictionary $Properties -Key 'version'
    if ($null -ne $policyVersion) {
        $entries['PolicyVersion'] = [string] $policyVersion
    }
    $mode = Get-BylawDictionaryValue -Dictionary $Properties -Key 'mode'
    if ($mode) {
        $entries['Mode'] = if ($mode -eq 'Indexed') { 'Indexed' } elseif ($mode -eq $script:BylawKubernetesMode) { $script:BylawKubernetesMode } elseif ($mode -eq $script:BylawNetworkDataMode) { $script:BylawNetworkDataMode } else { 'All' }
    }
    elseif ($null -ne (Get-BylawDictionaryValue -Dictionary $Properties -Key 'policyRule')) {
        # A policy without a mode: Azure documents a null mode as the same as Indexed, and Bylaw's
        # default is All, so it is written (BYL6012).
        $entries['Mode'] = 'Indexed'
    }
    if ($other.Count -gt 0) {
        $entries['Metadata'] = $other
    }
    ConvertTo-BylawSourceHashtable -Name 'Properties' -Entries $entries
}

function Get-BylawParameterSource {
    # A Parameter declaration: one line when it is short, the hashtable form otherwise (ADR-0021).
    param([Parameter(Mandatory)] [object] $Spec, [string] $Format = 'PlainJson')

    $entries = [ordered]@{}
    # The type is inferred from a string default, and EPAC output names a parameter after it when it
    # has no display name, so neither is written when it is what the compiler would give.
    if ($Spec.Type -and -not ($Spec.Type -ceq 'String' -and $Spec.HasDefault -and $Spec.Default -is [string])) {
        $entries['Type'] = $Spec.Type
    }
    # An empty allowedValues restricts nothing, so it isn't written (ADR-0041).
    if ($null -ne $Spec.AllowedValues -and @($Spec.AllowedValues).Count -gt 0) {
        $entries['AllowedValues'] = [object[]] @($Spec.AllowedValues)
    }
    if ($Spec.HasDefault) {
        $entries['Default'] = $Spec.Default
    }
    $isEffect = $Format -eq 'Epac' -and $Spec.PSObject.Properties['IsEffect'] -and $Spec.IsEffect
    if ($null -ne $Spec.DisplayName -and -not ($Format -eq 'Epac' -and $Spec.DisplayName -ceq $(if ($isEffect) { 'Effect' } else { Get-BylawGeneratedDisplayName -Name $Spec.DslName }))) {
        $entries['DisplayName'] = $Spec.DisplayName
    }
    if ($null -ne $Spec.Description -and -not ($isEffect -and $Spec.Description -ceq $script:BylawEffectDescription)) {
        $entries['Description'] = $Spec.Description
    }
    if ($Spec.NeedsJsonName) {
        $entries['JsonName'] = $Spec.JsonName
    }
    if ($Spec.Metadata.PSBase.Count -gt 0) {
        $entries['Metadata'] = $Spec.Metadata
    }
    $verbatim = @()
    if ($null -ne $Spec.Schema) {
        # A schema can be long, so it is written one key per line.
        $entries['Schema'] = ConvertTo-BylawSourceBlockLiteral -Value $Spec.Schema -Indent 4
        $verbatim = @('Schema')
    }
    ConvertTo-BylawSourceHashtable -Name "Parameter $($Spec.DslName)" -Entries $entries -Verbatim $verbatim
}
