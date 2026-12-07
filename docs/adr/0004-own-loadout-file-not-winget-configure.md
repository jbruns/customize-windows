---
status: accepted
---

# Our own Loadout file driven through the WinGet module, not winget configure

The Loadout is installed with winget, and Microsoft's declarative route for that is a `winget configure` file. We decided to keep the Loadout in our own data file and install it package by package through the `Microsoft.WinGet.Client` PowerShell module, because we need a result we can act on for every package and a few things a configuration file cannot say today. We expect `winget configure` to reach parity; this is a choice for now, to be revisited when it does.

## Considered Options

- **A `winget configure` file.** Rejected for now: a run continues past failed packages and leaves finding them to the caller, the file cannot mark a package as self-updating or as a Shell patcher, and its newer format was still receiving correctness fixes in late 2026.
- **`winget import` with a JSON list.** Rejected: one aggregate exit code for the whole run, and no scope or options per package.
- **Calling `winget.exe` and reading exit codes.** Rejected: the module returns the same information as an object, and can install or repair winget itself.

## Consequences

- The Loadout file is ours to keep meaningful: a scope has to be declared for every package, because some install only without elevation and others only with it, so a run has an elevated pass and a normal one.
- The module is fetched from the PowerShell Gallery when the Loadout is installed, so that step needs the Gallery as well as winget's sources.
- Only winget's sources are used. Nothing is downloaded and run from a URL of our own, so software that leaves winget leaves the Loadout, as FileZilla did. Licence keys and sign-ins stay manual and are never stored by the project.
- Office is not in the Loadout, but is installed the same way where it can be: through winget's `Microsoft.Office` package, with our own configuration file overriding the package's. The one exception to "nothing from a URL of our own" is `Install-Office.ps1 -DirectDownload`, an explicit switch for when winget's manifest lags Microsoft's download; it fetches the Office Deployment Tool from Microsoft's own address and runs it only with a valid Microsoft signature. Office's product key, like the Windows one, comes from the machine file, which git ignores. See ADR-0005.
- Revisit when `winget configure` reports each package's outcome in a form a script can act on and can express per-package scope in one run. The Loadout file is then the input to generate a configuration file from, not something to throw away.
