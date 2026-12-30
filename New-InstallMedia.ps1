<#
.SYNOPSIS
    Builds Windows install media for one machine: an unmodified Windows image plus the answer file and this project.

.DESCRIPTION
    With -IsoPath, run on Windows from an elevated PowerShell window. The script erases a USB stick,
    copies the contents of an unmodified Enterprise ISO onto it (splitting the install image with DISM
    when it is too big for FAT32; the image's contents are not changed), and then adds:

        autounattend.xml                 written by New-AnswerFile.ps1 for this machine
        customize-windows\               FirstLogon.ps1, Customize-Windows.ps1, the Loadout and its
                                         installer, the Office installer, the Overlay, LGPO.exe,
                                         the machine file and, when the machine file names one,
                                         the Driver set (in Drivers\) with its installer

    With -Media, it puts those additions on install media this script built earlier, replacing the
    ones there: the stick is not erased and Windows is not copied again. Use it to move a stick to
    another machine, or to bring its scripts and Overlay up to date. It needs no elevation.

    With -StagingFolder, it writes only those additions into a folder. That folder, made into an ISO
    and attached to a virtual machine as a second DVD drive beside the unmodified Windows ISO, gives
    the same install there:

        Windows (needs the Windows ADK):  oscdimg -u2 -udfver102 <folder> answer.iso
        macOS:                            hdiutil makehybrid -iso -joliet -o answer.iso <folder>

.EXAMPLE
    .\New-InstallMedia.ps1 -IsoPath C:\iso\windows.iso -MachineFile .\machine.psd1

.EXAMPLE
    .\New-InstallMedia.ps1 -Media E:\ -MachineFile .\machine.laptop.psd1

.EXAMPLE
    ./New-InstallMedia.ps1 -StagingFolder ./answer -MachineFile ./machine.psd1
#>
[CmdletBinding(DefaultParameterSetName = "Usb")]
param (
    # An unmodified Windows Enterprise ISO.
    [Parameter(Mandatory = $true, ParameterSetName = "Usb")]
    [string]$IsoPath,

    # The USB disk to erase, as numbered by Get-Disk. Asked for when left out.
    [Parameter(ParameterSetName = "Usb")]
    [int]$DiskNumber = -1,

    # Write only the answer file and this project into this folder, for a virtual machine.
    [Parameter(Mandatory = $true, ParameterSetName = "Staging")]
    [string]$StagingFolder,

    # Install media built earlier (its drive or folder root): replace its answer file and customize-windows
    # folder for this machine, leaving Windows on it as it is.
    [Parameter(Mandatory = $true, ParameterSetName = "Media")]
    [string]$Media,

    # Per-machine values (see machine.example.psd1). Anything missing is asked for.
    [string]$MachineFile,

    # LGPO.exe to put on the media. Found beside this script or downloaded from Microsoft when left out.
    [string]$LGPOExe
)

$ErrorActionPreference = "Stop"

$LGPODownloadLocation = "https://download.microsoft.com/download/8/5/C/85C25433-A1B0-4FFA-9429-7E023E7DA8D8/LGPO.zip"
$PayloadFiles = "FirstLogon.ps1", "Customize-Windows.ps1", "Install-Loadout.ps1", "LoadoutTools.psm1", "Loadout.psd1", "Install-Office.ps1", "OfficeTools.psm1", "Install-Drivers.ps1", "DriverTools.psm1"
# FAT32 cannot hold a file of 4 GB or more, and Windows will not format a FAT32 volume above 32 GB,
# so bigger sticks get a partition safely under that.
$Fat32MaxFileSize = 4GB - 1
$Fat32MaxVolumeSize = 31GB

function Find-LGPO {
    # Copies inside an earlier staging folder do not count: copying one onto itself fails.
    # Only the path below this script is looked at, as this project's own folder is usually called customize-windows too.
    (Get-ChildItem -Path $PSScriptRoot -File -Filter "LGPO.exe" -Recurse |
        Where-Object { $_.FullName.Substring($PSScriptRoot.Length) -notmatch '[\\/]customize-windows[\\/]' } | Select-Object -First 1).FullName
}

# Adds the answer file and this project to the root of the media (or the staging folder).
function Add-AnswerFileAndProject {
    param([string]$MediaRoot)

    $Payload = Join-Path $MediaRoot "customize-windows"
    New-Item -ItemType Directory -Path $Payload -Force | Out-Null

    Copy-Item -LiteralPath $AnswerFile -Destination (Join-Path $MediaRoot "autounattend.xml") -Force

    foreach ($File in $PayloadFiles) {
        Copy-Item -LiteralPath (Join-Path $PSScriptRoot $File) -Destination $Payload -Force
    }
    # Replace any Overlay from an earlier run; copying a folder onto an existing one would nest it.
    $PayloadOverlay = Join-Path $Payload "Overlay"
    If (Test-Path -LiteralPath $PayloadOverlay) {
        Remove-Item -LiteralPath $PayloadOverlay -Recurse -Force
    }
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot "Overlay") -Destination $PayloadOverlay -Recurse
    Copy-Item -LiteralPath $LGPOExe -Destination (Join-Path $Payload "LGPO.exe") -Force
    # A machine file from an earlier run does not stay behind for a machine given without one: its product
    # key, Loadout choices and Office block belong to another machine.
    $PayloadMachineFile = Join-Path $Payload "machine.psd1"
    If ($MachineFile) {
        Copy-Item -LiteralPath $MachineFile -Destination $PayloadMachineFile -Force
    }
    ElseIf (Test-Path -LiteralPath $PayloadMachineFile) {
        Remove-Item -LiteralPath $PayloadMachineFile -Force
    }
    # The Driver set is replaced whole, like the Overlay, and one from an earlier run does not stay behind.
    $PayloadDrivers = Join-Path $Payload "Drivers"
    If (Test-Path -LiteralPath $PayloadDrivers) {
        Remove-Item -LiteralPath $PayloadDrivers -Recurse -Force
    }
    If ($DriverSet) {
        Write-Host "Copying the Driver set ($($DriverSet.InfCount) driver package(s))."
        Copy-Item -LiteralPath $DriverSet.Path -Destination $PayloadDrivers -Recurse
    }
}

