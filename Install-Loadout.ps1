<#
.SYNOPSIS
    Installs the Loadout (Loadout.psd1) with winget. Safe to run any number of times.

.DESCRIPTION
    Start it from a normal PowerShell window, not an elevated one. It then needs no attention:

      1. checks the network, fetches Microsoft's WinGet module from the PowerShell Gallery, and installs
         or repairs winget itself if it has to;
      2. works out what is missing (nothing is ever uninstalled);
      3. installs machine-scope packages in an elevated pass, behind one elevation prompt;
      4. installs user-scope packages in this window;
      5. prints what happened to every package and the steps left to the owner.

    One package failing never stops the others. The exit code is 1 if anything failed.
    Why this is not a "winget configure" file: docs/adr/0004.

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .\Install-Loadout.ps1

.EXAMPLE
    .\Install-Loadout.ps1 -WhatIf

    Prints the plan and changes nothing.

.EXAMPLE
    .\Install-Loadout.ps1 -AllowHashMismatch GPSoftware.DirectoryOpus

    Installs that one package although its download does not match winget's manifest. Do this only
    after reading what an earlier run reported about the download.
#>
[CmdletBinding(SupportsShouldProcess = $true)]
param (
    # The Loadout. Loadout.psd1 beside this script when left out.
    [string]$LoadoutPath,

    # Per-machine values; only LoadoutGroups and LoadoutSkip are used here. Optional: without it, every group installs.
    # machine.psd1 beside this script when left out.
    [string]$MachineFile,

    # Also upgrade Loadout packages that are already present, except those that update themselves.
    [switch]$Upgrade,

    # Leave out the Shell patchers, for example while a Windows feature update is being sorted out.
    [switch]$SkipShellPatchers,

    # Packages to install even though the download does not match winget's manifest.
    [string[]]$AllowHashMismatch = @(),

    # How long one package may take before it is abandoned.
    [int]$TimeoutMinutes = 15,

    # The three below are how this script starts its own elevated pass. Not for use by hand.
    [Parameter(DontShow = $true)][string]$ElevatedPlanFile,
    [Parameter(DontShow = $true)][string]$ElevatedResultFile,
    [Parameter(DontShow = $true)][ValidateSet("", "Enable", "Disable")][string]$HashOverrideSetting = ""
)

$ErrorActionPreference = "Stop"
# Not parameter defaults: Windows PowerShell leaves $PSScriptRoot empty there when a script is started with -File.
If (-Not($LoadoutPath)) { $LoadoutPath = Join-Path $PSScriptRoot "Loadout.psd1" }
If (-Not($MachineFile)) { $MachineFile = Join-Path $PSScriptRoot "machine.psd1" }
Import-Module (Join-Path $PSScriptRoot "LoadoutTools.psm1") -Force

$WinGetModule = "Microsoft.WinGet.Client"
# Older clients point at a source address that Microsoft has retired.
$MinimumWinGetVersion = [version]"1.6.3482"
$TempFolder = [System.IO.Path]::GetTempPath()
$LogFile = Join-Path $TempFolder "customize-windows-Loadout.log"
# winget's own log for each package goes here.
$LogFolder = Join-Path $TempFolder "customize-windows-Loadout"
$Timeout = [timespan]::FromMinutes($TimeoutMinutes)

