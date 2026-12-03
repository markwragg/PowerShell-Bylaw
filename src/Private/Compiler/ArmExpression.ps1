# A small reader for the ARM template expressions policy rules use, such as
# "[if(greaterOrEquals(length(field('name')), 3), substring(field('name'), 0, 3), '')]", so checks
# can look at their structure (ADR-0053). It reads function calls, string, number and boolean literals,
# and member (.name) and index ([...]) access. Anything else, it gives up on and returns $null, so
# a check never reports what it can't read.
#
# Nodes are pscustomobjects with a Kind:
#   Call    Name, Arguments
#   String  Value
#   Number  Value
#   Literal Value (true, false or null)
#   Member  Target, Name        target.name
#   Index   Target, Index       target[index]

function ConvertFrom-BylawArmExpression {
    # The expression's tree, or $null when the text isn't a whole expression in brackets, starts
    # with '[[' (an escaped literal), or can't be read.
    [OutputType([pscustomobject])]
    param([AllowNull()] [AllowEmptyString()] [string] $Text)

    if ([string]::IsNullOrEmpty($Text) -or -not $Text.StartsWith('[') -or -not $Text.EndsWith(']') -or $Text.StartsWith('[[')) {
        return $null
    }
    $state = [pscustomobject]@{ Text = $Text.Substring(1, $Text.Length - 2); Position = 0 }
    try {
        $node = Read-BylawArmExpression -State $state
        Skip-BylawArmSpace -State $state
        if ($state.Position -ne $state.Text.Length) {
            return $null
        }
        $node
    }
    catch [System.FormatException] {
        $null
    }
}

function Skip-BylawArmSpace {
    param([Parameter(Mandatory)] [pscustomobject] $State)
    while ($State.Position -lt $State.Text.Length -and [char]::IsWhiteSpace($State.Text[$State.Position])) {
        $State.Position++
    }
}

function Read-BylawArmExpression {
    # primary, then any number of .name and [index].
    param([Parameter(Mandatory)] [pscustomobject] $State)

    $node = Read-BylawArmPrimary -State $State
    while ($true) {
        Skip-BylawArmSpace -State $State
        if ($State.Position -ge $State.Text.Length) {
            break
        }
        $next = $State.Text[$State.Position]
        if ($next -eq '.') {
            $State.Position++
            $name = Read-BylawArmIdentifier -State $State
            $node = [pscustomobject]@{ Kind = 'Member'; Target = $node; Name = $name }
        }
        elseif ($next -eq '[') {
            $State.Position++
            $index = Read-BylawArmExpression -State $State
            Skip-BylawArmSpace -State $State
            if ($State.Position -ge $State.Text.Length -or $State.Text[$State.Position] -ne ']') {
                throw [System.FormatException]::new('Expected ].')
            }
            $State.Position++
            $node = [pscustomobject]@{ Kind = 'Index'; Target = $node; Index = $index }
        }
        else {
            break
        }
    }
    $node
}

function Read-BylawArmIdentifier {
    param([Parameter(Mandatory)] [pscustomobject] $State)

    Skip-BylawArmSpace -State $State
    $start = $State.Position
    while ($State.Position -lt $State.Text.Length -and ([char]::IsLetterOrDigit($State.Text[$State.Position]) -or $State.Text[$State.Position] -eq '_')) {
        $State.Position++
    }
    if ($State.Position -eq $start) {
        throw [System.FormatException]::new('Expected a name.')
    }
    $State.Text.Substring($start, $State.Position - $start)
}

function Read-BylawArmPrimary {
    param([Parameter(Mandatory)] [pscustomobject] $State)

    Skip-BylawArmSpace -State $State
    if ($State.Position -ge $State.Text.Length) {
        throw [System.FormatException]::new('Unexpected end.')
    }
    $first = $State.Text[$State.Position]
    if ($first -eq "'") {
        # A string; '' is a quote inside it.
        $builder = [System.Text.StringBuilder]::new()
        $State.Position++
        while ($true) {
            if ($State.Position -ge $State.Text.Length) {
                throw [System.FormatException]::new('Unterminated string.')
            }
            $char = $State.Text[$State.Position]
            if ($char -eq "'") {
                if ($State.Position + 1 -lt $State.Text.Length -and $State.Text[$State.Position + 1] -eq "'") {
                    $null = $builder.Append("'")
                    $State.Position += 2
                    continue
                }
                $State.Position++
                break
            }
            $null = $builder.Append($char)
            $State.Position++
        }
        return [pscustomobject]@{ Kind = 'String'; Value = $builder.ToString() }
    }
    if ([char]::IsDigit($first) -or $first -eq '-') {
        $start = $State.Position
        $State.Position++
        while ($State.Position -lt $State.Text.Length -and ([char]::IsDigit($State.Text[$State.Position]) -or $State.Text[$State.Position] -eq '.')) {
            $State.Position++
        }
        return [pscustomobject]@{ Kind = 'Number'; Value = $State.Text.Substring($start, $State.Position - $start) }
    }
    $name = Read-BylawArmIdentifier -State $State
    Skip-BylawArmSpace -State $State
    if ($State.Position -lt $State.Text.Length -and $State.Text[$State.Position] -eq '(') {
        $State.Position++
        $arguments = [System.Collections.Generic.List[object]]::new()
        Skip-BylawArmSpace -State $State
        if ($State.Position -lt $State.Text.Length -and $State.Text[$State.Position] -eq ')') {
            $State.Position++
        }
        else {
            while ($true) {
                $arguments.Add((Read-BylawArmExpression -State $State))
                Skip-BylawArmSpace -State $State
                if ($State.Position -ge $State.Text.Length) {
                    throw [System.FormatException]::new('Unterminated call.')
                }
                $separator = $State.Text[$State.Position]
                $State.Position++
                if ($separator -eq ')') {
                    break
                }
                if ($separator -ne ',') {
                    throw [System.FormatException]::new('Expected , or ).')
                }
            }
        }
        return [pscustomobject]@{ Kind = 'Call'; Name = $name; Arguments = $arguments.ToArray() }
    }
    if ($name -in 'true', 'false', 'null') {
        return [pscustomobject]@{ Kind = 'Literal'; Value = $name }
    }
    throw [System.FormatException]::new("Unexpected name '$name'.")
}

function Get-BylawArmNode {
    # Every node in a tree, depth first, each as @{ Node; Ancestors }, the ancestors from the root.
    param([Parameter(Mandatory)] [pscustomobject] $Node, [object[]] $Ancestors = @())

    [pscustomobject]@{ Node = $Node; Ancestors = $Ancestors }
    $children = switch ($Node.Kind) {
        'Call' { $Node.Arguments }
        'Member' { , $Node.Target }
        'Index' { $Node.Target, $Node.Index }
        default { @() }
    }
    foreach ($child in @($children)) {
        if ($null -ne $child) {
            Get-BylawArmNode -Node $child -Ancestors (@($Ancestors) + $Node)
        }
    }
}

function Test-BylawArmCall {
    # Whether a node is a call to one of the functions named, ignoring case.
    param([AllowNull()] [object] $Node, [Parameter(Mandatory)] [string[]] $Name)
    $null -ne $Node -and $Node.Kind -eq 'Call' -and $Name -contains $Node.Name
}
