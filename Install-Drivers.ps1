<#
.SYNOPSIS
    Installs the Driver set: the drivers the owner put on the install media for this machine.
    Safe to run any number of times.

.DESCRIPTION
    FirstLogon.ps1 runs this after the Overlay is applied. To run it again, start it from an elevated
    PowerShell window. It gives every driver package (.inf) in the Drivers folder beside it to Windows
    with pnputil, one at a time, so that one failing does not stop the others, and ends with a table of
    what happened to each.

    Windows decides the rest. It uses a driver only on a device the driver matches and only when it
    ranks better than the one already there; it asks before trusting a publisher it does not know; and
    it refuses a driver that is not signed. This script overrides none of that, and never removes or
    replaces a driver: Windows Update may later install a better one.

    Media with no Drivers folder is a machine with no Driver set, and nothing is done.

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .\Install-Drivers.ps1

.EXAMPLE
    .\Install-Drivers.ps1 -WhatIf

    Lists the driver packages and changes nothing.
#>
[CmdletBinding(SupportsShouldProcess = $true)]
param (
    # The Driver set. The Drivers folder beside this script, where New-InstallMedia.ps1 puts it, when left out.
    [string]$DriverPath
)

$ErrorActionPreference = "Stop"
# Not a parameter default: Windows PowerShell leaves $PSScriptRoot empty there when a script is started with -File.
If (-Not($DriverPath)) { $DriverPath = Join-Path $PSScriptRoot "Drivers" }
Import-Module (Join-Path $PSScriptRoot "DriverTools.psm1") -Force

$LogFile = Join-Path ([System.IO.Path]::GetTempPath()) "customize-windows-Drivers.log"

If (-Not(Test-Path -LiteralPath $DriverPath -PathType Container)) {
    Write-Host "There is no Driver set at $DriverPath, so no drivers were installed."
    exit 0
}
$Packages = @(Get-DriverSetInf -Path $DriverPath)
If (-Not($Packages)) {
    Write-Warning "The Driver set at $DriverPath holds no driver package (.inf), so no drivers were installed."
    exit 1
}
$Root = (Resolve-Path -LiteralPath $DriverPath).ProviderPath
# Each package is reported by its path inside the Driver set.
$Packages = @($Packages | Select-Object FullName, @{ Name = "Name"; Expression = { $_.FullName.Substring($Root.Length).TrimStart('\', '/') } })

Write-Host "The Driver set at $Root holds $($Packages.Count) driver package(s):"
$Packages | ForEach-Object { Write-Host "  $($_.Name)" }
If (-Not($PSCmdlet.ShouldProcess("$($Packages.Count) driver package(s)", "Give to Windows with pnputil"))) {
    exit 0
}

If ($env:OS -ne "Windows_NT") {
    throw "Installing drivers needs Windows."
}
$Principal = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
If (-Not($Principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator))) {
    Write-Error "This script must be run from an elevated PowerShell window." -ErrorAction Stop
}

Start-Transcript -Path $LogFile -Append | Out-Null
$Results = @()
Try {
    Write-Host "Installing the Driver set. Windows may ask whether to trust a publisher."
    foreach ($Package in $Packages) {
        Write-Host ""
        Write-Host $Package.Name
        # pnputil's own messages are in the language of Windows; only its exit code is read.
        & pnputil.exe /add-driver $Package.FullName /install | Out-Host
        $Outcome = Get-DriverOutcome -ExitCode $LASTEXITCODE
        $Results += [pscustomobject]@{ Driver = $Package.Name; Outcome = $Outcome.Outcome; NeedsRestart = $Outcome.NeedsRestart; Reason = $Outcome.Reason }
    }

    Write-Host ""
    $Results | Format-Table Driver, Outcome, Reason -AutoSize -Wrap | Out-Host
    If ($Results | Where-Object NeedsRestart) {
        Write-Host "Restart Windows to finish installing the drivers."
    }
    Write-Host "A log is at $LogFile."
}
Finally {
    Stop-Transcript | Out-Null
}

$Failed = @($Results | Where-Object { $_.Outcome -eq "Failed" })
If ($Failed) {
    Write-Warning "$($Failed.Count) of $($Results.Count) driver package(s) could not be installed: $(($Failed | ForEach-Object { $_.Driver }) -join ', ')"
    exit 1
}
exit 0