function Test-Elevated {
    $Principal = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
    $Principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Test-HostReachable {
    param([string]$HostName)
    $Client = New-Object System.Net.Sockets.TcpClient
    Try {
        $Client.ConnectAsync($HostName, 443).Wait(5000) -and $Client.Connected
    }
    Catch { $false }
    Finally { $Client.Close() }
}

# Makes winget and its PowerShell module usable, or throws saying what is in the way.
function Initialize-WinGet {
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    $ModuleMissing = -Not(Get-Module -ListAvailable -Name $WinGetModule)
    # The Gallery is only needed the first time, to fetch the module.
    $Hosts = @("cdn.winget.microsoft.com") + @(If ($ModuleMissing) { "www.powershellgallery.com" })
    foreach ($HostName in $Hosts) {
        If (-Not(Test-HostReachable $HostName)) {
            throw "Cannot reach $HostName. Connect this machine to the internet and run again."
        }
    }

    If ($ModuleMissing) {
        Write-Host "Fetching the $WinGetModule module from the PowerShell Gallery..."
        If (-Not(Get-PackageProvider -ListAvailable -Name NuGet -ErrorAction SilentlyContinue | Where-Object { $_.Version -ge [version]"2.8.5.201" })) {
            Install-PackageProvider -Name NuGet -MinimumVersion 2.8.5.201 -Scope CurrentUser -Force | Out-Null
        }
        Install-Module -Name $WinGetModule -Repository PSGallery -Scope CurrentUser -Force
    }
    Import-Module $WinGetModule

    $Usable = $false
    Try {
        Assert-WinGetPackageManager -ErrorAction Stop
        $Usable = ([version]((Get-WinGetVersion) -replace '^v' -replace '-.*$')) -ge $MinimumWinGetVersion
    }
    Catch { $Usable = $false }
    If (-Not($Usable)) {
        Write-Host "Installing or repairing winget..."
        Repair-WinGetPackageManager -Latest -Force -ErrorAction Stop
    }
}

# Identifiers of what winget reports as installed. Empty, with a warning, when that cannot be asked.
function Get-InstalledId {
    Try {
        If (-Not(Get-Module -ListAvailable -Name $WinGetModule)) { throw "the $WinGetModule module is not installed yet" }
        Import-Module $WinGetModule
        @(Get-WinGetPackage -ErrorAction Stop | ForEach-Object { $_.Id })
    }
    Catch {
        Write-Warning "Could not ask winget what is installed ($($_.Exception.Message)), so the plan assumes nothing is."
        @()
    }
}

# What the owner needs to see before overriding a hash mismatch: what was expected, what arrived, and who signed it.
function Get-HashMismatchEvidence {
    param([string]$Id, [string]$PackageLog)

    $Lines = @()
    If (Test-Path -LiteralPath $PackageLog) { $Lines = @(Get-Content -LiteralPath $PackageLog) }
    $Detail = Get-HashMismatchDetail -LogLine $Lines
    If (-Not($Detail.ExpectedHash)) {
        # Fall back to the newest of winget's own logs.
        $Diagnostics = Join-Path $env:LOCALAPPDATA "Packages\Microsoft.DesktopAppInstaller_8wekyb3d8bbwe\LocalState\DiagOutputDir"
        $Newest = Get-ChildItem -LiteralPath $Diagnostics -Filter "*.log" -ErrorAction SilentlyContinue | Sort-Object LastWriteTime | Select-Object -Last 1
        If ($Newest) { $Detail = Get-HashMismatchDetail -LogLine @(Get-Content -LiteralPath $Newest.FullName) }
    }

    $Evidence = [ordered]@{
        Id = $Id; Version = ""; Url = ""; ExpectedHash = $Detail.ExpectedHash; ActualHash = $Detail.ActualHash
        Signature = "The download could not be found to inspect."; Signer = ""; FileVersion = ""; PackageLog = $PackageLog
    }
    Try {
        $Evidence.Version = [string](Find-WinGetPackage -Id $Id -MatchOption EqualsCaseInsensitive -Source winget -ErrorAction Stop | Select-Object -First 1).Version
    }
    Catch { Write-Verbose "No version for ${Id}: $($_.Exception.Message)" }
    If ($Detail.ExpectedHash) {
        # The module does not expose an installer's address, so this one read-only question goes to winget.exe.
        Try {
            $Show = @(& winget.exe show --id $Id --exact --source winget --accept-source-agreements --disable-interactivity 2>$null)
            $Evidence.Url = [string](Get-InstallerUrl -ShowOutput $Show -ExpectedHash $Detail.ExpectedHash)
        }
        Catch { Write-Verbose "No installer address for ${Id}: $($_.Exception.Message)" }
    }
    If ($Detail.DownloadPath -and (Test-Path -LiteralPath $Detail.DownloadPath)) {
        # winget leaves the download without a file extension. Windows reads a signature by file type,
        # so inspect a copy named .exe. The copy is never run.
        $Copy = Join-Path $LogFolder "$Id.download.exe"
        Try {
            Copy-Item -LiteralPath $Detail.DownloadPath -Destination $Copy -Force
            If (-Not($Evidence.ActualHash)) { $Evidence.ActualHash = (Get-FileHash -LiteralPath $Copy -Algorithm SHA256).Hash }
            $Signature = Get-AuthenticodeSignature -LiteralPath $Copy
            $Evidence.Signature = [string]$Signature.Status
            If ($Signature.SignerCertificate) { $Evidence.Signer = $Signature.SignerCertificate.Subject }
            $Evidence.FileVersion = [string][System.Diagnostics.FileVersionInfo]::GetVersionInfo($Copy).ProductVersion
        }
        Catch { $Evidence.Signature = "The download could not be inspected: $($_.Exception.Message)" }
        Finally { Remove-Item -LiteralPath $Copy -Force -ErrorAction SilentlyContinue }
    }
    [pscustomobject]$Evidence
}

# Asks the WinGet module to install or upgrade one package, in a separate process so that it can be abandoned.
function Invoke-WinGet {
    param($Step, [string]$PackageLog)

    $Module = $WinGetModule
    $Id = $Step.Id
    $Action = $Step.Action
    $Scope = $Step.Scope
    $SkipHashCheck = [bool]$Step.AllowHashMismatch
    $LogPath = $PackageLog
    $Job = Start-Job -ScriptBlock {
        Try {
            Import-Module $using:Module -ErrorAction Stop
            $Arguments = @{ Id = $using:Id; MatchOption = "EqualsCaseInsensitive"; Source = "winget"; Mode = "Silent"; Log = $using:LogPath; ErrorAction = "Stop" }
            If ($using:SkipHashCheck) { $Arguments.AllowHashMismatch = $true }
            If ($using:Action -eq "Upgrade") {
                $Result = Update-WinGetPackage @Arguments
            }
            Else {
                # "OrUnknown" because many manifests do not say which scope their installer uses.
                $Arguments.Scope = If ($using:Scope -eq "User") { "UserOrUnknown" } Else { "SystemOrUnknown" }
                $Result = Install-WinGetPackage @Arguments
            }
            $Code = 0
            $Message = ""
            If ($Result.ExtendedErrorCode) {
                $Code = $Result.ExtendedErrorCode.HResult
                $Message = $Result.ExtendedErrorCode.Message
            }
            [pscustomobject]@{
                Status = [string]$Result.Status; HResult = $Code; InstallerErrorCode = [long]$Result.InstallerErrorCode
                RebootRequired = [bool]$Result.RebootRequired; Message = $Message; TimedOut = $false
            }
        }
        Catch {
            [pscustomobject]@{
                Status = "Error"; HResult = $_.Exception.HResult; InstallerErrorCode = 0
                RebootRequired = $false; Message = $_.Exception.Message; TimedOut = $false
            }
        }
    }
    Try {
        If (Wait-Job -Job $Job -Timeout $Timeout.TotalSeconds) {
            $Output = @(Receive-Job -Job $Job) | Select-Object -Last 1
            If ($Output) { return $Output }
            return [pscustomobject]@{ Status = "Error"; HResult = 0; InstallerErrorCode = 0; RebootRequired = $false; Message = "The WinGet module returned nothing."; TimedOut = $false }
        }
        Stop-Job -Job $Job
        [pscustomobject]@{ Status = ""; HResult = 0; InstallerErrorCode = 0; RebootRequired = $false; Message = ""; TimedOut = $true }
    }
    Finally {
        Remove-Job -Job $Job -Force
    }
}

# One line of the final report.
function Get-ReportRow {
    param($Step, [string]$Outcome, [string]$Reason, [bool]$NeedsRestart = $false, $Evidence = $null)
    [pscustomobject]@{ Id = $Step.Id; Outcome = $Outcome; Reason = $Reason; NeedsRestart = $NeedsRestart; Note = $Step.Note; Evidence = $Evidence }
}

# Carries out one planned step, trying once more after a transient failure, and returns what to report.
function Invoke-LoadoutStep {
    param($Step)

    $Verb = If ($Step.Action -eq "Upgrade") { "Upgrading" } Else { "Installing" }
    Write-Host "$Verb $($Step.Id)..."
    $PackageLog = Join-Path $LogFolder "$($Step.Id).log"
    Remove-Item -LiteralPath $PackageLog -Force -ErrorAction SilentlyContinue

    $Outcome = Get-LoadoutOutcome -Action $Step.Action -Result (Invoke-WinGet -Step $Step -PackageLog $PackageLog)
    If ($Outcome.Transient) {
        Write-Host "  $($Outcome.Reason) Trying once more."
        Start-Sleep -Seconds 10
        $Outcome = Get-LoadoutOutcome -Action $Step.Action -Result (Invoke-WinGet -Step $Step -PackageLog $PackageLog)
    }

    $Reason = $Outcome.Reason
    $Evidence = $null
    If ($Outcome.HashMismatch) {
        $Evidence = Get-HashMismatchEvidence -Id $Step.Id -PackageLog $PackageLog
    }
    Write-Host "  $($Outcome.Outcome). $Reason"
    Get-ReportRow -Step $Step -Outcome $Outcome.Outcome -Reason $Reason -NeedsRestart $Outcome.NeedsRestart -Evidence $Evidence
}

# Whether winget's admin setting that permits a hash override is on. Unknown counts as off, the default.
function Test-HashOverrideSetting {
    Try { [bool](Get-WinGetSetting -ErrorAction Stop).adminSettings.InstallerHashOverride }
    Catch { $false }
}

# The elevated pass: this script, started again by itself with a plan to carry out.
function Invoke-ElevatedPass {
    param([string]$PlanFile, [string]$ResultFile, [string]$Setting)

    $Report = @{ SettingWasOn = $false; SettingError = ""; Results = @() }
    Try {
        Import-Module $WinGetModule
        If ($Setting) {
            Try {
                $Report.SettingWasOn = Test-HashOverrideSetting
                If ($Setting -eq "Enable" -and -Not($Report.SettingWasOn)) { Enable-WinGetSetting -Name InstallerHashOverride -ErrorAction Stop }
                If ($Setting -eq "Disable") { Disable-WinGetSetting -Name InstallerHashOverride -ErrorAction Stop }
            }
            Catch { $Report.SettingError = $_.Exception.Message }
        }
        $Steps = @()
        If ($PlanFile) { $Steps = @((Get-Content -LiteralPath $PlanFile -Raw | ConvertFrom-Json).Steps) }
        If ($Steps) { Write-Host "Installing the machine-scope part of the Loadout. This window closes by itself." }
        foreach ($Step in $Steps) {
            $Report.Results += Invoke-LoadoutStep -Step $Step
        }
    }
    Finally {
        ConvertTo-Json -InputObject $Report -Depth 5 | Set-Content -LiteralPath $ResultFile -Encoding UTF8
    }
}

# Starts the elevated pass. Started says whether elevation was granted; Report is what the pass wrote,
# or nothing if it was declined or its window was closed before it finished.
function Request-ElevatedPass {
    param([object[]]$Step = @(), [string]$Setting = "")

    $PlanFile = Join-Path $LogFolder "elevated-plan.json"
    $ResultFile = Join-Path $LogFolder "elevated-result.json"
    Remove-Item -LiteralPath $ResultFile -Force -ErrorAction SilentlyContinue
    ConvertTo-Json -InputObject @{ Steps = @($Step) } -Depth 5 | Set-Content -LiteralPath $PlanFile -Encoding UTF8

    $Arguments = @(
        "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", "`"$PSCommandPath`"",
        "-ElevatedPlanFile", "`"$PlanFile`"", "-ElevatedResultFile", "`"$ResultFile`"", "-TimeoutMinutes", "$TimeoutMinutes"
    )
    If ($Setting) { $Arguments += "-HashOverrideSetting", $Setting }
    $Pass = @{ Started = $false; Report = $null }
    Try {
        Start-Process -FilePath "powershell.exe" -Verb RunAs -ArgumentList $Arguments -Wait -ErrorAction Stop
        $Pass.Started = $true
        If (Test-Path -LiteralPath $ResultFile) {
            $Pass.Report = Get-Content -LiteralPath $ResultFile -Raw | ConvertFrom-Json
        }
    }
    Catch {
        Write-Warning "The elevated pass did not start: $($_.Exception.Message)"
    }
    $Pass
}

function Show-Plan {
    param([object[]]$Plan)
    $Plan | ForEach-Object {
        [pscustomobject]@{
            Package = $_.Id
            Plan    = $_.Action
            Pass    = $_.Pass
            Detail  = If ($_.AllowHashMismatch) { "Hash check off for this package." } Else { $_.Reason }
        }
    } | Format-Table -AutoSize -Wrap | Out-String | Write-Host
}

function Show-Summary {
    param([object[]]$Row)

    Write-Host ""
    $Row | Format-Table -AutoSize -Wrap -Property @{ Label = "Package"; Expression = { $_.Id } },
    @{ Label = "Outcome"; Expression = { If ($_.NeedsRestart) { "$($_.Outcome), needs restart" } Else { $_.Outcome } } }, Reason | Out-String | Write-Host

    foreach ($Mismatch in @($Row | Where-Object { $_.Evidence })) {
        $Evidence = $Mismatch.Evidence
        Write-Host "Hash mismatch: $($Evidence.Id)"
        Write-Host "  The file at the vendor's address is not the one winget's manifest was written for. Usually the vendor"
        Write-Host "  replaced the download and the manifest has not caught up; rarely, the download has been tampered with."
        Write-Host "    Version in winget:  $($Evidence.Version)"
        Write-Host "    Address:            $($Evidence.Url)"
        Write-Host "    Expected SHA256:    $($Evidence.ExpectedHash)"
        Write-Host "    Downloaded SHA256:  $($Evidence.ActualHash)"
        Write-Host "    Signature:          $($Evidence.Signature)"
        Write-Host "    Signed by:          $($Evidence.Signer)"
        Write-Host "    File's own version: $($Evidence.FileVersion)"
        Write-Host "    winget's log:       $($Evidence.PackageLog)"
        Write-Host "  A valid signature from the vendor and a version at or above winget's point to a replaced download."
        Write-Host "  To install it anyway, from a normal window:"
        Write-Host "    powershell -ExecutionPolicy Bypass -File `"$PSCommandPath`" -AllowHashMismatch $($Evidence.Id)"
        Write-Host ""
    }

    $Notes = @($Row | Where-Object { $_.Outcome -eq "Installed" -and $_.Note })
    If ($Notes) {
        Write-Host "Left to you:"
        $Notes | ForEach-Object { Write-Host "  $($_.Id): $($_.Note)" }
        Write-Host ""
    }
    $Restart = @($Row | Where-Object { $_.NeedsRestart })
    If ($Restart) {
        Write-Host "Asked for a restart: $($Restart.Id -join ', '). Restart when it suits you."
        Write-Host ""
    }
}

# --- The elevated pass stops here. ---
If ($ElevatedResultFile) {
    Invoke-ElevatedPass -PlanFile $ElevatedPlanFile -ResultFile $ElevatedResultFile -Setting $HashOverrideSetting
    return
}

# "powershell -File" hands over "A,B" as one string.
$AllowHashMismatch = @($AllowHashMismatch | ForEach-Object { $_ -split "," } | ForEach-Object { $_.Trim() } | Where-Object { $_ })

$Loadout = @(Read-Loadout -Path $LoadoutPath)
$Machine = @{}
If (Test-Path -LiteralPath $MachineFile) {
    $Machine = Import-PowerShellDataFile -LiteralPath $MachineFile
}
$PlanArguments = @{
    Loadout = $Loadout; Machine = $Machine; Upgrade = $Upgrade; SkipShellPatchers = $SkipShellPatchers; AllowHashMismatch = $AllowHashMismatch
}
# A mistake in the machine file or the parameters stops the run here, before anything is fetched or installed.
Get-LoadoutPlan @PlanArguments | Out-Null

If (-Not($WhatIfPreference)) {
    If (Test-Elevated) {
        throw "Start this from a normal PowerShell window, not an elevated one. Some packages only install without elevation; the script asks for elevation itself, once, for the rest."
    }
    New-Item -ItemType Directory -Path $LogFolder -Force | Out-Null
    Start-Transcript -Path $LogFile -Append | Out-Null
}

$Failed = $false
Try {
    If (-Not($WhatIfPreference)) { Initialize-WinGet }
    $Plan = @(Get-LoadoutPlan @PlanArguments -InstalledId (Get-InstalledId))
    $ToDo = @($Plan | Where-Object { $_.Pass })

    If (-Not($PSCmdlet.ShouldProcess("$($ToDo.Count) of $($Plan.Count) Loadout packages", "Install or upgrade"))) {
        Show-Plan $Plan
        return
    }

    $Results = @{}
    $Elevated = @($ToDo | Where-Object { $_.Pass -eq "Elevated" })
    $Override = @($ToDo | Where-Object { $_.AllowHashMismatch })
    $RestoreSetting = $false
    # Why a hash override cannot work in this run, if it cannot.
    $OverrideBlocked = ""

    If ($Elevated -or $Override) {
        Write-Host "Starting the elevated pass. Approve the prompt; nothing more is asked after that."
        $Setting = If ($Override) { "Enable" } Else { "" }
        $Pass = Request-ElevatedPass -Step $Elevated -Setting $Setting
        $Report = $Pass.Report
        If ($Report) {
            foreach ($Result in @($Report.Results)) { $Results[$Result.Id] = $Result }
            If ($Report.SettingError) { $OverrideBlocked = "winget's hash override setting could not be turned on: $($Report.SettingError)" }
        }
        ElseIf ($Pass.Started) { $OverrideBlocked = "the elevated pass did not finish, so winget's hash override setting may not be on." }
        Else { $OverrideBlocked = "elevation was declined, so winget's hash override setting was not turned on." }

        # A pass that started but left no report may have turned the setting on, so that case restores it too.
        $LeftAsFound = $Report -and ($Report.SettingWasOn -or $Report.SettingError)
        $RestoreSetting = $Override -and $Pass.Started -and -Not($LeftAsFound)

        $Missing = If ($Pass.Started) { "The elevated pass did not finish." } Else { "Elevation was declined." }
        foreach ($Step in $Elevated) {
            If (-Not($Results.ContainsKey($Step.Id))) {
                $Results[$Step.Id] = Get-ReportRow -Step $Step -Outcome "Failed" -Reason $Missing
            }
        }
    }

    Try {
        foreach ($Step in @($ToDo | Where-Object { $_.Pass -eq "Normal" })) {
            $Row = Invoke-LoadoutStep -Step $Step
            If ($Step.AllowHashMismatch -and $Row.Outcome -eq "Failed") {
                $Row.Reason += If ($OverrideBlocked) { " The hash override could not be used: $OverrideBlocked" }
                Else { " The hash override did not get it installed. If this package can only install with winget itself elevated, the override is not possible: wait for its manifest to be corrected." }
            }
            $Results[$Step.Id] = $Row
        }
    }
    Finally {
        If ($RestoreSetting) {
            Write-Host "Turning winget's hash override setting back off. Approve the prompt."
            $Restored = Request-ElevatedPass -Setting "Disable"
            If (-Not($Restored) -or $Restored.SettingError) {
                Write-Warning "winget's hash override setting is still on. Turn it off from an elevated window: winget settings --disable InstallerHashOverride"
            }
        }
    }

    $Rows = @($Plan | ForEach-Object {
            If ($Results.ContainsKey($_.Id)) { $Results[$_.Id] }
            Else {
                $Outcome = If ($_.Action -eq "Skip") { "Skipped" } Else { "Present" }
                Get-ReportRow -Step $_ -Outcome $Outcome -Reason $_.Reason
            }
        })
    Show-Summary $Rows
    $Failed = [bool]@($Rows | Where-Object { $_.Outcome -eq "Failed" })
    If ($Failed) {
        Write-Host "Finished with failures. Run again to retry what is missing. A log is at $LogFile; winget's own logs are in $LogFolder."
    }
    Else {
        Write-Host "Done. A log is at $LogFile."
    }
}
Finally {
    If (-Not($WhatIfPreference)) { Stop-Transcript | Out-Null }
}
If ($Failed) { exit 1 }
