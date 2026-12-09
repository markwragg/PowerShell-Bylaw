# Suppressing a diagnostic someone has accepted (ADR-0054): a comment in a .bylaw.ps1 file,
#
#   # bylaw-suppress BYL3041: denies every public IP address, by design
#
# at the end of the line a diagnostic points to, or on its own line directly above it; or a code in
# bylaw.json's "suppress", with its reason, for the whole project. Only warnings and Information are
# suppressed: an error never is.
#
#   BYL5050  a bylaw-suppress comment without a reason, with a code that isn't a Bylaw code, or with
#            nothing after it to apply to (warning)
#   BYL5051  a bylaw-suppress comment that suppressed nothing (Information)
#   BYL5052  a suppression that names an error, which can't be suppressed (warning)
#   BYL5053  a code in bylaw.json's "suppress" that is retired (Information)

$script:BylawSuppressPattern = '(?i)^#\s*bylaw-suppress\b(?<rest>.*)$'

# Codes that are no longer reported, and when and why, as docs/diagnostics records them. A code is
# never reused, so a suppression that names one can say it's retired.
$script:BylawRetiredDiagnostics = @{
    'BYL3077' = 'retired on 2026-12-02, when DenyAction''s effect parameter was allowed AuditAction (ADR-0017)'
    'BYL3116' = 'retired on 2026-12-01, when a fixed patch in PolicyDefinition -Version became part of BYL1053 (ADR-0033)'
    'BYL3161' = 'retired on 2026-12-03, when any policy could name several resource types (ADR-0055)'
}

function Get-BylawSuppressionComment {
    # The bylaw-suppress comments in a file, as @{ File; Line; Target; Codes; Reason; Problem }.
    # Target is the line it applies to, or 0. Problem says why it applies to nothing, or is $null.
    [OutputType([pscustomobject])]
    param([Parameter(Mandatory)] [string] $File)

    $tokens = $null
    $errors = $null
    $null = [System.Management.Automation.Language.Parser]::ParseFile($File, [ref] $tokens, [ref] $errors)
    if ($null -eq $tokens) {
        return
    }
    $skip = [System.Management.Automation.Language.TokenKind[]] @('Comment', 'NewLine', 'LineContinuation', 'EndOfInput')
    for ($index = 0; $index -lt $tokens.Count; $index++) {
        $token = $tokens[$index]
        if ($token.Kind -ne [System.Management.Automation.Language.TokenKind]::Comment -or $token.Text -notmatch $script:BylawSuppressPattern) {
            continue
        }
        $rest = $Matches['rest']
        $line = $token.Extent.StartLineNumber
        # At the end of a line, it applies to that line; on its own line, to the next line of code.
        $before = $index -gt 0 -and $tokens[$index - 1].Extent.EndLineNumber -eq $line -and $tokens[$index - 1].Kind -notin $skip
        $target = 0
        if ($before) {
            $target = $line
        }
        else {
            for ($next = $index + 1; $next -lt $tokens.Count; $next++) {
                if ($tokens[$next].Kind -notin $skip) {
                    $target = $tokens[$next].Extent.StartLineNumber
                    break
                }
            }
        }

        $problem = $null
        $codes = @()
        $reason = ''
        if ($rest -notmatch '^\s+(?<codes>[^:]+?)\s*:\s*(?<reason>.*?)\s*$' -or -not $Matches['reason']) {
            $problem = 'needs the codes, a colon, then the reason, as in # bylaw-suppress BYL3041: denies every public IP address'
        }
        else {
            $reason = $Matches['reason']
            $codes = @($Matches['codes'] -split '\s*,\s*' | Where-Object { $_ } | ForEach-Object { $_.ToUpperInvariant() })
            $bad = @($codes | Where-Object { $_ -notmatch '^BYL\d{4}$' })
            if ($bad.Count -gt 0) {
                $problem = "names $(($bad | ForEach-Object { "'$_'" }) -join ', '), which isn't a Bylaw diagnostic code, such as BYL3041"
            }
            elseif ($target -eq 0) {
                $problem = 'has nothing after it to apply to'
            }
        }
        [pscustomobject]@{ File = $File; Line = $line; Target = $target; Codes = $codes; Reason = $reason; Problem = $problem }
    }
}

