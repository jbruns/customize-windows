param (
    # Run on an edition other than Enterprise. Many Overlay policies are ignored there (see docs/adr/0002).
    [switch]$AllowUnsupportedEdition,

    # Windows product key. If not specified, product key will not be changed.
    $ProductKey,

    # Absolute path to LGPO.exe.
    # If not specified, this script will attempt to download LGPO.zip from Microsoft.
    $LGPOExe,

    # Directory holding the Overlay as LGPO text files (Machine.txt, User.txt, one file per Windows version, and Office.txt).
    $OverlayPath = (Join-Path $PSScriptRoot "Overlay"),

    # Per-machine values; only the Office block is read here. With one, the Office part of the Overlay is applied too.
    $MachineFile = (Join-Path $PSScriptRoot "machine.psd1"),

    # Array of Windows Optional Features to enable.
    # Features whose names start with Microsoft-Hyper-V are skipped on virtual machines.
    $FeaturesToEnable = @(
        "Microsoft-Windows-Subsystem-Linux",
        "Microsoft-Hyper-V-Tools-All",
        "Microsoft-Hyper-V-Services",
        "VirtualMachinePlatform"
    ),

    # Array of service names that will be set to Disabled state. Check this list and ensure that none are required in your situation.
    # Nothing is uninstalled - so merely restoring these to the default StartupType state will be enough to restore their functionality.
    $ServicesToDisable = @(
        # https://openconnectivity.org/technology/reference-implementation/alljoyn/
        # AllJoyn (no longer relevant?)
        "AJRouter",
        # Application Level Gateway
        "ALG",
        # Internet Connection Sharing
        "SharedAccess",
        # Microsoft Windows SMS Router Service
        "SmsRouter",
        # Payments and NFC/SE Manager
        "SEMgrSvc",
        # Phone Service
        "PhoneSvc",
        # Retail Demo Service
        "RetailDemo",
        # Enables Windows Insider features
        "wisvc",
        # Share WMP Libraries to other machines
        "WMPNetworkSvc",
        # Mobile broadband support
        "WwanSvc"
    ),

    # Array of AppX package names that will be uninstalled (for the current user and "online/provisioned").
    # Used on Windows 10 only. From Windows 11 24H2 the Overlay's app removal policy does this instead, and this list is ignored;
    # a test checks that the policy removes everything listed here.
    $AppsToRemove = @(
        # Windows 10 specific (not present on Windows 11; skipped there)
        "Microsoft.Office.OneNote",
        "Microsoft.Messaging",
        "Microsoft.SkypeApp",
        # Windows 11 + Windows 10 common
        "Clipchamp.Clipchamp",
        "Microsoft.BingNews",
        "Microsoft.BingWeather",
        "Microsoft.GetHelp",
        "Microsoft.Getstarted",
        "Microsoft.MicrosoftOfficeHub",
        "Microsoft.MicrosoftSolitaireCollection",
        "Microsoft.MicrosoftStickyNotes",
        "Microsoft.OutlookForWindows",
        "Microsoft.Paint",
        "Microsoft.People",
        "Microsoft.PowerAutomateDesktop",
        "Microsoft.Windows.DevHome",
        "Microsoft.Windows.Photos",
        "Microsoft.WindowsAlarms",
        "Microsoft.windowscommunicationsapps",
        "Microsoft.WindowsFeedbackHub",
        "Microsoft.WindowsMaps",
        "Microsoft.WindowsSoundRecorder",
        "Microsoft.YourPhone",
        "Microsoft.ZuneMusic",
        "Microsoft.ZuneVideo",
        "MicrosoftCorporationII.QuickAssist"
    )
)

# Location from where LGPO will be retrieved, if necessary.
$LGPODownloadLocation = "https://download.microsoft.com/download/8/5/C/85C25433-A1B0-4FFA-9429-7E023E7DA8D8/LGPO.zip"

# The Overlay file that holds what differs between Windows 11 and Windows 10, such as the pinned feature
# release. Applying the wrong one would offer the machine the other Windows. Windows 11 starts at build 22000.
function Get-OsOverlayFileName {
    param([int]$BuildNumber)
    # An unknown build must not fall through to either file.
    If ($BuildNumber -lt 10240) { throw "Cannot tell which Windows this is from build number '$BuildNumber'." }
    If ($BuildNumber -ge 22000) { "Windows11.txt" } Else { "Windows10.txt" }
}

# All of them must be there, though not all are applied.
foreach ($OverlayFile in (@("Machine.txt", "User.txt", "Windows11.txt", "Windows10.txt", "Office.txt") | ForEach-Object { Join-Path $OverlayPath $_ })) {
    If (-Not(Test-Path $OverlayFile)) {
        Write-Error "Cannot find Overlay file at $OverlayFile. The directory can be overridden using the -OverlayPath parameter." -ErrorAction Stop
    }
}

