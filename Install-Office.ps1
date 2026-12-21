<#
.SYNOPSIS
    Installs Office (Office LTSC Professional Plus 2024) on a machine whose machine file asks for it.
    Safe to run again: with Office present it brings the installed apps in line with the machine file.

.DESCRIPTION
    Start it from an elevated PowerShell window. It then needs no attention:

      1. reads the Office block of the machine file; without one it does nothing;
      2. stops if a different Office suite is installed (removing that is left to you);
      3. writes an Office Deployment Tool configuration file for this machine;
      4. has winget fetch and check Microsoft's Office Deployment Tool (its Microsoft.Office package)
         and run it with that file in place of the package's own;
      5. deletes the configuration file, which holds the product key.

    It installs and nothing more. How Office behaves is policy: Customize-Windows.ps1 applies
    Overlay\Office.txt on the same machines. Why this edition: docs/adr/0005.

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .\Install-Office.ps1

.EXAMPLE
    .\Install-Office.ps1 -WhatIf

    Prints the configuration file, with the product key hidden, and changes nothing.

.EXAMPLE
    .\Install-Office.ps1 -DirectDownload

    Fetches the Office Deployment Tool from Microsoft directly instead of through winget, and runs it
    only if Microsoft signed it. For when winget's manifest is behind Microsoft's download (a hash
    mismatch); winget cannot be told to skip that check from an elevated window.
#>
[CmdletBinding(SupportsShouldProcess = $true)]
param (
    # Per-machine values; only the Office block is used here. machine.psd1 beside this script when left out.
    [string]$MachineFile,

    # Fetch the Office Deployment Tool from Microsoft directly, checking its signature, instead of through winget.
    [switch]$DirectDownload
)

$ErrorActionPreference = "Stop"
# Not a parameter default: Windows PowerShell leaves $PSScriptRoot empty there when a script is started with -File.
If (-Not($MachineFile)) { $MachineFile = Join-Path $PSScriptRoot "machine.psd1" }
Import-Module (Join-Path $PSScriptRoot "OfficeTools.psm1") -Force
Import-Module (Join-Path $PSScriptRoot "LoadoutTools.psm1") -Force

$WinGetModule = "Microsoft.WinGet.Client"
$WinGetPackage = "Microsoft.Office"
# Where winget's package gets the Office Deployment Tool from; -DirectDownload uses the same address.
$DeploymentToolUrl = "https://officecdn.microsoft.com/pr/wsus/setup.exe"
$TempFolder = [System.IO.Path]::GetTempPath()
$LogFile = Join-Path $TempFolder "customize-windows-Office.log"
$WinGetLog = Join-Path $TempFolder "customize-windows-Office-winget.log"

