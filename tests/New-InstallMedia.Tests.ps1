# Only the staging part of New-InstallMedia.ps1 runs away from Windows; formatting the stick and
# copying the Windows image need a Windows machine and are covered by the test installs.

[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter', '', Justification = 'Stand-ins for the storage cmdlets take their parameters and change nothing.')]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSShouldProcess', '', Justification = 'Stand-ins for the storage cmdlets take their parameters and change nothing.')]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Stand-ins for the storage cmdlets take their parameters and change nothing.')]
param()

BeforeAll {
    $script:Root = Split-Path $PSScriptRoot -Parent
    $script:Script = Join-Path $script:Root 'New-InstallMedia.ps1'

    $script:Lgpo = Join-Path $TestDrive 'LGPO.exe'
    Set-Content -LiteralPath $script:Lgpo -Value 'not really LGPO'
    $script:Machine = Join-Path $TestDrive 'machine.psd1'
    Set-Content -LiteralPath $script:Machine -Value "@{ ComputerName = 'STAGE-PC'; AccountName = 'stager'; TimeZone = 'UTC'; ProductKey = 'AAAAA-BBBBB-CCCCC-DDDDD-EEEEE' }"
}

Describe 'New-InstallMedia.ps1 -StagingFolder' {
    BeforeAll {
        $script:Stage = Join-Path $TestDrive 'stage'
        $arguments = @{ StagingFolder = $script:Stage; MachineFile = $script:Machine; LGPOExe = $script:Lgpo }
        & $script:Script @arguments
        $script:Payload = Join-Path $script:Stage 'customize-windows'
    }

    It 'writes the answer file for this machine at the root' {
        $xml = [System.IO.File]::ReadAllText((Join-Path $script:Stage 'autounattend.xml'))
        $xml | Should -Match '<ComputerName>STAGE-PC</ComputerName>'
        $xml | Should -Match '<Name>stager</Name>'
    }

    It 'puts <_> where the first-logon flow looks for it' -ForEach @(
        'FirstLogon.ps1', 'Customize-Windows.ps1', 'Install-Loadout.ps1', 'LoadoutTools.psm1', 'Loadout.psd1', 'Install-Office.ps1', 'OfficeTools.psm1', 'Install-Drivers.ps1', 'DriverTools.psm1', 'LGPO.exe', 'machine.psd1', 'Overlay/Machine.txt', 'Overlay/User.txt', 'Overlay/Windows11.txt', 'Overlay/Windows10.txt', 'Overlay/Office.txt'
    ) {
        Join-Path $script:Payload $_ | Should -Exist
    }

    It 'copies the Overlay unchanged' {
        foreach ($file in 'Machine.txt', 'User.txt', 'Windows11.txt', 'Windows10.txt', 'Office.txt') {
            (Get-FileHash (Join-Path $script:Payload "Overlay/$file")).Hash |
                Should -Be (Get-FileHash (Join-Path $script:Root "Overlay/$file")).Hash
        }
    }

    It 'leaves no copy of the answer file in the temp folder' {
        Join-Path ([System.IO.Path]::GetTempPath()) 'customize-windows-autounattend.xml' | Should -Not -Exist
    }

    It 'leaves out what a new machine does not need' {
        foreach ($name in 'tests', 'docs', '.git', 'AnswerFile', 'New-InstallMedia.ps1', 'New-AnswerFile.ps1') {
            Join-Path $script:Payload $name | Should -Not -Exist
        }
    }

    It 'can be run again over the same folder' {
        $arguments = @{ StagingFolder = $script:Stage; MachineFile = $script:Machine; LGPOExe = $script:Lgpo }
        { & $script:Script @arguments } | Should -Not -Throw
        Join-Path $script:Payload 'Overlay/Overlay' | Should -Not -Exist
    }
}