# The storage cmdlets below are given -ErrorAction Stop one by one: they come from a module, and do not see
# this script's $ErrorActionPreference.

# Windows only: erases a disk and leaves it with an empty MBR partition table.
function Clear-DiskToMbr {
    param([int]$DiskNumber)

    If ((Get-Disk -Number $DiskNumber -ErrorAction Stop).PartitionStyle -ne "RAW") {
        Clear-Disk -Number $DiskNumber -RemoveData -RemoveOEM -Confirm:$false -ErrorAction Stop
    }
    # A cleared disk is not always a blank one: a removable stick can keep its partition table, now empty.
    $Style = (Get-Disk -Number $DiskNumber -ErrorAction Stop).PartitionStyle
    If ($Style -eq "RAW") {
        Initialize-Disk -Number $DiskNumber -PartitionStyle MBR -ErrorAction Stop
    }
    ElseIf ($Style -ne "MBR") {
        Set-Disk -Number $DiskNumber -PartitionStyle MBR -ErrorAction Stop
    }
    $Style = (Get-Disk -Number $DiskNumber -ErrorAction Stop).PartitionStyle
    If ($Style -ne "MBR") {
        throw "Disk $DiskNumber is erased, but Windows left it as $Style instead of MBR, so it cannot be made into install media."
    }
}