function Test-Elevated {
    $Principal = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
    $Principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

# What Click-to-Run says is installed, and what Get-OfficeInstallState makes of it.
function Get-InstalledOffice {
    $Configuration = Get-ItemProperty -LiteralPath "HKLM:\SOFTWARE\Microsoft\Office\ClickToRun\Configuration" -ErrorAction SilentlyContinue
    $Ids = ""
    If ($Configuration -and $Configuration.PSObject.Properties["ProductReleaseIds"]) { $Ids = [string]$Configuration.ProductReleaseIds }
    [pscustomobject]@{ State = (Get-OfficeInstallState -ProductReleaseId $Ids); Products = $Ids }
}

# Makes winget and its PowerShell module usable, as Install-Loadout.ps1 does for the Loadout.
function Initialize-WinGet {
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    If (-Not(Get-Module -ListAvailable -Name $WinGetModule)) {
        Write-Host "Fetching the $WinGetModule module from the PowerShell Gallery..."
        If (-Not(Get-PackageProvider -ListAvailable -Name NuGet -ErrorAction SilentlyContinue | Where-Object { $_.Version -ge [version]"2.8.5.201" })) {
            Install-PackageProvider -Name NuGet -MinimumVersion 2.8.5.201 -Scope CurrentUser -Force | Out-Null
        }
        Install-Module -Name $WinGetModule -Repository PSGallery -Scope CurrentUser -Force
    }
    Import-Module $WinGetModule
    Try {
        Assert-WinGetPackageManager -ErrorAction Stop
    }
    Catch {
        Write-Host "Installing or repairing winget..."
        Repair-WinGetPackageManager -Latest -Force -ErrorAction Stop
    }
}

# Runs the Office Deployment Tool through winget. Returns $true when it installed; otherwise says why and returns $false.
function Install-ThroughWinGet {
    param([string]$ConfigurationFile)

    # Whatever setting winget up writes out must not become part of this function's answer.
    Initialize-WinGet | Out-Null
    Remove-Item -LiteralPath $WinGetLog -Force -ErrorAction SilentlyContinue
    # The override replaces the package's own arguments, which would install the subscription product.
    # -Force, because winget may take an Office that is already present for this package and do nothing.
    $Arguments = @{
        Id = $WinGetPackage; MatchOption = "EqualsCaseInsensitive"; Source = "winget"; Mode = "Silent"
        Override = "/configure `"$ConfigurationFile`""; Force = $true; Log = $WinGetLog; ErrorAction = "Stop"
    }
    Try {
        $Result = Install-WinGetPackage @Arguments
        $Code = 0
        $Message = ""
        If ($Result.ExtendedErrorCode) {
            $Code = $Result.ExtendedErrorCode.HResult
            $Message = $Result.ExtendedErrorCode.Message
        }
        $Reported = [pscustomobject]@{
            Status = [string]$Result.Status; HResult = $Code; InstallerErrorCode = [long]$Result.InstallerErrorCode
            RebootRequired = [bool]$Result.RebootRequired; Message = $Message; TimedOut = $false
        }
    }
    Catch {
        $Reported = [pscustomobject]@{
            Status = "Error"; HResult = $_.Exception.HResult; InstallerErrorCode = 0
            RebootRequired = $false; Message = $_.Exception.Message; TimedOut = $false
        }
    }

    $Outcome = Get-LoadoutOutcome -Action "Install" -Result $Reported
    If ($Outcome.Outcome -eq "Installed") {
        If ($Outcome.NeedsRestart) { Write-Host "Office asked for a restart. Restart when it suits you." }
        return $true
    }
    If ($Outcome.HashMismatch) {
        $Lines = @()
        If (Test-Path -LiteralPath $WinGetLog) { $Lines = @(Get-Content -LiteralPath $WinGetLog) }
        $Detail = Get-HashMismatchDetail -LogLine $Lines
        Write-Warning "Microsoft's Office Deployment Tool at $DeploymentToolUrl is not the file winget's manifest was written for."
        Write-Host "    Expected SHA256:    $($Detail.ExpectedHash)"
        Write-Host "    Downloaded SHA256:  $($Detail.ActualHash)"
        Write-Host "  Microsoft replaces that file every month or two and the manifest follows days or weeks later."
        Write-Host "  Wait for it, or fetch the file from Microsoft directly and run it only if Microsoft signed it:"
        Write-Host "    powershell -ExecutionPolicy Bypass -File `"$PSCommandPath`" -DirectDownload"
        return $false
    }
    If ($Outcome.Outcome -eq "Present") {
        Write-Warning "winget took Office for already installed and did not run the Office Deployment Tool, so nothing was changed. Run again with -DirectDownload."
        return $false
    }
    Write-Warning "winget did not install Office: $($Outcome.Outcome). $($Outcome.Reason)"
    Write-Host "  winget's log is $WinGetLog. The Office Deployment Tool keeps its own logs in $TempFolder."
    $false
}

# Fetches the Office Deployment Tool from Microsoft, runs it only if Microsoft signed it, and returns whether it succeeded.
function Install-Directly {
    param([string]$ConfigurationFile)

    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    $Tool = Join-Path $TempFolder ("customize-windows-Office-setup-" + [guid]::NewGuid().ToString("N") + ".exe")
    Try {
        Write-Host "Fetching the Office Deployment Tool from $DeploymentToolUrl..."
        Invoke-WebRequest -Uri $DeploymentToolUrl -OutFile $Tool -UseBasicParsing
        $Signature = Get-AuthenticodeSignature -LiteralPath $Tool
        $Signer = ""
        If ($Signature.SignerCertificate) { $Signer = $Signature.SignerCertificate.Subject }
        # A valid status means Windows trusts the whole chain; the subject says whose it is.
        If ($Signature.Status -ne "Valid" -or $Signer -notmatch '(^|,\s*)O=Microsoft Corporation(,|$)') {
            Write-Warning "The download is not validly signed by Microsoft (signature: $($Signature.Status); signer: $Signer). It was not run."
            return $false
        }
        Write-Host "Signed by: $Signer"
        $ExitCode = (Start-Process -FilePath $Tool -ArgumentList "/configure `"$ConfigurationFile`"" -Wait -PassThru).ExitCode
        If ($ExitCode -ne 0) {
            Write-Warning "The Office Deployment Tool failed (exit code $ExitCode). Its logs are in $TempFolder."
            return $false
        }
        $true
    }
    Finally {
        Remove-Item -LiteralPath $Tool -Force -ErrorAction SilentlyContinue
    }
}

$Machine = @{}
If (Test-Path -LiteralPath $MachineFile) {
    $Machine = Import-PowerShellDataFile -LiteralPath $MachineFile
}
# A mistake in the machine file stops the run here, before anything is fetched or installed.
$Setting = Read-OfficeSetting -Machine $Machine
If (-Not($Setting)) {
    Write-Host "$MachineFile has no Office block, so this machine does not get Office. See machine.example.psd1."
    exit 0
}

$Route = If ($DirectDownload) { "Microsoft's download, checked by signature" } Else { "winget's $WinGetPackage package" }
If (-Not($PSCmdlet.ShouldProcess("Office with $($Setting.Apps -join ', ')", "Install through $Route"))) {
    Write-Host (Get-OfficeConfiguration -Setting $Setting -HideProductKey)
    return
}

If ($env:OS -ne "Windows_NT") { throw "Office installs on Windows only." }
If (-Not(Test-Elevated)) { throw "Start this from an elevated PowerShell window: installing Office needs administrator rights." }

$Before = Get-InstalledOffice
If ($Before.State -eq "Other") {
    throw "A different Office is installed ($($Before.Products)). Uninstall it from Settings > Apps, then run this again. Nothing was changed."
}

Start-Transcript -Path $LogFile -Append | Out-Null
$Succeeded = $false
# The file holds the product key, so its name is not guessable and it is deleted whatever happens.
$ConfigurationFile = Join-Path $TempFolder ("customize-windows-Office-" + [guid]::NewGuid().ToString("N") + ".xml")
Try {
    [System.IO.File]::WriteAllText($ConfigurationFile, (Get-OfficeConfiguration -Setting $Setting), (New-Object System.Text.UTF8Encoding $false))
    $Doing = If ($Before.State -eq "Present") { "Office is present; bringing its apps in line with" } Else { "Installing Office with" }
    Write-Host "$Doing $($Setting.Apps -join ', '). This takes a while and shows nothing until it ends."

    $ToolSucceeded = If ($DirectDownload) { Install-Directly -ConfigurationFile $ConfigurationFile } Else { Install-ThroughWinGet -ConfigurationFile $ConfigurationFile }
    If ($ToolSucceeded) {
        # The tool can report success without having installed anything, so look.
        $After = Get-InstalledOffice
        If ($After.State -eq "Present") {
            $Succeeded = $true
        }
        Else {
            Write-Warning "The Office Deployment Tool reported success, but Office is not installed. Its logs are in $TempFolder."
        }
    }
}
Finally {
    Remove-Item -LiteralPath $ConfigurationFile -Force -ErrorAction SilentlyContinue
    If (Test-Path -LiteralPath $ConfigurationFile) {
        Write-Warning "Could not delete $ConfigurationFile, which holds the product key. Delete it by hand."
    }
    Stop-Transcript | Out-Null
}

If (-Not($Succeeded)) {
    Write-Host "Office was not installed. Run this again to retry. A log is at $LogFile."
    exit 1
}
Write-Host "Done. A log is at $LogFile."
If ($Setting.ProductKey) {
    Write-Host "Office activates itself with the product key when it is online. File > Account in any Office app shows whether it has."
}
Else {
    Write-Host "Left to you: activate Office. Enter the product key under File > Account in any Office app."
}
