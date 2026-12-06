# Reads the Loadout and decides what to do with it. Nothing here installs anything or calls winget:
# Install-Loadout.ps1 does that, and these functions are the part that can be tested anywhere.

Set-StrictMode -Version 2

$script:EntryKeys = 'Id', 'Group', 'Scope', 'SelfUpdating', 'ShellPatcher', 'Note'

function Read-Loadout {
    <#
    .SYNOPSIS
        Returns the entries of a Loadout file in file order, or throws saying what is wrong with it.
    #>
    param([Parameter(Mandatory = $true)][string]$Path)

    $data = Import-PowerShellDataFile -LiteralPath $Path
    if (-not $data.ContainsKey('Packages')) { throw "$Path has no Packages list." }

    $seen = @{}
    foreach ($entry in $data.Packages) {
        $id = [string]$entry['Id']
        if (-not $id) { throw "$Path has an entry without an Id." }
        foreach ($key in $entry.Keys) {
            if ($script:EntryKeys -notcontains $key) { throw "${id}: '$key' is not a Loadout key. Known keys: $($script:EntryKeys -join ', ')." }
        }
        if (-not $entry['Group']) { throw "${id}: Group is missing." }
        if ('Machine', 'User' -notcontains $entry['Scope']) { throw "${id}: Scope must be Machine or User." }
        # winget identifiers are not case-sensitive.
        if ($seen.ContainsKey($id.ToLowerInvariant())) { throw "$id is in the Loadout more than once." }
        $seen[$id.ToLowerInvariant()] = $true

        [pscustomobject]@{
            Id           = $id
            Group        = [string]$entry['Group']
            Scope        = [string]$entry['Scope']
            SelfUpdating = [bool]$entry['SelfUpdating']
            ShellPatcher = [bool]$entry['ShellPatcher']
            Note         = [string]$entry['Note']
        }
    }
}

function Get-LoadoutPlan {
    <#
    .SYNOPSIS
        Decides, for every Loadout entry, what a run should do with it on this machine.

    .OUTPUTS
        One object per entry, in Loadout order. Action is Install, Upgrade, Present (nothing to do) or
        Skip (left out on purpose); Reason says why for the last two. Pass is Elevated or User for the
        entries that will be acted on.
    #>
    param(
        [Parameter(Mandatory = $true)][object[]]$Loadout,
        # The machine file's values; only LoadoutGroups and LoadoutSkip are read.
        [hashtable]$Machine = @{},
        # Identifiers of the packages winget reports as installed.
        [string[]]$InstalledId = @(),
        [switch]$Upgrade,
        [switch]$SkipShellPatchers,
        [string[]]$AllowHashMismatch = @()
    )

    $knownGroups = @($Loadout.Group | Sort-Object -Unique)
    $groups = @($Machine['LoadoutGroups'] | Where-Object { $_ })
    foreach ($group in $groups) {
        if ($knownGroups -notcontains $group) { throw "LoadoutGroups names '$group', which is not a Loadout group. Groups: $($knownGroups -join ', ')." }
    }
    $skip = @($Machine['LoadoutSkip'] | Where-Object { $_ })
    foreach ($id in $skip) {
        if ($Loadout.Id -notcontains $id) { throw "LoadoutSkip names '$id', which is not in the Loadout." }
    }
    foreach ($id in $AllowHashMismatch) {
        if ($Loadout.Id -notcontains $id) { throw "-AllowHashMismatch names '$id', which is not in the Loadout." }
    }

    foreach ($entry in $Loadout) {
        $action = 'Install'
        $reason = ''
        if ($groups -and $groups -notcontains $entry.Group) {
            $action = 'Skip'; $reason = "Group $($entry.Group) is not chosen for this machine."
        }
        elseif ($skip -contains $entry.Id) {
            $action = 'Skip'; $reason = 'Skipped in the machine file.'
        }
        elseif ($SkipShellPatchers -and $entry.ShellPatcher) {
            $action = 'Skip'; $reason = 'Shell patcher, left out by -SkipShellPatchers.'
        }
        elseif ($InstalledId -contains $entry.Id) {
            if (-not $Upgrade) { $action = 'Present'; $reason = 'Already present.' }
            elseif ($entry.SelfUpdating) { $action = 'Present'; $reason = 'Already present; it updates itself.' }
            else { $action = 'Upgrade' }
        }

        # winget refuses a hash override in an elevated session, so an overridden package goes in the
        # normal pass and its installer asks for elevation itself.
        $override = $AllowHashMismatch -contains $entry.Id
        $pass = $null
        if ($action -eq 'Install' -or $action -eq 'Upgrade') {
            $pass = if ($entry.Scope -eq 'User' -or $override) { 'User' } else { 'Elevated' }
        }

        [pscustomobject]@{
            Id                = $entry.Id
            Action            = $action
            Pass              = $pass
            Scope             = $entry.Scope
            AllowHashMismatch = [bool]($override -and $pass)
            Reason            = $reason
            Note              = $entry.Note
        }
    }
}

