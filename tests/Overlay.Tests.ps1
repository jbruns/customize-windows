# Structural checks on the Overlay's LGPO text files. These run anywhere PowerShell does;
# they do not prove a machine ends up Quiet.

BeforeDiscovery {
    $script:OverlayCases = @(
        @{ File = 'Machine.txt'; Configuration = 'Computer' }
        @{ File = 'User.txt'; Configuration = 'User' }
        @{ File = 'Windows11.txt'; Configuration = 'Computer' }
        @{ File = 'Windows10.txt'; Configuration = 'Computer' }
        @{ File = 'Office.txt'; Configuration = 'User' }
    )
}

BeforeAll {
    function Read-OverlayFile {
        param([string]$Path)
        $lines = @(Get-Content -LiteralPath $Path | Where-Object { $_.Trim() -and -not $_.StartsWith(';') })
        if ($lines.Count % 4 -ne 0) {
            throw "$Path has $($lines.Count) non-comment lines; entries must be four lines each."
        }
        for ($i = 0; $i -lt $lines.Count; $i += 4) {
            [pscustomobject]@{
                Configuration = $lines[$i]
                Key           = $lines[$i + 1]
                Value         = $lines[$i + 2]
                Action        = $lines[$i + 3]
            }
        }
    }
    $script:OverlayDirectory = Join-Path (Split-Path $PSScriptRoot -Parent) 'Overlay'
}

Describe 'Overlay file <File>' -ForEach $script:OverlayCases {
    BeforeAll {
        $script:Path = Join-Path $script:OverlayDirectory $File
        $script:Entries = @(Read-OverlayFile -Path $script:Path)
    }

    It 'has entries' {
        $script:Entries.Count | Should -BeGreaterThan 0
    }

    It 'only holds <Configuration> policy' {
        $script:Entries | Where-Object { $_.Configuration -cne $Configuration } | Should -BeNullOrEmpty
    }

    It 'uses only actions LGPO understands' {
        $valid = '^(DWORD:\d+|QWORD:\d+|SZ:.*|EXSZ:.*|MULTISZ:.*|BINARY:[0-9a-fA-F,]*|DELETE|DELETEALLVALUES|DELETEKEYS|CLEAR|CREATEKEY)$'
        $script:Entries | Where-Object { $_.Action -cnotmatch $valid } | Should -BeNullOrEmpty
    }

    It 'keeps registry keys relative, with no hive prefix or stray slashes' {
        $script:Entries | Where-Object { $_.Key -match '^(HK|\\)|/|\\$' } | Should -BeNullOrEmpty
    }

    It 'sets each value once' {
        $script:Entries | Group-Object { "$($_.Key)!$($_.Value)".ToLowerInvariant() } |
            Where-Object Count -GT 1 | Select-Object -ExpandProperty Name | Should -BeNullOrEmpty
    }

    It 'uses CRLF line endings and plain ASCII' {
        $bytes = [System.IO.File]::ReadAllBytes($script:Path)
        ($bytes | Where-Object { $_ -gt 127 }).Count | Should -Be 0
        $text = [System.Text.Encoding]::ASCII.GetString($bytes)
        [regex]::Matches($text, "(?<!`r)`n").Count | Should -Be 0
    }

    It 'has no whitespace-only lines (LGPO rejects them)' {
        Get-Content -LiteralPath $script:Path | Where-Object { $_ -match '^\s+$' } | Should -BeNullOrEmpty
    }

    It 'does not restrict printing (issue #1)' {
        $script:Entries | Where-Object { $_.Key -like '*\Windows NT\Printers' -and $_.Value -eq 'EnableDeviceControl' } |
            Should -BeNullOrEmpty
    }
}