# Windows only: erases a USB disk and copies the ISO onto it.
function Initialize-UsbInstallMedia {
    param([string]$IsoPath, [int]$DiskNumber)

    # Only USB disks are ever offered or accepted, and never one that Windows is running from.
    $UsbDisks = @(Get-Disk -ErrorAction Stop | Where-Object { ($_.BusType -eq "USB") -and -Not($_.IsBoot) -and -Not($_.IsSystem) })
    If (-Not($UsbDisks)) {
        throw "No USB disk found."
    }
    Write-Host "USB disks:"
    $UsbDisks | Format-Table Number, FriendlyName, @{ Name = "Size (GB)"; Expression = { [math]::Round($_.Size / 1GB, 1) } }, PartitionStyle -AutoSize | Out-Host
    If ($DiskNumber -lt 0) {
        $Answer = Read-Host -Prompt "Number of the disk to erase"
        If ($Answer -notmatch '^\d+$') {
            throw "'$Answer' is not a disk number. Nothing was changed."
        }
        $DiskNumber = [int]$Answer
    }
    $Disk = $UsbDisks | Where-Object { $_.Number -eq $DiskNumber }
    If (-Not($Disk)) {
        throw "Disk $DiskNumber is not a USB disk. Nothing was changed."
    }

    # Mount and check the ISO before erasing anything.
    $WasMounted = (Get-DiskImage -ImagePath $IsoPath -ErrorAction Stop).Attached
    $Image = Mount-DiskImage -ImagePath $IsoPath -PassThru -ErrorAction Stop
    Try {
        $IsoLetter = ($Image | Get-Volume).DriveLetter
        If (-Not($IsoLetter)) {
            throw "Windows did not give the mounted ISO a drive letter. Nothing was changed."
        }
        $IsoRoot = "${IsoLetter}:\"
        $InstallImages = @(Get-ChildItem -LiteralPath (Join-Path $IsoRoot "sources") -File | Where-Object { $_.Name -in "install.wim", "install.esd" })
        If (-Not($InstallImages)) {
            throw "$IsoPath has no sources\install.wim or install.esd, so it is not Windows install media. Nothing was changed."
        }
        $ImagesToSplit = @($InstallImages | Where-Object { $_.Length -gt $Fat32MaxFileSize })
        If ($ImagesToSplit | Where-Object { $_.Extension -ne ".wim" }) {
            throw "The install image in $IsoPath is too big for FAT32 and is not a .wim, so it cannot be split. Nothing was changed."
        }

        $IsoSize = (Get-ChildItem -LiteralPath $IsoRoot -Recurse -File | Measure-Object -Property Length -Sum).Sum
        $DriverSetSize = 0
        If ($DriverSet) { $DriverSetSize = $DriverSet.Size }
        $Capacity = [math]::Min($Disk.Size, $Fat32MaxVolumeSize)
        If (($IsoSize + $DriverSetSize) -gt ($Capacity * 0.95)) {
            throw "The ISO holds $([math]::Round($IsoSize / 1GB, 1)) GB and the Driver set $([math]::Round($DriverSetSize / 1GB, 1)) GB, which will not fit on disk $($Disk.Number). Nothing was changed."
        }

        Write-Warning "Everything on disk $($Disk.Number) ($($Disk.FriendlyName), $([math]::Round($Disk.Size / 1GB, 1)) GB) will be erased."
        $ExistingDrives = @(Get-Partition -DiskNumber $Disk.Number -ErrorAction SilentlyContinue | Where-Object DriveLetter | ForEach-Object { "$($_.DriveLetter):" })
        If ($ExistingDrives) {
            Write-Warning "It currently holds drive(s) $($ExistingDrives -join ', ')."
        }
        If ($DriverSet -and ($ExistingDrives | Where-Object { $DriverSet.Path.StartsWith($_, [StringComparison]::OrdinalIgnoreCase) })) {
            throw "The Driver set at $($DriverSet.Path) is on the disk that would be erased. Copy it somewhere else first. Nothing was changed."
        }
        If ((Read-Host -Prompt "Type ERASE $($Disk.Number) to continue") -cne "ERASE $($Disk.Number)") {
            throw "Not confirmed. Nothing was changed."
        }

        Write-Host "Erasing and formatting disk $($Disk.Number)."
        Clear-DiskToMbr -DiskNumber $Disk.Number
        $PartitionArguments = @{ DiskNumber = $Disk.Number; IsActive = $true; AssignDriveLetter = $true }
        If ($Disk.Size -gt $Fat32MaxVolumeSize) {
            $PartitionArguments.Size = $Fat32MaxVolumeSize
        }
        Else {
            $PartitionArguments.UseMaximumSize = $true
        }
        $Partition = New-Partition @PartitionArguments -ErrorAction Stop
        Format-Volume -Partition $Partition -FileSystem FAT32 -NewFileSystemLabel "WININSTALL" -ErrorAction Stop | Out-Null
        $MediaLetter = (Get-Partition -DiskNumber $Disk.Number -PartitionNumber $Partition.PartitionNumber -ErrorAction Stop).DriveLetter
        If (-Not($MediaLetter) -or ($MediaLetter -eq [char]0)) {
            throw "Windows did not give the new partition a drive letter. The stick is erased and formatted but empty; assign a letter in Disk Management and run this again."
        }
        $MediaRoot = "${MediaLetter}:\"

        Write-Host "Copying Windows from the ISO."
        # /A-:R clears the read-only attribute that files on an ISO carry. /R and /W stop robocopy retrying a failing stick for ever.
        $RobocopyArguments = @($IsoRoot, $MediaRoot, "/E", "/A-:R", "/R:1", "/W:1", "/NFL", "/NDL", "/NJH", "/NJS", "/NP")
        If ($ImagesToSplit) {
            $RobocopyArguments += @("/XF") + @($ImagesToSplit | ForEach-Object { $_.Name })
        }
        & robocopy.exe @RobocopyArguments | Out-Host
        # Robocopy exit codes below 8 mean success.
        If ($LASTEXITCODE -ge 8) {
            throw "Copying the ISO contents failed (robocopy exit code $LASTEXITCODE)."
        }

        foreach ($ImageToSplit in $ImagesToSplit) {
            Write-Host "Splitting $($ImageToSplit.Name) to fit FAT32. Its contents are not changed."
            $SplitName = [System.IO.Path]::ChangeExtension($ImageToSplit.Name, ".swm")
            & dism.exe /Split-Image "/ImageFile:$($ImageToSplit.FullName)" "/SWMFile:$(Join-Path (Join-Path $MediaRoot 'sources') $SplitName)" /FileSize:3800 | Out-Host
            If ($LASTEXITCODE -ne 0) {
                throw "Splitting the install image failed (DISM exit code $LASTEXITCODE)."
            }
        }
    }
    Finally {
        # Leave the ISO mounted if the owner had it mounted already.
        If (-Not($WasMounted)) {
            Dismount-DiskImage -ImagePath $IsoPath | Out-Null
        }
    }

    Add-AnswerFileAndProject -MediaRoot $MediaRoot
    Write-Host "Install media is ready on $MediaRoot"
}