Describe 'New-InstallMedia.ps1 with a Driver set' {
    BeforeAll {
        $script:Drivers = Join-Path $TestDrive 'drivers'
        foreach ($file in 'net/e1.inf', 'net/e1.sys', 'gpu/setup.exe') {
            $path = Join-Path $script:Drivers $file
            New-Item -ItemType Directory -Path (Split-Path $path -Parent) -Force | Out-Null
            Set-Content -LiteralPath $path -Value $file
        }
        function Add-MachineFile {
            param([string]$Name, [string]$Drivers)
            $path = Join-Path $TestDrive $Name
            $line = if ($Drivers) { "; Drivers = '$Drivers'" } else { '' }
            Set-Content -LiteralPath $path -Value "@{ ComputerName = 'STAGE-PC'; AccountName = 'stager'; TimeZone = 'UTC'$line }"
            $path
        }
        $script:DriverStage = Join-Path $TestDrive 'driver-stage'
        $arguments = @{ StagingFolder = $script:DriverStage; MachineFile = (Add-MachineFile 'with.psd1' $script:Drivers); LGPOExe = $script:Lgpo }
        & $script:Script @arguments 3>&1 | Out-Null
    }

    It 'puts the whole Driver set where its installer looks for it' {
        foreach ($file in 'net/e1.inf', 'net/e1.sys', 'gpu/setup.exe') {
            Join-Path $script:DriverStage "customize-windows/Drivers/$file" | Should -Exist
        }
    }

    It 'warns about a folder that holds an installer and no driver package' {
        $arguments = @{ StagingFolder = $script:DriverStage; MachineFile = (Join-Path $TestDrive 'with.psd1'); LGPOExe = $script:Lgpo }
        $warnings = & $script:Script @arguments 3>&1 | Where-Object { $_ -is [System.Management.Automation.WarningRecord] }
        "$warnings" | Should -Match "'gpu' holds an installer"
        Join-Path $script:DriverStage 'customize-windows/Drivers/Drivers' | Should -Not -Exist
    }

    It 'takes a relative Drivers path from the folder the machine file is in' {
        $stage = Join-Path $TestDrive 'relative-stage'
        $arguments = @{ StagingFolder = $stage; MachineFile = (Add-MachineFile 'relative.psd1' 'drivers'); LGPOExe = $script:Lgpo }
        & $script:Script @arguments 3>&1 | Out-Null
        Join-Path $stage 'customize-windows/Drivers/net/e1.inf' | Should -Exist
    }

    It 'takes the Driver set off media rebuilt for a machine without one' {
        $arguments = @{ StagingFolder = $script:DriverStage; MachineFile = (Add-MachineFile 'without.psd1'); LGPOExe = $script:Lgpo }
        & $script:Script @arguments
        Join-Path $script:DriverStage 'customize-windows/Drivers' | Should -Not -Exist
    }

    It 'refuses to take the Driver set from the copy it is about to replace' {
        $stage = Join-Path $TestDrive 'self-stage'
        $staged = Join-Path $stage 'customize-windows/Drivers'
        $arguments = @{ StagingFolder = $stage; MachineFile = (Add-MachineFile 'first.psd1' $script:Drivers); LGPOExe = $script:Lgpo }
        & $script:Script @arguments 3>&1 | Out-Null
        $arguments.MachineFile = Add-MachineFile 'self.psd1' $staged
        { & $script:Script @arguments 3>&1 | Out-Null } | Should -Throw '*inside the staging folder*'
        Join-Path $staged 'net/e1.inf' | Should -Exist
    }

    It 'stops before touching anything when the Driver set <Name>' -ForEach @(
        @{ Name = 'is missing'; Folder = 'no-such-drivers'; Message = '*Cannot find the Driver set*' }
        @{ Name = 'holds no driver package'; Folder = 'drivers/gpu'; Message = '*no driver package (.inf)*' }
    ) {
        $stage = Join-Path $TestDrive "never-$Folder".Replace('/', '-')
        $arguments = @{ StagingFolder = $stage; MachineFile = (Add-MachineFile 'bad.psd1' $Folder); LGPOExe = $script:Lgpo }
        { & $script:Script @arguments } | Should -Throw $Message
        $stage | Should -Not -Exist
    }
}

