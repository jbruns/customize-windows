# Lint settings for PSScriptAnalyzer. Run: Invoke-ScriptAnalyzer -Path . -Recurse -Settings ./PSScriptAnalyzerSettings.psd1
@{
    # These scripts are run by hand and watched, so progress goes to the host.
    ExcludeRules = @('PSAvoidUsingWriteHost')

    Rules = @{
        # Windows 10 and 11 ship Windows PowerShell 5.1; the scripts must run there.
        PSUseCompatibleSyntax = @{
            Enable         = $true
            TargetVersions = @('5.1')
        }
    }
}
