<#
.SYNOPSIS
    Runs once, at the first logon after Windows Setup, from the customize-windows folder on the install media.

.DESCRIPTION
    The answer file creates the local administrator account with an empty password and logs it on once.
    This script then:
      1. makes the owner set a real password;
      2. runs Customize-Windows.ps1, which applies the Overlay before anything else;
      3. runs Install-Drivers.ps1, which installs the Driver set if the media carries one;
      4. offers to restart.

    None of this needs a network. The rest of Provisioning (Install-Loadout.ps1, Install-Office.ps1),
    which does, and Personalisation are not run here.
#>
[CmdletBinding()]
param (
    # Per-machine values. ProductKey is used here; Customize-Windows.ps1 reads the Office block. Optional.
    # machine.psd1 beside this script when left out.
    [string]$MachineFile
)

# Not a parameter default: Windows PowerShell leaves $PSScriptRoot empty there when a script is started with -File.
If (-Not($MachineFile)) { $MachineFile = Join-Path $PSScriptRoot "machine.psd1" }

$LogFile = Join-Path $env:TEMP "customize-windows-FirstLogon.log"
Start-Transcript -Path $LogFile -Append | Out-Null

Write-Host "Finishing the Windows install. Do not close this window until it asks to restart."
Write-Host ""

function ConvertTo-PlainText {
    param([securestring]$Secure)
    (New-Object System.Net.NetworkCredential("", $Secure)).Password
}

# Safety net: if this window is closed before a password is set, Windows asks for one at the next logon.
# Accounts made by Windows Setup never expire their password, and that has to be cleared for the flag to work.
Try {
    Set-LocalUser -Name $env:USERNAME -PasswordNeverExpires $false -ErrorAction Stop
    & net.exe user $env:USERNAME /logonpasswordchg:yes | Out-Null
    If ($LASTEXITCODE -ne 0) { throw "net.exe exited with code $LASTEXITCODE." }
}
Catch {
    Write-Warning "Could not require a password change at next logon: $($_.Exception.Message) Set the password below before closing this window."
}

Write-Host "Set a password for the account '$env:USERNAME'."
$PasswordSet = $false
While (-Not($PasswordSet)) {
    $Password = Read-Host -Prompt "New password" -AsSecureString
    $Confirmation = Read-Host -Prompt "Confirm password" -AsSecureString
    If (-Not(ConvertTo-PlainText $Password)) {
        Write-Host "The password cannot be empty."
    }
    ElseIf ((ConvertTo-PlainText $Password) -cne (ConvertTo-PlainText $Confirmation)) {
        Write-Host "The passwords do not match."
    }
    Else {
        Try {
            Set-LocalUser -Name $env:USERNAME -Password $Password -ErrorAction Stop
            & net.exe user $env:USERNAME /logonpasswordchg:no | Out-Null
            Set-LocalUser -Name $env:USERNAME -PasswordNeverExpires $true
            $PasswordSet = $true
        }
        Catch {
            Write-Host "Windows rejected that password: $($_.Exception.Message)"
        }
    }
}

$CustomizeArguments = @{ MachineFile = $MachineFile }
If (Test-Path -LiteralPath $MachineFile) {
    Try {
        $Machine = Import-PowerShellDataFile -LiteralPath $MachineFile
        If ($Machine.ProductKey) {
            $CustomizeArguments.ProductKey = $Machine.ProductKey
        }
    }
    Catch {
        Write-Warning "Could not read $MachineFile, so no product key will be installed: $($_.Exception.Message)"
    }
}

$Succeeded = $false
Try {
    & (Join-Path $PSScriptRoot "Customize-Windows.ps1") @CustomizeArguments
    $Succeeded = ($LASTEXITCODE -eq 0)
}
Catch {
    Write-Warning $_.Exception.Message
}

# The Driver set goes on after the Overlay and whatever became of it: a machine with no network driver
# needs this one to get any further. It does nothing on media that carries no Driver set.
Try {
    & (Join-Path $PSScriptRoot "Install-Drivers.ps1")
    If ($LASTEXITCODE -ne 0) { $Succeeded = $false }
}
Catch {
    Write-Warning "Installing the Driver set failed: $($_.Exception.Message)"
    $Succeeded = $false
}

Stop-Transcript | Out-Null
Write-Host ""
If ($Succeeded) {
    Write-Host "Done. Windows needs a restart to finish. A log is at $LogFile."
}
Else {
    Write-Host "Finished with errors; see above and the log at $LogFile. Customize-Windows.ps1 and Install-Drivers.ps1 are safe to run again."
}
Read-Host -Prompt "Press Enter to restart, or close this window to restart later" | Out-Null
# A short delay lets the answer file's own cleanup finish after this window closes.
& shutdown.exe /r /t 20 /c "Restarting to finish the Windows install."