$ComputerInfo = Get-ComputerInfo

If ($ComputerInfo.OsName -like "*Windows Server*") {
    Write-Error "This script does not support Windows Server." -ErrorAction Stop
}

If (($ComputerInfo.OsName -notlike "*Enterprise*") -and -Not($AllowUnsupportedEdition)) {
    Write-Error "This is '$($ComputerInfo.OsName)'. Only Enterprise editions are supported: other editions ignore many of the Overlay's policies, so the machine would not end up Quiet. Use -AllowUnsupportedEdition to run anyway." -ErrorAction Stop
}

$Identity = [Security.Principal.WindowsIdentity]::GetCurrent()
If (-Not((New-Object Security.Principal.WindowsPrincipal $Identity).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator))) {
    Write-Error "This script must be run from an elevated PowerShell window." -ErrorAction Stop
}

$OverlayFiles = @("Machine.txt", "User.txt", (Get-OsOverlayFileName -BuildNumber $ComputerInfo.OsBuildNumber)) | ForEach-Object { Join-Path $OverlayPath $_ }

# Office's part of the Overlay goes on machines whose machine file asks for Office, before Office is
# installed, so its first launch is already Quiet. A mistake in the Office block must not keep the rest
# of the Overlay off the machine: it is reported at the end instead.
$OfficeOverlayLines = @()
$OfficeProblem = ""
If (Test-Path -LiteralPath $MachineFile) {
    Try {
        Import-Module (Join-Path $PSScriptRoot "OfficeTools.psm1") -Force
        $Office = Read-OfficeSetting -Machine (Import-PowerShellDataFile -LiteralPath $MachineFile)
        $OfficeOverlayLines = @(Get-OfficeOverlayLine -Setting $Office -OverlayPath $OverlayPath)
    }
    Catch {
        $OfficeProblem = "Reading the Office block of $MachineFile, so Office's part of the Overlay was not applied: $($_.Exception.Message)"
        Write-Warning $OfficeProblem
    }
}

# The Overlay's app removal policy exists from Windows 11 24H2 (build 26100). Older Windows removes apps here instead.
$HasAppRemovalPolicy = [int]$ComputerInfo.OsBuildNumber -ge 26100

Switch ($ComputerInfo.CsModel) {
    # Hyper-V
    "Virtual Machine" {
        $MachineType="VM"
    }

    # VMWare
    "VMware Virtual Platform" {
        $MachineType="VM"
    }

    # Oracle VM
    "VirtualBox" {
        $MachineType="VM"
    }

    # Xen
    "HVM domU" {
        $MachineType="VM"
    }

    # If none of the other cases, then physical
    default {
        $MachineType="Physical"
    }
}

# Use the LGPO.exe that was specified, or one already beside this script, or download it.
function Find-LGPO {
    (Get-ChildItem -Path $PSScriptRoot -File -Filter "LGPO.exe" -Recurse | Select-Object -First 1).FullName
}

If (-Not($LGPOExe)) {
    $LGPOExe = Find-LGPO
    If (-Not($LGPOExe)) {
        $LGPOzip = Join-Path $PSScriptRoot "LGPO.zip"
        Invoke-WebRequest -Uri $LGPODownloadLocation -OutFile $LGPOzip -UseBasicParsing
        Expand-Archive $LGPOzip -DestinationPath $PSScriptRoot -Force
        $LGPOExe = Find-LGPO
    }
    If (-Not($LGPOExe)) {
        Write-Error "Could not find or download LGPO.exe. Its location can be given using the -LGPOExe parameter." -ErrorAction Stop
    }
    Write-Host "Using LGPO.exe at $LGPOExe."
}
ElseIf (-Not(Test-Path $LGPOExe)) {
    Write-Error "Cannot find LGPO.exe at $LGPOExe." -ErrorAction Stop
}

