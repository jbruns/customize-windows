# The Loadout file and the decisions made from it. Installing needs Windows and winget, and is
# covered by the test installs; everything here runs anywhere.

BeforeAll {
    $script:Root = Split-Path $PSScriptRoot -Parent
    Import-Module (Join-Path $script:Root 'LoadoutTools.psm1') -Force

    function Get-LoadoutFile {
        param([string]$Content)
        $file = Join-Path $TestDrive ("loadout-{0}.psd1" -f [guid]::NewGuid())
        Set-Content -LiteralPath $file -Value $Content
        $file
    }
}

Describe 'Read-Loadout' {
    It 'returns the entries in file order, with the optional keys filled in' {
        $file = Get-LoadoutFile @"
@{ Packages = @(
    @{ Id = 'Vendor.Second'; Group = 'Media'; Scope = 'User'; SelfUpdating = `$true }
    @{ Id = 'Vendor.First'; Group = 'Games'; Scope = 'Machine'; ShellPatcher = `$true; Note = 'Enter licence key.' }
) }
"@
        $entries = @(Read-Loadout -Path $file)
        $entries.Id | Should -Be 'Vendor.Second', 'Vendor.First'
        $entries[0].SelfUpdating | Should -BeTrue
        $entries[0].ShellPatcher | Should -BeFalse
        $entries[0].Note | Should -BeNullOrEmpty
        $entries[1].Scope | Should -Be 'Machine'
        $entries[1].Note | Should -Be 'Enter licence key.'
    }

    It 'rejects <Name>' -ForEach @(
        @{ Name = 'an entry without a scope'; Entry = "@{ Id = 'A.B'; Group = 'Media' }"; Message = '*A.B*Scope*' }
        @{ Name = 'a scope that is neither Machine nor User'; Entry = "@{ Id = 'A.B'; Group = 'Media'; Scope = 'System' }"; Message = '*A.B*Scope*' }
        @{ Name = 'a key it does not know'; Entry = "@{ Id = 'A.B'; Group = 'Media'; Scope = 'User'; Version = '1' }"; Message = '*A.B*Version*' }
        @{ Name = 'the same package twice, whatever the casing'; Entry = "@{ Id = 'A.B'; Group = 'Media'; Scope = 'User' }; @{ Id = 'a.b'; Group = 'Media'; Scope = 'User' }"; Message = '*a.b*more than once*' }
    ) {
        $file = Get-LoadoutFile "@{ Packages = @( $Entry ) }"
        { Read-Loadout -Path $file } | Should -Throw $Message
    }
}

Describe 'Loadout.psd1' {
    BeforeAll {
        $script:Loadout = @(Read-Loadout -Path (Join-Path $script:Root 'Loadout.psd1'))
    }

    It 'is readable and uses only the agreed groups' {
        $script:Loadout.Count | Should -BeGreaterThan 0
        $script:Loadout.Group | Sort-Object -Unique |
            Should -Be 'Communication', 'Development', 'Games', 'Making', 'Media', 'Personalisation', 'Productivity'
    }

    It 'installs <_> without elevation, because its installer offers nothing else' -ForEach @(
        'Spotify.Spotify', 'Discord.Discord', 'OpenWhisperSystems.Signal'
    ) {
        ($script:Loadout | Where-Object Id -EQ $_).Scope | Should -Be 'User'
    }

    It 'marks StartAllBack as a Shell patcher' {
        ($script:Loadout | Where-Object Id -EQ 'StartIsBack.StartAllBack').ShellPatcher | Should -BeTrue
    }

    It 'stores no licence keys' {
        Get-Content (Join-Path $script:Root 'Loadout.psd1') -Raw | Should -Not -Match '[A-Z0-9]{5}-[A-Z0-9]{5}-'
    }
}

