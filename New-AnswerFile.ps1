<#
.SYNOPSIS
    Writes an autounattend.xml for one machine from the committed template.

.DESCRIPTION
    The template in AnswerFile\ was generated with the Schneegans unattend generator and holds
    placeholders for the computer name, the local administrator account name and the time zone.
    Those per-machine values come from a machine file (see machine.example.psd1), from parameters,
    or from a prompt. Parameters win over the machine file.

    The result goes in the root of the install media. It works for Windows 11 and Windows 10.

.EXAMPLE
    ./New-AnswerFile.ps1 -MachineFile ./machine.psd1 -OutFile E:\autounattend.xml
#>
[CmdletBinding()]
param (
    # A .psd1 file with ComputerName, AccountName, TimeZone and, optionally, ProductKey and an Office block.
    [string]$MachineFile,

    [string]$ComputerName,

    # Name of the local administrator account that Windows Setup creates.
    [string]$AccountName,

    # A Windows time zone ID, as listed by "tzutil /l" or "Get-TimeZone -ListAvailable".
    [string]$TimeZone,

    [string]$OutFile = (Join-Path $PWD "autounattend.xml"),

    # The committed template when left out.
    [string]$TemplatePath
)

$ErrorActionPreference = "Stop"
# Not a parameter default: Windows PowerShell leaves $PSScriptRoot empty there when a script is started with -File.
If (-Not($TemplatePath)) { $TemplatePath = Join-Path $PSScriptRoot "AnswerFile/autounattend.template.xml" }

$Machine = @{}
If ($MachineFile) {
    $Machine = Import-PowerShellDataFile -LiteralPath $MachineFile
    # The answer file does not use the Office block, but a mistake in it is better found now, before
    # the media is built, than at first logon.
    Import-Module (Join-Path $PSScriptRoot "OfficeTools.psm1") -Force
    Read-OfficeSetting -Machine $Machine | Out-Null
}

# Parameters win over the machine file; anything still missing is asked for.
$Values = @{}
foreach ($Name in "ComputerName", "AccountName", "TimeZone") {
    $Value = $PSBoundParameters[$Name]
    If (-Not($Value)) { $Value = $Machine[$Name] }
    If (-Not($Value)) { $Value = Read-Host -Prompt $Name }
    $Values[$Name] = "$Value".Trim()
}

If ($Values.ComputerName -notmatch '^[A-Za-z0-9]([A-Za-z0-9-]{0,13}[A-Za-z0-9])?$' -or $Values.ComputerName -match '^\d+$') {
    throw "ComputerName '$($Values.ComputerName)' is not valid: use 1 to 15 letters, digits or hyphens, not all digits, not starting or ending with a hyphen."
}
If ($Values.AccountName -notmatch '^[^"/\\\[\]:;|=,+*?<>@]{1,20}$' -or $Values.AccountName.EndsWith(".") -or
    $Values.AccountName -in "Administrator", "Guest", "DefaultAccount", "WDAGUtilityAccount") {
    throw "AccountName '$($Values.AccountName)' is not valid: use 1 to 20 characters, none of `"/\[]:;|=,+*?<>@, not ending with a period, and not a built-in account name."
}
If ($Values.AccountName -eq $Values.ComputerName) {
    throw "AccountName and ComputerName are both '$($Values.AccountName)'. Windows Setup fails when they are the same."
}

# Windows Setup only accepts Windows time zone IDs. Windows PowerShell knows exactly those;
# PowerShell 7 on other systems also knows IANA names, so there the ID must convert from a Windows one.
$KnownTimeZone = $false
If ($Values.TimeZone -match "^[\w .+\-()']+$") {
    If ([TimeZoneInfo].GetMethod("TryConvertWindowsIdToIanaId", [type[]]@([string], [string].MakeByRefType()))) {
        $Ignored = $null
        $KnownTimeZone = [TimeZoneInfo]::TryConvertWindowsIdToIanaId($Values.TimeZone, [ref]$Ignored)
    }
    Else {
        Try { [void][TimeZoneInfo]::FindSystemTimeZoneById($Values.TimeZone); $KnownTimeZone = $true } Catch { $KnownTimeZone = $false }
    }
}
If (-Not($KnownTimeZone)) {
    throw "TimeZone '$($Values.TimeZone)' is not a Windows time zone ID. Run 'tzutil /l' on Windows to list them."
}

$Xml = [System.IO.File]::ReadAllText((Resolve-Path -LiteralPath $TemplatePath))

# Each placeholder must appear exactly as often as expected, so a regenerated template that
# no longer matches fails here instead of producing a broken answer file.
$Replacements = @(
    @{ Old = "<ComputerName>CW-COMPUTERNAME</ComputerName>"; New = "<ComputerName>{0}</ComputerName>"; Value = $Values.ComputerName }
    @{ Old = "<TimeZone>UTC</TimeZone>"; New = "<TimeZone>{0}</TimeZone>"; Value = $Values.TimeZone }
    @{ Old = "<Name>CW-ACCOUNT</Name>"; New = "<Name>{0}</Name>"; Value = $Values.AccountName }
    @{ Old = "<Username>CW-ACCOUNT</Username>"; New = "<Username>{0}</Username>"; Value = $Values.AccountName }
)
foreach ($Replacement in $Replacements) {
    $Count = ([regex]::Matches($Xml, [regex]::Escape($Replacement.Old))).Count
    If ($Count -ne 1) {
        throw "Expected '$($Replacement.Old)' once in $TemplatePath but found it $Count times."
    }
    $Escaped = [System.Security.SecurityElement]::Escape($Replacement.Value)
    $Xml = $Xml.Replace($Replacement.Old, ($Replacement.New -f $Escaped))
}

# .NET resolves relative paths against the process directory, not PowerShell's current location.
$OutFile = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutFile)
[System.IO.File]::WriteAllText($OutFile, $Xml, (New-Object System.Text.UTF8Encoding $false))
Write-Verbose "Wrote $OutFile for computer '$($Values.ComputerName)'."
