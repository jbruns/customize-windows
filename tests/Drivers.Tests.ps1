# The Driver set: what the machine file says about it, what the media build checks, and what is made of
# pnputil's answers. Installing drivers needs Windows and is covered by the test installs; everything
# here runs anywhere.

BeforeAll {
    $script:Root = Split-Path $PSScriptRoot -Parent
    Import-Module (Join-Path $script:Root 'DriverTools.psm1') -Force

    # Makes a folder of files, each given as a path relative to it.
    function Add-Folder {
        param([string]$Name, [string[]]$File = @())
        $folder = Join-Path $TestDrive $Name
        New-Item -ItemType Directory -Path $folder -Force | Out-Null
        foreach ($relative in $File) {
            $path = Join-Path $folder $relative
            New-Item -ItemType Directory -Path (Split-Path $path -Parent) -Force | Out-Null
            Set-Content -LiteralPath $path -Value '0123456789' -NoNewline
        }
        $folder
    }
}

Describe 'Read-DriverSetting' {
    It 'returns nothing for a machine with no Driver set' {
        Read-DriverSetting -Machine @{ ComputerName = 'PC' } | Should -BeNullOrEmpty
        Read-DriverSetting | Should -BeNullOrEmpty
    }

    It 'returns a full path as it is' {
        $folder = Add-Folder 'full'
        Read-DriverSetting -Machine @{ Drivers = $folder } -MachineFolder (Join-Path $TestDrive 'elsewhere') | Should -Be $folder
    }

    It 'takes a relative path from the folder the machine file is in' {
        $folder = Add-Folder 'beside/drivers'
        Read-DriverSetting -Machine @{ Drivers = 'drivers' } -MachineFolder (Join-Path $TestDrive 'beside') | Should -Be $folder
    }

    It 'rejects <Name>' -ForEach @(
        @{ Name = 'an empty value'; Value = '  ' }
        @{ Name = 'several folders'; Value = 'a', 'b' }
        @{ Name = 'a value that is not a path'; Value = @{ Path = 'a' } }
    ) {
        { Read-DriverSetting -Machine @{ Drivers = $Value } -MachineFolder $TestDrive } | Should -Throw '*Drivers*one folder*'
    }
}

Describe 'Get-DriverSetInf' {
    It 'finds every driver package in the folder and below it, in a steady order' {
        $folder = Add-Folder 'find' 'net/e1.inf', 'net/e1.sys', 'thunderbolt/x64/tbt.INF', 'readme.txt'
        $found = @(Get-DriverSetInf -Path $folder)
        $found.Name | Should -Be 'e1.inf', 'tbt.INF'
    }

    It 'does not take a disc autorun file for a driver' {
        $folder = Add-Folder 'autorun' 'autorun.inf', 'net/e1.inf'
        @(Get-DriverSetInf -Path $folder).Name | Should -Be 'e1.inf'
    }
}

Describe 'Test-DriverSet' {
    It 'reports how many driver packages there are and how much room they take' {
        $folder = Add-Folder 'good' 'net/e1.inf', 'net/e1.sys', 'net/e1.cat', 'tbt/tbt.inf'
        $set = Test-DriverSet -Path $folder
        $set.Path | Should -Be $folder
        $set.InfCount | Should -Be 2
        $set.Size | Should -Be 40
        $set.InstallerOnly | Should -BeNullOrEmpty
    }

    It 'names the folders that hold an installer and no driver package' {
        $folder = Add-Folder 'mixed' 'net/e1.inf', 'gpu/setup.exe', 'audio/pkg/install.msi', 'chipset/setup.exe', 'chipset/drv/c.inf', 'notes/readme.txt', 'disc/setup.exe', 'disc/autorun.inf'
        (Test-DriverSet -Path $folder).InstallerOnly | Should -Be 'audio', 'disc', 'gpu'
    }

    It 'stops when the folder is <Name>' -ForEach @(
        @{ Name = 'missing'; File = $null; Message = '*Cannot find the Driver set*' }
        @{ Name = 'empty'; File = @(); Message = '*no driver package (.inf)*' }
        @{ Name = 'installers only'; File = @('gpu/setup.exe'); Message = '*no driver package (.inf)*' }
    ) {
        $folder = Join-Path $TestDrive "bad-$Name"
        if ($null -ne $File) { $folder = Add-Folder "bad-$Name" $File }
        { Test-DriverSet -Path $folder } | Should -Throw $Message
    }

    It 'stops when given a file' {
        $folder = Add-Folder 'file' 'e1.inf'
        { Test-DriverSet -Path (Join-Path $folder 'e1.inf') } | Should -Throw '*Cannot find the Driver set*'
    }
}

Describe 'Get-DriverOutcome' {
    It 'calls exit code <ExitCode> <Outcome>' -ForEach @(
        @{ ExitCode = 0; Outcome = 'Installed'; Restart = $false }
        @{ ExitCode = 3010; Outcome = 'Installed'; Restart = $true }
        @{ ExitCode = 259; Outcome = 'NotNeeded'; Restart = $false }
        @{ ExitCode = 2; Outcome = 'Failed'; Restart = $false }
        @{ ExitCode = -536870353; Outcome = 'Failed'; Restart = $false }
    ) {
        $result = Get-DriverOutcome -ExitCode $ExitCode
        $result.Outcome | Should -Be $Outcome
        $result.NeedsRestart | Should -Be $Restart
        $result.Reason | Should -Not -BeNullOrEmpty
    }

    It 'gives the exit code of a failure, as Windows writes it' {
        (Get-DriverOutcome -ExitCode -536870353).Reason | Should -Match '0xE000022F'
    }
}

Describe 'Install-Drivers.ps1' {
    BeforeAll {
        $script:Install = Join-Path $script:Root 'Install-Drivers.ps1'
    }

    It 'does nothing, and says so, on media with no Driver set' {
        $output = & $script:Install -DriverPath (Join-Path $TestDrive 'no-such-folder') 6>&1
        "$output" | Should -Match 'no Driver set'
    }

    It 'lists what it would install with -WhatIf, and changes nothing' {
        $folder = Add-Folder 'plan' 'net/e1.inf', 'tbt/tbt.inf'
        $output = & $script:Install -DriverPath $folder -WhatIf 6>&1 | Out-String
        $output | Should -Match 'e1\.inf'
        $output | Should -Match 'tbt\.inf'
    }

    It 'runs after the Overlay at first logon' {
        $firstLogon = Get-Content -LiteralPath (Join-Path $script:Root 'FirstLogon.ps1') -Raw
        $firstLogon.IndexOf('(Join-Path $PSScriptRoot "Install-Drivers.ps1")') | Should -BeGreaterThan $firstLogon.IndexOf('"Customize-Windows.ps1") @CustomizeArguments')
    }
}