Describe 'Get-LoadoutPlan' {
    BeforeAll {
        $script:Sample = @(Read-Loadout -Path (Get-LoadoutFile @"
@{ Packages = @(
    @{ Id = 'Tools.Archiver'; Group = 'Productivity'; Scope = 'Machine' }
    @{ Id = 'Chat.Client'; Group = 'Communication'; Scope = 'User'; SelfUpdating = `$true }
    @{ Id = 'Shell.Patcher'; Group = 'Personalisation'; Scope = 'Machine'; ShellPatcher = `$true }
    @{ Id = 'Games.Launcher'; Group = 'Games'; Scope = 'Machine'; SelfUpdating = `$true }
) }
"@))
        function Get-Step {
            param([string]$Id, [hashtable]$With = @{})
            Get-LoadoutPlan -Loadout $script:Sample @With | Where-Object Id -EQ $Id
        }
    }

    It 'installs everything missing on a machine with no opinion, in Loadout order' {
        $plan = @(Get-LoadoutPlan -Loadout $script:Sample)
        $plan.Id | Should -Be 'Tools.Archiver', 'Chat.Client', 'Shell.Patcher', 'Games.Launcher'
        $plan.Action | Sort-Object -Unique | Should -Be 'Install'
    }

    It 'puts machine-scope packages in the elevated pass and user-scope ones in the normal pass' {
        (Get-Step 'Tools.Archiver').Pass | Should -Be 'Elevated'
        (Get-Step 'Chat.Client').Pass | Should -Be 'Normal'
    }

    It 'leaves alone what is already present, whatever the casing winget reports' {
        $step = Get-Step 'Tools.Archiver' @{ InstalledId = 'tools.archiver' }
        $step.Action | Should -Be 'Present'
        $step.Pass | Should -BeNullOrEmpty
    }

    It 'installs only the groups the machine file names' {
        $with = @{ Machine = @{ LoadoutGroups = 'Productivity', 'Games' } }
        (Get-Step 'Tools.Archiver' $with).Action | Should -Be 'Install'
        (Get-Step 'Games.Launcher' $with).Action | Should -Be 'Install'
        $skipped = Get-Step 'Chat.Client' $with
        $skipped.Action | Should -Be 'Skip'
        $skipped.Reason | Should -Match 'Communication'
    }

    It 'skips the packages the machine file lists' {
        $step = Get-Step 'Games.Launcher' @{ Machine = @{ LoadoutSkip = @('games.launcher') } }
        $step.Action | Should -Be 'Skip'
        $step.Reason | Should -Match 'machine file'
    }

    It 'refuses <Name> before planning anything' -ForEach @(
        @{ Name = 'a group that does not exist'; With = @{ Machine = @{ LoadoutGroups = @('Productivity', 'Gaming') } }; Message = '*Gaming*' }
        @{ Name = 'a skipped package that is not in the Loadout'; With = @{ Machine = @{ LoadoutSkip = @('Nobody.Nothing') } }; Message = '*Nobody.Nothing*' }
        @{ Name = 'a hash override for a package that is not in the Loadout'; With = @{ AllowHashMismatch = @('Nobody.Nothing') }; Message = '*Nobody.Nothing*' }
    ) {
        { Get-LoadoutPlan -Loadout $script:Sample @With } | Should -Throw $Message
    }

    It 'leaves Shell patchers out when asked to' {
        $step = Get-Step 'Shell.Patcher' @{ SkipShellPatchers = $true }
        $step.Action | Should -Be 'Skip'
        $step.Reason | Should -Match 'Shell patcher'
        (Get-Step 'Tools.Archiver' @{ SkipShellPatchers = $true }).Action | Should -Be 'Install'
    }

    It 'upgrades what is present only when asked, and never what updates itself' {
        $with = @{ Upgrade = $true; InstalledId = 'Tools.Archiver', 'Chat.Client', 'Shell.Patcher' }
        (Get-Step 'Tools.Archiver' $with).Action | Should -Be 'Upgrade'
        (Get-Step 'Tools.Archiver' $with).Pass | Should -Be 'Elevated'
        (Get-Step 'Shell.Patcher' $with).Action | Should -Be 'Upgrade'
        $selfUpdating = Get-Step 'Chat.Client' $with
        $selfUpdating.Action | Should -Be 'Present'
        $selfUpdating.Reason | Should -Match 'updates itself'
        (Get-Step 'Games.Launcher' $with).Action | Should -Be 'Install'
    }

    It 'installs a package named for a hash override from the normal pass, with the check off for it alone' {
        $with = @{ AllowHashMismatch = @('tools.archiver') }
        $named = Get-Step 'Tools.Archiver' $with
        $named.Pass | Should -Be 'Normal'
        $named.AllowHashMismatch | Should -BeTrue
        $other = Get-Step 'Shell.Patcher' $with
        $other.Pass | Should -Be 'Elevated'
        $other.AllowHashMismatch | Should -BeFalse
    }
}

Describe 'Get-LoadoutOutcome' {
    BeforeAll {
        function Get-Outcome {
            param([string]$Action = 'Install', [hashtable]$Result)
            $full = @{ Status = 'Ok'; HResult = 0; InstallerErrorCode = 0; RebootRequired = $false; Message = ''; TimedOut = $false }
            foreach ($key in $Result.Keys) { $full[$key] = $Result[$key] }
            Get-LoadoutOutcome -Action $Action -Result ([pscustomobject]$full)
        }
    }

    It 'reports a clean install as installed and a clean upgrade as upgraded' {
        (Get-Outcome -Result @{}).Outcome | Should -Be 'Installed'
        (Get-Outcome -Action 'Upgrade' -Result @{}).Outcome | Should -Be 'Upgraded'
    }

    It 'treats <Name> as already present, not as a failure' -ForEach @(
        @{ Name = 'a package winget finds installed'; Result = @{ Status = 'InstallError'; HResult = -1978335135 } }
        @{ Name = 'another version being installed'; Result = @{ Status = 'InstallError'; HResult = -1978334963 } }
        @{ Name = 'no newer version to upgrade to'; Result = @{ Status = 'NoApplicableUpgrade'; HResult = -1978335189 } }
    ) {
        $outcome = Get-Outcome -Result $Result
        $outcome.Outcome | Should -Be 'Present'
        $outcome.Reason | Should -Not -BeNullOrEmpty
    }

    It 'says when an installed package wants a restart' {
        (Get-Outcome -Result @{ RebootRequired = $true }).NeedsRestart | Should -BeTrue
        $finish = Get-Outcome -Result @{ Status = 'InstallError'; HResult = -1978334967 }
        $finish.Outcome | Should -Be 'Installed'
        $finish.NeedsRestart | Should -BeTrue
        (Get-Outcome -Result @{}).NeedsRestart | Should -BeFalse
    }

    It 'fails a package that cannot install until the machine restarts' {
        $outcome = Get-Outcome -Result @{ Status = 'InstallError'; HResult = -1978334966 }
        $outcome.Outcome | Should -Be 'Failed'
        $outcome.NeedsRestart | Should -BeTrue
    }

    It 'singles out a hash mismatch, which is never retried on its own' {
        $outcome = Get-Outcome -Result @{ Status = 'DownloadError'; HResult = -1978335215 }
        $outcome.Outcome | Should -Be 'Failed'
        $outcome.HashMismatch | Should -BeTrue
        $outcome.Transient | Should -BeFalse
    }

    It 'calls <Name> transient, so it is tried once more' -ForEach @(
        @{ Name = 'a failed download'; Result = @{ Status = 'DownloadError'; HResult = -2147012889 } }
        @{ Name = 'no connection'; Result = @{ Status = 'InternetError'; HResult = -2147012867 } }
        @{ Name = 'a source that cannot be reached'; Result = @{ Status = 'CatalogError'; HResult = -1978335217 } }
        @{ Name = 'another installation in progress'; Result = @{ Status = 'InstallError'; HResult = -1978334974 } }
    ) {
        $outcome = Get-Outcome -Result $Result
        $outcome.Outcome | Should -Be 'Failed'
        $outcome.Transient | Should -BeTrue
    }

    It 'gives the reason, the winget error code and the installer exit code for any other failure' {
        $outcome = Get-Outcome -Result @{ Status = 'InstallError'; HResult = -1978335226; InstallerErrorCode = 1603; Message = 'Installer failed.' }
        $outcome.Outcome | Should -Be 'Failed'
        $outcome.Transient | Should -BeFalse
        $outcome.Reason | Should -Match 'Installer failed\.'
        $outcome.Reason | Should -Match '0x8A150006'
        $outcome.Reason | Should -Match '1603'
    }

    It 'says so when an installer refuses to run elevated' {
        (Get-Outcome -Result @{ Status = 'InstallError'; HResult = -1978335146 }).Reason | Should -Match 'Scope'
    }

    It 'fails a package that ran out of time without retrying it' {
        $outcome = Get-Outcome -Result @{ Status = ''; TimedOut = $true }
        $outcome.Outcome | Should -Be 'Failed'
        $outcome.Reason | Should -Match 'time'
        $outcome.Transient | Should -BeFalse
    }
}

Describe 'Get-HashMismatchDetail' {
    It 'finds both hashes and the downloaded file in winget''s log' {
        $log = @(
            '2026-12-06 10:00:01.100 [CLI ] Generated temp download path: C:\Users\owner\AppData\Local\Temp\WinGet\Vendor.Tool.1.2\AAAA1111'
            '2026-12-06 10:00:09.200 [CORE] Package hash verification failed. SHA256 in manifest [aaaa1111] does not match download [bbbb2222] with file size [1024] and content type [application/octet-stream]'
        )
        $detail = Get-HashMismatchDetail -LogLine $log
        $detail.ExpectedHash | Should -Be 'AAAA1111'
        $detail.ActualHash | Should -Be 'BBBB2222'
        $detail.DownloadPath | Should -Be 'C:\Users\owner\AppData\Local\Temp\WinGet\Vendor.Tool.1.2\AAAA1111'
    }

    It 'returns nothing it did not find' {
        $detail = Get-HashMismatchDetail -LogLine @('2026-12-06 10:00:01.100 [CLI ] Something else happened')
        $detail.ExpectedHash | Should -BeNullOrEmpty
        $detail.DownloadPath | Should -BeNullOrEmpty
    }
}

Describe 'Get-InstallerUrl' {
    It 'takes the address from the line above the expected hash, whatever language the labels are in' {
        $show = @(
            'Gefunden Tool [Vendor.Tool]'
            'Homepage: https://vendor.example/'
            'Installationsprogramm:'
            '  Installer-URL: https://cdn.vendor.example/files/Tool-1.2.exe'
            '  Installer-SHA256: aaaa1111'
        )
        Get-InstallerUrl -ShowOutput $show -ExpectedHash 'AAAA1111' | Should -Be 'https://cdn.vendor.example/files/Tool-1.2.exe'
    }

    It 'returns nothing when the hash is not shown' {
        Get-InstallerUrl -ShowOutput @('Homepage: https://vendor.example/') -ExpectedHash 'AAAA1111' | Should -BeNullOrEmpty
    }
}

Describe 'Install-Loadout.ps1 -WhatIf' {
    BeforeAll {
        $script:Installer = Join-Path $script:Root 'Install-Loadout.ps1'
        $script:DryLoadout = Get-LoadoutFile "@{ Packages = @( @{ Id = 'Dry.Machine'; Group = 'Media'; Scope = 'Machine' }; @{ Id = 'Dry.Game'; Group = 'Games'; Scope = 'User' } ) }"
        $script:DryMachine = Join-Path $TestDrive 'dry-machine.psd1'
    }

    It 'prints the plan for this machine and installs nothing' {
        Set-Content -LiteralPath $script:DryMachine -Value "@{ LoadoutGroups = @('Media') }"
        $output = (& $script:Installer -LoadoutPath $script:DryLoadout -MachineFile $script:DryMachine -WhatIf 3>$null 6>&1 | Out-String) -replace '\s+', ' '
        $output | Should -Match 'Dry\.Machine Install Elevated'
        $output | Should -Match 'Dry\.Game Skip .*Games is not chosen'
        $output | Should -Not -Match 'Installing Dry'
    }

    It 'stops on a mistake in the machine file before doing anything' {
        Set-Content -LiteralPath $script:DryMachine -Value "@{ LoadoutSkip = @('Dry.Missing') }"
        { & $script:Installer -LoadoutPath $script:DryLoadout -MachineFile $script:DryMachine -WhatIf 3>$null 6>$null } | Should -Throw '*Dry.Missing*'
    }
}
