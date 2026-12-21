<#
.SYNOPSIS
    Looks for policy definitions newer than the ones the Overlay is checked against, and opens an issue listing the new policies.

.DESCRIPTION
    For Windows 11, Microsoft Edge, Office and Firefox, finds the newest published administrative templates. When
    they are newer than the source pinned in tools/PolicyDefinitions.psd1 and no issue exists for that
    release yet, it compares the two and opens a needs-triage issue. The issue is the record that a
    release has been seen: one release, one issue.

    A newer release is compared with the pinned source, so until the pin moves, each later release's
    issue repeats the earlier one's policies. A release that adds nothing and drops nothing gets no issue.

    It never changes the Overlay or any other file in the repository.

    Needs the gh command, signed in, unless -DryRun is given.
#>
[CmdletBinding()]
param (
    # Print the issue instead of opening it, and do not look for existing issues.
    [switch]$DryRun,

    # Compare against this release instead of looking for one: a hashtable with Name, Type and Url,
    # plus Replaces (the name of the pinned source it supersedes). For trying the comparison out.
    [hashtable]$Release,

    [string]$Repository = $env:GITHUB_REPOSITORY,

    [string]$OverlayPath = (Join-Path (Split-Path $PSScriptRoot -Parent) "Overlay")
)

$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"
Import-Module (Join-Path $PSScriptRoot "OverlayTools.psm1") -Force

$Config = Import-PowerShellDataFile -LiteralPath (Join-Path $PSScriptRoot "PolicyDefinitions.psd1")
$UserAgent = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) policy-definitions-watch"
$script:Problems = 0

# A problem is shown on the workflow run and fails it at the end, without stopping the rest.
function Write-Problem {
    param([string]$Message)
    Write-Host "::warning::$Message"
    $script:Problems++
}

function Get-WebText {
    param([string]$Uri)
    (Invoke-WebRequest -Uri $Uri -UseBasicParsing -UserAgent $UserAgent -TimeoutSec 60).Content
}

# Finding a newer release must not stop the other source from being looked at.
function Find-Release {
    param([hashtable]$Pinned)
    Try {
        If ($Pinned.ContainsKey("Version")) {
            $Feed = Get-WebText "https://edgeupdates.microsoft.com/api/products?view=enterprise" | ConvertFrom-Json
            return Select-EdgePolicyRelease -Product $Feed -PinnedVersion $Pinned.Version
        }
        If ($Pinned.ContainsKey("Tag")) {
            # Signed in when it can be: GitHub allows few anonymous requests from a shared address.
            $Headers = @{}
            If ($env:GH_TOKEN) { $Headers.Authorization = "Bearer $env:GH_TOKEN" }
            $Latest = Invoke-RestMethod -Uri "https://api.github.com/repos/mozilla/policy-templates/releases/latest" -Headers $Headers -UserAgent $UserAgent -TimeoutSec 60
            return Select-FirefoxTemplateRelease -Release $Latest -PinnedTag $Pinned.Tag
        }
        If ($Pinned.ContainsKey("Release")) {
            return Read-OfficeTemplatePage -Html (Get-WebText "https://www.microsoft.com/en-us/download/details.aspx?id=$($Pinned.PageId)") -Id $Pinned.PageId -PinnedRelease $Pinned.Release
        }
        If ($Pinned.ContainsKey("DownloadId")) {
            # Microsoft publishes no list of these that stays current, so several pages are asked.
            $Year = (Get-Date).Year
            $Pages = @(
                "https://www.microsoft.com/en-us/download/details.aspx?id=$($Pinned.DownloadId)"
                "https://learn.microsoft.com/en-us/troubleshoot/windows-client/group-policy/create-and-manage-central-store"
                "https://www.microsoft.com/en-us/search/explore?q=Administrative+Templates+(.admx)+for+Windows+11"
                "https://www.microsoft.com/en-us/search/explore?q=Administrative+Templates+(.admx)+for+Windows+11+$Year+Update"
                "https://www.microsoft.com/en-us/search/explore?q=Administrative+Templates+(.admx)+for+Windows+11+$($Year + 1)+Update"
            )
            $Html = @(foreach ($Page in $Pages) {
                    Try { Get-WebText $Page } Catch { Write-Problem "Could not read $Page ($($_.Exception.Message))" }
                })
            # A page that loads but lists no downloads at all (a bot check, an empty shell) must not pass for "nothing newer".
            If (-Not(Select-DownloadCenterId -Html $Html -After 0)) {
                throw "The pages that list Windows administrative templates named no downloads at all."
            }
            foreach ($Id in (Select-DownloadCenterId -Html $Html -After $Pinned.DownloadId)) {
                Try {
                    $Candidate = Read-DownloadCenterPage -Html (Get-WebText "https://www.microsoft.com/en-us/download/details.aspx?id=$Id") -Id $Id
                    If ($Candidate) { return $Candidate }
                }
                Catch { Write-Problem "Could not read Download Center page $Id ($($_.Exception.Message))" }
            }
        }
    }
    Catch {
        Write-Problem "Could not look for a release newer than $($Pinned.Name): $($_.Exception.Message)"
    }
}

