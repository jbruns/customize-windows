# Reads the Office part of the machine file and decides what to install and what to set. Nothing here
# installs or changes anything: Install-Office.ps1 and Customize-Windows.ps1 do that, and these functions
# are the part that can be tested anywhere. Why this product: docs/adr/0005.

Set-StrictMode -Version 2

# The Office Deployment Tool's names for the volume LTSC edition and its only update channel, which
# carries security and quality fixes and never features.
$script:Product = 'ProPlus2024Volume'
$script:Channel = 'PerpetualVL2024'

# What a machine may ask for, by the Office Deployment Tool's app IDs, and what it gets when it does not say.
$script:ChoosableApps = 'Word', 'Excel', 'PowerPoint', 'Outlook', 'OneNote', 'Access'
$script:DefaultApps = 'Word', 'Excel', 'PowerPoint', 'Outlook'
# Never installed: OneDrive (and its older sync client, Groove), Skype for Business (Lync), the new
# Outlook, Publisher and Teams.
$script:NeverInstalled = 'Groove', 'Lync', 'OneDrive', 'OutlookForWindows', 'Publisher', 'Teams'

$script:SettingKeys = 'ProductKey', 'Apps', 'DefaultSaveFolder'

function Read-OfficeSetting {
    <#
    .SYNOPSIS
        Returns what the machine file says about Office, or nothing when the machine does not get Office.
        Throws saying what is wrong with it.

    .OUTPUTS
        ProductKey (may be empty), Apps (in a fixed order) and DefaultSaveFolder (may be empty).
    #>
    param([hashtable]$Machine = @{})

    if (-not $Machine.ContainsKey('Office')) { return }
    $office = $Machine['Office']
    if ($office -isnot [hashtable]) { throw 'Office in the machine file must be a table. Use "Office = @{ }" for the defaults.' }
    foreach ($key in $office.Keys) {
        if ($script:SettingKeys -notcontains $key) { throw "Office: '$key' is not a known key. Known keys: $($script:SettingKeys -join ', ')." }
    }

    $productKey = ([string]$office['ProductKey']).Trim()
    # The key itself is never put in a message.
    if ($productKey -and $productKey -notmatch '^[A-Za-z0-9]{5}(-[A-Za-z0-9]{5}){4}$') {
        throw 'Office: ProductKey must be five groups of five letters or digits, separated by hyphens.'
    }

    $asked = @($office['Apps'] | Where-Object { $_ })
    if (-not $asked) { $asked = $script:DefaultApps }
    foreach ($app in $asked) {
        if ($script:ChoosableApps -notcontains $app) { throw "Office: '$app' is not an app this project installs. Apps: $($script:ChoosableApps -join ', ')." }
    }
    $apps = @($script:ChoosableApps | Where-Object { $asked -contains $_ })

    $folder = ([string]$office['DefaultSaveFolder']).Trim()
    if ($folder) {
        if ($folder -notmatch '^([A-Za-z]:\\|\\\\[^\\]|%[A-Za-z_][A-Za-z0-9_()]*%)') {
            throw "Office: DefaultSaveFolder '$folder' must be a full path, such as 'D:\Documents' or '%USERPROFILE%\Nextcloud\Documents'."
        }
        # The Overlay is handed to LGPO as plain ASCII text, one value per line.
        if ($folder -match '[^\x20-\x7E]|["<>|?*/]') {
            throw "Office: DefaultSaveFolder '$folder' may only hold plain ASCII characters that are allowed in a path."
        }
    }

    [pscustomobject]@{ ProductKey = $productKey.ToUpperInvariant(); Apps = $apps; DefaultSaveFolder = $folder }
}

