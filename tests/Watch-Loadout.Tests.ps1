# The parts of the Loadout watch that need no network: where a package lives in winget's repository,
# deciding which packages are missing, and writing the issue.

BeforeAll {
    $script:Root = Split-Path $PSScriptRoot -Parent
    Import-Module (Join-Path $script:Root 'tools/LoadoutWatchTools.psm1') -Force
}

Describe 'Get-WinGetManifestPath' {
    It 'puts <Id> at <Path>' -ForEach @(
        @{ Id = 'Mozilla.Firefox'; Path = 'manifests/m/Mozilla/Firefox' }
        @{ Id = '7zip.7zip'; Path = 'manifests/7/7zip/7zip' }
        @{ Id = 'voidtools.Everything'; Path = 'manifests/v/voidtools/Everything' }
        @{ Id = 'GIMP.GIMP.3'; Path = 'manifests/g/GIMP/GIMP/3' }
        @{ Id = 'Notepad++.Notepad++'; Path = 'manifests/n/Notepad++/Notepad++' }
    ) {
        Get-WinGetManifestPath -Id $Id | Should -BeExactly $Path
    }

    It 'refuses an identifier with no publisher' {
        { Get-WinGetManifestPath -Id 'Firefox' } | Should -Throw '*Firefox*'
    }
}

Describe 'Find-MissingLoadoutPackage' {
    It 'returns the packages winget''s repository does not have, with where it looked' {
        $status = { param($Path) if ($Path -eq 'manifests/g/Gone/Tool') { 404 } else { 200 } }
        $missing = @(Find-MissingLoadoutPackage -Id 'Here.Tool', 'Gone.Tool', 'Also.Here' -GetStatus $status)
        $missing.Id | Should -Be 'Gone.Tool'
        $missing.Path | Should -Be 'manifests/g/Gone/Tool'
    }

    It 'returns nothing when every package is there' {
        @(Find-MissingLoadoutPackage -Id 'Here.Tool' -GetStatus { 200 }).Count | Should -Be 0
    }

    It 'fails instead of calling a package missing when the answer is <_>' -ForEach 403, 429, 500 {
        $status = [scriptblock]::Create("$_")
        { Find-MissingLoadoutPackage -Id 'Here.Tool' -GetStatus $status } | Should -Throw "*Here.Tool*$_*"
    }

    It 'fails when the question cannot be asked at all' {
        { Find-MissingLoadoutPackage -Id 'Here.Tool' -GetStatus { throw 'no network' } } | Should -Throw '*no network*'
    }
}

Describe 'Get-LoadoutWatchTitle' {
    It 'names the missing packages in a fixed order, so the same finding gives the same title' {
        $title = Get-LoadoutWatchTitle -Id 'Zed.Tool', 'Alpha.Tool'
        $title | Should -Be (Get-LoadoutWatchTitle -Id 'Alpha.Tool', 'Zed.Tool')
        $title | Should -Match 'Alpha\.Tool, Zed\.Tool'
    }
}

Describe 'ConvertTo-LoadoutWatchIssue' {
    BeforeAll {
        $script:Body = ConvertTo-LoadoutWatchIssue -Missing @(
            [pscustomobject]@{ Id = 'Gone.Tool'; Path = 'manifests/g/Gone/Tool' }
            [pscustomobject]@{ Id = 'Lost.App.2'; Path = 'manifests/l/Lost/App/2' }
        )
    }

    It 'lists each missing package and where it was looked for' {
        $script:Body | Should -Match '`Gone\.Tool`.*manifests/g/Gone/Tool'
        $script:Body | Should -Match '`Lost\.App\.2`.*manifests/l/Lost/App/2'
    }

    It 'says what to check and where to change it' {
        $script:Body | Should -Match 'casing'
        $script:Body | Should -Match 'Loadout\.psd1'
    }

    It 'uses the project''s word for the list' {
        $script:Body | Should -Match 'Loadout'
        $script:Body | Should -Not -Match 'SWL|software list'
    }
}
