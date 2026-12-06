<#
.SYNOPSIS
    Checks that every package in the Loadout still exists in winget, and opens an issue naming the ones that do not.

.DESCRIPTION
    A package can leave winget's community repository without warning, and the Loadout installer then
    fails on it. This asks GitHub whether each package's manifest folder is still in
    microsoft/winget-pkgs. When some are not, and no open issue already names the same packages, it
    opens a needs-triage issue.

    A rate limit, an outage or any other unclear answer fails the run. It is never reported as a
    missing package.

    It never changes the Loadout or any other file in the repository.

    Needs the gh command, signed in, unless -DryRun is given. Uses GH_TOKEN for the lookups when set.
#>
[CmdletBinding()]
param (
    # Print the issue instead of opening it, and do not look for existing issues.
    [switch]$DryRun,

    [string]$Repository = $env:GITHUB_REPOSITORY,

    [string]$LoadoutPath = (Join-Path (Split-Path $PSScriptRoot -Parent) "Loadout.psd1")
)

$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"
$Root = Split-Path $PSScriptRoot -Parent
Import-Module (Join-Path $Root "LoadoutTools.psm1") -Force
Import-Module (Join-Path $PSScriptRoot "LoadoutWatchTools.psm1") -Force

$Headers = @{ Accept = "application/vnd.github+json"; "User-Agent" = "loadout-watch" }
If ($env:GH_TOKEN) { $Headers.Authorization = "Bearer $env:GH_TOKEN" }

# The HTTP status of asking GitHub for a path in winget's repository. Throws when there is no answer at all.
$GetStatus = {
    param([string]$Path)
    $Uri = "https://api.github.com/repos/microsoft/winget-pkgs/contents/" + (($Path.Split("/") | ForEach-Object { [uri]::EscapeDataString($_) }) -join "/")
    Try {
        [int](Invoke-WebRequest -Uri $Uri -Headers $Headers -UseBasicParsing -TimeoutSec 60).StatusCode
    }
    Catch {
        $Response = $_.Exception.Response
        If (-Not($Response)) { throw }
        [int]$Response.StatusCode
    }
}

$Ids = @((Read-Loadout -Path $LoadoutPath).Id)
$Missing = @(Find-MissingLoadoutPackage -Id $Ids -GetStatus $GetStatus)
If (-Not($Missing)) {
    Write-Host "All $($Ids.Count) Loadout packages are in winget."
    exit 0
}

$Title = Get-LoadoutWatchTitle -Id $Missing.Id
$Body = ConvertTo-LoadoutWatchIssue -Missing $Missing
Write-Host "$($Missing.Count) of $($Ids.Count) Loadout packages are missing from winget: $($Missing.Id -join ', ')"
If ($DryRun) {
    Write-Host "----- $Title -----"
    Write-Host $Body
    exit 0
}

$Existing = @(& gh issue list --repo $Repository --state open --search "`"$Title`" in:title" --json title --limit 100 | ConvertFrom-Json)
If ($LASTEXITCODE -ne 0) { throw "Could not list issues (gh exit code $LASTEXITCODE)." }
If ($Existing | Where-Object { $_.title -eq $Title }) {
    Write-Host "An open issue already names these packages."
    exit 0
}

$BodyFile = Join-Path ([System.IO.Path]::GetTempPath()) ("loadout-watch-" + [guid]::NewGuid().ToString("N") + ".md")
Try {
    [System.IO.File]::WriteAllText($BodyFile, $Body, (New-Object System.Text.UTF8Encoding $false))
    & gh issue create --repo $Repository --title $Title --label "needs-triage" --body-file $BodyFile
    If ($LASTEXITCODE -ne 0) { throw "Could not open the issue (gh exit code $LASTEXITCODE)." }
}
Finally {
    Remove-Item -LiteralPath $BodyFile -Force -ErrorAction SilentlyContinue
}
