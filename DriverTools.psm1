# Reads the Driver set's part of the machine file, checks a Driver set before it goes on the media, and
# decides what pnputil's answers mean. Nothing here installs or copies anything: New-InstallMedia.ps1 and
# Install-Drivers.ps1 do that, and these functions are the part that can be tested anywhere.

Set-StrictMode -Version 2

# pnputil's exit codes for "/add-driver <inf> /install". They are Windows error codes.
$script:RestartRequired = 3010
# ERROR_NO_MORE_ITEMS: the package was added, and no device was given it.
$script:NoDeviceUpdated = 259

function Read-DriverSetting {
    <#
    .SYNOPSIS
        Returns the folder the machine file names as its Driver set, or nothing when it names none.
        A relative path is taken from the folder the machine file is in. Does not look at the folder.
    #>
    param(
        [hashtable]$Machine = @{},
        [string]$MachineFolder = (Get-Location).Path
    )

    if (-not $Machine.ContainsKey('Drivers')) { return }
    $value = $Machine['Drivers']
    if (($value -isnot [string]) -or -not $value.Trim()) {
        throw 'Drivers in the machine file must be the path of one folder. Leave it out for a machine with no Driver set.'
    }
    $value = $value.Trim()
    # Windows PowerShell throws on a character no path may hold; say which value it was.
    try {
        if (-not [System.IO.Path]::IsPathRooted($value)) { $value = Join-Path $MachineFolder $value }
        [System.IO.Path]::GetFullPath($value)
    }
    catch {
        throw "Drivers in the machine file must be the path of one folder, and '$value' is not a path: $($_.Exception.Message)"
    }
}

function Get-DriverSetInf {
    <#
    .SYNOPSIS
        Returns the driver packages (.inf files) in a folder and below it, in a steady order.
    #>
    param([Parameter(Mandatory = $true)][string]$Path)

    # A disc's autorun.inf is not a driver package.
    @(Get-ChildItem -LiteralPath $Path -Recurse -File | Where-Object { ($_.Extension -eq '.inf') -and ($_.Name -ne 'autorun.inf') } | Sort-Object FullName)
}

function Test-DriverSet {
    <#
    .SYNOPSIS
        Checks a folder is a Driver set that can go on the media. Throws saying what is wrong with it.

    .OUTPUTS
        Path, InfCount, Size (bytes, of everything in the folder) and InstallerOnly: the folders directly
        inside it that hold an installer and no driver package, which will do nothing on the new machine.
    #>
    param([Parameter(Mandatory = $true)][string]$Path)

    if (-not (Test-Path -LiteralPath $Path -PathType Container)) {
        throw "Cannot find the Driver set at $Path. Drivers in the machine file must be a folder of driver packages."
    }
    $inf = @(Get-DriverSetInf -Path $Path)
    if (-not $inf) {
        throw "The Driver set at $Path holds no driver package (.inf). Windows can only be given drivers in that form: extract them from the vendor's installer."
    }

    $installerOnly = @(Get-ChildItem -LiteralPath $Path -Directory | Sort-Object Name | Where-Object {
            (Get-ChildItem -LiteralPath $_.FullName -Recurse -File | Where-Object { '.exe', '.msi' -contains $_.Extension }) -and
            -not (Get-DriverSetInf -Path $_.FullName)
        } | ForEach-Object { $_.Name })

    $size = (Get-ChildItem -LiteralPath $Path -Recurse -File | Measure-Object -Property Length -Sum).Sum
    [pscustomobject]@{
        Path          = (Resolve-Path -LiteralPath $Path).ProviderPath
        InfCount      = $inf.Count
        Size          = [long]$size
        InstallerOnly = $installerOnly
    }
}

function Get-DriverOutcome {
    <#
    .SYNOPSIS
        Turns pnputil's exit code for one driver package into the outcome a run reports.

    .OUTPUTS
        Outcome (Installed, NotNeeded or Failed), NeedsRestart and Reason.
    #>
    param([Parameter(Mandatory = $true)][int]$ExitCode)

    $outcome = [pscustomobject]@{ Outcome = 'Failed'; NeedsRestart = $false; Reason = '' }
    if ($ExitCode -eq 0) {
        $outcome.Outcome = 'Installed'
        $outcome.Reason = 'Windows is using it.'
    }
    elseif ($ExitCode -eq $script:RestartRequired) {
        $outcome.Outcome = 'Installed'
        $outcome.NeedsRestart = $true
        $outcome.Reason = 'Windows will use it after a restart.'
    }
    elseif ($ExitCode -eq $script:NoDeviceUpdated) {
        $outcome.Outcome = 'NotNeeded'
        $outcome.Reason = 'Windows has it, and no device here took it: none matches, or each already has a better driver.'
    }
    else {
        $outcome.Reason = 'pnputil exit code 0x{0:X8}. Its own message is above and in the log.' -f $ExitCode
    }
    $outcome
}

Export-ModuleMember -Function Read-DriverSetting, Get-DriverSetInf, Test-DriverSet, Get-DriverOutcome
