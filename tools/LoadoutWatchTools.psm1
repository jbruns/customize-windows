# Checks that the packages in the Loadout still exist in winget's community repository
# (microsoft/winget-pkgs). Nothing here uses the network or changes the Loadout.

Set-StrictMode -Version 2

function Get-WinGetManifestPath {
    <#
    .SYNOPSIS
        Where a package's manifests live in microsoft/winget-pkgs: under the publisher's first letter in
        lower case, then one folder per part of the identifier. The path is case-sensitive.
    #>
    param([Parameter(Mandatory = $true)][string]$Id)

    $parts = @($Id.Split('.') | Where-Object { $_ })
    if ($parts.Count -lt 2) { throw "'$Id' is not a winget identifier: it needs a publisher and a package name." }
    'manifests/{0}/{1}' -f $parts[0].Substring(0, 1).ToLowerInvariant(), ($parts -join '/')
}

function Find-MissingLoadoutPackage {
    <#
    .SYNOPSIS
        Returns the packages whose manifests are not in winget's repository, with the path looked for.

    .DESCRIPTION
        Only a clear "not found" counts as missing. Any other answer, or no answer, throws: a rate limit
        or an outage must not be reported as a package having left winget.
    #>
    param(
        [Parameter(Mandatory = $true)][string[]]$Id,
        # Given a repository path, returns the HTTP status of asking for it.
        [Parameter(Mandatory = $true)][scriptblock]$GetStatus
    )

    foreach ($package in $Id) {
        $path = Get-WinGetManifestPath -Id $package
        $status = [int](& $GetStatus $path)
        if ($status -eq 404) {
            [pscustomobject]@{ Id = $package; Path = $path }
        }
        elseif ($status -ne 200) {
            throw "Could not tell whether $package is in winget: asking for $path answered $status."
        }
    }
}

function Get-LoadoutWatchTitle {
    <#
    .SYNOPSIS
        The issue title for a set of missing packages. The same packages always give the same title,
        which is how an existing issue is recognised.
    #>
    param([Parameter(Mandatory = $true)][string[]]$Id)
    'Loadout packages missing from winget: {0}' -f (($Id | Sort-Object) -join ', ')
}

function ConvertTo-LoadoutWatchIssue {
    <#
    .SYNOPSIS
        Writes the issue body for packages that are in the Loadout but not in winget's repository.
    #>
    param([Parameter(Mandatory = $true)][object[]]$Missing)

    $lines = @(
        'These packages are in `Loadout.psd1` but have no manifests in [microsoft/winget-pkgs](https://github.com/microsoft/winget-pkgs), so `Install-Loadout.ps1` fails on them.'
        ''
        '| Package | Looked for |'
        '|---|---|'
    )
    foreach ($package in ($Missing | Sort-Object Id)) {
        $lines += '| `{0}` | `{1}` |' -f $package.Id, $package.Path
    }
    $lines += @(
        ''
        'For each one:'
        ''
        '- Check the casing. The path is case-sensitive, so an identifier that differs only in casing counts as missing.'
        '- Look for a rename or a successor under the same publisher folder.'
        '- If the package has left winget, replace it or remove it in `Loadout.psd1`. Only winget''s sources are used (see `docs/adr/0004`).'
        ''
        'Opened by the weekly Loadout watch. It opens no second issue for the same packages while this one is open.'
    )
    $lines -join "`n"
}

Export-ModuleMember -Function Get-WinGetManifestPath, Find-MissingLoadoutPackage, Get-LoadoutWatchTitle, ConvertTo-LoadoutWatchIssue