function Get-OfficeConfiguration {
    <#
    .SYNOPSIS
        The Office Deployment Tool configuration file for one machine, as text.

    .DESCRIPTION
        It says what to install and nothing about how Office behaves: every setting is policy, in the
        Overlay. Updates stay on. With a product key, Office activates itself online.
    #>
    param(
        # What Read-OfficeSetting returned.
        [Parameter(Mandatory = $true)]$Setting,
        # Write a placeholder instead of the product key, for showing the file.
        [switch]$HideProductKey
    )

    $escape = { param($Text) [System.Security.SecurityElement]::Escape([string]$Text) }
    $key = $(if ($HideProductKey -and $Setting.ProductKey) { 'XXXXX-XXXXX-XXXXX-XXXXX-XXXXX' } else { $Setting.ProductKey })
    $excluded = @($script:ChoosableApps | Where-Object { $Setting.Apps -notcontains $_ }) + $script:NeverInstalled | Sort-Object

    $lines = @(
        '<Configuration>'
        '  <Add OfficeClientEdition="64" Channel="{0}">' -f $script:Channel
        $(if ($key) { '    <Product ID="{0}" PIDKEY="{1}">' -f $script:Product, (& $escape $key) } else { '    <Product ID="{0}">' -f $script:Product })
        '      <Language ID="MatchOS" Fallback="en-us" />'
    )
    $lines += @($excluded | ForEach-Object { '      <ExcludeApp ID="{0}" />' -f $_ })
    $lines += @('    </Product>', '  </Add>')
    if ($key) { $lines += '  <Property Name="AUTOACTIVATE" Value="1" />' }
    $lines += @(
        '  <Updates Enabled="TRUE" />'
        '  <Display Level="None" AcceptEULA="TRUE" />'
        '</Configuration>'
    )
    $lines -join "`r`n"
}

function Get-OfficeSaveFolderPolicy {
    <#
    .SYNOPSIS
        The policy entries, as LGPO text lines, that make a folder the default place to save in Word,
        Excel and PowerPoint. This is Personalisation, not part of the Overlay: it comes from the machine
        file and is applied alongside Office.txt. tools/Test-Overlay.ps1 checks these entries too.
    #>
    param([Parameter(Mandatory = $true)][string]$Folder)

    # Each app's "Default file location" policy.
    $policies = @(
        @{ App = 'Word'; Key = 'Software\Policies\Microsoft\Office\16.0\Word\Options'; ValueName = 'doc-path' }
        @{ App = 'Excel'; Key = 'Software\Policies\Microsoft\Office\16.0\Excel\Options'; ValueName = 'DefaultPath' }
        @{ App = 'PowerPoint'; Key = 'Software\Policies\Microsoft\Office\16.0\PowerPoint\RecentFolderList'; ValueName = 'Default' }
    )
    foreach ($policy in $policies) {
        "; Default file location ($($policy.App)), from the machine file"
        'User'
        $policy.Key
        $policy.ValueName
        "EXSZ:$Folder"
        ''
    }
}

function Get-OfficeOverlayLine {
    <#
    .SYNOPSIS
        The LGPO text lines that a machine's Office setting adds to what is applied: nothing for a machine
        without Office, otherwise Office.txt and then the default save folder if the machine names one.
    #>
    param(
        # What Read-OfficeSetting returned; nothing for a machine without Office.
        $Setting,
        [Parameter(Mandatory = $true)][string]$OverlayPath
    )

    if (-not $Setting) { return }
    Get-Content -LiteralPath (Join-Path $OverlayPath 'Office.txt')
    if ($Setting.DefaultSaveFolder) { Get-OfficeSaveFolderPolicy -Folder $Setting.DefaultSaveFolder }
}

function Get-OfficeInstallState {
    <#
    .SYNOPSIS
        Absent, Present or Other, from the products Click-to-Run says are installed: the ProductReleaseIds
        value under HKLM\SOFTWARE\Microsoft\Office\ClickToRun\Configuration, empty when there is none.

    .DESCRIPTION
        Other means a different Office suite is installed, with or without ours. Removing it is left to
        the owner. Visio and Project are separate products and do not count either way.
    #>
    param([string]$ProductReleaseId)

    $suites = @("$ProductReleaseId".Split(',') | ForEach-Object { $_.Trim() } | Where-Object { $_ -and $_ -notmatch '^(Visio|Project)' })
    if (-not $suites) { return 'Absent' }
    if (@($suites | Where-Object { $_ -ne $script:Product })) { return 'Other' }
    'Present'
}

Export-ModuleMember -Function Read-OfficeSetting, Get-OfficeConfiguration, Get-OfficeSaveFolderPolicy, Get-OfficeOverlayLine, Get-OfficeInstallState