Describe 'New-InstallMedia.ps1 -Media' {
    BeforeAll {
        # Media built earlier for one machine, with Windows (a stand-in) and that machine's Driver set on it.
        function New-OldMedia {
            param([string]$Name)
            $media = Join-Path $TestDrive $Name
            New-Item -ItemType Directory -Path (Join-Path $media 'sources') -Force | Out-Null
            Set-Content -LiteralPath (Join-Path $media 'sources/install.swm') -Value 'windows'
            $drivers = Join-Path $TestDrive "$Name-old-drivers/old"
            New-Item -ItemType Directory -Path $drivers -Force | Out-Null
            Set-Content -LiteralPath (Join-Path $drivers 'old.inf') -Value 'old'
            $old = Join-Path $TestDrive "$Name-old.psd1"
            Set-Content -LiteralPath $old -Value "@{ ComputerName = 'OLD-PC'; AccountName = 'olduser'; TimeZone = 'UTC'; Drivers = '$(Split-Path $drivers -Parent)' }"
            & $script:Script -StagingFolder $media -MachineFile $old -LGPOExe $script:Lgpo
            $media
        }
        $script:NewDrivers = Join-Path $TestDrive 'new-drivers'
        New-Item -ItemType Directory -Path (Join-Path $script:NewDrivers 'net') -Force | Out-Null
        Set-Content -LiteralPath (Join-Path $script:NewDrivers 'net/new.inf') -Value 'new'
        $script:NewMachine = Join-Path $TestDrive 'machine.new.psd1'
        Set-Content -LiteralPath $script:NewMachine -Value "@{ ComputerName = 'NEW-PC'; AccountName = 'newuser'; TimeZone = 'UTC'; Drivers = '$script:NewDrivers' }"

        $script:Media = New-OldMedia 'media'
        & $script:Script -Media $script:Media -MachineFile $script:NewMachine -LGPOExe $script:Lgpo
    }

    It 'writes the answer file for the new machine' {
        $xml = [System.IO.File]::ReadAllText((Join-Path $script:Media 'autounattend.xml'))
        $xml | Should -Match '<ComputerName>NEW-PC</ComputerName>'
        $xml | Should -Not -Match 'OLD-PC'
    }

    It 'replaces the machine file' {
        (Get-Content -LiteralPath (Join-Path $script:Media 'customize-windows/machine.psd1') -Raw) | Should -Match 'NEW-PC'
    }

    It 'replaces the Driver set whole' {
        Join-Path $script:Media 'customize-windows/Drivers/net/new.inf' | Should -Exist
        Join-Path $script:Media 'customize-windows/Drivers/old' | Should -Not -Exist
    }

    It 'leaves Windows on the media alone' {
        Get-Content -LiteralPath (Join-Path $script:Media 'sources/install.swm') | Should -Be 'windows'
    }

    It 'takes the old machine file off when given none' {
        $media = New-OldMedia 'no-machine'
        Mock Read-Host { 'PROMPT-PC' } -ParameterFilter { $Prompt -eq 'ComputerName' }
        Mock Read-Host { 'prompted' } -ParameterFilter { $Prompt -eq 'AccountName' }
        Mock Read-Host { 'UTC' } -ParameterFilter { $Prompt -eq 'TimeZone' }
        & $script:Script -Media $media -LGPOExe $script:Lgpo
        Join-Path $media 'customize-windows/machine.psd1' | Should -Not -Exist
        Join-Path $media 'customize-windows/Drivers' | Should -Not -Exist
        [System.IO.File]::ReadAllText((Join-Path $media 'autounattend.xml')) | Should -Match '<ComputerName>PROMPT-PC</ComputerName>'
    }

    It 'refuses a folder that is not Windows install media, changing nothing' {
        $folder = Join-Path $TestDrive 'not-media'
        New-Item -ItemType Directory -Path $folder | Out-Null
        { & $script:Script -Media $folder -MachineFile $script:NewMachine -LGPOExe $script:Lgpo } | Should -Throw '*not Windows install media*'
        Get-ChildItem -LiteralPath $folder | Should -BeNullOrEmpty
    }

    It 'refuses media that does not exist' {
        { & $script:Script -Media (Join-Path $TestDrive 'absent') -MachineFile $script:NewMachine -LGPOExe $script:Lgpo } | Should -Throw '*Cannot find the install media*'
    }

    It 'refuses to take the Driver set from the copy it is about to replace' {
        $media = New-OldMedia 'self-media'
        $self = Join-Path $TestDrive 'self-media.psd1'
        Set-Content -LiteralPath $self -Value "@{ ComputerName = 'NEW-PC'; AccountName = 'newuser'; TimeZone = 'UTC'; Drivers = '$(Join-Path $media 'customize-windows/Drivers')' }"
        { & $script:Script -Media $media -MachineFile $self -LGPOExe $script:Lgpo } | Should -Throw '*inside the install media*'
        Join-Path $media 'customize-windows/Drivers/old/old.inf' | Should -Exist
    }
}

Describe 'New-InstallMedia.ps1 safety' {
    It 'does not mistake LGPO.exe in an earlier staging folder for the one to copy' {
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($script:Script, [ref]$null, [ref]$null)
        $find = $ast.Find({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $args[0].Name -eq 'Find-LGPO' }, $true)
        $find.Extent.Text | Should -Match 'customize-windows'
    }

    It 'stops before touching anything when LGPO.exe is given but missing' {
        $stage = Join-Path $TestDrive 'never'
        $arguments = @{ StagingFolder = $stage; MachineFile = $script:Machine; LGPOExe = (Join-Path $TestDrive 'absent.exe') }
        { & $script:Script @arguments } | Should -Throw '*LGPO*'
        $stage | Should -Not -Exist
    }

    It 'refuses to build a stick anywhere but Windows' -Skip:($env:OS -eq 'Windows_NT') {
        $arguments = @{ IsoPath = (Join-Path $TestDrive 'windows.iso'); DiskNumber = 99; MachineFile = $script:Machine; LGPOExe = $script:Lgpo }
        { & $script:Script @arguments } | Should -Throw '*Windows*'
    }
}

