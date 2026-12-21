<#
.SYNOPSIS
    Downloads Microsoft's and Mozilla's policy definitions (ADMX and en-US ADML) into one folder, for tools/Test-Overlay.ps1.

.DESCRIPTION
    The sources are listed in tools/PolicyDefinitions.psd1. An .msi source needs Windows (msiexec unpacks
    it; nothing is installed), and so does a self-extracting one (it is run to unpack itself). Cabinet
    sources unpack with the tar that Windows and macOS include.
#>
[CmdletBinding()]
param (
    # Folder to fill with .admx files and an en-US subfolder of .adml files.
    [Parameter(Mandatory = $true)]
    [string]$Destination,

    # What to download: hashtables with Name, Type and Url. The sources in tools/PolicyDefinitions.psd1 when left out.
    [hashtable[]]$Source
)

$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"

$OnWindows = ($env:OS -eq "Windows_NT")
If (-Not($Source)) {
    $Source = (Import-PowerShellDataFile -LiteralPath (Join-Path $PSScriptRoot "PolicyDefinitions.psd1")).Sources
}
$Destination = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Destination)
$Languages = Join-Path $Destination "en-US"
New-Item -ItemType Directory -Path $Languages -Force | Out-Null

$Work = Join-Path ([System.IO.Path]::GetTempPath()) ("policy-definitions-" + [guid]::NewGuid().ToString("N"))
Try {
    $Number = 0
    foreach ($Item in $Source) {
        $Number++
        $Folder = Join-Path $Work "$Number"
        $Unpacked = Join-Path $Folder "unpacked"
        New-Item -ItemType Directory -Path $Unpacked -Force | Out-Null
        Write-Host "Downloading the $($Item.Name) policy definitions."

        switch ($Item.Type) {
            "Msi" {
                If (-Not($OnWindows)) { throw "Unpacking $($Item.Name) needs Windows: it is an .msi." }
                $Download = Join-Path $Folder "download.msi"
                Invoke-WebRequest -Uri $Item.Url -OutFile $Download -UseBasicParsing
                # An administrative install unpacks the files without installing anything.
                $ExitCode = (Start-Process -FilePath "msiexec.exe" -ArgumentList "/a `"$Download`" /qn TARGETDIR=`"$Unpacked`"" -Wait -PassThru).ExitCode
                If ($ExitCode -ne 0) { throw "Unpacking $($Item.Name) failed (msiexec exit code $ExitCode)." }
            }
            "CabOfZip" {
                $Download = Join-Path $Folder "download.cab"
                Invoke-WebRequest -Uri $Item.Url -OutFile $Download -UseBasicParsing
                # Windows' own tar reads cabinet files; named in full so another tar on the path is not used.
                $Tar = $(If ($OnWindows) { Join-Path $env:SystemRoot "System32\tar.exe" } Else { "tar" })
                & $Tar -xf $Download -C $Unpacked
                If ($LASTEXITCODE -ne 0) { throw "Unpacking $($Item.Name) failed (tar exit code $LASTEXITCODE)." }
                foreach ($Zip in @(Get-ChildItem -LiteralPath $Unpacked -Filter "*.zip" -File)) {
                    Expand-Archive -LiteralPath $Zip.FullName -DestinationPath (Join-Path $Unpacked $Zip.BaseName) -Force
                }
            }
            "Zip" {
                $Download = Join-Path $Folder "download.zip"
                Invoke-WebRequest -Uri $Item.Url -OutFile $Download -UseBasicParsing
                Expand-Archive -LiteralPath $Download -DestinationPath $Unpacked -Force
            }
            "SelfExtractor" {
                If (-Not($OnWindows)) { throw "Unpacking $($Item.Name) needs Windows: it unpacks itself." }
                $Download = Join-Path $Folder "download.exe"
                Invoke-WebRequest -Uri $Item.Url -OutFile $Download -UseBasicParsing
                # It is run, so it must be Microsoft's.
                $Signature = Get-AuthenticodeSignature -LiteralPath $Download
                If ($Signature.Status -ne "Valid" -or $Signature.SignerCertificate.Subject -notmatch '(^|,\s*)O=Microsoft Corporation(,|$)') {
                    throw "$($Item.Name) is not validly signed by Microsoft (signature: $($Signature.Status)). It was not run."
                }
                $ExitCode = (Start-Process -FilePath $Download -ArgumentList "/quiet /extract:`"$Unpacked`"" -Wait -PassThru).ExitCode
                If ($ExitCode -ne 0) { throw "Unpacking $($Item.Name) failed (exit code $ExitCode)." }
            }
            default { throw "Unknown source type '$($Item.Type)' for $($Item.Name)." }
        }

        $Admx = @(Get-ChildItem -LiteralPath $Unpacked -Filter "*.admx" -File -Recurse)
        If (-Not($Admx)) {
            $Found = (Get-ChildItem -LiteralPath $Unpacked -Recurse -File | Select-Object -First 20 -ExpandProperty Name) -join ", "
            throw "$($Item.Name) contained no .admx files. It contained: $Found"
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
