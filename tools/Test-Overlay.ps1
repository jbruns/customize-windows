<#
.SYNOPSIS
    Checks every Overlay value against Microsoft's policy definitions and writes the Overlay report.

.DESCRIPTION
    Fails (exit code 1) when an Overlay entry sets a registry value that no policy definition knows,
    sets it under the wrong one of Computer and User, with the wrong registry type, or to a value
    the policy does not define. It never changes the Overlay.

    -PolicyDefinitionsPath is a folder of .admx files with an en-US subfolder of .adml files, as
    written by tools/Get-PolicyDefinitions.ps1.
#>
[CmdletBinding()]
param (
    [Parameter(Mandatory = $true)]
    [string]$PolicyDefinitionsPath,

    [string]$OverlayPath = (Join-Path (Split-Path $PSScriptRoot -Parent) "Overlay"),

    # Where to write the Markdown report. Not written when left out.
    [string]$ReportPath
)

$ErrorActionPreference = "Stop"
Import-Module (Join-Path $PSScriptRoot "OverlayTools.psm1") -Force

$Config = Import-PowerShellDataFile -LiteralPath (Join-Path $PSScriptRoot "PolicyDefinitions.psd1")
$Definitions = Read-PolicyDefinition -Path $PolicyDefinitionsPath
$Entries = @(Read-Overlay -Path $OverlayPath)
# A machine with Office can also get a default save folder from its machine file. Those entries are not
# in an Overlay file, so they are written out here to be checked like the rest.
$SaveFolderFile = "Office default save folder"
If (Test-Path -LiteralPath (Join-Path $OverlayPath "Office.txt")) {
    Import-Module (Join-Path (Split-Path $PSScriptRoot -Parent) "OfficeTools.psm1") -Force
    $Work = Join-Path ([System.IO.Path]::GetTempPath()) ("overlay-check-" + [guid]::NewGuid().ToString("N"))
    New-Item -ItemType Directory -Path $Work | Out-Null
    Try {
        $SaveFolderPath = Join-Path $Work $SaveFolderFile
        Get-OfficeSaveFolderPolicy -Folder "(the folder the machine file names)" | Set-Content -LiteralPath $SaveFolderPath
        $Entries += @(Read-OverlayFile -Path $SaveFolderPath)
    }
    Finally {
        Remove-Item -LiteralPath $Work -Recurse -Force -ErrorAction SilentlyContinue
    }
}
$Results = @(Test-OverlayEntry -Entry $Entries -Definition $Definitions -Exception $Config.Exceptions -KnownList $Config.KnownLists)

If ($ReportPath) {
    $FileHeading = @{
        "Windows11.txt" = "Computer policy, Windows 11 only"; "Windows10.txt" = "Computer policy, Windows 10 only"
        "Office.txt" = "User policy, machines with Office only"
        $SaveFolderFile = "User policy, machines whose Office block names a default save folder"
    }
    $Report = ConvertTo-OverlayReport -Result $Results -DefinitionDescription $Config.Description -FileHeading $FileHeading
    $ReportPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($ReportPath)
    [System.IO.File]::WriteAllText($ReportPath, $Report + "`n", (New-Object System.Text.UTF8Encoding $false))
}

$Unknown = @($Results | Where-Object { -Not $_.Known })
foreach ($Problem in $Unknown) {
    Write-Host ("{0}: {1}!{2} = {3}`n    {4}" -f $Problem.Configuration, $Problem.Key, $Problem.ValueName, $Problem.Action, $Problem.Problem)
}
Write-Host ("{0} Overlay entries checked against {1} defined registry values; {2} not recognised." -f $Results.Count, $Definitions.Count, $Unknown.Count)
If ($Unknown) { exit 1 }
exit 0
