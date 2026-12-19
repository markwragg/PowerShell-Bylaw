# The steps Build-Bylaw and Test-Bylaw share (ADR-0061), so the two always make the same checks:
# the build's input, then compiling every file, the checks across the build, and suppressions.
# Each step returns what it found; the caller decides whether to report, throw or return it.

# The diagnostics -Partial leaves out (ADR-0061): checks across the build whose finding rests on
# something being absent from it, which a build of some of a project's files can't know. Every
# code the checks across the build can report is listed, true when -Partial leaves it out, and a
# test fails when one isn't, so a new check has to say.
$script:BylawBuildWideDiagnostics = @{
    # Initiative members against the build's policies (ADR-0034, ADR-0058).
    BYL3120 = $true   # a member by name that isn't in the build
    BYL3121 = $false
    BYL3122 = $false
    BYL3123 = $false
    BYL3124 = $false
    BYL3125 = $false
    BYL3126 = $false
    BYL3127 = $false
    BYL3128 = $false
    BYL3129 = $false
    BYL3131 = $false
    BYL3132 = $false
    BYL3133 = $false
    BYL3134 = $false
    # Resource checks across the build (ADR-0053).
    BYL3145 = $true   # security rules checked one way, with no policy in the build checking the other
    BYL3146 = $true   # an App Service setting checked one way, with no policy in the build checking the other
    # Names unique across the build (ADR-0013): a clash among the files given is a clash anyway.
    BYL5020 = $false
}

function ConvertTo-BylawDiagnosticRecord {
    # Test-Bylaw's object for a diagnostic (ADR-0061): flat, so ConvertTo-Json and CI annotations
    # need no knowledge of Bylaw's classes. It prints as the line the console shows for it, and as a
    # table of its severity, code, line and message.
    [OutputType('Bylaw.Diagnostic')]
    param(
        [Parameter(Mandatory)] [BylawDiagnostic] $Diagnostic,
        # The reason a suppression gives, for a suppressed diagnostic (ADR-0054).
        [string] $SuppressionReason
    )

    $location = $Diagnostic.Location
    $record = [pscustomobject]@{
        PSTypeName        = 'Bylaw.Diagnostic'
        Severity          = $Diagnostic.Severity.ToString()
        Code              = $Diagnostic.Code
        Message           = $Diagnostic.Message
        File              = if ($location -and $location.File) { $location.File } else { '' }
        Line              = if ($location) { $location.Line } else { 0 }
        Column            = if ($location) { $location.Column } else { 0 }
        Keyword           = if ($location -and $location.Keyword) { $location.Keyword } else { '' }
        HelpUri           = $Diagnostic.HelpUri
        Suppressed        = [bool] $SuppressionReason
        SuppressionReason = if ($SuppressionReason) { $SuppressionReason } else { '' }
    }
    $text = $Diagnostic.ToString()
    $record | Add-Member -MemberType ScriptMethod -Name ToString -Value { $text }.GetNewClosure() -Force
    $display = [System.Management.Automation.PSPropertySet]::new('DefaultDisplayPropertySet', [string[]] @('Severity', 'Code', 'Line', 'Message'))
    $record | Add-Member -MemberType MemberSet -Name PSStandardMembers -Value ([System.Management.Automation.PSMemberInfo[]] @($display)) -Force
    $record
}

function Resolve-BylawBuildSource {
    # Step 1: the files to build (ADR-0013), the settings (ADR-0012) and the format (ADR-0011).
    # Diagnostics, when there are any, stop the build before anything is compiled.
    param(
        [Parameter(Mandatory)] [AllowEmptyCollection()] [string[]] $Path,
        [string] $SettingsPath,
        [string] $Format,
        # Where to look for bylaw.json when Path finds no .bylaw.ps1 files, such as the folder of
        # the JSON Test-Bylaw checks (ADR-0067). Without it, finding no files ends here.
        [string] $SettingsStart
    )

    $discovery = if ($Path.Count -gt 0) { Find-BylawSourceFile -Path $Path } else { @{ Files = @(); Diagnostics = @() } }
    if ($discovery.Diagnostics.Count -gt 0) {
        return [pscustomobject]@{ Diagnostics = @($discovery.Diagnostics); Sources = @(); Settings = $null; Emitter = $null }
    }
    $sources = @($discovery.Files)
    if ($sources.Count -eq 0 -and -not $SettingsStart) {
        return [pscustomobject]@{ Diagnostics = @(); Sources = @(); Settings = $null; Emitter = $null }
    }
    $start = if ($sources.Count -gt 0) { $sources[0].Root } else { $SettingsStart }
    $settingsFile = if ($SettingsPath) { $SettingsPath } else { Find-BylawSettingsFile -StartPath $start }
    $settingsResult = Read-BylawSettingsFile -Path $settingsFile
    if ($settingsResult.Diagnostics.Count -gt 0) {
        return [pscustomobject]@{ Diagnostics = @($settingsResult.Diagnostics); Sources = $sources; Settings = $null; Emitter = $null }
    }
    $settings = $settingsResult.Settings
    if ($settings.Path) {
        Write-Verbose "Settings: $($settings.Path) (language version $($settings.LanguageVersion))"
    }
    # -Format, then format in bylaw.json, then plain JSON.
    $formatName = if ($Format) { $Format } elseif ($settings.Format) { $settings.Format } else { 'PlainJson' }
    Write-Verbose "Format: $formatName"
    [pscustomobject]@{ Diagnostics = @(); Sources = $sources; Settings = $settings; Emitter = (Get-BylawEmitter -Format $formatName) }
}

