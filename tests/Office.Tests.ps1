# The Office block of the machine file and the decisions made from it. Installing needs Windows and is
# covered by the test installs; everything here runs anywhere.

BeforeAll {
    $script:Root = Split-Path $PSScriptRoot -Parent
    Import-Module (Join-Path $script:Root 'OfficeTools.psm1') -Force
    $script:Key = 'ABCDE-12345-FGHIJ-67890-KLMNO'

    function Get-Configuration {
        param([hashtable]$Office = @{}, [switch]$HideProductKey)
        $setting = Read-OfficeSetting -Machine @{ Office = $Office }
        $xml = New-Object System.Xml.XmlDocument
        $xml.LoadXml((Get-OfficeConfiguration -Setting $setting -HideProductKey:$HideProductKey))
        $xml
    }
}

Describe 'Read-OfficeSetting' {
    It 'returns nothing for a machine that does not ask for Office' {
        Read-OfficeSetting -Machine @{ ComputerName = 'PC' } | Should -BeNullOrEmpty
        Read-OfficeSetting | Should -BeNullOrEmpty
    }

    It 'gives an empty Office block Word, Excel, PowerPoint and Outlook, no key and no folder' {
        $setting = Read-OfficeSetting -Machine @{ Office = @{} }
        $setting.Apps | Should -Be 'Word', 'Excel', 'PowerPoint', 'Outlook'
        $setting.ProductKey | Should -BeNullOrEmpty
        $setting.DefaultSaveFolder | Should -BeNullOrEmpty
    }

    It 'takes the apps asked for, whatever their order or case' {
        (Read-OfficeSetting -Machine @{ Office = @{ Apps = 'onenote', 'Word' } }).Apps | Should -Be 'Word', 'OneNote'
    }

    It 'rejects <Name>' -ForEach @(
        @{ Name = 'an Office value that is not a table'; Machine = @{ Office = $true }; Message = '*must be a table*' }
        @{ Name = 'a key it does not know'; Machine = @{ Office = @{ Channel = 'Current' } }; Message = "*'Channel' is not a known key*" }
        @{ Name = 'an app it never installs'; Machine = @{ Office = @{ Apps = 'Word', 'Teams' } }; Message = "*'Teams' is not an app*" }
        @{ Name = 'a relative save folder'; Machine = @{ Office = @{ DefaultSaveFolder = 'Documents' } }; Message = '*full path*' }
        @{ Name = 'a save folder LGPO text cannot carry'; Machine = @{ Office = @{ DefaultSaveFolder = "D:\Dok$([char]0xFC)mente" } }; Message = '*plain ASCII*' }
    ) {
        { Read-OfficeSetting -Machine $Machine } | Should -Throw $Message
    }

    It 'rejects a malformed product key without repeating it' {
        $thrown = $null
        try { Read-OfficeSetting -Machine @{ Office = @{ ProductKey = 'SECRET-BUT-WRONG' } } } catch { $thrown = $_ }
        $thrown | Should -Not -BeNullOrEmpty
        "$thrown" | Should -Not -Match 'SECRET'
    }

    It 'accepts a save folder given as <_>' -ForEach 'D:\Documents', '%USERPROFILE%\Nextcloud\Documents', '\\nas\home\Documents' {
        (Read-OfficeSetting -Machine @{ Office = @{ DefaultSaveFolder = $_ } }).DefaultSaveFolder | Should -Be $_
    }
}

Describe 'Get-OfficeConfiguration' {
    It 'installs the 64-bit volume LTSC edition from its own channel, in the language of Windows' {
        $xml = Get-Configuration
        $xml.Configuration.Add.OfficeClientEdition | Should -Be '64'
        $xml.Configuration.Add.Channel | Should -Be 'PerpetualVL2024'
        $xml.Configuration.Add.Product.ID | Should -Be 'ProPlus2024Volume'
        $xml.Configuration.Add.Product.Language.ID | Should -Be 'MatchOS'
    }

    It 'leaves out every app that was not asked for, and the ones never installed' {
        $excluded = @((Get-Configuration).Configuration.Add.Product.ExcludeApp.ID)
        $excluded | Sort-Object | Should -Be ('Access', 'Groove', 'Lync', 'OneDrive', 'OneNote', 'OutlookForWindows', 'Publisher', 'Teams' | Sort-Object)
    }

    It 'installs an extra app when the machine asks for it' {
        $excluded = @((Get-Configuration -Office @{ Apps = 'Word', 'Access' }).Configuration.Add.Product.ExcludeApp.ID)
        $excluded | Should -Not -Contain 'Word'
        $excluded | Should -Not -Contain 'Access'
        $excluded | Should -Contain 'Excel'
        $excluded | Should -Contain 'OneDrive'
    }

    It 'keeps updates on and installs silently' {
        $xml = Get-Configuration
        $xml.Configuration.Updates.Enabled | Should -Be 'TRUE'
        $xml.Configuration.Updates.Attributes.Count | Should -Be 1
        $xml.Configuration.Display.Level | Should -Be 'None'
        $xml.Configuration.Display.AcceptEULA | Should -Be 'TRUE'
    }

    It 'pins no version' {
        (Get-Configuration).Configuration.Add.GetAttribute('Version') | Should -BeNullOrEmpty
    }

    It 'says nothing about how Office behaves: that is the Overlay''s job' {
        (Get-Configuration).SelectNodes('//AppSettings').Count | Should -Be 0
    }

    It 'activates with the product key when there is one' {
        $xml = Get-Configuration -Office @{ ProductKey = $script:Key.ToLowerInvariant() }
        $xml.Configuration.Add.Product.PIDKEY | Should -BeExactly $script:Key
        $xml.SelectSingleNode('//Property[@Name="AUTOACTIVATE"]').Value | Should -Be '1'
    }

    It 'neither names a key nor tries to activate when there is none' {
        $xml = Get-Configuration
        $xml.Configuration.Add.Product.GetAttribute('PIDKEY') | Should -BeNullOrEmpty
        $xml.SelectSingleNode('//Property[@Name="AUTOACTIVATE"]') | Should -BeNullOrEmpty
    }

    It 'can be shown without the product key' {
        (Get-Configuration -Office @{ ProductKey = $script:Key } -HideProductKey).OuterXml | Should -Not -Match 'ABCDE'
    }
}

