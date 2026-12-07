# Only the staging part of New-InstallMedia.ps1 runs away from Windows; formatting the stick and
# copying the Windows image need a Windows machine and are covered by the test installs.

BeforeAll {
    $script:Root = Split-Path $PSScriptRoot -Parent
    $script:Script = Join-Path $script:Root 'New-InstallMedia.ps1'

    $script:Lgpo = Join-Path $TestDrive 'LGPO.exe'
    Set-Content -LiteralPath $script:Lgpo -Value 'not really LGPO'
    $script:Machine = Join-Path $TestDrive 'machine.psd1'
    Set-Content -LiteralPath $script:Machine -Value "@{ ComputerName = 'STAGE-PC'; AccountName = 'stager'; TimeZone = 'UTC'; ProductKey = 'AAAAA-BBBBB-CCCCC-DDDDD-EEEEE' }"
}

Describe 'New-InstallMedia.ps1 -StagingFolder' {
    BeforeAll {
        $script:Stage = Join-Path $TestDrive 'stage'
        $arguments = @{ StagingFolder = $script:Stage; MachineFile = $script:Machine; LGPOExe = $script:Lgpo }
        & $script:Script @arguments
        $script:Payload = Join-Path $script:Stage 'customize-windows'
    }

    It 'writes the answer file for this machine at the root' {
        $xml = [System.IO.File]::ReadAllText((Join-Path $script:Stage 'autounattend.xml'))
        $xml | Should -Match '<ComputerName>STAGE-PC</ComputerName>'
        $xml | Should -Match '<Name>stager</Name>'
    }

    It 'puts <_> where the first-logon flow looks for it' -ForEach @(
        'FirstLogon.ps1', 'Customize-Windows.ps1', 'Install-Loadout.ps1', 'LoadoutTools.psm1', 'Loadout.psd1', 'Install-Office.ps1', 'OfficeTools.psm1', 'LGPO.exe', 'machine.psd1', 'Overlay/Machine.txt', 'Overlay/User.txt', 'Overlay/Windows11.txt', 'Overlay/Windows10.txt', 'Overlay/Office.txt'
    ) {
        Join-Path $script:Payload $_ | Should -Exist
    }

    It 'copies the Overlay unchanged' {
        foreach ($file in 'Machine.txt', 'User.txt', 'Windows11.txt', 'Windows10.txt', 'Office.txt') {
            (Get-FileHash (Join-Path $script:Payload "Overlay/$file")).Hash |
                Should -Be (Get-FileHash (Join-Path $script:Root "Overlay/$file")).Hash
        }
    }

    It 'leaves no copy of the answer file in the temp folder' {
        Join-Path ([System.IO.Path]::GetTempPath()) 'customize-windows-autounattend.xml' | Should -Not -Exist
    }

    It 'leaves out what a new machine does not need' {
        foreach ($name in 'tests', 'docs', '.git', 'AnswerFile', 'New-InstallMedia.ps1', 'New-AnswerFile.ps1') {
            Join-Path $script:Payload $name | Should -Not -Exist
        }
    }

    It 'can be run again over the same folder' {
        $arguments = @{ StagingFolder = $script:Stage; MachineFile = $script:Machine; LGPOExe = $script:Lgpo }
        { & $script:Script @arguments } | Should -Not -Throw
        Join-Path $script:Payload 'Overlay/Overlay' | Should -Not -Exist
    }
}

Describe 'New-InstallMedia.ps1 safety' {
    It 'does not mistake LGPO.exe in an earlier staging folder for the one to copy' {
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($script:Script, [ref]$null, [ref]$null)
        $find = $ast.Find({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $args[0].Name -eq 'Find-LGPO' }, $true)
        $find.Extent.Text | Should -Match 'customize-windows'
    }

    It 'stops before touching anything when LGPO.exe is given but missing' {
        $stage = Join-Path $TestDrive 'never'
        $arguments = @{ StagingFolder = $stage; MachineFile = $script:Machine; LGPOExe = (Join-Path $TestDrive 'absent.exe') }
        { & $script:Script @arguments } | Should -Throw '*LGPO*'
        $stage | Should -Not -Exist
    }

    It 'refuses to build a stick anywhere but Windows' -Skip:($env:OS -eq 'Windows_NT') {
        $arguments = @{ IsoPath = (Join-Path $TestDrive 'windows.iso'); DiskNumber = 99; MachineFile = $script:Machine; LGPOExe = $script:Lgpo }
        { & $script:Script @arguments } | Should -Throw '*Windows*'
    }
}
