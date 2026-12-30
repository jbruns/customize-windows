# Per-machine values. Copy to machine.psd1, or to machine.<name>.psd1 to keep several machines side by side
# (git ignores machine*.psd1), edit, and pass it to New-InstallMedia.ps1 or New-AnswerFile.ps1.
# Put the copy in the customize-windows folder on the install media so FirstLogon.ps1 can read the product key.
@{
    ComputerName = 'EXAMPLE-PC'

    # The local administrator account that Windows Setup creates.
    AccountName  = 'example'

    # A Windows time zone ID, as listed by "tzutil /l".
    TimeZone     = 'UTC'

    # Optional. Leave it out to skip activation.
    # ProductKey = 'XXXXX-XXXXX-XXXXX-XXXXX-XXXXX'

    # Optional. Which groups of the Loadout (Loadout.psd1) this machine gets. Leave it out for all of them.
    # LoadoutGroups = 'Productivity', 'Development', 'Communication', 'Media', 'Games', 'Making', 'Personalisation'

    # Optional. Loadout packages this machine does not get, by winget identifier.
    # LoadoutSkip = 'Valve.Steam', 'GOG.Galaxy'

    # Optional. The machine's Driver set: a folder of drivers this machine needs and Windows does not
    # provide, as driver packages (.inf files with what they come with), not installers. The media gets
    # a copy and first logon installs it. A relative path starts from this file's folder.
    # Drivers = 'C:\Drivers\EXAMPLE-PC'

    # Optional. With an Office block the machine gets Office (Office LTSC Professional Plus 2024, see
    # docs/adr/0005) and Office's part of the Overlay. "Office = @{ }" takes every default.
    # Office = @{
    #     # A volume licence key (MAK). Leave it out to install without activating.
    #     ProductKey = 'XXXXX-XXXXX-XXXXX-XXXXX-XXXXX'
    #
    #     # Which apps, of Word, Excel, PowerPoint, Outlook, OneNote and Access. These four when left out.
    #     Apps = 'Word', 'Excel', 'PowerPoint', 'Outlook'
    #
    #     # Where Word, Excel and PowerPoint open and save by default. Documents when left out.
    #     DefaultSaveFolder = '%USERPROFILE%\Nextcloud\Documents'
    # }
}
