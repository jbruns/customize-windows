# Overlay report

Generated from `Overlay/Machine.txt` and `Overlay/User.txt` by `tools/Test-Overlay.ps1`. Do not edit by hand.

Policy names come from the Windows 11 26H2, Microsoft Edge 158 and Windows Notepad administrative templates.

## Computer policy

| Policy | Setting | Registry value |
| --- | --- | --- |
| Allow widgets | Disabled | `Software\Policies\Microsoft\Dsh!AllowNewsAndInterests` = `DWORD:0` |
| Do not show Windows tips | Enabled | `Software\Policies\Microsoft\Windows\CloudContent!DisableSoftLanding` = `DWORD:1` |
| Turn off Microsoft consumer experiences | Enabled | `Software\Policies\Microsoft\Windows\CloudContent!DisableWindowsConsumerFeatures` = `DWORD:1` |
| Turn off cloud consumer account state content | Enabled | `Software\Policies\Microsoft\Windows\CloudContent!DisableConsumerAccountStateContent` = `DWORD:1` |
| Turn off cloud optimized content | Enabled | `Software\Policies\Microsoft\Windows\CloudContent!DisableCloudOptimizedContent` = `DWORD:1` |
| Show or hide "Most used" list from Start menu | Choose one of the following actions: Hide | `Software\Policies\Microsoft\Windows\Explorer!ShowOrHideMostUsedApps` = `DWORD:2` |
| Remove "Recently added" list from Start Menu | Enabled | `Software\Policies\Microsoft\Windows\Explorer!HideRecentlyAddedApps` = `DWORD:1` |
| Remove Personalized Website Recommendations from the Recommended section in the Start Menu | Enabled | `Software\Policies\Microsoft\Windows\Explorer!HideRecommendedPersonalizedSites` = `DWORD:1` |
| Show files based on your account and cloud provider activity | Enabled | `Software\Policies\Microsoft\Windows\Explorer!DisableGraphRecentItems` = `DWORD:1` |
| Fully disable Search UI | Enabled | `Software\Policies\Microsoft\Windows\Windows Search!DisableSearch` = `DWORD:1` |
| Configures search on the taskbar | Search on the taskbar: Hide | `Software\Policies\Microsoft\Windows\Windows Search!SearchOnTaskbarMode` = `DWORD:0` |
| Allow search highlights | Disabled | `Software\Policies\Microsoft\Windows\Windows Search!EnableDynamicContentInWSB` = `DWORD:0` |
| Allow Cloud Search | Cloud Search Setting: Disable Cloud Search | `Software\Policies\Microsoft\Windows\Windows Search!AllowCloudSearch` = `DWORD:0` |
| Allow search and Cortana to use location | Disabled | `Software\Policies\Microsoft\Windows\Windows Search!AllowSearchToUseLocation` = `DWORD:0` |
| Allow Cortana | Disabled | `Software\Policies\Microsoft\Windows\Windows Search!AllowCortana` = `DWORD:0` |
| Allow Cortana above lock screen | Disabled | `Software\Policies\Microsoft\Windows\Windows Search!AllowCortanaAboveLock` = `DWORD:0` |
| Allow Diagnostic Data | AllowTelemetry: Send required diagnostic data | `Software\Policies\Microsoft\Windows\DataCollection!AllowTelemetry` = `DWORD:1` |
| Configure diagnostic data opt-in settings user interface | Enabled | `Software\Policies\Microsoft\Windows\DataCollection!DisableTelemetryOptInSettingsUx` = `DWORD:1` |
| Allow device name to be sent in Windows diagnostic data | Disabled | `Software\Policies\Microsoft\Windows\DataCollection!AllowDeviceNameInTelemetry` = `DWORD:0` |
| Limit Diagnostic Log Collection | Enabled | `Software\Policies\Microsoft\Windows\DataCollection!LimitDiagnosticLogCollection` = `DWORD:1` |
| Limit Dump Collection | Enabled | `Software\Policies\Microsoft\Windows\DataCollection!LimitDumpCollection` = `DWORD:1` |
| Limit optional diagnostic data for Desktop Analytics | Disabled | `Software\Policies\Microsoft\Windows\DataCollection!LimitEnhancedDiagnosticDataWindowsAnalytics` = `DWORD:0` |
| Configure collection of browsing data for Desktop Analytics | Configure telemetry collection: Do not allow sending intranet or internet history | `Software\Microsoft\Windows\CurrentVersion\Policies\DataCollection!MicrosoftEdgeDataOptIn` = `DWORD:0` |
| Disable OneSettings Downloads | Enabled | `Software\Policies\Microsoft\Windows\DataCollection!DisableOneSettingsDownloads` = `DWORD:1` |
| Enable OneSettings Auditing | Enabled | `Software\Policies\Microsoft\Windows\DataCollection!EnableOneSettingsAuditing` = `DWORD:1` |
| Do not show feedback notifications | Enabled | `Software\Policies\Microsoft\Windows\DataCollection!DoNotShowFeedbackNotifications` = `DWORD:1` |
| Toggle user control over Insider builds | Disabled | `Software\Policies\Microsoft\Windows\PreviewBuilds!AllowBuildPreview` = `DWORD:0` |
| Archive infrequently used apps | Disabled | `Software\Policies\Microsoft\Windows\Appx!AllowAutomaticAppArchiving` = `DWORD:0` |
| Do not sync | Enabled | `Software\Policies\Microsoft\Windows\SettingSync!DisableSettingSync` = `DWORD:2` |
| Do not sync | Allow users to turn syncing on: Off | `Software\Policies\Microsoft\Windows\SettingSync!DisableSettingSyncUserOverride` = `DWORD:1` |
| Do not sync accessibility settings | Enabled | `Software\Policies\Microsoft\Windows\SettingSync!DisableAccessibilitySettingSync` = `DWORD:2` |
| Do not sync accessibility settings | Allow users to turn "accessibility" syncing on: Off | `Software\Policies\Microsoft\Windows\SettingSync!DisableAccessibilitySettingSyncUserOverride` = `DWORD:1` |
| Do not sync app settings | Enabled | `Software\Policies\Microsoft\Windows\SettingSync!DisableApplicationSettingSync` = `DWORD:2` |
| Do not sync app settings | Allow users to turn "app settings" syncing on: Off | `Software\Policies\Microsoft\Windows\SettingSync!DisableApplicationSettingSyncUserOverride` = `DWORD:1` |
| Do not sync Apps | Enabled | `Software\Policies\Microsoft\Windows\SettingSync!DisableAppSyncSettingSync` = `DWORD:2` |
| Do not sync Apps | Allow users to turn "AppSync" syncing on: Off | `Software\Policies\Microsoft\Windows\SettingSync!DisableAppSyncSettingSyncUserOverride` = `DWORD:1` |
| Do not sync browser settings | Enabled | `Software\Policies\Microsoft\Windows\SettingSync!DisableWebBrowserSettingSync` = `DWORD:2` |
| Do not sync browser settings | Allow users to turn "browser" syncing on: Off | `Software\Policies\Microsoft\Windows\SettingSync!DisableWebBrowserSettingSyncUserOverride` = `DWORD:1` |
| Do not sync desktop personalization | Enabled | `Software\Policies\Microsoft\Windows\SettingSync!DisableDesktopThemeSettingSync` = `DWORD:2` |
| Do not sync desktop personalization | Allow users to turn "desktop personalization" syncing on: Off | `Software\Policies\Microsoft\Windows\SettingSync!DisableDesktopThemeSettingSyncUserOverride` = `DWORD:1` |
| Do not sync language preferences settings | Enabled | `Software\Policies\Microsoft\Windows\SettingSync!DisableLanguageSettingSync` = `DWORD:2` |
| Do not sync language preferences settings | Allow users to turn "language preferences" syncing on: Off | `Software\Policies\Microsoft\Windows\SettingSync!DisableLanguageSettingSyncUserOverride` = `DWORD:1` |
| Do not sync other Windows settings | Enabled | `Software\Policies\Microsoft\Windows\SettingSync!DisableWindowsSettingSync` = `DWORD:2` |
| Do not sync other Windows settings | Allow users to turn "other Windows settings" syncing on: Off | `Software\Policies\Microsoft\Windows\SettingSync!DisableWindowsSettingSyncUserOverride` = `DWORD:1` |
| Do not sync passwords | Enabled | `Software\Policies\Microsoft\Windows\SettingSync!DisableCredentialsSettingSync` = `DWORD:2` |
| Do not sync passwords | Allow users to turn "passwords" syncing on: Off | `Software\Policies\Microsoft\Windows\SettingSync!DisableCredentialsSettingSyncUserOverride` = `DWORD:1` |
| Do not sync personalize | Enabled | `Software\Policies\Microsoft\Windows\SettingSync!DisablePersonalizationSettingSync` = `DWORD:2` |
| Do not sync personalize | Allow users to turn "personalize" syncing on: Off | `Software\Policies\Microsoft\Windows\SettingSync!DisablePersonalizationSettingSyncUserOverride` = `DWORD:1` |
| Do not sync start settings | Enabled | `Software\Policies\Microsoft\Windows\SettingSync!DisableStartLayoutSettingSync` = `DWORD:2` |
| Do not sync start settings | Allow users to turn "start layout" syncing on: Off | `Software\Policies\Microsoft\Windows\SettingSync!DisableStartLayoutSettingSyncUserOverride` = `DWORD:1` |
| Allow Recall to be enabled | Disabled | `Software\Policies\Microsoft\Windows\WindowsAI!AllowRecallEnablement` = `DWORD:0` |
| Turn off saving snapshots for use with Recall | Enabled | `Software\Policies\Microsoft\Windows\WindowsAI!DisableAIDataAnalysis` = `DWORD:1` |
| Disable Click to Do | Enabled | `Software\Policies\Microsoft\Windows\WindowsAI!DisableClickToDo` = `DWORD:1` |
| Disable Settings agentic search experience | Enabled | `Software\Policies\Microsoft\Windows\WindowsAI!DisableSettingsAgent` = `DWORD:1` |
| Configure Agent Connectors | Configure Agent Connectors: Force Disable | `Software\Policies\Microsoft\Windows\WindowsAI!ConfigureAgentConnectors` = `DWORD:2` |
| Disable Copilot Pin Screen | Enabled | `Software\Policies\Microsoft\Windows\CloudContent!DisableCopilotPinScreen` = `DWORD:1` |
| Disable Image Creator | Enabled | `Software\Microsoft\Windows\CurrentVersion\Policies\Paint!DisableImageCreator` = `DWORD:1` |
| Disable Cocreator | Enabled | `Software\Microsoft\Windows\CurrentVersion\Policies\Paint!DisableCocreator` = `DWORD:1` |
| Disable generative fill | Enabled | `Software\Microsoft\Windows\CurrentVersion\Policies\Paint!DisableGenerativeFill` = `DWORD:1` |
| Disable AI features in Notepad | Enabled | `Software\Policies\WindowsNotepad!DisableAIFeatures` = `DWORD:1` |
| Hide the First-run experience and splash screen | Enabled | `Software\Policies\Microsoft\Edge!HideFirstRunExperience` = `DWORD:1` |
| Automatically import another browser's data and settings at first run | Automatically import another browser's data and settings at first run: Disables automatic import, and the import section of the first-run experience is skipped | `Software\Policies\Microsoft\Edge!AutoImportAtFirstRun` = `DWORD:4` |
| Set Microsoft Edge as default browser | Disabled | `Software\Policies\Microsoft\Edge!DefaultBrowserSettingEnabled` = `DWORD:0` |
| Enables default browser settings campaigns | Disabled | `Software\Policies\Microsoft\Edge!DefaultBrowserSettingsCampaignEnabled` = `DWORD:0` |
| Allow notifications to set Microsoft Edge as default PDF reader | Disabled | `Software\Policies\Microsoft\Edge!ShowPDFDefaultRecommendationsEnabled` = `DWORD:0` |
| Allow Pin to taskbar wizard | Disabled | `Software\Policies\Microsoft\Edge!PinningWizardAllowed` = `DWORD:0` |
| Allow feature recommendations and browser assistance notifications from Microsoft Edge | Disabled | `Software\Policies\Microsoft\Edge!ShowRecommendationsEnabled` = `DWORD:0` |
| Choose whether users can receive customized background images and text, suggestions, notifications, and tips for Microsoft services | Disabled | `Software\Policies\Microsoft\Edge!SpotlightExperiencesAndRecommendationsEnabled` = `DWORD:0` |
| Shopping in Microsoft Edge Enabled | Disabled | `Software\Policies\Microsoft\Edge!EdgeShoppingAssistantEnabled` = `DWORD:0` |
| Show Microsoft Rewards experiences | Disabled | `Software\Policies\Microsoft\Edge!ShowMicrosoftRewards` = `DWORD:0` |
| Microsoft Edge Insider Promotion Enabled | Disabled | `Software\Policies\Microsoft\Edge!MicrosoftEdgeInsiderPromotionEnabled` = `DWORD:0` |
| Shows button on native PDF viewer in Microsoft Edge that allows users to sign up for Adobe Acrobat subscription | Disabled | `Software\Policies\Microsoft\Edge!ShowAcrobatSubscriptionButton` = `DWORD:0` |
| Enable Microsoft Bing trending suggestions in the address bar | Disabled | `Software\Policies\Microsoft\Edge!AddressBarTrendingSuggestEnabled` = `DWORD:0` |
| Allow Microsoft content on the new tab page | Disabled | `Software\Policies\Microsoft\Edge!NewTabPageContentEnabled` = `DWORD:0` |
| Hide the default top sites from the new tab page | Enabled | `Software\Policies\Microsoft\Edge!NewTabPageHideDefaultTopSites` = `DWORD:1` |
| Disable Bing chat entry-points on Microsoft Edge Enterprise new tab page | Disabled | `Software\Policies\Microsoft\Edge!NewTabPageBingChatEnabled` = `DWORD:0` |
| Show Hubs Sidebar | Disabled | `Software\Policies\Microsoft\Edge!HubsSidebarEnabled` = `DWORD:0` |
| Standalone Sidebar Enabled | Disabled | `Software\Policies\Microsoft\Edge!StandaloneHubsSidebarEnabled` = `DWORD:0` |
| Enable the Search bar | Disabled | `Software\Policies\Microsoft\Edge!SearchbarAllowed` = `DWORD:0` |
| Allow the Search bar at Windows startup | Disabled | `Software\Policies\Microsoft\Edge!SearchbarIsEnabledOnStartup` = `DWORD:0` |
| Enable Copilot address bar suggestions | Disabled | `Software\Policies\Microsoft\Edge!CopilotAddressBarSuggestionsEnabled` = `DWORD:0` |
| Controls the availability of browsing with Copilot in Microsoft Edge. | Disabled | `Software\Policies\Microsoft\Edge!AllowBrowsingWithCopilot` = `DWORD:0` |
| Allow Copilot to take browser actions on your behalf. | Disabled | `Software\Policies\Microsoft\Edge!CopilotCoworkToolActionsEnabled` = `DWORD:0` |
| Settings for GenAI local foundational model | Settings for GenAI local foundational model: Do not download model | `Software\Policies\Microsoft\Edge!GenAILocalFoundationalModelSettings` = `DWORD:1` |
| Enable startup boost | Disabled | `Software\Policies\Microsoft\Edge!StartupBoostEnabled` = `DWORD:0` |
| Continue running background apps after Microsoft Edge closes | Disabled | `Software\Policies\Microsoft\Edge!BackgroundModeEnabled` = `DWORD:0` |
| Launch Microsoft Edge on Windows startup | Disabled | `Software\Policies\Microsoft\Edge!LaunchEdgeOnWindowsStartupEnabled` = `DWORD:0` |
| Send required and optional diagnostic data about browser usage | Send required and optional diagnostic data about browser usage: Required data | `Software\Policies\Microsoft\Edge!DiagnosticData` = `DWORD:1` |
| Allow personalization of ads, Microsoft Edge, search, news and other Microsoft services by sending browsing history, favorites and collections, usage and other browsing data to Microsoft | Disabled | `Software\Policies\Microsoft\Edge!PersonalizationReportingEnabled` = `DWORD:0` |
| Allow user feedback | Disabled | `Software\Policies\Microsoft\Edge!UserFeedbackAllowed` = `DWORD:0` |
| Create Desktop Shortcut upon install default | Disabled | `Software\Policies\Microsoft\EdgeUpdate!CreateDesktopShortcutDefault` = `DWORD:0` |
| Remove Default Microsoft Store packages from the system. | Enabled | `Software\Policies\Microsoft\Windows\Appx\RemoveDefaultMicrosoftStorePackages!Enabled` = `DWORD:1` |
| Remove Default Microsoft Store packages from the system. | Feedback Hub: On | `Software\Policies\Microsoft\Windows\Appx\RemoveDefaultMicrosoftStorePackages\Microsoft.WindowsFeedbackHub_8wekyb3d8bbwe!RemovePackage` = `DWORD:1` |
| Remove Default Microsoft Store packages from the system. | Microsoft 365 Copilot: On | `Software\Policies\Microsoft\Windows\Appx\RemoveDefaultMicrosoftStorePackages\Microsoft.MicrosoftOfficeHub_8wekyb3d8bbwe!RemovePackage` = `DWORD:1` |
| Remove Default Microsoft Store packages from the system. | Microsoft Clipchamp: On | `Software\Policies\Microsoft\Windows\Appx\RemoveDefaultMicrosoftStorePackages\Clipchamp.Clipchamp_yxz26nhyzhsrt!RemovePackage` = `DWORD:1` |
| Remove Default Microsoft Store packages from the system. | Microsoft Copilot: On | `Software\Policies\Microsoft\Windows\Appx\RemoveDefaultMicrosoftStorePackages\Microsoft.Copilot_8wekyb3d8bbwe!RemovePackage` = `DWORD:1` |
| Remove Default Microsoft Store packages from the system. | Microsoft News: On | `Software\Policies\Microsoft\Windows\Appx\RemoveDefaultMicrosoftStorePackages\Microsoft.BingNews_8wekyb3d8bbwe!RemovePackage` = `DWORD:1` |
| Remove Default Microsoft Store packages from the system. | Microsoft Photos **: On | `Software\Policies\Microsoft\Windows\Appx\RemoveDefaultMicrosoftStorePackages\Microsoft.Windows.Photos_8wekyb3d8bbwe!RemovePackage` = `DWORD:1` |
| Remove Default Microsoft Store packages from the system. | Microsoft Solitaire Collection: On | `Software\Policies\Microsoft\Windows\Appx\RemoveDefaultMicrosoftStorePackages\Microsoft.MicrosoftSolitaireCollection_8wekyb3d8bbwe!RemovePackage` = `DWORD:1` |
| Remove Default Microsoft Store packages from the system. | Microsoft Sticky Notes: On | `Software\Policies\Microsoft\Windows\Appx\RemoveDefaultMicrosoftStorePackages\Microsoft.MicrosoftStickyNotes_8wekyb3d8bbwe!RemovePackage` = `DWORD:1` |
| Remove Default Microsoft Store packages from the system. | MSN Weather: On | `Software\Policies\Microsoft\Windows\Appx\RemoveDefaultMicrosoftStorePackages\Microsoft.BingWeather_8wekyb3d8bbwe!RemovePackage` = `DWORD:1` |
| Remove Default Microsoft Store packages from the system. | Outlook for Windows: On | `Software\Policies\Microsoft\Windows\Appx\RemoveDefaultMicrosoftStorePackages\Microsoft.OutlookForWindows_8wekyb3d8bbwe!RemovePackage` = `DWORD:1` |
| Remove Default Microsoft Store packages from the system. | Paint: On | `Software\Policies\Microsoft\Windows\Appx\RemoveDefaultMicrosoftStorePackages\Microsoft.Paint_8wekyb3d8bbwe!RemovePackage` = `DWORD:1` |
| Remove Default Microsoft Store packages from the system. | Quick Assist: On | `Software\Policies\Microsoft\Windows\Appx\RemoveDefaultMicrosoftStorePackages\MicrosoftCorporationII.QuickAssist_8wekyb3d8bbwe!RemovePackage` = `DWORD:1` |
| Remove Default Microsoft Store packages from the system. | Windows Media Player **: On | `Software\Policies\Microsoft\Windows\Appx\RemoveDefaultMicrosoftStorePackages\Microsoft.ZuneMusic_8wekyb3d8bbwe!RemovePackage` = `DWORD:1` |
| Remove Default Microsoft Store packages from the system. | Windows Sound Recorder: On | `Software\Policies\Microsoft\Windows\Appx\RemoveDefaultMicrosoftStorePackages\Microsoft.WindowsSoundRecorder_8wekyb3d8bbwe!RemovePackage` = `DWORD:1` |
| Remove Default Microsoft Store packages from the system. | Microsoft Teams: On | `Software\Policies\Microsoft\Windows\Appx\RemoveDefaultMicrosoftStorePackages\MSTeams_8wekyb3d8bbwe!RemovePackage` = `DWORD:1` |
| Remove Default Microsoft Store packages from the system. | Microsoft To Do: On | `Software\Policies\Microsoft\Windows\Appx\RemoveDefaultMicrosoftStorePackages\Microsoft.Todos_8wekyb3d8bbwe!RemovePackage` = `DWORD:1` |
| Remove Default Microsoft Store packages from the system. | Snipping Tool: Off | `Software\Policies\Microsoft\Windows\Appx\RemoveDefaultMicrosoftStorePackages\Microsoft.ScreenSketch_8wekyb3d8bbwe!RemovePackage` = `DWORD:0` |
| Remove Default Microsoft Store packages from the system. | Windows Calculator: Off | `Software\Policies\Microsoft\Windows\Appx\RemoveDefaultMicrosoftStorePackages\Microsoft.WindowsCalculator_8wekyb3d8bbwe!RemovePackage` = `DWORD:0` |
| Remove Default Microsoft Store packages from the system. | Windows Camera **: Off | `Software\Policies\Microsoft\Windows\Appx\RemoveDefaultMicrosoftStorePackages\Microsoft.WindowsCamera_8wekyb3d8bbwe!RemovePackage` = `DWORD:0` |
| Remove Default Microsoft Store packages from the system. | Windows Notepad **: Off | `Software\Policies\Microsoft\Windows\Appx\RemoveDefaultMicrosoftStorePackages\Microsoft.WindowsNotepad_8wekyb3d8bbwe!RemovePackage` = `DWORD:0` |
| Remove Default Microsoft Store packages from the system. | Windows Terminal: Off | `Software\Policies\Microsoft\Windows\Appx\RemoveDefaultMicrosoftStorePackages\Microsoft.WindowsTerminal_8wekyb3d8bbwe!RemovePackage` = `DWORD:0` |
| Remove Default Microsoft Store packages from the system. | Xbox Gaming App: Off | `Software\Policies\Microsoft\Windows\Appx\RemoveDefaultMicrosoftStorePackages\Microsoft.GamingApp_8wekyb3d8bbwe!RemovePackage` = `DWORD:0` |
| Remove Default Microsoft Store packages from the system. | Xbox Identity Provider *: Off | `Software\Policies\Microsoft\Windows\Appx\RemoveDefaultMicrosoftStorePackages\Microsoft.XboxIdentityProvider_8wekyb3d8bbwe!RemovePackage` = `DWORD:0` |
| Remove Default Microsoft Store packages from the system. | Xbox Speech To Text Overlay *: Off | `Software\Policies\Microsoft\Windows\Appx\RemoveDefaultMicrosoftStorePackages\Microsoft.XboxSpeechToTextOverlay_8wekyb3d8bbwe!RemovePackage` = `DWORD:0` |
| Remove Default Microsoft Store packages from the system. | Xbox TCUI *: Off | `Software\Policies\Microsoft\Windows\Appx\RemoveDefaultMicrosoftStorePackages\Microsoft.Xbox.TCUI_8wekyb3d8bbwe!RemovePackage` = `DWORD:0` |
| Remove Default Microsoft Store packages from the system. | Specify additional package family names to remove: Microsoft.GetHelp_8wekyb3d8bbwe\0Microsoft.Getstarted_8wekyb3d8bbwe\0Microsoft.People_8wekyb3d8bbwe\0Microsoft.PowerAutomateDesktop_8wekyb3d8bbwe\0Microsoft.Windows.DevHome_8wekyb3d8bbwe\0Microsoft.WindowsAlarms_8wekyb3d8bbwe\0microsoft.windowscommunicationsapps_8wekyb3d8bbwe\0Microsoft.WindowsMaps_8wekyb3d8bbwe\0Microsoft.YourPhone_8wekyb3d8bbwe\0Microsoft.ZuneVideo_8wekyb3d8bbwe | `Software\Policies\Microsoft\Windows\Appx\RemoveDefaultMicrosoftStorePackages!DynamicRemovalList` = `MULTISZ:Microsoft.GetHelp_8wekyb3d8bbwe\0Microsoft.Getstarted_8wekyb3d8bbwe\0Microsoft.People_8wekyb3d8bbwe\0Microsoft.PowerAutomateDesktop_8wekyb3d8bbwe\0Microsoft.Windows.DevHome_8wekyb3d8bbwe\0Microsoft.WindowsAlarms_8wekyb3d8bbwe\0microsoft.windowscommunicationsapps_8wekyb3d8bbwe\0Microsoft.WindowsMaps_8wekyb3d8bbwe\0Microsoft.YourPhone_8wekyb3d8bbwe\0Microsoft.ZuneVideo_8wekyb3d8bbwe` |
| Configure detection for potentially unwanted applications | Enabled | `Software\Policies\Microsoft\Windows Defender!PUAProtection` = `DWORD:1` |
| Configure the 'Block at First Sight' feature | Enabled | `Software\Policies\Microsoft\Windows Defender\Spynet!DisableBlockAtFirstSeen` = `DWORD:0` |
| Prevent users and apps from accessing dangerous websites | Enabled | `Software\Policies\Microsoft\Windows Defender\Windows Defender Exploit Guard\Network Protection!EnableNetworkProtection` = `DWORD:1` |
| Configure Attack Surface Reduction rules | Enabled | `Software\Policies\Microsoft\Windows Defender\Windows Defender Exploit Guard\ASR!ExploitGuard_ASR_Rules` = `DWORD:1` |
| Configure Attack Surface Reduction rules | 75668c1f-73b5-4cf0-bb93-3ecf5cb7cc84 = 1 | `Software\Policies\Microsoft\Windows Defender\Windows Defender Exploit Guard\ASR\Rules!75668c1f-73b5-4cf0-bb93-3ecf5cb7cc84` = `SZ:1` |
| Configure Attack Surface Reduction rules | 3b576869-a4ec-4529-8536-b80a7769e899 = 1 | `Software\Policies\Microsoft\Windows Defender\Windows Defender Exploit Guard\ASR\Rules!3b576869-a4ec-4529-8536-b80a7769e899` = `SZ:1` |
| Configure Attack Surface Reduction rules | d4f940ab-401b-4efc-aadc-ad5f3c50688a = 1 | `Software\Policies\Microsoft\Windows Defender\Windows Defender Exploit Guard\ASR\Rules!d4f940ab-401b-4efc-aadc-ad5f3c50688a` = `SZ:1` |
| Configure Attack Surface Reduction rules | 92e97fa1-2edf-4476-bdd6-9dd0b4dddc7b = 1 | `Software\Policies\Microsoft\Windows Defender\Windows Defender Exploit Guard\ASR\Rules!92e97fa1-2edf-4476-bdd6-9dd0b4dddc7b` = `SZ:1` |
| Configure Attack Surface Reduction rules | 5beb7efe-fd9a-4556-801d-275e5ffc04cc = 1 | `Software\Policies\Microsoft\Windows Defender\Windows Defender Exploit Guard\ASR\Rules!5beb7efe-fd9a-4556-801d-275e5ffc04cc` = `SZ:1` |
| Configure Attack Surface Reduction rules | d3e037e1-3eb8-44c8-a917-57927947596d = 1 | `Software\Policies\Microsoft\Windows Defender\Windows Defender Exploit Guard\ASR\Rules!d3e037e1-3eb8-44c8-a917-57927947596d` = `SZ:1` |
| Configure Attack Surface Reduction rules | be9ba2d9-53ea-4cdc-84e5-9b1eeee46550 = 1 | `Software\Policies\Microsoft\Windows Defender\Windows Defender Exploit Guard\ASR\Rules!be9ba2d9-53ea-4cdc-84e5-9b1eeee46550` = `SZ:1` |
| Configure Attack Surface Reduction rules | 9e6c4e1f-7d60-472f-ba1a-a39ef669e4b2 = 1 | `Software\Policies\Microsoft\Windows Defender\Windows Defender Exploit Guard\ASR\Rules!9e6c4e1f-7d60-472f-ba1a-a39ef669e4b2` = `SZ:1` |
| Configure Attack Surface Reduction rules | b2b3f03d-6a65-4f7b-a9c7-1c7ef74a9ba4 = 1 | `Software\Policies\Microsoft\Windows Defender\Windows Defender Exploit Guard\ASR\Rules!b2b3f03d-6a65-4f7b-a9c7-1c7ef74a9ba4` = `SZ:1` |
| Configure Attack Surface Reduction rules | 26190899-1602-49e8-8b27-eb1d0a1ce869 = 1 | `Software\Policies\Microsoft\Windows Defender\Windows Defender Exploit Guard\ASR\Rules!26190899-1602-49e8-8b27-eb1d0a1ce869` = `SZ:1` |
| Configure Attack Surface Reduction rules | 7674ba52-37eb-4a4f-a9a1-f0f9a1619a2c = 1 | `Software\Policies\Microsoft\Windows Defender\Windows Defender Exploit Guard\ASR\Rules!7674ba52-37eb-4a4f-a9a1-f0f9a1619a2c` = `SZ:1` |
| Configure Attack Surface Reduction rules | c1db55ab-c21a-4637-bb3f-a12568109d35 = 1 | `Software\Policies\Microsoft\Windows Defender\Windows Defender Exploit Guard\ASR\Rules!c1db55ab-c21a-4637-bb3f-a12568109d35` = `SZ:1` |
| Configure Attack Surface Reduction rules | e6db77e5-3df2-4cf1-b95a-636979351e5b = 1 | `Software\Policies\Microsoft\Windows Defender\Windows Defender Exploit Guard\ASR\Rules!e6db77e5-3df2-4cf1-b95a-636979351e5b` = `SZ:1` |
| Configure Attack Surface Reduction rules | 56a863a9-875e-4185-98a7-b882c64b5ce5 = 1 | `Software\Policies\Microsoft\Windows Defender\Windows Defender Exploit Guard\ASR\Rules!56a863a9-875e-4185-98a7-b882c64b5ce5` = `SZ:1` |
| Configure Attack Surface Reduction rules | d1e49aac-8f56-4280-b9ba-993a6d77406c = 2 | `Software\Policies\Microsoft\Windows Defender\Windows Defender Exploit Guard\ASR\Rules!d1e49aac-8f56-4280-b9ba-993a6d77406c` = `SZ:2` |
| Configure Windows Defender SmartScreen | Enabled | `Software\Policies\Microsoft\Windows\System!EnableSmartScreen` = `DWORD:1` |
| Configure Windows Defender SmartScreen | Pick one of the following settings: Warn | `Software\Policies\Microsoft\Windows\System!ShellSmartScreenLevel` = `SZ:Warn` |
| Service Enabled | Enabled | `Software\Policies\Microsoft\Windows\WTDS\Components!ServiceEnabled` = `DWORD:1` |
| Notify Malicious | Enabled | `Software\Policies\Microsoft\Windows\WTDS\Components!NotifyMalicious` = `DWORD:1` |
| Notify Password Reuse | Enabled | `Software\Policies\Microsoft\Windows\WTDS\Components!NotifyPasswordReuse` = `DWORD:1` |
| Notify Unsafe App | Enabled | `Software\Policies\Microsoft\Windows\WTDS\Components!NotifyUnsafeApp` = `DWORD:1` |
| Turn off multicast name resolution | Enabled | `Software\Policies\Microsoft\Windows NT\DNSClient!EnableMulticast` = `DWORD:0` |
| Configure NetBIOS settings | Configure NetBIOS options: Disable NetBIOS name resolution | `Software\Policies\Microsoft\Windows NT\DNSClient!EnableNetbios` = `DWORD:0` |
| Turn off Autoplay | Turn off Autoplay on: All drives | `Software\Microsoft\Windows\CurrentVersion\Policies\Explorer!NoDriveTypeAutoRun` = `DWORD:255` |
| Set the default behavior for AutoRun | Default AutoRun Behavior: Do not execute any autorun commands | `Software\Microsoft\Windows\CurrentVersion\Policies\Explorer!NoAutorun` = `DWORD:1` |
| Disallow Autoplay for non-volume devices | Enabled | `Software\Policies\Microsoft\Windows\Explorer!NoAutoplayfornonVolume` = `DWORD:1` |
| Interactive logon: Machine inactivity limit | 900 | `Software\Microsoft\Windows\CurrentVersion\Policies\System!InactivityTimeoutSecs` = `DWORD:900` |

