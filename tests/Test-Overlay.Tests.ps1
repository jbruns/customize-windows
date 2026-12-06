# The Overlay check, against a small made-up set of policy definitions. The real definitions are
# downloaded and checked by the workflow in .github/workflows.

BeforeAll {
    $script:Root = Split-Path $PSScriptRoot -Parent
    $script:Definitions = Join-Path $PSScriptRoot 'fixtures/PolicyDefinitions'
    Import-Module (Join-Path $script:Root 'tools/OverlayTools.psm1') -Force
    $script:Index = Read-PolicyDefinition -Path $script:Definitions

    function Test-Entry {
        param([string]$Configuration = 'Computer', [string]$Key = 'Software\Policies\Sample', [string]$Value, [string]$Action, [hashtable[]]$Exception = @())
        $entry = [pscustomobject]@{ Configuration = $Configuration; Key = $Key; Value = $Value; Action = $Action }
        Test-OverlayEntry -Entry $entry -Definition $script:Index -Exception $Exception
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
        $entries[1].Value | Should -Be 'UserThing'
        $entries[1].Action | Should -Be 'DWORD:0'
    }

    It 'rejects a file with an incomplete entry' {
        $file = Join-Path $TestDrive 'broken.txt'
        Set-Content -LiteralPath $file -Value @('Computer', 'Software\Policies\Sample', 'QuietThing')
        { Read-OverlayFile -Path $file } | Should -Throw '*four lines*'
    }
}

Describe 'Test-OverlayEntry' {
    It 'names the policy and state of a known value' {
        $result = Test-Entry -Value 'QuietThing' -Action 'DWORD:1'
        $result.Known | Should -BeTrue
        $result.PolicyName | Should -Be 'Turn off the thing'
        $result.Setting | Should -Be 'Enabled'
    }

    It 'ignores case in the key and value name, as the registry does' {
        (Test-Entry -Key 'SOFTWARE\policies\sample' -Value 'quietthing' -Action 'DWORD:0').Setting | Should -Be 'Disabled'
    }

    It 'rejects a typo in the value name' {
        $result = Test-Entry -Value 'QuiteThing' -Action 'DWORD:1'
        $result.Known | Should -BeFalse
        $result.Problem | Should -Match 'No policy definition'
    }

    It 'rejects a typo in the key' {
        (Test-Entry -Key 'Software\Policies\Sampel' -Value 'QuietThing' -Action 'DWORD:1').Known | Should -BeFalse
    }

    It 'rejects a machine-only policy under User, and the reverse' {
        (Test-Entry -Configuration 'User' -Value 'QuietThing' -Action 'DWORD:1').Problem | Should -Match 'Machine-only'
        (Test-Entry -Configuration 'Computer' -Value 'UserThing' -Action 'DWORD:1').Problem | Should -Match 'User-only'
    }

    It 'accepts a policy for both under either' {
        (Test-Entry -Configuration 'User' -Value 'Mode' -Action 'DWORD:2').Known | Should -BeTrue
        (Test-Entry -Configuration 'Computer' -Value 'Mode' -Action 'DWORD:2').Known | Should -BeTrue
    }

    It 'rejects a value the policy does not define' {
        (Test-Entry -Value 'QuietThing' -Action 'DWORD:7').Problem | Should -Match "does not define the value '7'"
        (Test-Entry -Value 'Mode' -Action 'DWORD:1').Problem | Should -Match 'defined: 0, 2'
    }

    It 'describes a choice by its label and option' {
        (Test-Entry -Value 'Mode' -Action 'DWORD:2').Setting | Should -Be 'Mode: Loud'
    }

    It 'reads a checkbox the way the definition does, even when ticked means 0' {
        (Test-Entry -Value 'ModeOverride' -Action 'DWORD:0').Setting | Should -Be 'Let users change the mode: On'
        (Test-Entry -Value 'ModeOverride' -Action 'DWORD:1').Setting | Should -Be 'Let users change the mode: Off'
    }

    It 'accepts any text for a free-text setting' {
        (Test-Entry -Value 'ModeNote' -Action 'SZ:anything').Setting | Should -Be 'Note: anything'
    }

    It 'accepts any value name under a list policy' {
        $result = Test-Entry -Key 'Software\Policies\Sample\Rules' -Value 'made-up-name' -Action 'SZ:1'
        $result.Known | Should -BeTrue
        $result.Setting | Should -Be 'made-up-name = 1'
    }

    It 'accepts a listed exception and says why' {
        $exception = @{ Key = 'Software\Elsewhere'; Value = 'Timeout'; Name = 'A security option'; Reason = 'not a template policy.' }
        $result = Test-Entry -Key 'Software\Elsewhere' -Value 'Timeout' -Action 'DWORD:900' -Exception $exception
        $result.Known | Should -BeTrue
        $result.PolicyName | Should -Be 'A security option'
        $result.Source | Should -Match 'not a template policy'
    }
}

Describe 'ConvertTo-OverlayReport' {
    It 'shows policy name, setting and registry value, and marks unknown entries' {
        $results = @(
            Test-Entry -Value 'QuietThing' -Action 'DWORD:1'
            Test-Entry -Value 'QuiteThing' -Action 'DWORD:1'
        )
        $report = ConvertTo-OverlayReport -Result $results
        $report | Should -Match '\| Turn off the thing \| Enabled \| `Software\\Policies\\Sample!QuietThing` = `DWORD:1` \|'
        $report | Should -Match 'UNKNOWN'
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

    It 'leaves the Overlay files untouched' {
        $overlay = Get-OverlayFolder -Name 'untouched' -MachineLines @('Computer', 'Software\Policies\Sample', 'QuietThing', 'DWORD:7')
        $before = (Get-FileHash (Join-Path $overlay 'Machine.txt')).Hash
        & $script:Pwsh -NoProfile -File $script:Check -PolicyDefinitionsPath $script:Definitions -OverlayPath $overlay | Out-Null
        (Get-FileHash (Join-Path $overlay 'Machine.txt')).Hash | Should -Be $before
    }
}