# winget's own error codes (doc/windows/package-manager/winget/returnCodes.md in microsoft/winget-cli).
$script:WinGetError = @{
    HashMismatch            = [int]0x8A150011
    ProhibitsElevation      = [int]0x8A150056
    UpdateNotApplicable     = [int]0x8A15002B
    PackageAlreadyInstalled = [int]0x8A150061
    InstallInProgress       = [int]0x8A150102
    RebootToFinish          = [int]0x8A150109
    RebootBeforeInstall     = [int]0x8A15010A
    AnotherVersionInstalled = [int]0x8A15010D
}

function Get-LoadoutOutcome {
    <#
    .SYNOPSIS
        Turns what the WinGet module reported for one package into the outcome a run reports.

    .OUTPUTS
        Outcome is Installed, Upgraded, Present or Failed. Transient marks a failure worth one more try.
    #>
    param(
        # What was attempted: Install or Upgrade.
        [Parameter(Mandatory = $true)][string]$Action,
        # Status, HResult, InstallerErrorCode, RebootRequired and Message from the module, plus TimedOut.
        [Parameter(Mandatory = $true)]$Result
    )

    $outcome = @{ Outcome = 'Failed'; NeedsRestart = [bool]$Result.RebootRequired; HashMismatch = $false; Transient = $false; Reason = '' }
    $done = if ($Action -eq 'Upgrade') { 'Upgraded' } else { 'Installed' }
    $code = [int]$Result.HResult
    $e = $script:WinGetError

    if ($Result.TimedOut) {
        $outcome.Reason = 'Ran out of time and was abandoned. Its installer may still be running.'
    }
    elseif ($Result.Status -eq 'Ok') {
        $outcome.Outcome = $done
    }
    elseif ($code -eq $e.RebootToFinish) {
        $outcome.Outcome = $done
        $outcome.NeedsRestart = $true
    }
    elseif ($code -eq $e.PackageAlreadyInstalled -or $code -eq $e.AnotherVersionInstalled) {
        $outcome.Outcome = 'Present'
        $outcome.Reason = 'Already present.'
    }
    elseif ($code -eq $e.UpdateNotApplicable -or $Result.Status -eq 'NoApplicableUpgrade') {
        $outcome.Outcome = 'Present'
        $outcome.Reason = 'Already up to date.'
    }
    elseif ($code -eq $e.RebootBeforeInstall) {
        $outcome.NeedsRestart = $true
        $outcome.Reason = 'The machine has to restart before this can install. Restart, then run again.'
    }
    elseif ($code -eq $e.HashMismatch) {
        $outcome.HashMismatch = $true
        $outcome.Reason = 'The downloaded installer is not the file winget''s manifest describes (hash mismatch).'
    }
    elseif ($code -eq $e.ProhibitsElevation) {
        $outcome.Reason = 'Its installer refuses to run elevated. Its Scope in the Loadout should be User.'
    }
    else {
        $outcome.Transient = ($code -eq $e.InstallInProgress) -or ('DownloadError', 'InternetError', 'CatalogError' -contains $Result.Status)
        $parts = @()
        if ($Result.Message) { $parts += [string]$Result.Message }
        $parts += '{0} (0x{1:X8})' -f $Result.Status, $code
        if ($Result.InstallerErrorCode) { $parts += "installer exit code $($Result.InstallerErrorCode)" }
        $outcome.Reason = $parts -join '; '
    }
    [pscustomobject]$outcome
}

function Get-HashMismatchDetail {
    <#
    .SYNOPSIS
        Finds, in the lines of winget's log for one package, the hash its manifest expects, the hash of
        what was downloaded, and where the download was left.
    #>
    param([string[]]$LogLine = @())

    $detail = @{ ExpectedHash = ''; ActualHash = ''; DownloadPath = '' }
    foreach ($line in $LogLine) {
        if ($line -match 'SHA256 in manifest \[([0-9A-Fa-f]+)\] does not match download \[([0-9A-Fa-f]+)\]') {
            $detail.ExpectedHash = $Matches[1].ToUpperInvariant()
            $detail.ActualHash = $Matches[2].ToUpperInvariant()
        }
        elseif ($line -match 'Generated temp download path: (.+)$') {
            $detail.DownloadPath = $Matches[1].Trim()
        }
    }
    [pscustomobject]$detail
}

function Get-InstallerUrl {
    <#
    .SYNOPSIS
        Finds the installer's address in the output of "winget show". The labels are translated, so it
        goes by position: winget prints the address on the line above the installer's hash.
    #>
    param([string[]]$ShowOutput = @(), [Parameter(Mandatory = $true)][string]$ExpectedHash)

    for ($i = 1; $i -lt $ShowOutput.Count; $i++) {
        if ($ShowOutput[$i] -match [regex]::Escape($ExpectedHash) -and $ShowOutput[$i - 1] -match '(https?://\S+)') {
            return $Matches[1]
        }
    }
}

Export-ModuleMember -Function Read-Loadout, Get-LoadoutPlan, Get-LoadoutOutcome, Get-HashMismatchDetail, Get-InstallerUrl