Describe 'Get-OfficeSaveFolderPolicy' {
    It 'writes one four-line user entry each for Word, Excel and PowerPoint' {
        $lines = @(Get-OfficeSaveFolderPolicy -Folder 'D:\Documents' | Where-Object { $_ -and -not $_.StartsWith(';') })
        $lines.Count | Should -Be 12
        0, 4, 8 | ForEach-Object { $lines[$_] | Should -Be 'User' }
        3, 7, 11 | ForEach-Object { $lines[$_] | Should -Be 'EXSZ:D:\Documents' }
        $lines[1], $lines[5], $lines[9] | ForEach-Object { $_ | Should -BeLike 'Software\Policies\Microsoft\Office\16.0\*' }
    }
}

Describe 'Get-OfficeOverlayLine' {
    BeforeAll {
        $script:OverlayPath = Join-Path $script:Root 'Overlay'
        $script:OfficeFile = @(Get-Content -LiteralPath (Join-Path $script:OverlayPath 'Office.txt'))
    }

    It 'adds nothing to the Overlay of a machine that does not get Office' {
        @(Get-OfficeOverlayLine -Setting $null -OverlayPath $script:OverlayPath).Count | Should -Be 0
    }

    It 'adds Office.txt, unchanged, for a machine that gets Office' {
        $lines = @(Get-OfficeOverlayLine -Setting (Read-OfficeSetting -Machine @{ Office = @{} }) -OverlayPath $script:OverlayPath)
        $lines | Should -Be $script:OfficeFile
    }

    It 'follows Office.txt with the default save folder, when the machine names one' {
        $setting = Read-OfficeSetting -Machine @{ Office = @{ DefaultSaveFolder = 'D:\Documents' } }
        $lines = @(Get-OfficeOverlayLine -Setting $setting -OverlayPath $script:OverlayPath)
        $lines[0..($script:OfficeFile.Count - 1)] | Should -Be $script:OfficeFile
        $added = @($lines | Select-Object -Skip $script:OfficeFile.Count | Where-Object { $_ -and -not $_.StartsWith(';') })
        $added.Count | Should -Be 12
        $added | Where-Object { $_ -eq 'EXSZ:D:\Documents' } | Should -HaveCount 3
        # LGPO reads entries four lines at a time, so the file's last entry must be closed off first.
        ($lines | Where-Object { $_ -and -not $_.StartsWith(';') }).Count % 4 | Should -Be 0
    }
}

Describe 'Get-OfficeInstallState' {
    It 'reads <Ids> as <Expected>' -ForEach @(
        @{ Ids = ''; Expected = 'Absent' }
        @{ Ids = 'ProPlus2024Volume'; Expected = 'Present' }
        @{ Ids = 'VisioPro2024Volume, ProPlus2024Volume'; Expected = 'Present' }
        @{ Ids = 'O365HomePremRetail'; Expected = 'Other' }
        @{ Ids = 'ProPlus2021Volume'; Expected = 'Other' }
        # A second Office suite beside ours is still one the owner has to remove; Visio and Project are not suites.
        @{ Ids = 'ProPlus2024Volume,O365HomePremRetail'; Expected = 'Other' }
        @{ Ids = 'ProjectPro2024Volume,ProPlus2024Volume'; Expected = 'Present' }
        @{ Ids = 'VisioPro2024Volume'; Expected = 'Absent' }
    ) {
        Get-OfficeInstallState -ProductReleaseId $Ids | Should -Be $Expected
    }
}

Describe 'Install-Office.ps1' {
    BeforeAll { $script:Script = Join-Path $script:Root 'Install-Office.ps1' }

    It 'shows the plan under -WhatIf without the product key' {
        $machine = Join-Path $TestDrive 'machine.psd1'
        Set-Content -LiteralPath $machine -Value "@{ Office = @{ ProductKey = '$($script:Key)' } }"
        $output = (& $script:Script -MachineFile $machine -WhatIf 6>&1 | Out-String)
        $output | Should -Match 'ProPlus2024Volume'
        $output | Should -Not -Match 'ABCDE'
    }

    It 'stops on a mistake in the Office block' {
        $machine = Join-Path $TestDrive 'broken.psd1'
        Set-Content -LiteralPath $machine -Value "@{ Office = @{ Apps = 'Clippy' } }"
        { & $script:Script -MachineFile $machine -WhatIf } | Should -Throw "*'Clippy'*"
    }
}