Describe 'New-InstallMedia.ps1 finding LGPO.exe' {
    BeforeAll {
        # A clone in a folder called customize-windows, as git names it.
        $script:Clone = Join-Path $TestDrive 'clone/customize-windows'
        New-Item -ItemType Directory -Path $script:Clone -Force | Out-Null
        foreach ($item in Get-ChildItem -LiteralPath $script:Root -File | Where-Object { $_.Extension -in '.ps1', '.psm1' -or $_.Name -eq 'Loadout.psd1' }) {
            Copy-Item -LiteralPath $item.FullName -Destination $script:Clone
        }
        foreach ($folder in 'Overlay', 'AnswerFile') {
            Copy-Item -LiteralPath (Join-Path $script:Root $folder) -Destination $script:Clone -Recurse
        }
        # What an earlier staging folder inside the clone leaves, and what the download unpacks to.
        foreach ($place in @{ Folder = 'answer/customize-windows'; Text = 'staged' }, @{ Folder = 'LGPO_30'; Text = 'downloaded' }) {
            $folder = Join-Path $script:Clone $place.Folder
            New-Item -ItemType Directory -Path $folder -Force | Out-Null
            Set-Content -LiteralPath (Join-Path $folder 'LGPO.exe') -Value $place.Text
        }
    }

    It 'uses the downloaded copy, not a staged one, in a clone called customize-windows' {
        Mock Invoke-WebRequest { throw 'It tried to download LGPO.' }
        $stage = Join-Path $TestDrive 'lgpo-stage'
        & (Join-Path $script:Clone 'New-InstallMedia.ps1') -StagingFolder $stage -MachineFile $script:Machine
        Get-Content -LiteralPath (Join-Path $stage 'customize-windows/LGPO.exe') | Should -Be 'downloaded'
    }
}

Describe 'Clear-DiskToMbr' {
    BeforeAll {
        # Only this function is loaded from the script, and every storage cmdlet it uses is replaced by a
        # stand-in that works on $script:Fake, so no real disk is touched.
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($script:Script, [ref]$null, [ref]$null)
        $function = $ast.Find({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Clear-DiskToMbr' }, $true)
        . ([scriptblock]::Create($function.Extent.Text))

        function Get-Disk { [CmdletBinding()] param($Number) [pscustomobject]@{ Number = $Number; PartitionStyle = $script:Fake.Style } }
        function Clear-Disk {
            [CmdletBinding(SupportsShouldProcess = $true)] param($Number, [switch]$RemoveData, [switch]$RemoveOEM)
            $script:Fake.Calls += 'Clear'
            if ($script:Fake.ClearFails) { Write-Error 'The disk is write protected.' } else { $script:Fake.Style = $script:Fake.AfterClear }
        }
        function Initialize-Disk {
            [CmdletBinding()] param($Number, $PartitionStyle)
            $script:Fake.Calls += 'Initialize'
            if ($script:Fake.Style -ne 'RAW') { Write-Error 'The disk has already been initialized.' } else { $script:Fake.Style = $PartitionStyle }
        }
        function Set-Disk {
            [CmdletBinding()] param($Number, $PartitionStyle)
            $script:Fake.Calls += 'Convert'
            if (-not $script:Fake.Stuck) { $script:Fake.Style = $PartitionStyle }
        }
    }

    It 'makes a <Before> disk that clears to <AfterClear> into MBR' -ForEach @(
        @{ Before = 'RAW'; AfterClear = 'RAW'; Calls = @('Initialize') }
        @{ Before = 'GPT'; AfterClear = 'RAW'; Calls = @('Clear', 'Initialize') }
        @{ Before = 'GPT'; AfterClear = 'GPT'; Calls = @('Clear', 'Convert') }
        @{ Before = 'MBR'; AfterClear = 'MBR'; Calls = @('Clear') }
    ) {
        $script:Fake = @{ Style = $Before; AfterClear = $AfterClear; ClearFails = $false; Stuck = $false; Calls = @() }
        Clear-DiskToMbr -DiskNumber 7
        $script:Fake.Style | Should -Be 'MBR'
        $script:Fake.Calls | Should -Be $Calls
    }

    It 'stops at the first storage error' {
        $script:Fake = @{ Style = 'GPT'; AfterClear = 'GPT'; ClearFails = $true; Stuck = $false; Calls = @() }
        { Clear-DiskToMbr -DiskNumber 7 } | Should -Throw '*write protected*'
        $script:Fake.Calls | Should -Be @('Clear')
    }

    It 'stops when the disk does not become MBR' {
        $script:Fake = @{ Style = 'GPT'; AfterClear = 'GPT'; ClearFails = $false; Stuck = $true; Calls = @() }
        { Clear-DiskToMbr -DiskNumber 7 } | Should -Throw '*GPT instead of MBR*'
    }
}