$Found = @()
If ($Release) {
    $Found += @{ Release = $Release; Pinned = ($Config.Sources | Where-Object { $_.Name -eq $Release.Replaces }) }
    If (-Not($Found[0].Pinned)) { throw "No pinned source is named '$($Release.Replaces)'." }
}
Else {
    # Only sources that say how to recognise a newer release are watched.
    foreach ($Pinned in @($Config.Sources | Where-Object { $_.ContainsKey("Version") -or $_.ContainsKey("DownloadId") -or $_.ContainsKey("Release") -or $_.ContainsKey("Tag") })) {
        $Newer = Find-Release -Pinned $Pinned
        If ($Newer) { $Found += @{ Release = $Newer; Pinned = $Pinned } }
        Else { Write-Host "$($Pinned.Name): nothing newer found." }
    }
}

$Work = Join-Path ([System.IO.Path]::GetTempPath()) ("policy-watch-" + [guid]::NewGuid().ToString("N"))
Try {
    $Number = 0
    foreach ($Item in $Found) {
        $Number++
        $New = $Item.Release
        $Title = "New policy definitions: $($New.Name)"
        Try {
            Write-Host "$($Item.Pinned.Name): found $($New.Name)."

            If (-Not($DryRun)) {
                # Open or closed: a release that already has an issue has been seen.
                $Existing = @(& gh issue list --repo $Repository --state all --search "`"$Title`" in:title" --json title --limit 100 | ConvertFrom-Json)
                If ($LASTEXITCODE -ne 0) { throw "Could not list issues (gh exit code $LASTEXITCODE)." }
                If ($Existing | Where-Object { $_.title -eq $Title }) {
                    Write-Host "  An issue for it already exists."
                    continue
                }
            }

            $OldPath = Join-Path $Work "$Number-pinned"
            $NewPath = Join-Path $Work "$Number-new"
            $Download = @{ Name = $New.Name; Type = $New.Type; Url = $New.Url }
            & (Join-Path $PSScriptRoot "Get-PolicyDefinitions.ps1") -Destination $OldPath -Source $Item.Pinned
            & (Join-Path $PSScriptRoot "Get-PolicyDefinitions.ps1") -Destination $NewPath -Source $Download
            $OldDefinitions = Read-PolicyDefinition -Path $OldPath
            $NewDefinitions = Read-PolicyDefinition -Path $NewPath

            $NewPolicies = @(Compare-PolicyDefinition -Reference $OldDefinitions -Difference $NewDefinitions)
            $Entries = @(Read-Overlay -Path $OverlayPath)
            $Lost = @(Find-UndefinedOverlayEntry -Entry $Entries -Reference $OldDefinitions -Difference $NewDefinitions)
            Write-Host "  $($NewPolicies.Count) new policies; $($Lost.Count) Overlay entries no longer defined."
            If (-Not($NewPolicies) -and -Not($Lost)) {
                Write-Host "  Nothing to report."
                continue
            }

            $ReleaseForIssue = @{}
            foreach ($Name in @($New.Keys | Where-Object { $_ -ne "Replaces" })) { $ReleaseForIssue[$Name] = $New[$Name] }
            $Body = ConvertTo-PolicyDefinitionIssue -Release $ReleaseForIssue -PinnedName $Item.Pinned.Name -NewPolicy $NewPolicies -LostEntry $Lost -Keyword $Config.CandidateKeywords
            If ($DryRun) {
                Write-Host "----- $Title -----"
                Write-Host $Body
                continue
            }
            $BodyFile = Join-Path $Work "$Number-issue.md"
            [System.IO.File]::WriteAllText($BodyFile, $Body, (New-Object System.Text.UTF8Encoding $false))
            & gh issue create --repo $Repository --title $Title --label "needs-triage" --body-file $BodyFile
            If ($LASTEXITCODE -ne 0) { throw "Could not open the issue (gh exit code $LASTEXITCODE)." }
        }
        Catch {
            Write-Problem "$($New.Name): $($_.Exception.Message)"
        }
    }
}
Finally {
    Remove-Item -LiteralPath $Work -Recurse -Force -ErrorAction SilentlyContinue
}

If ($script:Problems) { exit 1 }
exit 0
