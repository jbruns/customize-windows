<#
.SYNOPSIS
    Downloads Microsoft's policy definitions (ADMX and en-US ADML) into one folder, for tools/Test-Overlay.ps1.

.DESCRIPTION
    Windows only: it unpacks the downloads with msiexec and Windows' tar. The sources are listed in
    tools/PolicyDefinitions.psd1. Nothing is installed; the .msi is only unpacked.
#>
[CmdletBinding()]
param (
    # Folder to fill with .admx files and an en-US subfolder of .adml files.
    [Parameter(Mandatory = $true)]
    [string]$Destination
)

$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"

If ($env:OS -ne "Windows_NT") {
    throw "Unpacking the policy definitions needs Windows."
}

$Config = Import-PowerShellDataFile -LiteralPath (Join-Path $PSScriptRoot "PolicyDefinitions.psd1")
$Destination = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Destination)
$Languages = Join-Path $Destination "en-US"
New-Item -ItemType Directory -Path $Languages -Force | Out-Null

$Work = Join-Path ([System.IO.Path]::GetTempPath()) ("policy-definitions-" + [guid]::NewGuid().ToString("N"))
Try {
    $Number = 0
    foreach ($Source in $Config.Sources) {
        $Number++
        $Folder = Join-Path $Work "$Number"
        $Unpacked = Join-Path $Folder "unpacked"
        New-Item -ItemType Directory -Path $Unpacked -Force | Out-Null
        Write-Host "Downloading the $($Source.Name) policy definitions."

        switch ($Source.Type) {
            "Msi" {
                $Download = Join-Path $Folder "download.msi"
                Invoke-WebRequest -Uri $Source.Url -OutFile $Download -UseBasicParsing
                # An administrative install unpacks the files without installing anything.
                $ExitCode = (Start-Process -FilePath "msiexec.exe" -ArgumentList "/a `"$Download`" /qn TARGETDIR=`"$Unpacked`"" -Wait -PassThru).ExitCode
                If ($ExitCode -ne 0) { throw "Unpacking $($Source.Name) failed (msiexec exit code $ExitCode)." }
            }
            "CabOfZip" {
                $Download = Join-Path $Folder "download.cab"
                Invoke-WebRequest -Uri $Source.Url -OutFile $Download -UseBasicParsing
                # Windows' own tar reads cabinet files; named in full so another tar on the path is not used.
                & (Join-Path $env:SystemRoot "System32\tar.exe") -xf $Download -C $Unpacked
                If ($LASTEXITCODE -ne 0) { throw "Unpacking $($Source.Name) failed (tar exit code $LASTEXITCODE)." }
                foreach ($Zip in @(Get-ChildItem -LiteralPath $Unpacked -Filter "*.zip" -File)) {
                    Expand-Archive -LiteralPath $Zip.FullName -DestinationPath (Join-Path $Unpacked $Zip.BaseName) -Force
                }
            }
            default { throw "Unknown source type '$($Source.Type)' for $($Source.Name)." }
        }

        $Admx = @(Get-ChildItem -LiteralPath $Unpacked -Filter "*.admx" -File -Recurse)
        If (-Not($Admx)) {
            $Found = (Get-ChildItem -LiteralPath $Unpacked -Recurse -File | Select-Object -First 20 -ExpandProperty Name) -join ", "
            throw "$($Source.Name) contained no .admx files. It contained: $Found"
        }
        $Admx | Copy-Item -Destination $Destination -Force
        Get-ChildItem -LiteralPath $Unpacked -Filter "*.adml" -File -Recurse |
            Where-Object { $_.Directory.Name -eq "en-US" } | Copy-Item -Destination $Languages -Force
        Write-Host "  $($Admx.Count) .admx files."
    }
}
Finally {
    Remove-Item -LiteralPath $Work -Recurse -Force -ErrorAction SilentlyContinue
}
