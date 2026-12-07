<#
.SYNOPSIS
    Checks that every package in the Loadout, and the package Office is installed through, still exists
    in winget, and opens an issue naming the ones that do not.

.DESCRIPTION
    A package can leave winget's community repository without warning, and the Loadout installer then
    fails on it. This asks GitHub whether each package's manifest folder is still in
    microsoft/winget-pkgs. When some are not, it
    opens a needs-triage issue. While that issue is open, packages that go missing later are
    added to it as a comment; there is never more than one open issue.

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

# Office is not in the Loadout, but Install-Office.ps1 gets the Office Deployment Tool through this package.
$Ids = @((Read-Loadout -Path $LoadoutPath).Id) + "Microsoft.Office"
$Missing = @(Find-MissingLoadoutPackage -Id $Ids -GetStatus $GetStatus)
If (-Not($Missing)) {
    Write-Host "All $($Ids.Count) packages are in winget."
    exit 0
}

# One issue at a time: the title is fixed, and later findings are added to the open issue as comments.
$Title = "Loadout packages missing from winget"
Write-Host "$($Missing.Count) of $($Ids.Count) Loadout packages are missing from winget: $($Missing.Id -join ', ')"
If ($DryRun) {
    Write-Host "----- $Title -----"
    Write-Host (ConvertTo-LoadoutWatchIssue -Missing $Missing)
    exit 0
}

$Found = @(& gh issue list --repo $Repository --state open --search "`"$Title`" in:title" --json number,title,body,comments --limit 100 | ConvertFrom-Json)
If ($LASTEXITCODE -ne 0) { throw "Could not list issues (gh exit code $LASTEXITCODE)." }
$Open = $Found | Where-Object { $_.title -eq $Title } | Select-Object -First 1

$Arguments = @("issue", "create", "--repo", $Repository, "--title", $Title, "--label", "needs-triage")
$Body = ConvertTo-LoadoutWatchIssue -Missing $Missing
If ($Open) {
    $Unreported = @(Select-UnreportedPackage -Missing $Missing -IssueText (@($Open.body) + @($Open.comments | ForEach-Object { $_.body })))
    If (-Not($Unreported)) {
        Write-Host "Issue #$($Open.number) already names these packages."
        exit 0
    }
    Write-Host "Adding $($Unreported.Id -join ', ') to issue #$($Open.number)."
    $Arguments = @("issue", "comment", $Open.number, "--repo", $Repository)
    $Body = ConvertTo-LoadoutWatchIssue -Missing $Unreported -AsComment
}

$BodyFile = Join-Path ([System.IO.Path]::GetTempPath()) ("loadout-watch-" + [guid]::NewGuid().ToString("N") + ".md")
Try {
    [System.IO.File]::WriteAllText($BodyFile, $Body, (New-Object System.Text.UTF8Encoding $false))
    & gh @Arguments --body-file $BodyFile
    If ($LASTEXITCODE -ne 0) { throw "gh $($Arguments[0..1] -join ' ') failed (exit code $LASTEXITCODE)." }
}
Finally {
    Remove-Item -LiteralPath $BodyFile -Force -ErrorAction SilentlyContinue
}
