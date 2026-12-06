# Structural checks on the Overlay's LGPO text files. These run anywhere PowerShell does;
# they do not prove a machine ends up Quiet.

BeforeDiscovery {
    $script:OverlayCases = @(
        @{ File = 'Machine.txt'; Configuration = 'Computer' }
        @{ File = 'User.txt'; Configuration = 'User' }
    )
}

BeforeAll {
    function Read-OverlayFile {
        param([string]$Path)
        $lines = @(Get-Content -LiteralPath $Path | Where-Object { $_.Trim() -and -not $_.StartsWith(';') })
        if ($lines.Count % 4 -ne 0) {
            throw "$Path has $($lines.Count) non-comment lines; entries must be four lines each."
        }
        for ($i = 0; $i -lt $lines.Count; $i += 4) {
            [pscustomobject]@{
                Configuration = $lines[$i]
                Key           = $lines[$i + 1]
                Value         = $lines[$i + 2]
                Action        = $lines[$i + 3]
            }
        }
    }
    $script:OverlayDirectory = Join-Path (Split-Path $PSScriptRoot -Parent) 'Overlay'
}

Describe 'Overlay file <File>' -ForEach $script:OverlayCases {
    BeforeAll {
        $script:Path = Join-Path $script:OverlayDirectory $File
        $script:Entries = @(Read-OverlayFile -Path $script:Path)
    }

    It 'has entries' {
        $script:Entries.Count | Should -BeGreaterThan 0
    }

    It 'only holds <Configuration> policy' {
        $script:Entries | Where-Object { $_.Configuration -cne $Configuration } | Should -BeNullOrEmpty
    }

    It 'uses only actions LGPO understands' {
        $valid = '^(DWORD:\d+|QWORD:\d+|SZ:.*|EXSZ:.*|MULTISZ:.*|BINARY:[0-9a-fA-F,]*|DELETE|DELETEALLVALUES|DELETEKEYS|CLEAR|CREATEKEY)$'
        $script:Entries | Where-Object { $_.Action -cnotmatch $valid } | Should -BeNullOrEmpty
    }

    It 'keeps registry keys relative, with no hive prefix or stray slashes' {
        $script:Entries | Where-Object { $_.Key -match '^(HK|\\)|/|\\$' } | Should -BeNullOrEmpty
    }

    It 'sets each value once' {
        $script:Entries | Group-Object { "$($_.Key)!$($_.Value)".ToLowerInvariant() } |
            Where-Object Count -GT 1 | Select-Object -ExpandProperty Name | Should -BeNullOrEmpty
    }

    It 'uses CRLF line endings and plain ASCII' {
        $bytes = [System.IO.File]::ReadAllBytes($script:Path)
        ($bytes | Where-Object { $_ -gt 127 }).Count | Should -Be 0
        $text = [System.Text.Encoding]::ASCII.GetString($bytes)
        [regex]::Matches($text, "(?<!`r)`n").Count | Should -Be 0
    }

    It 'has no whitespace-only lines (LGPO rejects them)' {
        Get-Content -LiteralPath $script:Path | Where-Object { $_ -match '^\s+$' } | Should -BeNullOrEmpty
    }

    It 'does not restrict printing (issue #1)' {
        $script:Entries | Where-Object { $_.Key -like '*\Windows NT\Printers' -and $_.Value -eq 'EnableDeviceControl' } |
            Should -BeNullOrEmpty
    }
}

Describe 'App removal policy' {
    BeforeAll {
        $base = 'Software\Policies\Microsoft\Windows\Appx\RemoveDefaultMicrosoftStorePackages'
        $entries = @(Read-OverlayFile -Path (Join-Path $script:OverlayDirectory 'Machine.txt')) | Where-Object { $_.Key -like "$base*" }
        $script:Removed = @($entries | Where-Object { $_.Value -eq 'RemovePackage' -and $_.Action -eq 'DWORD:1' } | ForEach-Object { Split-Path $_.Key -Leaf })
        $script:Kept = @($entries | Where-Object { $_.Value -eq 'RemovePackage' -and $_.Action -eq 'DWORD:0' } | ForEach-Object { Split-Path $_.Key -Leaf })
        $list = $entries | Where-Object { $_.Value -eq 'DynamicRemovalList' }
        $script:Removed += ($list.Action -replace '^MULTISZ:') -split '\\0'

        # The script's own list, read from its parameter defaults without running it.
        $scriptPath = Join-Path (Split-Path $PSScriptRoot -Parent) 'Customize-Windows.ps1'
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($scriptPath, [ref]$null, [ref]$null)
        $param = $ast.ParamBlock.Parameters | Where-Object { $_.Name.VariablePath.UserPath -eq 'AppsToRemove' }
        $script:ScriptApps = @($param.DefaultValue.FindAll({ $args[0] -is [System.Management.Automation.Language.StringConstantExpressionAst] }, $true) | ForEach-Object Value)
    }

    It 'names every package as a package family name' {
        $script:Removed + $script:Kept | Where-Object { $_ -notmatch '^[A-Za-z0-9.]+_[a-z0-9]{13}$' } | Should -BeNullOrEmpty
    }

    It 'keeps the Xbox apps' {
        $script:Kept | Where-Object { $_ -like '*Xbox*' -or $_ -like '*GamingApp*' } | Should -HaveCount 4
        $script:Removed | Where-Object { $_ -like '*Xbox*' -or $_ -like '*GamingApp*' } | Should -BeNullOrEmpty
    }

    It 'removes every app the script removes on Windows 10, apart from the Windows 10-only ones' {
        $windows10Only = 'Microsoft.Office.OneNote', 'Microsoft.Messaging', 'Microsoft.SkypeApp'
        $removedNames = $script:Removed | ForEach-Object { ($_ -split '_')[0] }
        $script:ScriptApps | Where-Object { $_ -notin $windows10Only -and $_ -notin $removedNames } | Should -BeNullOrEmpty
    }
}
