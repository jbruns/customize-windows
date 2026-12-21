# Where the policy definitions (Microsoft's and Mozilla's) come from, and the Overlay values that are not ADMX policies.
@{
    # Shown in the report.
    Description = 'the Windows 11 26H2, Microsoft Edge 158, Windows Notepad, Office (5568.1000) and Firefox (v8.5) administrative templates'

    Sources     = @(
        @{
            Name = 'Windows 11 26H2'
            Type = 'Msi'
            # The Download Center page this came from; the watch workflow looks for a higher one.
            DownloadId = 108847
            Url  = 'https://download.microsoft.com/download/9159cafd-e6a0-4053-bb43-289376d5f1a7/Administrative%20Templates%20(.admx)%20for%20Windows%2011%20Sep%202026%20Update.msi'
        }
        @{
            Name = 'Microsoft Edge 158'
            Type = 'CabOfZip'
            # The watch workflow looks for a higher Stable major version.
            Version = '158.0.4370.61'
            Url  = 'https://msedge.sf.dl.delivery.mp.microsoft.com/filestreamingservice/files/812ee606-7d55-46f7-b270-00004bbe6123/MicrosoftEdgePolicyTemplates.cab'
        }
        @{
            Name = 'Windows Notepad'
            Type = 'CabOfZip'
            Url  = 'https://download.microsoft.com/download/72ea16a9-4cc9-4032-945d-3a56a483d034/WindowsNotepadAdminTemplates.cab'
        }
        @{
            Name = 'Office 5568.1000'
            Type = 'SelfExtractor'
            # Office's templates keep one Download Center page; the watch workflow looks there for a higher version.
            PageId = 49030
            Release = '5568.1000'
            Url  = 'https://download.microsoft.com/download/cd208613-5ca8-445f-9855-5081666d124e/admintemplates_x64_5568_1000_en-us.exe'
        }
        @{
            Name = 'Mozilla Firefox v8.5'
            Type = 'Zip'
            # The templates' own version, not Firefox's. The watch workflow looks at Mozilla's latest release of them.
            Tag  = 'v8.5'
            Url  = 'https://github.com/mozilla/policy-templates/releases/download/v8.5/policy_templates_v8.5.zip'
        }
    )

    # Words in a new policy's display name that make it a likely candidate for the Overlay. Used only to
    # sort the watch workflow's issue. Words match where a word starts, in any case; abbreviations in
    # capitals match exactly.
    CandidateKeywords = @{
        Quiet      = @(
            'Copilot', 'AI', 'Recall', 'Click to Do', 'Agent', 'Recommend', 'Suggest', 'Tips', 'Spotlight', 'Widget', 'News',
            'Feed', 'Consumer', 'Advertis', 'Promot', 'Shopping', 'Rewards', 'Bing', 'Feedback', 'Telemetry', 'Diagnostic',
            'First run', 'Welcome', 'What''s new', 'Sidebar', 'Sync', 'Microsoft account', 'Sign in', 'Sign-in',
            'Notification', 'Upsell', 'Search highlights', 'Cloud content'
        )
        Protection = @(
            'SmartScreen', 'Defender', 'Phishing', 'Exploit', 'Ransomware', 'Credential', 'Tamper', 'Attack surface',
            'Network protection', 'LSA', 'NTLM', 'SMB', 'LLMNR', 'NetBIOS', 'AutoPlay', 'AutoRun', 'Malware', 'Unsafe', 'Insecure'
        )
    }

    Exceptions  = @(
        @{
            Configuration = 'Computer'
            Key    = 'Software\Policies\Microsoft\Windows\WindowsUpdate'
            ValueName = 'SetComplianceDeadline'
            Name   = 'Specify deadlines for automatic updates and restarts (Windows 10)'
            Reason = 'the Windows 10 form of the deadline policy, which the Windows 11 templates split in two.'
        }
        @{
            Configuration = 'Computer'
            Key    = 'Software\Policies\Microsoft\Windows\WindowsUpdate'
            ValueName = 'ConfigureDeadlineNoAutoReboot'
            Name   = 'Specify deadlines for automatic updates and restarts (Windows 10): no automatic restart until the end of the grace period'
            Reason = 'the Windows 10 form of the deadline policy, which the Windows 11 templates split in two.'
        }
        @{
            Configuration = 'Computer'
            Key    = 'Software\Microsoft\Windows\CurrentVersion\Policies\System'
            ValueName = 'InactivityTimeoutSecs'
            Name   = 'Interactive logon: Machine inactivity limit (seconds)'
            Reason = 'a security option, set in the 26H2 Security Baseline''s security template.'
        }
    )

    # Rows of list policies. The templates define the list but not its rows; these come from Microsoft's
    # attack surface reduction rules reference. A rule missing from here fails the check.
    KnownLists  = @(
        @{
            Key   = 'Software\Policies\Microsoft\Windows Defender\Windows Defender Exploit Guard\ASR\Rules'
            Data  = @{ '0' = 'Off'; '1' = 'Block'; '2' = 'Audit'; '6' = 'Warn' }
            Names = @{
                '75668c1f-73b5-4cf0-bb93-3ecf5cb7cc84' = 'Block Office applications from injecting code into other processes'
                '3b576869-a4ec-4529-8536-b80a7769e899' = 'Block Office applications from creating executable content'
                'd4f940ab-401b-4efc-aadc-ad5f3c50688a' = 'Block all Office applications from creating child processes'
                '92e97fa1-2edf-4476-bdd6-9dd0b4dddc7b' = 'Block Win32 API calls from Office macros'
                '5beb7efe-fd9a-4556-801d-275e5ffc04cc' = 'Block execution of potentially obfuscated scripts'
                'd3e037e1-3eb8-44c8-a917-57927947596d' = 'Block JavaScript or VBScript from launching downloaded executable content'
                'be9ba2d9-53ea-4cdc-84e5-9b1eeee46550' = 'Block executable content from email client and webmail'
                '9e6c4e1f-7d60-472f-ba1a-a39ef669e4b2' = 'Block credential stealing from the Windows local security authority subsystem (lsass.exe)'
                'b2b3f03d-6a65-4f7b-a9c7-1c7ef74a9ba4' = 'Block untrusted and unsigned processes that run from USB'
                '26190899-1602-49e8-8b27-eb1d0a1ce869' = 'Block Office communication application from creating child processes'
                '7674ba52-37eb-4a4f-a9a1-f0f9a1619a2c' = 'Block Adobe Reader from creating child processes'
                'c1db55ab-c21a-4637-bb3f-a12568109d35' = 'Use advanced protection against ransomware'
                'e6db77e5-3df2-4cf1-b95a-636979351e5b' = 'Block persistence through WMI event subscription'
                '56a863a9-875e-4185-98a7-b882c64b5ce5' = 'Block abuse of exploited vulnerable signed drivers'
                'd1e49aac-8f56-4280-b9ba-993a6d77406c' = 'Block process creations originating from PSExec and WMI commands'
            }
        }
    )
}