# The Overlay goes on first and in one LGPO call, so a failure anywhere else cannot leave it half applied.
Write-Host "Applying the Overlay."
$CombinedOverlay = Join-Path $env:TEMP "customize-windows-Overlay.txt"
@(Get-Content -LiteralPath $OverlayFiles) + $OfficeOverlayLines | Set-Content -LiteralPath $CombinedOverlay -Encoding Ascii
# Start-Process, so LGPO's progress messages on stderr are never turned into PowerShell errors.
$LGPOExitCode = (Start-Process -FilePath $LGPOExe -ArgumentList "/v /t `"$CombinedOverlay`"" -Wait -PassThru -NoNewWindow).ExitCode
Remove-Item -LiteralPath $CombinedOverlay -ErrorAction SilentlyContinue
If ($LGPOExitCode -ne 0) {
    Write-Error "LGPO.exe failed to apply the Overlay (exit code $LGPOExitCode). Nothing else was changed." -ErrorAction Stop
}

# Every later step runs on its own: one failing is reported at the end and does not stop the others.
$FailedSteps = @()
If ($OfficeProblem) { $FailedSteps += $OfficeProblem }
function Invoke-Step {
    param([string]$Name, [scriptblock]$Action)
    Write-Host $Name
    Try {
        $ErrorActionPreference = "Stop"
        & $Action
    }
    Catch {
        Write-Warning "Failed: $Name $($_.Exception.Message)"
        $script:FailedSteps += $Name
    }
}

foreach ($ServiceName in $ServicesToDisable) {
    # Not every Windows release has every service.
    If (Get-Service -Name $ServiceName -ErrorAction SilentlyContinue) {
        Invoke-Step "Disabling service $ServiceName." {
            Set-Service -Name $ServiceName -StartupType Disabled
        }
    }
}

Invoke-Step "Uninstalling OneDrive." {
    $OneDriveSetup = @("$env:SystemRoot\System32\OneDriveSetup.exe", "$env:SystemRoot\SysWOW64\OneDriveSetup.exe") | Where-Object { Test-Path $_ } | Select-Object -First 1
    If ($OneDriveSetup) {
        Start-Process -FilePath $OneDriveSetup -ArgumentList "/Uninstall" -Wait
    }
}

If ($ProductKey) {
    Invoke-Step "Applying product key and activating Windows." {
        $SoftwareLicensingService = Get-CimInstance -ClassName SoftwareLicensingService
        Invoke-CimMethod -InputObject $SoftwareLicensingService -MethodName InstallProductKey -Arguments @{ ProductKey = $ProductKey } | Out-Null
        Invoke-CimMethod -InputObject $SoftwareLicensingService -MethodName RefreshLicenseStatus | Out-Null
        # Activation needs the network, which a fresh install may not have yet. Windows retries by itself.
        Try {
            Get-CimInstance -ClassName SoftwareLicensingProduct -Filter "ApplicationID='55c92734-d682-4d71-983e-d6ec3f16059f' AND PartialProductKey IS NOT NULL" |
                ForEach-Object { Invoke-CimMethod -InputObject $_ -MethodName Activate | Out-Null }
        }
        Catch {
            Write-Host "Could not activate now; Windows will activate itself when it is next online."
        }
    }
}

foreach ($FeatureName in $FeaturesToEnable) {
    # Hyper-V features go on physical machines only.
    If (($FeatureName -like "Microsoft-Hyper-V*") -and ($MachineType -ne "Physical")) {
        Write-Host "Skipping Windows feature $FeatureName on a virtual machine."
        Continue
    }
    Invoke-Step "Enabling Windows feature $FeatureName." {
        Enable-WindowsOptionalFeature -Online -FeatureName $FeatureName -All -NoRestart | Out-Null
    }
}

If (-Not($HasAppRemovalPolicy)) {
    ForEach ($App in $AppsToRemove) {
        Invoke-Step "Removing app $App." {
            $PackageFullName = (Get-AppxPackage $App).PackageFullName
            $ProvPackageFullName = (Get-AppxProvisionedPackage -Online | Where-Object {$_.DisplayName -eq $App}).PackageName
            If ($PackageFullName) {
                Remove-AppxPackage -Package $PackageFullName
            }
            If ($ProvPackageFullName) {
                Remove-AppxProvisionedPackage -Online -PackageName $ProvPackageFullName | Out-Null
            }
        }
    }
}
Else {
    Invoke-Step "Removing the Recall feature, if present." {
        # The Overlay turns Recall off by policy; also remove its optional feature where Windows offers one.
        # The lookup throws on machines where the feature does not exist.
        $Recall = $null
        Try {
            $Recall = Get-WindowsOptionalFeature -Online -FeatureName "Recall" -ErrorAction Stop
        }
        Catch {
            Write-Verbose "No Recall feature on this machine."
        }
        If ($Recall -and ($Recall.State -ne "DisabledWithPayloadRemoved")) {
            Disable-WindowsOptionalFeature -Online -FeatureName "Recall" -Remove -NoRestart
        }
    }
    Write-Host "Apps are removed by policy at the next sign-in."
}

If ($FailedSteps) {
    Write-Warning "The Overlay was applied, but these steps failed: $($FailedSteps -join '; ')"
    exit 1
}
exit 0
