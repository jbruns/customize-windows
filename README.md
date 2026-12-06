# Customize-Windows

How to install Windows so that it stays out of its owner's way, using only what Microsoft documents and supports: an unmodified install image, an answer file, Group Policy, and app, feature and service management. Nothing but Microsoft's own tools configures the machine, and nothing is patched or stripped.

It is one person's configuration, published as it is. The choices are hard-coded and there are no releases.

> **Status:** the procedure below has not yet been run end to end on a real machine. The test installs are tracked in [#8](https://github.com/jbruns/customize-windows/issues/8) (Windows 11) and [#9](https://github.com/jbruns/customize-windows/issues/9) (Windows 10).

## What you need

- **Windows Enterprise, 64-bit Intel or AMD (x64).** The current Windows 11 release (26H2), or Windows 10 22H2. The answer file does nothing on ARM64.
- An unmodified Enterprise ISO, and a product key if the machine should activate.
- A USB stick of 16 GB or more, and a Windows machine to prepare it on, with a copy of this repository (clone it or download it as a zip).
- A wired network connection on the new machine. Windows Setup's Wi-Fi screen is skipped.

**Pro and Home are not supported.** Windows honours the policies that turn off consumer content, Windows Spotlight, optional diagnostic data and preinstalled apps only on its Enterprise and Education editions; on Pro and Home it ignores them without saying so. (Education is not a Target either: it has not been tried.) The script stops on anything but Enterprise rather than leave a machine that looks configured and is not. See [ADR 0002](docs/adr/0002-own-overlay-on-enterprise-not-a-community-tool.md).

## What you get

- **Quiet**: no account prompt in Windows Setup, no ads, tips or suggestions, no Copilot or Recall, a silent Edge, required diagnostic data only, no restart or feature upgrade you did not choose, and the preinstalled apps nobody asked for removed. Xbox and Game Bar are left alone.
- **Protection**: the few security settings worth having at home that Windows leaves off, such as attack surface reduction rules and a lock after 15 minutes idle. Microsoft's Security Baseline is not applied; see [ADR 0001](docs/adr/0001-drop-the-security-baseline.md).

Both live in the **Overlay**, a few text files of policy settings in [`Overlay/`](Overlay). [`docs/overlay-report.md`](docs/overlay-report.md) lists every setting by its Group Policy name. [`GLOSSARY.md`](GLOSSARY.md) defines the terms.

## Install

### 1. Describe the machine

Copy `machine.example.psd1` to `machine.psd1` and fill in the computer name, the account name, the time zone and, optionally, the product key. Git ignores `machine.psd1`. A computer name, account name or time zone left out is asked for in the next step; without a product key, activation is skipped.

The software installed in step 5 is the **Loadout**, listed in [`Loadout.psd1`](Loadout.psd1). Edit it now; the media gets a copy. To give this machine only part of it, set `LoadoutGroups` or `LoadoutSkip` in `machine.psd1`.

### 2. Build the media

From an elevated PowerShell window on a Windows machine, in this folder:

```powershell
Set-ExecutionPolicy -Scope Process Bypass    # allows these scripts in this window only
.\New-InstallMedia.ps1 -IsoPath C:\path\to\windows-enterprise.iso -MachineFile .\machine.psd1
```

The script lists the USB disks, asks which one to use, and erases it only after you type `ERASE` and its number. It copies the ISO onto the stick unchanged (splitting the install image where FAT32 requires it), then adds the answer file and a `customize-windows` folder holding these scripts, the Overlay, `LGPO.exe` (downloaded from Microsoft) and `machine.psd1`.

### 3. Install Windows

Boot the new machine from the stick. Windows Setup asks one thing: which disk to install to. Language, keyboard (US English), edition, computer name, time zone, privacy choices and the local administrator account come from the answer file. No Microsoft account is asked for.

### 4. First logon

Leave the stick in. Windows signs in to the new account once, with an empty password, and opens a window that:

1. makes you set a password;
2. applies the Overlay, disables a handful of unused services, uninstalls OneDrive, installs the product key and activates, and enables WSL and (on physical machines) Hyper-V;
3. offers to restart.

Restart and sign in. On Windows 11 the preinstalled apps are removed at that sign-in; on Windows 10 they are already gone. A log is kept in `%TEMP%\customize-windows-FirstLogon.log`.

### 5. Software

Install the Loadout with winget, from the stick (replace `D:` with its drive letter). Use a normal PowerShell window, not an elevated one:

```powershell
powershell -ExecutionPolicy Bypass -File D:\customize-windows\Install-Loadout.ps1
```

It fetches Microsoft's WinGet module, installs or repairs winget if needed, and asks for elevation once. After that it needs no attention. It ends with a table of what happened to each package and the steps left to you, such as entering licence keys. One package failing does not stop the others.

- **Run it again** whenever you like: it installs only what is missing and never uninstalls anything.
- **`-WhatIf`** prints the plan and changes nothing.
- **`-Upgrade`** also upgrades Loadout packages that are present, except those that update themselves.
- **`-SkipShellPatchers`** leaves out Shell patchers such as StartAllBack.

Logs are `%TEMP%\customize-windows-Loadout.log` and, per package, the `%TEMP%\customize-windows-Loadout` folder.

#### When a download does not match

winget checks every download against a hash in its manifest. A vendor that replaces a download without changing its name breaks that check until the manifest is corrected, usually within days. The run then fails that package and prints the expected and actual hashes, the download's signature and signer, and its version. If you are satisfied the file is the vendor's, install that one package anyway:

```powershell
powershell -ExecutionPolicy Bypass -File D:\customize-windows\Install-Loadout.ps1 -AllowHashMismatch GPSoftware.DirectoryOpus
```

That run asks for elevation twice (to permit the override in winget, then to withdraw the permission), and the package's own installer asks once more.

#### Before a Windows feature update

A Shell patcher depends on Explorer internals that feature updates change, and Windows preview builds have been reported to refuse an upgrade with one installed. Uninstall StartAllBack before a feature update, then run `Install-Loadout.ps1` again afterwards.

How the taskbar, Start menu and Explorer look is Personalisation. The Loadout can install software for it; setting it up is left to the owner.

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

Attach `answer.iso` as a second DVD drive, keep it attached through first logon, and install as above. Hyper-V is not enabled inside a Hyper-V, VMware, VirtualBox or Xen guest; other hosts are not recognised as virtual. The folder and the ISO hold `machine.psd1`; git ignores both.

## Changing the Overlay

Edit the files in `Overlay/`: `Machine.txt` and `User.txt` go on every machine, and `Windows11.txt` or `Windows10.txt` on that Windows only. Each entry is four lines in [LGPO text format](https://www.microsoft.com/en-us/download/details.aspx?id=55319), under a comment naming its Group Policy setting.

- Every push is checked against Microsoft's policy definitions; an entry that no policy defines, or a value the policy does not allow, fails the build.
- The same run produces a fresh `docs/overlay-report.md` as the `overlay-report` artifact. Commit it with the change.
- A weekly workflow opens an issue when Microsoft publishes new policy definitions for Windows 11 or Edge.

### Windows Update and the feature release

Updates stay automatic. An installed update waits for you to restart; Windows restarts by itself only once the deadline has passed: 7 days after the update was offered, or 2 days after it finished installing if that is later. After that it restarts whatever you are doing. See [ADR 0003](docs/adr/0003-control-when-updates-interrupt-not-whether-they-install.md).

The feature release is pinned, so the next one arrives only when you move the pin:

- **Windows 11:** change the release (for example `26H2`) in `Overlay/Windows11.txt` and run `Customize-Windows.ps1` again from an elevated PowerShell window. Do it before the pinned release leaves servicing; a release out of servicing gets no security updates. A machine installed from older media is brought up to the pinned release.
- **Windows 10:** 22H2 is the last release, so the pin in `Overlay/Windows10.txt` never moves. It is there so the machine is not offered Windows 11. Windows 10 gets security updates only through Microsoft's Extended Security Updates programme.

Tests and lint run locally with PowerShell 7, Pester and PSScriptAnalyzer:

```powershell
Invoke-Pester -Path tests
Invoke-ScriptAnalyzer -Path . -Recurse -Settings ./PSScriptAnalyzerSettings.psd1
```
