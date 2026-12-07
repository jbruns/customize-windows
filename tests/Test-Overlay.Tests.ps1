# The Overlay check, against a small made-up set of policy definitions. The real definitions are
# downloaded and checked by the workflow in .github/workflows.

BeforeAll {
    $script:Root = Split-Path $PSScriptRoot -Parent
    $script:Definitions = Join-Path $PSScriptRoot 'fixtures/PolicyDefinitions'
    Import-Module (Join-Path $script:Root 'tools/OverlayTools.psm1') -Force
    $script:Index = Read-PolicyDefinition -Path $script:Definitions

    function Test-Entry {
        param([string]$Configuration = 'Computer', [string]$Key = 'Software\Policies\Sample', [string]$ValueName, [string]$Action, [hashtable[]]$Exception = @(), [hashtable[]]$KnownList = @())
        $entry = [pscustomobject]@{ Configuration = $Configuration; Key = $Key; ValueName = $ValueName; Action = $Action }
        Test-OverlayEntry -Entry $entry -Definition $script:Index -Exception $Exception -KnownList $KnownList
    }

    function Get-OverlayFolder {
        param([string]$Name, [string[]]$MachineLines)
        $folder = Join-Path $TestDrive $Name
        New-Item -ItemType Directory -Path $folder -Force | Out-Null
        Set-Content -LiteralPath (Join-Path $folder 'Machine.txt') -Value $MachineLines
        Set-Content -LiteralPath (Join-Path $folder 'User.txt') -Value @('; nothing')
        $folder
    }
}

Describe 'Read-OverlayFile' {
    It 'returns one entry per four lines, ignoring comments and blank lines' {
        $file = Join-Path $TestDrive 'overlay.txt'
        Set-Content -LiteralPath $file -Value @('; a comment', 'Computer', 'Software\Policies\Sample', 'QuietThing', 'DWORD:1', '', 'User', 'Software\Policies\Sample', 'UserThing', 'DWORD:0')
        $entries = @(Read-OverlayFile -Path $file)
        $entries.Count | Should -Be 2
        $entries[1].Configuration | Should -Be 'User'
        $entries[1].ValueName | Should -Be 'UserThing'
        $entries[1].Action | Should -Be 'DWORD:0'
    }

    It 'rejects a file with an incomplete entry' {
        $file = Join-Path $TestDrive 'broken.txt'
        Set-Content -LiteralPath $file -Value @('Computer', 'Software\Policies\Sample', 'QuietThing')
        { Read-OverlayFile -Path $file } | Should -Throw '*four lines*'
    }
}

Describe 'Read-Overlay' {
    It 'reads every Overlay file, the shared ones first, and says which file each entry is from' {
        $folder = Join-Path $TestDrive 'ordered'
        New-Item -ItemType Directory -Path $folder -Force | Out-Null
        foreach ($name in 'Windows10.txt', 'Extra.txt', 'User.txt', 'Windows11.txt', 'Machine.txt') {
            Set-Content -LiteralPath (Join-Path $folder $name) -Value @('Computer', 'Software\Policies\Sample', $name, 'DWORD:1')
        }
        $entries = @(Read-Overlay -Path $folder)
        $entries.File | Should -Be @('Machine.txt', 'User.txt', 'Windows11.txt', 'Windows10.txt', 'Extra.txt')
        $entries[2].ValueName | Should -Be 'Windows11.txt'
    }
}