function Resolve-BylawBuildData {
    # Step 2: what the whole build reads once: the alias snapshot (ADR-0008), the role map
    # (ADR-0022) and the definition scope (ADR-0035). A snapshot or role map that can't be read
    # stops the command, as any unreadable input does; a -DefinitionScope Azure wouldn't accept is
    # a diagnostic, BYL5006.
    param(
        [Parameter(Mandatory)] [System.Management.Automation.PSCmdlet] $Cmdlet,
        [Parameter(Mandatory)] [object] $Settings,
        [string] $AliasCachePath,
        [string] $RoleCachePath,
        [string] $DefinitionScope,
        [bool] $HasDefinitionScope
    )

    try {
        $snapshotPath = Resolve-BylawAliasSnapshotPath -AliasCachePath $AliasCachePath -SettingsAliasCache $Settings.AliasCache
        $snapshotData = Read-BylawAliasSnapshotData -Path $snapshotPath
    }
    catch {
        $Cmdlet.ThrowTerminatingError((New-BylawErrorRecord -Message $_.Exception.Message -Id 'BylawAliasSnapshot' -Category ObjectNotFound))
    }
    Write-Verbose "Alias snapshot: $($snapshotData.Description)"
    try {
        $roleMapPath = Resolve-BylawRoleMapPath -RoleCachePath $RoleCachePath -SettingsRoleCache $Settings.RoleCache
        $roleData = Read-BylawRoleMapData -Path $roleMapPath
    }
    catch {
        $Cmdlet.ThrowTerminatingError((New-BylawErrorRecord -Message $_.Exception.Message -Id 'BylawRoleMap' -Category ObjectNotFound))
    }
    Write-Verbose "Role map: $($roleData.Path)"

    # The scope for plain JSON initiatives' member IDs: -DefinitionScope, then bylaw.json.
    $scope = $Settings.DefinitionScope
    $scopeDiagnostic = $null
    if ($HasDefinitionScope) {
        $problem = Get-BylawDefinitionScopeProblem -Scope $DefinitionScope
        if ($problem) {
            $scopeDiagnostic = [BylawDiagnostic]::new([BylawSeverity]::Error, 'BYL5006', "-DefinitionScope $problem", $null)
        }
        $scope = $DefinitionScope
    }
    [pscustomobject]@{ SnapshotData = $snapshotData; RoleData = $roleData; DefinitionScope = $scope; ScopeDiagnostic = $scopeDiagnostic }
}