# --- Checks that need nothing changed yet ---

If ($PSCmdlet.ParameterSetName -eq "Usb") {
    If ($env:OS -ne "Windows_NT") {
        throw "Building a USB stick needs Windows. Use -StagingFolder to prepare the answer file and customize-windows folder elsewhere."
    }
    $Identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    If (-Not((New-Object Security.Principal.WindowsPrincipal $Identity).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator))) {
        throw "This script must be run from an elevated PowerShell window."
    }
    If (-Not(Test-Path -LiteralPath $IsoPath)) {
        throw "Cannot find the ISO at $IsoPath."
    }
    $IsoPath = (Resolve-Path -LiteralPath $IsoPath).Path
}

If ($PSCmdlet.ParameterSetName -eq "Media") {
    If (-Not(Test-Path -LiteralPath $Media -PathType Container)) {
        throw "Cannot find the install media at $Media."
    }
    $Media = (Resolve-Path -LiteralPath $Media).ProviderPath
    # Only media that already holds Windows is updated, so a mistyped drive letter changes nothing.
    $MediaSources = Join-Path $Media "sources"
    If (-Not(Test-Path -LiteralPath $MediaSources -PathType Container) -or
        -Not(Get-ChildItem -LiteralPath $MediaSources -File | Where-Object { $_.Name -in "install.wim", "install.esd", "install.swm" })) {
        throw "$Media has no sources\install.wim, install.esd or install.swm, so it is not Windows install media. Build it with -IsoPath. Nothing was changed."
    }
}

# Where the answer file and customize-windows folder go when the media is not built from scratch.
$Target = $null
$TargetName = $null
If ($PSCmdlet.ParameterSetName -eq "Staging") { $Target = $StagingFolder; $TargetName = "staging folder" }
If ($PSCmdlet.ParameterSetName -eq "Media") { $Target = $Media; $TargetName = "install media" }

If ($MachineFile -and -Not(Test-Path -LiteralPath $MachineFile)) {
    throw "Cannot find the machine file at $MachineFile."
}

