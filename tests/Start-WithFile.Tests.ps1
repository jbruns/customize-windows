# Scripts are started with "powershell.exe -File": by the answer file at first logon, and by the README's
# commands. Windows PowerShell then leaves $PSScriptRoot empty in the parameter defaults of an advanced
# script, so a default built from it stops the script before its first line.

BeforeDiscovery {
    $root = Split-Path $PSScriptRoot -Parent
    $script:Scripts = @(Get-ChildItem -Path $root -Filter *.ps1 -File |
            ForEach-Object { @{ Name = $_.Name; Path = $_.FullName } })
    $script:OnWindows = $env:OS -eq 'Windows_NT'
}

BeforeAll {
    $script:Root = Split-Path $PSScriptRoot -Parent

    function Get-ScriptAst {
        param([string]$Path)
        [System.Management.Automation.Language.Parser]::ParseFile($Path, [ref]$null, [ref]$null)
    }

    # What makes a script an advanced one: CmdletBinding, or a Parameter attribute on any parameter.
    function Test-AdvancedScript {
        param($ParamBlock)
        $names = @($ParamBlock.Attributes) + @($ParamBlock.Parameters | ForEach-Object { $_.Attributes }) | ForEach-Object { $_.TypeName.Name }
        [bool]($names | Where-Object { $_ -in 'CmdletBinding', 'Parameter' })
    }
}

Describe 'Parameter defaults' {
    It '<Name> does not build one from $PSScriptRoot' -ForEach $script:Scripts {
        $block = (Get-ScriptAst $Path).ParamBlock
        if (-not $block -or -not (Test-AdvancedScript $block)) { return }
        $bad = @($block.Parameters | Where-Object { $_.DefaultValue -and $_.DefaultValue.Extent.Text -match 'PSScriptRoot' } |
                ForEach-Object { $_.Name.VariablePath.UserPath })
        $bad | Should -BeNullOrEmpty
    }
}

Describe 'Started with powershell.exe -File' -Skip:(-not $script:OnWindows) {
    # Runs each script only as far as the lines that fill in its paths. The rest would change this machine.
    It '<Name> finds <Expected> beside itself' -ForEach @(
        @{ Name = 'FirstLogon.ps1'; Variable = 'MachineFile'; Expected = 'machine.psd1' }
        @{ Name = 'Install-Drivers.ps1'; Variable = 'DriverPath'; Expected = 'Drivers' }
        @{ Name = 'Install-Loadout.ps1'; Variable = 'LoadoutPath'; Expected = 'Loadout.psd1' }
        @{ Name = 'Install-Loadout.ps1'; Variable = 'MachineFile'; Expected = 'machine.psd1' }
        @{ Name = 'Install-Office.ps1'; Variable = 'MachineFile'; Expected = 'machine.psd1' }
        @{ Name = 'New-AnswerFile.ps1'; Variable = 'TemplatePath'; Expected = 'AnswerFile/autounattend.template.xml' }
        @{ Name = 'Customize-Windows.ps1'; Variable = 'OverlayPath'; Expected = 'Overlay' }
        @{ Name = 'Customize-Windows.ps1'; Variable = 'MachineFile'; Expected = 'machine.psd1' }
    ) {
        $source = Join-Path $script:Root $Name
        $ast = Get-ScriptAst $source
        $fill = $ast.EndBlock.Statements | Where-Object { $_.Extent.Text -match "^If \(-Not\(\`$$Variable\)\) \{ \`$$Variable = " } | Select-Object -First 1
        $end = $(if ($fill) { $fill.Extent.EndOffset } else { $ast.ParamBlock.Extent.EndOffset })
        # Nothing but assignments may come before those lines, or this test would run it.
        @($ast.EndBlock.Statements | Where-Object { $_.Extent.EndOffset -le $end } | Where-Object {
                $_ -isnot [System.Management.Automation.Language.AssignmentStatementAst] -and
                $_.Extent.Text -notmatch '^If \(-Not\(\$\w+\)\) \{ \$\w+ = Join-Path \$PSScriptRoot "[^"]+" \}$' }) | Should -BeNullOrEmpty

        $probe = Join-Path $TestDrive $Name
        Set-Content -LiteralPath $probe -Value ($ast.Extent.Text.Substring(0, $end - $ast.Extent.StartOffset) + "`r`n`"FOUND=`$$Variable`"")
        $output = & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $probe 2>&1 | Out-String -Width 1000
        $output | Should -Match ([regex]::Escape("FOUND=$(Join-Path (Split-Path $probe -Parent) $Expected)"))
    }

    It 'Install-Drivers.ps1 lists the Driver set beside it' {
        $folder = Join-Path $TestDrive 'media'
        New-Item -ItemType Directory -Path (Join-Path $folder 'Drivers/net') -Force | Out-Null
        Copy-Item -LiteralPath (Join-Path $script:Root 'Install-Drivers.ps1'), (Join-Path $script:Root 'DriverTools.psm1') -Destination $folder
        Set-Content -LiteralPath (Join-Path $folder 'Drivers/net/e1.inf') -Value 'x'
        $output = & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $folder 'Install-Drivers.ps1') -WhatIf 2>&1 | Out-String -Width 1000
        $LASTEXITCODE | Should -Be 0
        $output | Should -Match 'holds 1 driver package'
    }
}