function Invoke-BylawBuildCheck {
    # Step 3: compile every file, each in its own runspace (ADR-0014); the checks across the
    # build; and suppressions (ADR-0054). Returns the compiled policies, every diagnostic, and which
    # of them a suppression hid.
    param(
        [Parameter(Mandatory)] [object[]] $Sources,
        [Parameter(Mandatory)] [object] $Settings,
        [Parameter(Mandatory)] [object] $Emitter,
        [Parameter(Mandatory)] [object] $Data,
        [bool] $AllowUnknownAlias,
        [int] $ThrottleLimit,
        [bool] $Restricted,
        # Diagnostics found before compiling, such as Test-Bylaw's from converting JSON (ADR-0067):
        # reported, and suppressed, with the compiler's.
        [object[]] $Found = @()
    )

    $throttle = if ($ThrottleLimit -gt 0) { $ThrottleLimit } else { Get-BylawDefaultThrottleLimit }
    $throttle = [Math]::Min($throttle, $Sources.Count)
    # A large build compiles in worker processes, unless -ThrottleLimit says how many files this
    # process compiles at once (ADR-0066).
    $workers = if ($ThrottleLimit -gt 0) { $null } else { Get-BylawWorkerPlan -FileCount $Sources.Count }
    # Restricted mode, from -Restricted or bylaw.json; neither can turn the other off (ADR-0047).
    $isRestricted = $Restricted -or $Settings.Restricted
    if ($isRestricted) {
        Write-Verbose 'Restricted mode: files may use only Bylaw''s keywords and literals'
    }
    $compile = Invoke-BylawBuildCompile -Sources $Sources -SnapshotData $Data.SnapshotData -RoleData $Data.RoleData -AllowUnknownAlias $AllowUnknownAlias -Format $Emitter.Name -DefinitionScope $Data.DefinitionScope -ThrottleLimit $throttle -Workers $workers -Restricted $isRestricted -SettingsPath $Settings.Path -Provenance $Settings.Provenance
    $compiled = $compile.Compiled
    $diagnostics = $compile.Diagnostics

    # The checks across the build: unique names, then, when every file compiled cleanly,
    # initiative members and resource checks against the build's policies. A JSON file that failed
    # to convert (Found) doesn't stop them: it isn't in the build, and it is reported on its own, so
    # one stray JSON file in a folder Test-Bylaw -IncludeJson searched doesn't hide the other
    # files' problems.
    foreach ($diagnostic in Test-BylawBuildNameSet -Compiled @($compiled)) {
        $diagnostics.Add($diagnostic)
    }
    if (@($diagnostics | Where-Object Severity -EQ ([BylawSeverity]::Error)).Count -eq 0) {
        foreach ($diagnostic in Test-BylawBuildPolicySet -Compiled @($compiled)) {
            $diagnostics.Add($diagnostic)
        }
    }

    # Suppressions: bylaw-suppress comments in the files, and bylaw.json's suppress. A comment that
    # suppressed nothing is reported only when every file compiled cleanly.
    $comments = @(foreach ($source in $Sources) { Get-BylawSuppressionComment -File $source.File })
    $clean = @($diagnostics | Where-Object Severity -EQ ([BylawSeverity]::Error)).Count -eq 0
    foreach ($diagnostic in $Found) {
        $diagnostics.Add($diagnostic)
    }
    $suppression = Invoke-BylawSuppression -Diagnostics $diagnostics.ToArray() -Comments $comments -Project $Settings.Suppress -ProjectPath $Settings.Path -Report:$clean
    $suppressedSet = [System.Collections.Generic.HashSet[object]]::new([System.Collections.Generic.ReferenceEqualityComparer]::Instance)
    foreach ($item in $suppression.Suppressed) {
        $null = $suppressedSet.Add($item.Diagnostic)
    }
    foreach ($diagnostic in $suppression.Added) {
        $diagnostics.Add($diagnostic)
    }
    [pscustomobject]@{
        Compiled      = $compiled
        Diagnostics   = $diagnostics
        Suppression   = $suppression
        SuppressedSet = $suppressedSet
        Reported      = @($diagnostics | Where-Object { -not $suppressedSet.Contains($_) })
    }
}

function Write-BylawBuildReport {
    # Step 4, for a build that reports to the console: Build-Bylaw, and a direct run of a file
    # (ADR-0062). Shows the warnings and Information that remain as blocks, then the errors, and
    # returns Errors, Warnings and Information. With -WarningsAsErrors, each warning is shown once,
    # as an error, and is among the errors (ADR-0054). The caller throws when there are errors.
    param(
        [Parameter(Mandatory)] [AllowEmptyCollection()] [object[]] $Reported,
        [bool] $WarningsAsErrors
    )

    $warnings = @($Reported | Where-Object Severity -EQ ([BylawSeverity]::Warning))
    $errors = @($Reported | Where-Object Severity -EQ ([BylawSeverity]::Error))
    if ($WarningsAsErrors -and $warnings.Count -gt 0) {
        $errors = @($errors) + @($warnings | ForEach-Object { [BylawDiagnostic]::new([BylawSeverity]::Error, $_.Code, "$($_.Message) This is a warning, which fails the build with -WarningsAsErrors.", $_.Location) })
    }
    else {
        Write-BylawDiagnosticBlock -Diagnostics $warnings
    }
    # Hidden unless asked for, with -InformationAction Continue (ADR-0053).
    $information = @($Reported | Where-Object Severity -EQ ([BylawSeverity]::Information))
    Write-BylawDiagnosticBlock -Diagnostics $information
    if ($errors.Count -gt 0) {
        Write-BylawDiagnosticBlock -Diagnostics $errors
    }
    [pscustomobject]@{ Errors = $errors; Warnings = $warnings; Information = $information }
}