Describe 'App removal policy' {
    BeforeAll {
        $base = 'Software\Policies\Microsoft\Windows\Appx\RemoveDefaultMicrosoftStorePackages'
        $entries = @(Read-OverlayFile -Path (Join-Path $script:OverlayDirectory 'Machine.txt')) | Where-Object { $_.Key -like "$base*" }
        $script:Removed = @($entries | Where-Object { $_.Value -eq 'RemovePackage' -and $_.Action -eq 'DWORD:1' } | ForEach-Object { Split-Path $_.Key -Leaf })
        $script:Kept = @($entries | Where-Object { $_.Value -eq 'RemovePackage' -and $_.Action -eq 'DWORD:0' } | ForEach-Object { Split-Path $_.Key -Leaf })
        $list = $entries | Where-Object { $_.Value -eq 'DynamicRemovalList' }
        $script:Removed += ($list.Action -replace '^MULTISZ:') -split '\\0'

        # The script's own list, read from its parameter defaults without running it.
        $scriptPath = Join-Path (Split-Path $PSScriptRoot -Parent) 'Customize-Windows.ps1'
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($scriptPath, [ref]$null, [ref]$null)
        $param = $ast.ParamBlock.Parameters | Where-Object { $_.Name.VariablePath.UserPath -eq 'AppsToRemove' }
        $script:ScriptApps = @($param.DefaultValue.FindAll({ $args[0] -is [System.Management.Automation.Language.StringConstantExpressionAst] }, $true) | ForEach-Object Value)
    }

    It 'names every package as a package family name' {
        $script:Removed + $script:Kept | Where-Object { $_ -notmatch '^[A-Za-z0-9.]+_[a-z0-9]{13}$' } | Should -BeNullOrEmpty
    }

    It 'keeps the Xbox apps' {
        $script:Kept | Where-Object { $_ -like '*Xbox*' -or $_ -like '*GamingApp*' } | Should -HaveCount 4
        $script:Removed | Where-Object { $_ -like '*Xbox*' -or $_ -like '*GamingApp*' } | Should -BeNullOrEmpty
    }

    It 'removes every app the script removes on Windows 10, apart from the Windows 10-only ones' {
        $windows10Only = 'Microsoft.Office.OneNote', 'Microsoft.Messaging', 'Microsoft.SkypeApp'
        $removedNames = $script:Removed | ForEach-Object { ($_ -split '_')[0] }
        $script:ScriptApps | Where-Object { $_ -notin $windows10Only -and $_ -notin $removedNames } | Should -BeNullOrEmpty
    }
}

Describe 'The pinned feature release' {
    BeforeAll {
        $script:PinNames = 'TargetReleaseVersion', 'ProductVersion', 'TargetReleaseVersionInfo'
        $script:ValueOf = {
            param($File, $Name)
            (@(Read-OverlayFile -Path (Join-Path $script:OverlayDirectory $File)) | Where-Object { $_.Value -eq $Name }).Action
        }
        # The function is lifted out of the script so the script itself (which changes the machine) is not run.
        $ast = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path (Split-Path $PSScriptRoot -Parent) 'Customize-Windows.ps1'), [ref]$null, [ref]$null)
        $function = $ast.Find({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $args[0].Name -eq 'Get-OsOverlayFileName' }, $true)
        . ([scriptblock]::Create($function.Extent.Text))
    }

    It 'pins <File> to <Product>, release <Release>' -ForEach @(
        @{ File = 'Windows11.txt'; Product = 'Windows 11'; Release = '2\dH2' }
        @{ File = 'Windows10.txt'; Product = 'Windows 10'; Release = '22H2' }
    ) {
        & $script:ValueOf $File 'TargetReleaseVersion' | Should -Be 'DWORD:1'
        & $script:ValueOf $File 'ProductVersion' | Should -Be "SZ:$Product"
        & $script:ValueOf $File 'TargetReleaseVersionInfo' | Should -Match "^SZ:$Release`$"
    }

    It 'is not set in a file that both Windows versions get' {
        foreach ($file in 'Machine.txt', 'User.txt') {
            @(Read-OverlayFile -Path (Join-Path $script:OverlayDirectory $file)) | Where-Object { $_.Value -in $script:PinNames } | Should -BeNullOrEmpty
        }
    }

    It 'gives build <Build> the <Expected> file' -ForEach @(
        @{ Build = 19045; Expected = 'Windows10.txt' }
        @{ Build = 21999; Expected = 'Windows10.txt' }
        @{ Build = 22000; Expected = 'Windows11.txt' }
        @{ Build = 26100; Expected = 'Windows11.txt' }
        @{ Build = 26300; Expected = 'Windows11.txt' }
    ) {
        Get-OsOverlayFileName -BuildNumber $Build | Should -Be $Expected
    }

    It 'refuses a build number it cannot place' -ForEach @(0, 9600) {
        { Get-OsOverlayFileName -BuildNumber $_ } | Should -Throw '*build number*'
    }

    It 'applies exactly one of the two files' {
        $script = Get-Content -LiteralPath (Join-Path (Split-Path $PSScriptRoot -Parent) 'Customize-Windows.ps1') -Raw
        $script | Should -Match '\$OverlayFiles = @\("Machine\.txt", "User\.txt", \(Get-OsOverlayFileName -BuildNumber \$ComputerInfo\.OsBuildNumber\)\)'
        ([regex]::Matches($script, '\$OverlayFiles\s*\+?=')).Count | Should -Be 1
    }
}

