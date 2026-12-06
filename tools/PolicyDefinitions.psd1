# Where Microsoft's policy definitions come from, and the Overlay values that are not ADMX policies.
@{
    # Shown in the report.
    Description = 'the Windows 11 26H2, Microsoft Edge 158 and Windows Notepad administrative templates'

    Sources     = @(
        @{
            Name = 'Windows 11 26H2'
            Type = 'Msi'
            Url  = 'https://download.microsoft.com/download/9159cafd-e6a0-4053-bb43-289376d5f1a7/Administrative%20Templates%20(.admx)%20for%20Windows%2011%20Sep%202026%20Update.msi'
        }
        @{
            Name = 'Microsoft Edge 158'
            Type = 'CabOfZip'
            Url  = 'https://msedge.sf.dl.delivery.mp.microsoft.com/filestreamingservice/files/812ee606-7d55-46f7-b270-00004bbe6123/MicrosoftEdgePolicyTemplates.cab'
        }
        @{
            Name = 'Windows Notepad'
            Type = 'CabOfZip'
            Url  = 'https://download.microsoft.com/download/72ea16a9-4cc9-4032-945d-3a56a483d034/WindowsNotepadAdminTemplates.cab'
        }
    )

    Exceptions  = @(
        @{
            Key    = 'Software\Microsoft\Windows\CurrentVersion\Policies\System'
            Value  = 'InactivityTimeoutSecs'
            Name   = 'Interactive logon: Machine inactivity limit'
            Reason = 'a security option, set in the 26H2 Security Baseline''s security template.'
        }
    )
}