Describe 'Test-OverlayEntry' {
    It 'names the policy and state of a known value' {
        $result = Test-Entry -ValueName 'QuietThing' -Action 'DWORD:1'
        $result.Known | Should -BeTrue
        $result.PolicyName | Should -Be 'Turn off the thing'
        $result.Setting | Should -Be 'Enabled'
    }

    It 'ignores case in the key and value name, as the registry does' {
        (Test-Entry -Key 'SOFTWARE\policies\sample' -ValueName 'quietthing' -Action 'DWORD:0').Setting | Should -Be 'Disabled'
    }

    It 'rejects a typo in the value name' {
        $result = Test-Entry -ValueName 'QuiteThing' -Action 'DWORD:1'
        $result.Known | Should -BeFalse
        $result.Problem | Should -Match 'No policy definition'
    }

    It 'rejects a typo in the key' {
        (Test-Entry -Key 'Software\Policies\Sampel' -ValueName 'QuietThing' -Action 'DWORD:1').Known | Should -BeFalse
    }

    It 'rejects a machine-only policy under User, and the reverse' {
        (Test-Entry -Configuration 'User' -ValueName 'QuietThing' -Action 'DWORD:1').Problem | Should -Match 'Machine-only'
        (Test-Entry -Configuration 'Computer' -ValueName 'UserThing' -Action 'DWORD:1').Problem | Should -Match 'User-only'
    }

    It 'accepts a policy for both under either' {
        (Test-Entry -Configuration 'User' -ValueName 'Mode' -Action 'DWORD:2').Known | Should -BeTrue
        (Test-Entry -Configuration 'Computer' -ValueName 'Mode' -Action 'DWORD:2').Known | Should -BeTrue
    }

    It 'rejects a value the policy does not define' {
        (Test-Entry -ValueName 'QuietThing' -Action 'DWORD:7').Problem | Should -Match "does not define the value '7'"
        (Test-Entry -ValueName 'Mode' -Action 'DWORD:1').Problem | Should -Match 'defined: 0, 2'
    }

    It 'describes a choice by its label and option' {
        (Test-Entry -ValueName 'Mode' -Action 'DWORD:2').Setting | Should -Be 'Mode: Loud'
    }

    It 'reads a checkbox the way the definition does, even when ticked means 0' {
        (Test-Entry -ValueName 'ModeOverride' -Action 'DWORD:0').Setting | Should -Be 'Let users change the mode: On'
        (Test-Entry -ValueName 'ModeOverride' -Action 'DWORD:1').Setting | Should -Be 'Let users change the mode: Off'
    }

    It 'accepts any text for a free-text setting' {
        (Test-Entry -ValueName 'ModeNote' -Action 'SZ:anything').Setting | Should -Be 'Note: anything'
    }

    It 'accepts any value name under a list policy' {
        $result = Test-Entry -Key 'Software\Policies\Sample\Rules' -ValueName 'made-up-name' -Action 'SZ:1'
        $result.Known | Should -BeTrue
        $result.Setting | Should -Be 'made-up-name = 1'
    }

    It 'accepts a listed exception and says why' {
        $exception = @{ Configuration = 'Computer'; Key = 'Software\Elsewhere'; ValueName = 'Timeout'; Name = 'A security option'; Reason = 'not a template policy.' }
        $result = Test-Entry -Key 'Software\Elsewhere' -ValueName 'Timeout' -Action 'DWORD:900' -Exception $exception
        $result.Known | Should -BeTrue
        $result.PolicyName | Should -Be 'A security option'
        $result.Note | Should -Match 'not a template policy'
        (Test-Entry -Configuration 'User' -Key 'Software\Elsewhere' -ValueName 'Timeout' -Action 'DWORD:900' -Exception $exception).Known | Should -BeFalse
    }

    It 'rejects the wrong registry type' {
        (Test-Entry -ValueName 'QuietThing' -Action 'SZ:1').Problem | Should -Match 'writes DWORD, not SZ'
        (Test-Entry -ValueName 'ModeNote' -Action 'DWORD:1').Problem | Should -Match 'not DWORD'
    }

    It 'rejects a number outside the range the policy allows' {
        (Test-Entry -ValueName 'ModeLimit' -Action 'DWORD:5').Known | Should -BeTrue
        (Test-Entry -ValueName 'ModeLimit' -Action 'DWORD:50').Problem | Should -Match '1 to 10'
    }

    It 'prefers the choice over the bare on/off when both use one value name' {
        (Test-Entry -ValueName 'Level' -Action 'DWORD:2').Setting | Should -Be 'Level: Audit'
    }

    It 'does not let a list vouch for a value that a policy defines outright' {
        (Test-Entry -Key 'Software\Policies\Sample\Rules' -ValueName 'Pinned' -Action 'DWORD:7').Known | Should -BeFalse
    }

    It 'checks the rows of a list whose rows are known' {
        $known = @{ Key = 'Software\Policies\Sample\Rules'; Data = @{ '1' = 'Block' }; Names = @{ 'rule-a' = 'Rule A' } }
        (Test-Entry -Key 'Software\Policies\Sample\Rules' -ValueName 'rule-a' -Action 'SZ:1' -KnownList $known).Setting | Should -Be 'Rule A: Block'
        (Test-Entry -Key 'Software\Policies\Sample\Rules' -ValueName 'rule-b' -Action 'SZ:1' -KnownList $known).Problem | Should -Match 'not a known row'
        (Test-Entry -Key 'Software\Policies\Sample\Rules' -ValueName 'rule-a' -Action 'SZ:9' -KnownList $known).Problem | Should -Match "does not define the value '9'"
    }

    It 'accepts removing a value that a policy defines' {
        (Test-Entry -ValueName 'QuietThing' -Action 'DELETE').Setting | Should -Match 'Not configured'
        (Test-Entry -ValueName 'QuiteThing' -Action 'DELETE').Known | Should -BeFalse
    }

    It 'shows a multi-string value as a list' {
        (Test-Entry -ValueName 'ModeNames' -Action 'MULTISZ:One\0Two').Setting | Should -Be 'ModeNames: One, Two'
    }
}