Describe 'The restart deadline' {
    BeforeAll {
        $script:NamesIn = { param($File) @(Read-OverlayFile -Path (Join-Path $script:OverlayDirectory $File)).Value }
    }

    It 'uses the Windows 11 names on Windows 11 and tells Windows to wait for the owner' {
        $names = & $script:NamesIn 'Windows11.txt'
        foreach ($name in 'SetComplianceDeadlineForQU', 'ConfigureDeadlineNoAutoRebootForQualityUpdates', 'SetComplianceDeadlineForFU', 'ConfigureDeadlineNoAutoRebootForFeatureUpdates') {
            $names | Should -Contain $name
        }
        $names | Should -Not -Contain 'SetComplianceDeadline'
    }

    It 'uses the Windows 10 names on Windows 10 and tells Windows to wait for the owner' {
        $names = & $script:NamesIn 'Windows10.txt'
        foreach ($name in 'SetComplianceDeadline', 'ConfigureDeadlineNoAutoReboot', 'ConfigureDeadlineForQualityUpdates', 'ConfigureDeadlineGracePeriod') {
            $names | Should -Contain $name
        }
        $names | Should -Not -Contain 'SetComplianceDeadlineForQU'
    }

    It 'sets no deadline without also telling Windows to wait' {
        foreach ($file in 'Machine.txt', 'User.txt') {
            (& $script:NamesIn $file) | Where-Object { $_ -like '*Deadline*' } | Should -BeNullOrEmpty
        }
    }
}

Describe 'Windows Update' {
    It 'never pauses, defers or turns off updates' {
        $forbidden = 'NoAutoUpdate', 'AUOptions', 'DeferQualityUpdates', 'DeferQualityUpdatesPeriodInDays', 'PauseQualityUpdatesStartTime',
            'DeferFeatureUpdates', 'DeferFeatureUpdatesPeriodInDays', 'PauseFeatureUpdatesStartTime', 'DoNotConnectToWindowsUpdateInternetLocations',
            'DisableWindowsUpdateAccess', 'SetDisablePauseUXAccess', 'SetDisableUXWUAccess', 'NoAutoRebootWithLoggedOnUsers',
            'UseWUServer', 'WUServer', 'WUStatusServer', 'PauseDeferrals', 'DeferUpgrade', 'ManagePreviewBuildsPolicyValue', 'BranchReadinessLevel'
        foreach ($file in 'Machine.txt', 'User.txt', 'Windows11.txt', 'Windows10.txt') {
            @(Read-OverlayFile -Path (Join-Path $script:OverlayDirectory $file)) | Where-Object { $_.Value -in $forbidden } | Should -BeNullOrEmpty
        }
    }
}