function Invoke-BylawSuppression {
    # Splits a build's diagnostics into those it reports and those suppressed. Returns
    # @{ Suppressed = @(@{ Diagnostic; Reason }); Added = the diagnostics about the suppressions }.
    # -Report adds BYL5051 for a comment that suppressed nothing: only for a build with no errors,
    # where every file compiled.
    param(
        [Parameter(Mandatory)] [AllowEmptyCollection()] [object[]] $Diagnostics,
        [AllowEmptyCollection()] [object[]] $Comments = @(),
        # bylaw.json's "suppress": code -> reason.
        [System.Collections.IDictionary] $Project = @{},
        # The bylaw.json file, for BYL5053.
        [string] $ProjectPath,
        [switch] $Report
    )

    $comparer = [System.StringComparer]::OrdinalIgnoreCase
    $byPlace = [System.Collections.Generic.Dictionary[string, System.Collections.Generic.List[object]]]::new($comparer)
    $added = [System.Collections.Generic.List[object]]::new()
    foreach ($comment in $Comments) {
        $location = [BylawSourceLocation]::new($comment.File, $comment.Line, 0, $null)
        if ($comment.Problem) {
            $added.Add([BylawDiagnostic]::new([BylawSeverity]::Warning, 'BYL5050', "This bylaw-suppress comment suppresses nothing: it $($comment.Problem).", $location))
            continue
        }
        $key = "$($comment.File)|$($comment.Target)"
        if (-not $byPlace.ContainsKey($key)) {
            $byPlace[$key] = [System.Collections.Generic.List[object]]::new()
        }
        $byPlace[$key].Add($comment)
    }

    # A retired code suppresses nothing: say so, as Information, so an upgrade fails no build.
    foreach ($code in @($Project.PSBase.Keys | Sort-Object)) {
        if ($script:BylawRetiredDiagnostics.ContainsKey([string] $code)) {
            $location = if ($ProjectPath) { [BylawSourceLocation]::new($ProjectPath, 0, 0, $null) } else { $null }
            $added.Add([BylawDiagnostic]::new([BylawSeverity]::Information, 'BYL5053', "suppress in bylaw.json names $code, which was $($script:BylawRetiredDiagnostics[[string] $code]), so it is never reported. Remove it from suppress.", $location))
        }
    }

    $used = [System.Collections.Generic.HashSet[object]]::new()
    $warnedError = [System.Collections.Generic.HashSet[string]]::new($comparer)
    $suppressed = [System.Collections.Generic.List[object]]::new()
    foreach ($diagnostic in $Diagnostics) {
        $file = if ($diagnostic.Location) { $diagnostic.Location.File } else { $null }
        $line = if ($diagnostic.Location) { $diagnostic.Location.Line } else { 0 }
        $comment = $null
        if ($file -and $byPlace.ContainsKey("$file|$line")) {
            $comment = $byPlace["$file|$line"] | Where-Object { $_.Codes -contains $diagnostic.Code } | Select-Object -First 1
        }
        $projectReason = if ($Project.Contains($diagnostic.Code)) { [string] $Project[$diagnostic.Code] } else { $null }
        if ($null -eq $comment -and -not $projectReason) {
            continue
        }
        if ($diagnostic.Severity -eq [BylawSeverity]::Error) {
            # An error is something Azure rejects or Bylaw can't compile: it is always reported.
            if ($comment) {
                $null = $used.Add($comment)
            }
            $where = if ($comment) { "$($comment.File):$($comment.Line)" } else { 'bylaw.json' }
            if ($warnedError.Add("$($diagnostic.Code)|$where")) {
                $location = if ($comment) { [BylawSourceLocation]::new($comment.File, $comment.Line, 0, $null) } else { $diagnostic.Location }
                $added.Add([BylawDiagnostic]::new([BylawSeverity]::Warning, 'BYL5052', "$($diagnostic.Code) is an error, which can't be suppressed: it is something Azure rejects or Bylaw can't compile. Remove it from the suppression.", $location))
            }
            continue
        }
        if ($comment) {
            $null = $used.Add($comment)
            $suppressed.Add([pscustomobject]@{ Diagnostic = $diagnostic; Reason = $comment.Reason })
        }
        else {
            $suppressed.Add([pscustomobject]@{ Diagnostic = $diagnostic; Reason = "$projectReason (bylaw.json)" })
        }
    }

    if ($Report) {
        foreach ($list in $byPlace.PSBase.Values) {
            foreach ($comment in $list) {
                if (-not $used.Contains($comment)) {
                    $location = [BylawSourceLocation]::new($comment.File, $comment.Line, 0, $null)
                    $retired = @($comment.Codes | Where-Object { $script:BylawRetiredDiagnostics.ContainsKey($_) } | ForEach-Object { "$_ was $($script:BylawRetiredDiagnostics[$_])" })
                    $why = if ($retired.Count -gt 0) { " $($retired -join '; '), so it is never reported. Remove it from the comment." } else { ' Remove it if the diagnostic no longer occurs.' }
                    $added.Add([BylawDiagnostic]::new([BylawSeverity]::Information, 'BYL5051', "This bylaw-suppress comment for $($comment.Codes -join ', ') suppressed nothing at line $($comment.Target).$why", $location))
                }
            }
        }
    }
    [pscustomobject]@{ Suppressed = $suppressed.ToArray(); Added = $added.ToArray() }
}