Describe 'ConvertTo-OverlayReport' {
    It 'shows policy name, setting and registry value, and marks unknown entries' {
        $results = @(
            Test-Entry -ValueName 'QuietThing' -Action 'DWORD:1'
            Test-Entry -ValueName 'QuiteThing' -Action 'DWORD:1'
        )
        $report = ConvertTo-OverlayReport -Result $results
        $report | Should -Match '\| Turn off the thing \| Enabled \| `Software\\Policies\\Sample!QuietThing` = `DWORD:1` \|'
        $report | Should -Match 'UNKNOWN'
    }

    It 'puts entries from a per-Windows file under their own heading' {
        $entry = [pscustomobject]@{ Configuration = 'Computer'; Key = 'Software\Policies\Sample'; ValueName = 'QuietThing'; Action = 'DWORD:1'; File = 'Windows10.txt' }
        $shared = [pscustomobject]@{ Configuration = 'Computer'; Key = 'Software\Policies\Sample'; ValueName = 'QuietThing'; Action = 'DWORD:0'; File = 'Machine.txt' }
        $results = @(Test-OverlayEntry -Entry $shared, $entry -Definition $script:Index)
        $report = ConvertTo-OverlayReport -Result $results -FileHeading @{ 'Windows10.txt' = 'Computer policy, Windows 10 only' }
        $report | Should -Match '(?s)## Computer policy\n.*DWORD:0.*## Computer policy, Windows 10 only\n.*DWORD:1'
        $report | Should -Not -Match "`r"
    }
}

Describe 'tools/Test-Overlay.ps1' {
    BeforeAll {
        $script:Check = Join-Path $script:Root 'tools/Test-Overlay.ps1'
        $script:Pwsh = (Get-Process -Id $PID).Path
    }

    It 'passes a correct Overlay and writes the report' {
        $overlay = Get-OverlayFolder -Name 'good' -MachineLines @('Computer', 'Software\Policies\Sample', 'QuietThing', 'DWORD:1')
        $report = Join-Path $TestDrive 'report.md'
        & $script:Pwsh -NoProfile -File $script:Check -PolicyDefinitionsPath $script:Definitions -OverlayPath $overlay -ReportPath $report | Out-Null
        $LASTEXITCODE | Should -Be 0
        Get-Content -LiteralPath $report -Raw | Should -Match 'Turn off the thing'
    }

    It 'fails the build on a typo in a policy key, and names the entry' {
        $overlay = Get-OverlayFolder -Name 'typo' -MachineLines @('Computer', 'Software\Policies\Sampel', 'QuietThing', 'DWORD:1')
        $output = & $script:Pwsh -NoProfile -File $script:Check -PolicyDefinitionsPath $script:Definitions -OverlayPath $overlay
        $LASTEXITCODE | Should -Be 1
        ($output -join "`n") | Should -Match 'Sampel'
    }

    It 'also checks the default save folder policies that an Office machine file can add' {
        $overlay = Get-OverlayFolder -Name 'office' -MachineLines @('Computer', 'Software\Policies\Sample', 'QuietThing', 'DWORD:1')
        Set-Content -LiteralPath (Join-Path $overlay 'Office.txt') -Value @('User', 'Software\Policies\Sample', 'UserThing', 'DWORD:1')
        # The sample definitions know nothing of Office, so the three policies must come back unrecognised.
        $output = (& $script:Pwsh -NoProfile -File $script:Check -PolicyDefinitionsPath $script:Definitions -OverlayPath $overlay) -join "`n"
        $LASTEXITCODE | Should -Be 1
        $output | Should -Match 'Word\\Options!doc-path'
        $output | Should -Match 'Excel\\Options!DefaultPath'
        $output | Should -Match 'PowerPoint\\RecentFolderList!Default'
    }

    It 'leaves the Overlay files untouched' {
        $overlay = Get-OverlayFolder -Name 'untouched' -MachineLines @('Computer', 'Software\Policies\Sample', 'QuietThing', 'DWORD:7')
        $before = (Get-FileHash (Join-Path $overlay 'Machine.txt')).Hash
        & $script:Pwsh -NoProfile -File $script:Check -PolicyDefinitionsPath $script:Definitions -OverlayPath $overlay | Out-Null
        (Get-FileHash (Join-Path $overlay 'Machine.txt')).Hash | Should -Be $before
    }
}