Describe 'Office' {
    BeforeAll { $script:Office = @(Read-OverlayFile -Path (Join-Path $script:OverlayDirectory 'Office.txt')) }

    It 'is configured only in Office.txt, which a machine without Office does not get' {
        foreach ($file in 'Machine.txt', 'User.txt', 'Windows11.txt', 'Windows10.txt') {
            @(Read-OverlayFile -Path (Join-Path $script:OverlayDirectory $file)) | Where-Object { $_.Key -like 'Software\Policies\Microsoft\Office\*' } | Should -BeNullOrEmpty
        }
        $script:Office | Where-Object { $_.Key -notlike 'Software\Policies\Microsoft\Office\*' } | Should -BeNullOrEmpty
    }

    It 'never turns off, delays or pins Office updates' {
        $script:Office | Where-Object { $_.Key -like '*\OfficeUpdate' } | Should -BeNullOrEmpty
    }

    It 'leaves online content and the all-connected-experiences switch alone' {
        $script:Office | Where-Object { $_.Value -in 'DisconnectedState', 'DownloadContentDisabled', 'UseOnlineContent' } | Should -BeNullOrEmpty
    }

    It 'sets no default save folder: that comes from the machine file' {
        $script:Office | Where-Object { $_.Value -in 'doc-path', 'DefaultPath' -or $_.Key -like '*\RecentFolderList' } | Should -BeNullOrEmpty
    }
}

Describe 'Microsoft Edge sign-in and sync' {
    It 'are left to the owner in <_>' -ForEach @('Machine.txt', 'User.txt', 'Windows11.txt', 'Windows10.txt') {
        # Value names, or for list policies the last part of the key.
        $forbidden = 'BrowserSignin', 'SyncDisabled', 'SyncTypesListDisabled', 'ForceSync', 'ForceSyncTypes', 'RestrictSigninToPattern',
            'NonRemovableProfileEnabled', 'ImplicitSignInEnabled', 'NonMicrosoftAccountSignInEnabled', 'ForceEphemeralProfiles',
            'RoamingProfileSupportEnabled', 'BrowserAddProfileEnabled', 'WebToBrowserSignInEnabled', 'SeamlessWebToBrowserSignInEnabled'
        @(Read-OverlayFile -Path (Join-Path $script:OverlayDirectory $_)) |
            Where-Object { $_.Key -like '*\Microsoft\Edge*' -and ($_.Value -in $forbidden -or ($_.Key -split '\\')[-1] -in $forbidden) } |
            Should -BeNullOrEmpty
    }
}

Describe 'Mozilla Firefox' {
    BeforeAll {
        $script:Firefox = @(Read-OverlayFile -Path (Join-Path $script:OverlayDirectory 'Machine.txt')) |
            Where-Object { $_.Key -like 'Software\Policies\Mozilla\Firefox*' }
    }

    It 'leaves what web pages, updates and sync rely on as Mozilla ships it (docs/adr/0006)' {
        $script:Firefox.Count | Should -BeGreaterThan 0
        $forbidden = 'Cookies', 'EnableTrackingProtection', 'Preferences', 'Permissions', 'EncryptedMediaExtensions', 'DNSOverHTTPS',
            'HttpsOnlyMode', 'HardwareAcceleration', 'NetworkPrediction', 'CaptivePortal', 'WebsiteFilter', 'SanitizeOnShutdown',
            'PrivateBrowsingModeAvailability', 'DisableAppUpdate', 'AppAutoUpdate', 'AppUpdatePin', 'ManualAppUpdateOnly',
            'DisableSystemAddonUpdate', 'DisableRemoteSettingsAndAcceptSecurityConsequences', 'DisableFirefoxAccounts'
        $script:Firefox | Where-Object { $_.Value -in $forbidden -or (($_.Key -replace '^Software\\Policies\\Mozilla\\Firefox\\?') -split '\\')[0] -in $forbidden } |
            Should -BeNullOrEmpty
    }

    It 'installs uBlock Origin from Mozilla, and lets the owner turn it off' {
        $settings = ($script:Firefox | Where-Object { $_.Value -eq 'ExtensionSettings' }).Action -replace '^SZ:' | ConvertFrom-Json
        @($settings.PSObject.Properties).Count | Should -Be 1
        $settings.'uBlock0@raymondhill.net'.installation_mode | Should -Be 'normal_installed'
        $settings.'uBlock0@raymondhill.net'.install_url | Should -BeLike 'https://addons.mozilla.org/*'
    }
}
