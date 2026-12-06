param (
    # Windows product key. If not specified, product key will not be changed.
    $ProductKey,

    # Absolute path to LGPO.exe.
    # If not specified, this script will attempt to download LGPO.zip from Microsoft.
    $LGPOExe,

    # Directory holding the Overlay as LGPO text files (Machine.txt and User.txt).
    $OverlayPath = (Join-Path $PSScriptRoot "Overlay"),

    # Array of Windows Optional Features to enable.
    # There is an additional check for Hyper-V to ensure the machine is not a VM, so if you want nested virt, no-op that check below.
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

$OverlayFiles = @("Machine.txt", "User.txt") | ForEach-Object { Join-Path $OverlayPath $_ }
foreach ($OverlayFile in $OverlayFiles) {
    If (-Not(Test-Path $OverlayFile)) {
        Write-Error "Cannot find Overlay file at $OverlayFile. The directory can be overridden using the -OverlayPath parameter." -ErrorAction Stop
    }
}

$ComputerInfo = Get-ComputerInfo

If ($ComputerInfo.OsName -like "*Windows Server*") {
    Write-Error "This script does not support Windows Server." -ErrorAction Stop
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
        Invoke-WebRequest -Uri $LGPODownloadLocation -OutFile $LGPOzip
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

Write-Host "Applying the Overlay."
foreach ($OverlayFile in $OverlayFiles) {
    & $LGPOExe /v /t $OverlayFile
    If ($LASTEXITCODE -ne 0) {
        Write-Error "LGPO.exe failed to apply $OverlayFile (exit code $LASTEXITCODE)." -ErrorAction Stop
    }
}

Write-Host "Disabling uneccessary services."
foreach ($ServiceName in $ServicesToDisable) {
    Set-Service -Name $ServiceName -StartupType Disabled
}

If ($ProductKey) {
    Write-Host "Applying product key and activating Windows."
    $ComputerName = Get-Content Env:COMPUTERNAME
    $SoftwareLicensingService = Get-WmiObject -Query "Select * From SoftwareLicensingService" -ComputerName $ComputerName
    $SoftwareLicensingService.InstallProductKey($ProductKey)
    $SoftwareLicensingService.RefreshLicenseStatus()
}

Write-Host "Enabling additional Windows features."
foreach ($FeatureName in $FeaturesToEnable) {
    Enable-WindowsOptionalFeature -Online -FeatureName $FeatureName -NoRestart
    # If it's Hyper-V, then also check to see if this is a physical machine.
    If (($FeatureName -eq "Microsoft-Hyper-V") -and ($MachineType -eq "Physical")) {
        Enable-WindowsOptionalFeature -Online -FeatureName $FeatureName -All -NoRestart
    }
}

If (-Not($HasAppRemovalPolicy)) {
    Write-Host "Removing AppX packages."
    ForEach ($App in $AppsToRemove) {
        $PackageFullName = (Get-AppxPackage $App).PackageFullName
        $ProvPackageFullName = (Get-AppxProvisionedPackage -Online | Where-Object {$_.DisplayName -eq $App}).PackageName
        If ($PackageFullName) {
            Write-Host "Removing Package: $App"
            Remove-AppxPackage -package $PackageFullName
        }
        Else {
            Write-Host "Unable to find package: $App"
        }
        If ($ProvPackageFullName) {
            Write-Host "Removing Provisioned Package: $ProvPackageFullName"
            Remove-AppxProvisionedPackage -online -packagename $ProvPackageFullName
        }
        Else {
            Write-Host "Unable to find provisioned package: $App"
        }
    }
}
Else {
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
        Write-Host "Removing the Recall feature."
        Disable-WindowsOptionalFeature -Online -FeatureName "Recall" -Remove -NoRestart
    }
    Write-Host "Apps are removed by policy at the next sign-in."
}

$OneDriveSetup = @("$env:SystemRoot\System32\OneDriveSetup.exe", "$env:SystemRoot\SysWOW64\OneDriveSetup.exe") | Where-Object { Test-Path $_ } | Select-Object -First 1
If ($OneDriveSetup) {
    Write-Host "Uninstalling OneDrive."
    & $OneDriveSetup /Uninstall
}