# The Driver set, when the machine file names one. A folder that is missing or holds no driver package
# stops the build here, before anything is downloaded, written or erased.
$DriverSet = $null
If ($MachineFile) {
    Import-Module (Join-Path $PSScriptRoot "DriverTools.psm1") -Force
    $MachineFilePath = (Resolve-Path -LiteralPath $MachineFile).ProviderPath
    $DriverFolder = Read-DriverSetting -Machine (Import-PowerShellDataFile -LiteralPath $MachineFilePath) -MachineFolder (Split-Path $MachineFilePath -Parent)
    If ($DriverFolder) {
        $DriverSet = Test-DriverSet -Path $DriverFolder
        # The copy on the media is replaced whole, so the media's own copy cannot be the source.
        If ($Target) {
            $StagedDrivers = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath((Join-Path (Join-Path $Target "customize-windows") "Drivers"))
            If (($DriverSet.Path + [System.IO.Path]::DirectorySeparatorChar).StartsWith($StagedDrivers + [System.IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase)) {
                throw "The Driver set at $($DriverSet.Path) is the copy inside the $TargetName, which this run replaces. Name the folder it was copied from. Nothing was changed."
            }
        }
        foreach ($Folder in $DriverSet.InstallerOnly) {
            Write-Warning "Driver set: '$Folder' holds an installer and no driver package (.inf), so it will do nothing on the new machine. Extract the driver from the installer, or run the installer yourself afterwards."
        }
    }
}

# Updated media must have room for the new Driver set once the old one is gone.
If ($Media -and $DriverSet) {
    $OldDrivers = Join-Path (Join-Path $Media "customize-windows") "Drivers"
    $OldDriversSize = 0
    If (Test-Path -LiteralPath $OldDrivers) {
        $OldDriversSize = [long](Get-ChildItem -LiteralPath $OldDrivers -Recurse -File | Measure-Object -Property Length -Sum).Sum
    }
    # The volume the media is on: the drive whose root is the longest match for its path.
    $Volume = [System.IO.DriveInfo]::GetDrives() | Where-Object {
        $_.IsReady -and ($Media + [System.IO.Path]::DirectorySeparatorChar).StartsWith($_.RootDirectory.FullName, [StringComparison]::OrdinalIgnoreCase)
    } | Sort-Object { $_.RootDirectory.FullName.Length } -Descending | Select-Object -First 1
    If ($Volume -and (($DriverSet.Size - $OldDriversSize + 50MB) -gt $Volume.AvailableFreeSpace)) {
        throw "The Driver set holds $([math]::Round($DriverSet.Size / 1GB, 2)) GB and $Media has $([math]::Round(($Volume.AvailableFreeSpace + $OldDriversSize) / 1GB, 2)) GB free for it, so it will not fit. Nothing was changed."
    }
}

If ($LGPOExe) {
    If (-Not(Test-Path -LiteralPath $LGPOExe)) {
        throw "Cannot find LGPO.exe at $LGPOExe."
    }
}
Else {
    $LGPOExe = Find-LGPO
    If (-Not($LGPOExe)) {
        Write-Host "Downloading LGPO from Microsoft."
        $LGPOzip = Join-Path $PSScriptRoot "LGPO.zip"
        Invoke-WebRequest -Uri $LGPODownloadLocation -OutFile $LGPOzip -UseBasicParsing
        Expand-Archive -LiteralPath $LGPOzip -DestinationPath $PSScriptRoot -Force
        $LGPOExe = Find-LGPO
    }
    If (-Not($LGPOExe)) {
        throw "Could not find or download LGPO.exe. Its location can be given using the -LGPOExe parameter."
    }
}

# Write the answer file now, so any question or mistake about the per-machine values comes before a disk is erased.
$AnswerFile = Join-Path ([System.IO.Path]::GetTempPath()) "customize-windows-autounattend.xml"
$AnswerFileArguments = @{ OutFile = $AnswerFile }
If ($MachineFile) { $AnswerFileArguments.MachineFile = $MachineFile }
& (Join-Path $PSScriptRoot "New-AnswerFile.ps1") @AnswerFileArguments

Try {
    If ($PSCmdlet.ParameterSetName -eq "Staging") {
        Add-AnswerFileAndProject -MediaRoot $StagingFolder
        Write-Host "Wrote the answer file and customize-windows folder to $StagingFolder."
    }
    ElseIf ($PSCmdlet.ParameterSetName -eq "Media") {
        Add-AnswerFileAndProject -MediaRoot $Media
        Write-Host "Replaced the answer file and customize-windows folder on $Media. Windows on it was left as it was."
    }
    Else {
        Initialize-UsbInstallMedia -IsoPath $IsoPath -DiskNumber $DiskNumber
    }
}
Finally {
    # It holds the account name; do not leave it in the temp folder.
    Remove-Item -LiteralPath $AnswerFile -Force -ErrorAction SilentlyContinue
}

