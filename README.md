# Customize-Windows

How to install Windows so that it stays out of its owner's way, using only what Microsoft documents and supports: an unmodified install image, an answer file, Group Policy, and app, feature and service management. No third-party tools run on the machine, and nothing is patched, stripped or tweaked.

It is one person's setup, published as it is. The choices are hard-coded and there are no releases.

> **Status:** the procedure below has not yet been run end to end on a real machine. The test installs are tracked in [#8](https://github.com/jbruns/customize-windows/issues/8) (Windows 11) and [#9](https://github.com/jbruns/customize-windows/issues/9) (Windows 10).

## What you need

- **Windows Enterprise.** The current Windows 11 release (26H2), or Windows 10 22H2.
- An unmodified Enterprise ISO, and a product key if the machine should activate.
- A USB stick of 8 GB or more, and a Windows machine to prepare it on.
- A wired network connection on the new machine. Setup's Wi-Fi screen is skipped.

**Pro and Home are not supported.** The policies that turn off consumer content, Windows Spotlight, optional diagnostic data and preinstalled apps are honoured only on Enterprise and Education; on Pro and Home, Windows ignores them without saying so. The script stops on those editions rather than leave a machine that looks configured and is not. See [ADR 0002](docs/adr/0002-own-overlay-on-enterprise-not-a-community-tool.md).

## What you get

- **Quiet**: no account prompt in Setup, no ads, tips or suggestions, no Copilot or Recall, a silent Edge, required diagnostic data only, and the preinstalled apps nobody asked for removed. Xbox and Game Bar are left alone.
- **Protection**: the few security settings worth having at home that Windows leaves off, such as attack surface reduction rules and a lock after 15 minutes idle. Microsoft's Security Baseline is not applied; see [ADR 0001](docs/adr/0001-drop-the-security-baseline.md).

Both live in the **Overlay**, two text files of policy settings in [`Overlay/`](Overlay). [`docs/overlay-report.md`](docs/overlay-report.md) lists every setting by its Group Policy name. [`GLOSSARY.md`](GLOSSARY.md) defines the terms.

## Install

### 1. Describe the machine

Copy `machine.example.psd1` to `machine.psd1` and fill in the computer name, the account name, the time zone and, optionally, the product key. Git ignores `machine.psd1`. Anything left out is asked for in the next step.

### 2. Build the media

From an elevated PowerShell window on a Windows machine, in this folder:

```powershell
.\New-InstallMedia.ps1 -IsoPath C:\path\to\windows-enterprise.iso -MachineFile .\machine.psd1
```

The script lists the USB disks, asks which one to use, and erases it only after you type `ERASE` and its number. It copies the ISO onto the stick unchanged (splitting the install image where FAT32 requires it), then adds the answer file and a `customize-windows` folder holding these scripts, the Overlay, `LGPO.exe` (downloaded from Microsoft) and `machine.psd1`.

If PowerShell refuses to run the script, allow it for this window first: `Set-ExecutionPolicy -Scope Process Bypass`.

### 3. Install Windows

Boot the new machine from the stick. Setup asks one thing: which disk to install to. Language, keyboard (US English), edition, computer name, time zone, privacy choices and the local administrator account come from the answer file. No Microsoft account is asked for.

### 4. First logon

Leave the stick in. Windows signs in to the new account once, with an empty password, and opens a window that:

1. makes you set a password;
2. applies the Overlay, disables a handful of unused services, uninstalls OneDrive, installs the product key and activates, and enables WSL and (on physical machines) Hyper-V;
3. offers to restart.

Restart. The preinstalled apps go at the next sign-in. A log is kept in `%TEMP%\customize-windows-FirstLogon.log`.

### 5. Software

Once signed in, install the usual software with winget, from the stick (replace `D:` with the stick's drive letter):

```powershell
powershell -ExecutionPolicy Bypass -File D:\customize-windows\Install-SWL.ps1
```

The list is in [`Install-SWL.ps1`](Install-SWL.ps1); edit it to taste. How the taskbar, Start menu and Explorer look is Personalisation, and is left to the owner.

### 6. Check

Go through the [Quiet checklist](docs/quiet-checklist.md).

## Virtual machines

A VM takes the unmodified Windows ISO plus a small second ISO with the answer file and scripts. Build the second one on any system with PowerShell:

```powershell
./New-InstallMedia.ps1 -StagingFolder ./answer -MachineFile ./machine.psd1
```

then turn the folder into an ISO:

```powershell
oscdimg -u2 -udfver102 answer answer.iso                # Windows, with the Windows ADK
hdiutil makehybrid -iso -joliet -o answer.iso answer    # macOS
```

Attach `answer.iso` as a second DVD drive and install as above. Hyper-V is not enabled inside a VM.

## Changing the Overlay

Edit `Overlay/Machine.txt` or `Overlay/User.txt`. Each entry is four lines in [LGPO text format](https://www.microsoft.com/en-us/download/details.aspx?id=55319), under a comment naming its Group Policy setting.

- Every push is checked against Microsoft's policy definitions; an entry that no policy defines, or a value the policy does not allow, fails the build.
- The same run produces a fresh `docs/overlay-report.md` as the `overlay-report` artifact. Commit it with the change.
- A weekly workflow opens an issue when Microsoft publishes new policy definitions for Windows 11 or Edge.

Tests and lint run locally with PowerShell 7, Pester and PSScriptAnalyzer:

```powershell
Invoke-Pester -Path tests
Invoke-ScriptAnalyzer -Path . -Recurse -Settings ./PSScriptAnalyzerSettings.psd1
```
