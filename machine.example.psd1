# Per-machine values. Copy to machine.psd1 (which git ignores), edit, and pass it to New-AnswerFile.ps1.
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
}
