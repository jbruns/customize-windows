# Quiet checklist

What to look at on a freshly installed machine, once you have restarted after first logon and signed in again. Each line is something that should be true. Quiet is the point; the last two sections check that Provisioning and Protection landed and that nothing useful broke.

Lines marked (11) apply to Windows 11 only.

## Windows Setup

- [ ] Windows Setup asked only which disk to install to.
- [ ] No Microsoft account, network or privacy screens appeared.
- [ ] The account has the password set at first logon.
- [ ] `%TEMP%\customize-windows-FirstLogon.log` reports no failed steps.

## Quiet

- [ ] Start shows no recommended or promoted apps, and no "account" prompts.
- [ ] Settings shows no suggestions, offers or Microsoft 365 banners on its home page.
- [ ] The lock screen shows no tips, facts or Spotlight content.
- [ ] No search box on the taskbar, and no Widgets button (11).
- [ ] File Explorer's Home shows no recommended or account-based files (11).
- [ ] No Copilot app or taskbar button, and no Recall or Click to Do (11).
- [ ] Edge opens with no first-run screens, a new tab page without news or promoted sites, no sidebar and no Copilot button.
- [ ] Settings > Privacy & security > Diagnostics & feedback shows required diagnostic data only, managed by policy.
- [ ] Settings > Accounts > Windows backup (on Windows 10, "Sync your settings") shows syncing off and not changeable.
- [ ] Signing in to Edge and turning on sync both work.
- [ ] While signed in to Edge there is still no Copilot button or sidebar, and no offer to organise tabs or finish your sentences.
- [ ] After a quick scan in Windows Security, no summary or "no action needed" notification appears.
- [ ] Settings > Privacy & security > Text and image generation is off and managed by policy (11).
- [ ] OneDrive is not installed.
- [ ] Settings > Windows Update says some settings are managed by the organisation, and "View configured update policies" lists the target feature version, the deadlines and the active hours.
- [ ] Windows Update still checks for, downloads and installs updates by itself, and offers no newer feature release.
- [ ] After an update that needs a restart, Windows asks and waits; it does not restart by itself before the deadline (about a week).

## Apps

- [ ] Gone: Clipchamp, Copilot, Microsoft 365 Copilot, Feedback Hub, News, Weather, Solitaire, Sticky Notes, Outlook, Teams, To Do, Photos, Paint, Media Player, Sound Recorder, Quick Assist, Get Help, Get Started, People, Power Automate, Dev Home, Clock, Mail and Calendar, Maps, Phone Link, Movies & TV. On Windows 10 also OneNote, Messaging and Skype; Copilot, Teams, To Do and Dev Home do not exist there.
- [ ] Still there: Calculator, Camera, Notepad, Snipping Tool, the Xbox apps, and Terminal (11).

## Still works

- [ ] Printing to a network or USB printer works.
- [ ] Game Bar opens with Win+G and records a clip.
- [ ] The Xbox app signs in.
- [ ] Windows is activated, if a product key was given.
- [ ] `wsl --status` runs; on a physical machine, Hyper-V Manager is present.

## Protection

- [ ] Windows Security > Virus & threat protection reports that some settings are managed by the administrator, and shows nothing turned off.
- [ ] The machine locks after 15 minutes idle.
