# Quiet checklist

What to look at on a freshly installed machine, after the restart that follows first logon and one more sign-in. Each line is something that should be true.

## Setup

- [ ] Setup asked only which disk to install to.
- [ ] No Microsoft account, network or privacy screens appeared.
- [ ] The account has the password set at first logon, and the first-logon window reported no failed steps.

## Quiet

- [ ] Start shows no recommended or promoted apps, and no "account" prompts.
- [ ] Settings shows no suggestions, offers or Microsoft 365 banners on its home page.
- [ ] The lock screen shows no tips, facts or Spotlight content.
- [ ] No Widgets button and no search box on the taskbar.
- [ ] File Explorer's Home shows no recommended or account-based files.
- [ ] No Copilot app or taskbar button, and no Recall or Click to Do.
- [ ] Edge opens with no first-run screens, a new tab page without news or promoted sites, no sidebar and no Copilot button.
- [ ] Settings > Privacy & security > Diagnostics & feedback shows required diagnostic data only, managed by policy.
- [ ] Settings > Accounts > Windows backup shows syncing off and not changeable.
- [ ] OneDrive is not installed.

## Apps

- [ ] Gone: Clipchamp, Copilot, Microsoft 365 Copilot, Feedback Hub, News, Weather, Solitaire, Sticky Notes, Outlook, Teams, To Do, Photos, Paint, Media Player, Sound Recorder, Quick Assist, Get Help, Get Started, People, Power Automate, Dev Home, Clock, Mail and Calendar, Maps, Phone Link, Movies & TV.
- [ ] Still there: Calculator, Camera, Notepad, Terminal, Snipping Tool, and the Xbox apps.

## Still works

- [ ] Printing to a network or USB printer works.
- [ ] Game Bar opens with Win+G and records a clip.
- [ ] The Xbox app signs in.
- [ ] Windows is activated, if a product key was given.
- [ ] `wsl --status` runs; on a physical machine, Hyper-V Manager is present.

## Protection

- [ ] Windows Security shows no warnings, and reports that some settings are managed by the administrator.
- [ ] The machine locks after 15 minutes idle.
