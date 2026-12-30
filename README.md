# Customize-Windows

How to install Windows so that it stays out of its owner's way, using only what Microsoft documents and supports: an unmodified install image, an answer file, Group Policy, and app, feature and service management. Nothing but Microsoft's own tools configures the machine, and nothing is patched or stripped.

It is one person's configuration, published as it is. The choices are hard-coded and there are no releases.

> **Status:** the procedure below has not yet been run end to end on a real machine. The test installs are tracked in [#8](https://github.com/jbruns/customize-windows/issues/8) (Windows 11) and [#9](https://github.com/jbruns/customize-windows/issues/9) (Windows 10).

## What you need

- **Windows Enterprise, 64-bit Intel or AMD (x64).** The current Windows 11 release (26H2), or Windows 10 22H2. The answer file does nothing on ARM64.
- An unmodified Enterprise ISO, and a product key if the machine should activate.
- A USB stick of 16 GB or more, and a Windows machine to prepare it on, with a copy of this repository (clone it or download it as a zip).
- A network connection on the new machine for installing software (steps 5 and 6) and for activation. Windows Setup and first logon need none. Windows Setup's Wi-Fi screen is skipped; connect to Wi-Fi from the taskbar after first logon.
- Optionally, drivers the machine needs that Windows does not provide: see [Drivers](#drivers).
- Optionally, for Office: a volume licence for Office LTSC Professional Plus 2024, and its product key (a MAK) if Office should activate itself.

**Pro and Home are not supported.** Windows honours the policies that turn off consumer content, Windows Spotlight, optional diagnostic data and preinstalled apps only on its Enterprise and Education editions; on Pro and Home it ignores them without saying so. (Education is not a Target either: it has not been tried.) The script stops on anything but Enterprise rather than leave a machine that looks configured and is not. See [ADR 0002](docs/adr/0002-own-overlay-on-enterprise-not-a-community-tool.md).

## What you get

- **Quiet**: no account prompt in Windows Setup, no ads, tips or suggestions, no Copilot or Recall, a silent Edge, required diagnostic data only, no restart or feature upgrade you did not choose, and the preinstalled apps nobody asked for removed. Xbox and Game Bar are left alone.
- **Office**, on machines that ask for it: Word, Excel, PowerPoint and classic Outlook from the feature-frozen LTSC edition, with no first-run screens, feedback prompts, optional diagnostic data or OneDrive prompts. A retail or subscription Office is not supported; see [ADR 0005](docs/adr/0005-office-ltsc-not-the-retail-subscription.md).
- **Firefox**, which the Loadout installs: no welcome pages, sponsored content, recommendations, studies, telemetry or save-password prompts, AI features off until you turn one on, and uBlock Origin installed. Mozilla takes its [Terms of Use](https://www.mozilla.org/about/legal/terms/firefox/) as accepted. Nothing that web pages rely on is turned off; see [ADR 0006](docs/adr/0006-quiet-firefox-by-policy-not-a-generated-profile.md).
- **Protection**: the few security settings worth having at home that Windows leaves off, such as attack surface reduction rules and a lock after 15 minutes idle. Microsoft's Security Baseline is not applied; see [ADR 0001](docs/adr/0001-drop-the-security-baseline.md).

Quiet and Protection live in the **Overlay**, a few text files of policy settings in [`Overlay/`](Overlay). [`docs/overlay-report.md`](docs/overlay-report.md) lists every setting by its Group Policy name. [`GLOSSARY.md`](GLOSSARY.md) defines the terms.

## Install

### 1. Describe the machine

Copy `machine.example.psd1` to `machine.psd1` and fill in the computer name, the account name, the time zone and, optionally, the product key. Git ignores `machine.psd1`. To keep several machines side by side, name each file `machine.<name>.psd1` (git ignores those too) and pass the one you are building for as `-MachineFile` in the next step; the install media holds one machine at a time. A computer name, account name or time zone left out is asked for in the next step; without a product key, activation is skipped.

The software installed in step 5 is the **Loadout**, listed in [`Loadout.psd1`](Loadout.psd1). Edit it now; the media gets a copy. To give this machine only part of it, set `LoadoutGroups` or `LoadoutSkip` in `machine.psd1`.

A machine that needs drivers Windows does not provide gets them from a `Drivers` folder named in `machine.psd1`; see [Drivers](#drivers).

A machine gets Office only if `machine.psd1` has an `Office` block. `Office = @{ }` is enough; the product key, the apps and a default save folder are optional values in it.

### 2. Build the media

From an elevated PowerShell window on a Windows machine, in this folder:

```powershell
Set-ExecutionPolicy -Scope Process Bypass    # allows these scripts in this window only
.\New-InstallMedia.ps1 -IsoPath C:\path\to\windows-enterprise.iso -MachineFile .\machine.psd1
```

The script lists the USB disks, asks which one to use, and erases it only after you type `ERASE` and its number. It copies the ISO onto the stick unchanged (splitting the install image where FAT32 requires it), then adds the answer file and a `customize-windows` folder holding these scripts, the Overlay, `LGPO.exe` (downloaded from Microsoft), `machine.psd1` and the Driver set, if the machine has one.

#### Reusing a stick for another machine

A stick holds one machine at a time, but moving it to another needs no fresh build. With `-Media` and the stick's drive letter, the script replaces only the machine's part: the answer file and the `customize-windows` folder, including `machine.psd1` and the Driver set. Windows on the stick is left as it is, and nothing is erased:

```powershell
.\New-InstallMedia.ps1 -Media E:\ -MachineFile .\machine.laptop.psd1
```

It needs no elevation, and it also brings the stick's scripts and Overlay up to date. It refuses a drive that does not already hold Windows install media, and a Driver set that will not fit. Copy the stick's `customize-windows\machine.psd1` somewhere else first if it is the only copy of that machine file.

### 3. Install Windows

Boot the new machine from the stick. No network is needed. Windows Setup asks one thing: which disk to install to. If it lists no disk, it needs a storage driver: see [Drivers](#drivers). Language, keyboard (US English), edition, computer name, time zone, privacy choices and the local administrator account come from the answer file. No Microsoft account is asked for.

### 4. First logon

Leave the stick in. Windows signs in to the new account once, with an empty password, and opens a window that:

1. makes you set a password;
2. applies the Overlay (with Office's part, if the machine gets Office), disables a handful of unused services, uninstalls OneDrive, installs the product key and activates if it can, and enables WSL and (on physical machines) Hyper-V;
3. installs the Driver set, if the machine has one;
4. offers to restart.

None of it needs a network: without one, Windows activates by itself once it is online.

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

### 6. Office

Skip this on a machine without an `Office` block. It has not been tried on Windows 10. From an elevated PowerShell window this time:

```powershell
powershell -ExecutionPolicy Bypass -File D:\customize-windows\Install-Office.ps1
```

It installs Office LTSC Professional Plus 2024, 64-bit, in the language of Windows, with the apps the machine file names (Word, Excel, PowerPoint and Outlook unless it says otherwise). OneDrive, Teams, the new Outlook and anything else not named are left out. It runs silently and takes a while. With a product key in the machine file, Office activates itself when online; without one, enter the key under File > Account.

winget fetches and checks Microsoft's Office Deployment Tool (its `Microsoft.Office` package), which then runs with a configuration file written for this machine in place of the package's own. That file holds the product key and is deleted when the run ends.

- **Run it again** after changing the apps in the machine file to add one. It never removes Office, and it stops without changing anything if a different Office product is installed: uninstall that first.
- **`-WhatIf`** prints the configuration file, with the key hidden, and changes nothing.
- **`-DirectDownload`** is for a hash mismatch. Microsoft replaces the Office Deployment Tool every month or two and winget's manifest follows days or weeks later; until it does, winget refuses the download, and it cannot be told to skip that check from an elevated window. With this switch the script fetches the tool from Microsoft itself and runs it only if it carries a valid Microsoft signature.

How Office behaves is set by policy in `Overlay/Office.txt`, applied at first logon, not by the installer. The log is `%TEMP%\customize-windows-Office.log`.

If you add the `Office` block, or change its default save folder, after first logon, apply the Overlay again before you install or open Office. From an elevated PowerShell window:

```powershell
powershell -ExecutionPolicy Bypass -File D:\customize-windows\Customize-Windows.ps1
```

Signing in to Office is allowed, because Outlook needs it to connect a Microsoft-hosted mailbox, personal or work. Nothing else needs an account.

### 7. Check

Go through the [Quiet checklist](docs/quiet-checklist.md).

## Drivers

Windows carries drivers for most hardware and Windows Update delivers most of the rest. The **Driver set** is for what neither provides: typically a network adapter Windows cannot use out of the box, which leaves the machine unable to fetch anything else.

Download those drivers from the manufacturer, put them in one folder, and name it in `machine.psd1`:

```powershell
Drivers = 'C:\Drivers\EXAMPLE-PC'
```

- **Driver packages only.** Windows takes a driver as an `.inf` file with the files beside it. A driver that comes as an installer has to be extracted first (many vendors offer a separate "driver only" download); the build warns about a folder that holds an installer and no `.inf`. Drivers that exist only as a program to run are yours to install afterwards.
- **Only what this machine needs.** Windows keeps every driver it is given, whether or not the machine has the device.
- **Signed drivers.** Windows refuses an unsigned driver and asks before trusting a publisher it does not know. Nothing here overrides either.

The build copies the folder to `customize-windows\Drivers` on the stick, and first logon gives each driver to Windows with `pnputil`. Windows uses one only on a device it matches, and only if it ranks better than the driver already there. The window ends with a table of what happened to each; the log is `%TEMP%\customize-windows-Drivers.log`. Nothing is ever removed, and Windows Update may later replace a driver with a better one.

To run it again, from an elevated PowerShell window:

```powershell
powershell -ExecutionPolicy Bypass -File D:\customize-windows\Install-Drivers.ps1
```

### When Windows Setup lists no disk

Some machines (those using Intel VMD or RST storage, for example) need a storage driver before Windows Setup can see the disk. Put it in the Driver set like any other, and in Windows Setup choose **Load driver**, then browse to its folder under `customize-windows\Drivers` on the stick. First logon is too late for this one driver, so that click is by hand.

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

Edit the files in `Overlay/`: `Machine.txt` and `User.txt` go on every machine, `Windows11.txt` or `Windows10.txt` on that Windows only, and `Office.txt` on machines that get Office. Each entry is four lines in [LGPO text format](https://www.microsoft.com/en-us/download/details.aspx?id=55319), under a comment naming its Group Policy setting.

- Every push is checked against Microsoft's and Mozilla's policy definitions; an entry that no policy defines, or a value the policy does not allow, fails the build.
- The same run produces a fresh `docs/overlay-report.md` as the `overlay-report` artifact. Commit it with the change.
- A weekly workflow opens an issue when new policy definitions are published for Windows 11, Edge, Office or Firefox.

### Windows Update and the feature release

Updates stay automatic. An installed update waits for you to restart; Windows restarts by itself only once the deadline has passed: 7 days after the update was offered, or 2 days after it finished installing if that is later. After that it restarts whatever you are doing. See [ADR 0003](docs/adr/0003-control-when-updates-interrupt-not-whether-they-install.md).

The feature release is pinned, so the next one arrives only when you move the pin:

- **Windows 11:** change the release (for example `26H2`) in `Overlay/Windows11.txt` and run `Customize-Windows.ps1` again from an elevated PowerShell window. Do it before the pinned release leaves servicing; a release out of servicing gets no security updates. A machine installed from older media is brought up to the pinned release.
- **Windows 10:** 22H2 is the last release, so the pin in `Overlay/Windows10.txt` never moves. It is there so the machine is not offered Windows 11. Windows 10 gets security updates only through Microsoft's Extended Security Updates programme.

### Office updates and the Office release

Office updates stay automatic and nothing in the Overlay touches them. The LTSC edition's only update channel carries security and quality fixes and never features, so there is no pin to maintain: the release is the edition. Office LTSC 2024 is supported until 9 October 2029. Moving to its successor means changing the product and channel in `OfficeTools.psm1` and installing again.

Tests and lint run locally with PowerShell 7, Pester and PSScriptAnalyzer:

```powershell
Invoke-Pester -Path tests
Invoke-ScriptAnalyzer -Path . -Recurse -Settings ./PSScriptAnalyzerSettings.psd1
```