## User policy

| Policy | Setting | Registry value |
| --- | --- | --- |
| Turn off all Windows spotlight features | Enabled | `Software\Policies\Microsoft\Windows\CloudContent!DisableWindowsSpotlightFeatures` = `DWORD:1` |
| Configure Windows spotlight on lock screen | Disabled | `Software\Policies\Microsoft\Windows\CloudContent!ConfigureWindowsSpotlight` = `DWORD:2` |
| Configure Windows spotlight on lock screen | Include content from Enterprise spotlight: Off | `Software\Policies\Microsoft\Windows\CloudContent!IncludeEnterpriseSpotlight` = `DWORD:0` |
| Turn off Spotlight collection on Desktop | Enabled | `Software\Policies\Microsoft\Windows\CloudContent!DisableSpotlightCollectionOnDesktop` = `DWORD:1` |
| Turn off Windows Spotlight on Action Center | Enabled | `Software\Policies\Microsoft\Windows\CloudContent!DisableWindowsSpotlightOnActionCenter` = `DWORD:1` |
| Turn off Windows Spotlight on Settings | Enabled | `Software\Policies\Microsoft\Windows\CloudContent!DisableWindowsSpotlightOnSettings` = `DWORD:1` |
| Turn off the Windows Welcome Experience | Enabled | `Software\Policies\Microsoft\Windows\CloudContent!DisableWindowsSpotlightWindowsWelcomeExperience` = `DWORD:1` |
| Do not suggest third-party content in Windows spotlight | Enabled | `Software\Policies\Microsoft\Windows\CloudContent!DisableThirdPartySuggestions` = `DWORD:1` |
| Do not use diagnostic data for tailored experiences | Enabled | `Software\Policies\Microsoft\Windows\CloudContent!DisableTailoredExperiencesWithDiagnosticData` = `DWORD:1` |
| Remove Recommended section from Start Menu | Enabled | `Software\Policies\Microsoft\Windows\Explorer!HideRecommendedSection` = `DWORD:1` |
| Remove Personalized Website Recommendations from the Recommended section in the Start Menu | Enabled | `Software\Policies\Microsoft\Windows\Explorer!HideRecommendedPersonalizedSites` = `DWORD:1` |
| Remove "Recently added" list from Start Menu | Enabled | `Software\Policies\Microsoft\Windows\Explorer!HideRecentlyAddedApps` = `DWORD:1` |
| Turn off account notifications in Start | Enabled | `Software\Policies\Microsoft\Windows\CurrentVersion\AccountNotifications!DisableAccountNotifications` = `DWORD:1` |
| Turn off notification area cleanup | Enabled | `Software\Microsoft\Windows\CurrentVersion\Policies\Explorer!NoAutoTrayNotify` = `DWORD:1` |
| Turn off Windows Copilot | Enabled | `Software\Policies\Microsoft\Windows\WindowsCopilot!TurnOffWindowsCopilot` = `DWORD:1` |
| Allow Diagnostic Data | AllowTelemetry: Send required diagnostic data | `Software\Policies\Microsoft\Windows\DataCollection!AllowTelemetry` = `DWORD:1` |
| Configure collection of browsing data for Desktop Analytics | Configure telemetry collection: Do not allow sending intranet or internet history | `Software\Microsoft\Windows\CurrentVersion\Policies\DataCollection!MicrosoftEdgeDataOptIn` = `DWORD:0` |

