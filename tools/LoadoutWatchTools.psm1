# The decisions behind the Loadout watch (Watch-Loadout.ps1): where a package lives in winget's
# community repository (microsoft/winget-pkgs), which packages count as missing, and what the issue says.
# Nothing here uses the network or changes the Loadout.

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
        or an outage must not be reported as a package having left winget. So does finding every one of
        three or more packages missing, which means the repository was rearranged.
    #>
    param(
        [Parameter(Mandatory = $true)][string[]]$Id,
        # Given a repository path, returns the HTTP status of asking for it.
        [Parameter(Mandatory = $true)][scriptblock]$GetStatus
    )

    $missing = @(foreach ($package in $Id) {
            $path = Get-WinGetManifestPath -Id $package
            $status = [int](& $GetStatus $path)
            if ($status -eq 404) {
                [pscustomobject]@{ Id = $package; Path = $path }
            }
            elseif ($status -ne 200) {
                throw "Could not tell whether $package is in winget: asking for $path answered $status."
            }
        })
    if ($Id.Count -ge 3 -and $missing.Count -eq $Id.Count) {
        throw "winget's repository answered 'not found' for every one of the $($Id.Count) Loadout packages. Its layout has probably changed; the watch needs updating."
    }
    $missing
}

function Select-UnreportedPackage {
    <#
    .SYNOPSIS
        Of the missing packages, returns those that the open issue (its body and comments) does not name yet.
    #>
    param([object[]]$Missing = @(), [string[]]$IssueText = @())

    $text = $IssueText -join "`n"
    @($Missing | Where-Object { -not $text.Contains(('`{0}`' -f $_.Id)) })
}

function ConvertTo-LoadoutWatchIssue {
    <#
    .SYNOPSIS
        Writes the issue body for packages that are in the Loadout but not in winget's repository, or,
        with -AsComment, a comment adding packages to an issue that is already open.
    #>
    param([Parameter(Mandatory = $true)][object[]]$Missing, [switch]$AsComment)

    $lines = @(
        if ($AsComment) { 'These Loadout packages are also missing from winget now.' }
        else { 'These packages are in `Loadout.psd1` but have no manifests in [microsoft/winget-pkgs](https://github.com/microsoft/winget-pkgs), so `Install-Loadout.ps1` fails on them.' }
        ''
        '| Package | Looked for |'
        '|---|---|'
    )
    foreach ($package in ($Missing | Sort-Object Id)) {
        $lines += '| `{0}` | `{1}` |' -f $package.Id, $package.Path
    }
    if ($Missing | Where-Object { $_.Id -eq 'Microsoft.Office' }) {
        $lines += @(
            ''
            '`Microsoft.Office` is not in the Loadout: `Install-Office.ps1` gets the Office Deployment Tool through it. Until it is back, Office installs only with `Install-Office.ps1 -DirectDownload` (see `docs/adr/0004`).'
        )
    }
    if (-not $AsComment) {
        $lines += @(
            ''
            'For each one:'
            ''
            '- Check the casing. The path is case-sensitive, so an identifier that differs only in casing counts as missing.'
            '- Look for a rename or a successor under the same publisher folder.'
            '- If the package has left winget, replace it or remove it in `Loadout.psd1`. Only winget''s sources are used (see `docs/adr/0004`).'
            ''
            'Opened by the weekly Loadout watch. While this issue is open, the watch adds a comment here when further packages go missing, and opens no other issue.'
        )
    }
    $lines -join "`n"
}

Export-ModuleMember -Function Get-WinGetManifestPath, Find-MissingLoadoutPackage, Select-UnreportedPackage, ConvertTo-LoadoutWatchIssue
