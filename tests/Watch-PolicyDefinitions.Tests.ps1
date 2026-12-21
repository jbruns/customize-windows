# The parts of the watch that need no network: choosing a newer release, comparing two sets of
# policy definitions, and writing the issue.

BeforeAll {
    $script:Root = Split-Path $PSScriptRoot -Parent
    Import-Module (Join-Path $script:Root 'tools/OverlayTools.psm1') -Force

    function Get-EdgeFeed {
        param([string[]]$Stable, [string[]]$Policy)
        $release = { param($Version) [pscustomobject]@{ ProductVersion = $Version; Artifacts = @([pscustomobject]@{ Location = "https://example.microsoft.com/$Version/templates.cab" }) } }
        @(
            [pscustomobject]@{ Product = 'Stable'; Releases = @($Stable | ForEach-Object { & $release $_ }) }
            [pscustomobject]@{ Product = 'Policy'; Releases = @($Policy | ForEach-Object { & $release $_ }) }
        )
    }

    $script:Keywords = @{ Quiet = @('Copilot', 'AI', 'Suggest'); Protection = @('SmartScreen') }
}

Describe 'Select-EdgePolicyRelease' {
    It 'returns nothing while Stable is on the pinned major version' {
        $feed = Get-EdgeFeed -Stable '158.0.10.5', '158.0.10.9' -Policy '160.0.1.0', '159.0.2.0', '158.0.10.9'
        Select-EdgePolicyRelease -Product $feed -PinnedVersion '158.0.10.5' | Should -BeNullOrEmpty
    }

    It 'returns the templates of a newer Stable major version, not of Beta or Dev' {
        $feed = Get-EdgeFeed -Stable '158.0.10.9', '159.0.2.7' -Policy '160.0.1.0', '159.0.2.9', '159.0.2.7', '159.0.2.1', '158.0.10.9'
        $release = Select-EdgePolicyRelease -Product $feed -PinnedVersion '158.0.10.5'
        $release.Name | Should -Be 'Microsoft Edge 159'
        $release.Version | Should -Be '159.0.2.7'
        $release.Url | Should -Be 'https://example.microsoft.com/159.0.2.7/templates.cab'
    }

    It 'ignores templates served from anywhere but a Microsoft host' {
        $feed = Get-EdgeFeed -Stable '159.0.2.7' -Policy '159.0.2.7'
        $feed[1].Releases[0].Artifacts[0].Location = "https://example.invalid/a'b.cab"
        Select-EdgePolicyRelease -Product $feed -PinnedVersion '158.0.10.5' | Should -BeNullOrEmpty
    }

    It 'compares versions as numbers' {
        $feed = Get-EdgeFeed -Stable '99.0.1.1', '100.0.1.1' -Policy '100.0.1.1'
        (Select-EdgePolicyRelease -Product $feed -PinnedVersion '99.0.1.1').Name | Should -Be 'Microsoft Edge 100'
    }
}

Describe 'Select-DownloadCenterId' {
    It 'returns only higher ids, highest first, once each' {
        $html = 'a href="details.aspx?id=108394" ... details.aspx?id=108900 ... details.aspx?id=108847', 'details.aspx?id=108900 details.aspx?id=109001'
        Select-DownloadCenterId -Html $html -After 108847 | Should -Be @(109001, 108900)
    }

    It 'returns nothing when no page mentions a higher id' {
        @(Select-DownloadCenterId -Html 'details.aspx?id=100' -After 108847).Count | Should -Be 0
    }
}

Describe 'Read-DownloadCenterPage' {
    It 'reads the release and the .msi address from a Windows 11 templates page' {
        $html = '<title>Download Administrative Templates (.admx) for Windows 11 2027 Update (27H2) from Official Microsoft Download Center</title> "url":"https://download.microsoft.com/download/abc/Administrative Templates (.admx) for Windows 11 Sep 2027 Update.msi"'
        $release = Read-DownloadCenterPage -Html $html -Id 109001
        $release.Name | Should -Be 'Windows 11 2027 Update (27H2)'
        $release.Url | Should -Be 'https://download.microsoft.com/download/abc/Administrative%20Templates%20(.admx)%20for%20Windows%2011%20Sep%202027%20Update.msi'
        $release.DownloadId | Should -Be 109001
        $release.Type | Should -Be 'Msi'
    }

    It 'ignores pages for anything else' -ForEach @(
        'Download Administrative Templates (.admx) for Windows Server 2025 from Official Microsoft Download Center'
        'Download Group Policy Settings Reference Spreadsheet for Windows 11 2027 Update (27H2) from Official Microsoft Download Center'
        'Download Administrative Templates (.admx) for Windows 11 <b>@someone</b> from Official Microsoft Download Center'
    ) {
        Read-DownloadCenterPage -Html "<title>$_</title> https://download.microsoft.com/download/abc/file.msi" -Id 1 | Should -BeNullOrEmpty
    }
}

Describe 'Select-FirefoxTemplateRelease' {
    BeforeAll {
        function Get-TemplateRelease {
            param([string]$Tag, [string]$Url = "https://github.com/mozilla/policy-templates/releases/download/$Tag/policy_templates_$Tag.zip")
            [pscustomobject]@{ tag_name = $Tag; assets = @([pscustomobject]@{ browser_download_url = $Url }) }
        }
    }

    It 'returns a newer release, comparing versions as numbers' {
        $release = Select-FirefoxTemplateRelease -Release (Get-TemplateRelease 'v8.10') -PinnedTag 'v8.5'
        $release.Name | Should -Be 'Mozilla Firefox v8.10'
        $release.Tag | Should -Be 'v8.10'
        $release.Type | Should -Be 'Zip'
        $release.Url | Should -Be 'https://github.com/mozilla/policy-templates/releases/download/v8.10/policy_templates_v8.10.zip'
    }

    It 'finds nothing when the latest release is <_>' -ForEach 'v8.5', 'v8.4' {
        Select-FirefoxTemplateRelease -Release (Get-TemplateRelease $_) -PinnedTag 'v8.5' | Should -BeNullOrEmpty
    }

    It 'does not accept an odd version or an address outside the project' {
        { Select-FirefoxTemplateRelease -Release (Get-TemplateRelease 'v9 @someone' 'https://github.com/mozilla/policy-templates/releases/download/v9.0/t.zip') -PinnedTag 'v8.5' } | Should -Throw '*does not name*'
        { Select-FirefoxTemplateRelease -Release (Get-TemplateRelease 'v9.0' 'https://example.invalid/t.zip') -PinnedTag 'v8.5' } | Should -Throw '*does not name*'
    }
}

Describe 'Read-OfficeTemplatePage' {
    BeforeAll {
        $script:Page = '<title>Download Administrative Template files (ADMX/ADML) for Microsoft Office from Official Microsoft Download Center</title> "url":"https://download.microsoft.com/download/abc-123/admintemplates_x64_5600_1000_en-us.exe" "url":"https://download.microsoft.com/download/abc-123/admintemplates_x86_5600_1000_en-us.exe"'
    }

    It 'reads a higher release and its 64-bit address' {
        $release = Read-OfficeTemplatePage -Html $script:Page -Id 49030 -PinnedRelease '5568.1000'
        $release.Name | Should -Be 'Office 5600.1000'
        $release.Release | Should -Be '5600.1000'
        $release.Url | Should -Be 'https://download.microsoft.com/download/abc-123/admintemplates_x64_5600_1000_en-us.exe'
        $release.PageId | Should -Be 49030
        $release.Type | Should -Be 'SelfExtractor'
    }

    It 'finds nothing when the page holds the pinned release or an older one' -ForEach '5600.1000', '5601.1000' {
        Read-OfficeTemplatePage -Html $script:Page -Id 49030 -PinnedRelease $_ | Should -BeNullOrEmpty
    }

    It 'does not take <_> for "nothing newer"' -ForEach @(
        '<title>Access Denied</title>'
        '<title>Download Administrative Template files (ADMX/ADML) for Microsoft Office from Official Microsoft Download Center</title> no downloads here'
        '<title>Download Something Else</title> https://download.microsoft.com/download/abc/admintemplates_x64_5600_1000_en-us.exe'
    ) {
        { Read-OfficeTemplatePage -Html $_ -Id 49030 -PinnedRelease '5568.1000' } | Should -Throw '*does not name*'
    }
}

Describe 'Compare-PolicyDefinition' {
    BeforeAll {
        $fixtures = Join-Path $PSScriptRoot 'fixtures/PolicyDefinitions'
        $newer = Join-Path $TestDrive 'newer'
        Copy-Item -LiteralPath $fixtures -Destination $newer -Recurse
        $admx = Join-Path $newer 'Sample.admx'
        (Get-Content -LiteralPath $admx -Raw).Replace('</policies>', @'
    <policy name="CopilotThing" class="User" displayName="$(string.CopilotThing)" key="Software\Policies\Sample" valueName="CopilotThing">
      <enabledValue><decimal value="1" /></enabledValue>
      <elements><text id="CopilotNote" valueName="CopilotNote" /></elements>
    </policy>
  </policies>
'@) | Set-Content -LiteralPath $admx
        $adml = Join-Path $newer 'en-US/Sample.adml'
        (Get-Content -LiteralPath $adml -Raw).Replace('</stringTable>', '<string id="CopilotThing">Turn off Copilot suggestions</string></stringTable>') | Set-Content -LiteralPath $adml
        $script:Old = Read-PolicyDefinition -Path $fixtures
        $script:New = Read-PolicyDefinition -Path $newer
    }

    It 'lists a policy that sets values the older definitions did not, once' {
        $new = @(Compare-PolicyDefinition -Reference $script:Old -Difference $script:New)
        $new.Count | Should -Be 1
        $new[0].Policy | Should -Be 'CopilotThing'
        $new[0].Name | Should -Be 'Turn off Copilot suggestions'
        $new[0].Class | Should -Be 'User'
        $new[0].RegistryValues.Count | Should -Be 2
    }

    It 'reports nothing new between identical definitions' {
        @(Compare-PolicyDefinition -Reference $script:Old -Difference $script:Old).Count | Should -Be 0
    }
}

Describe 'Find-UndefinedOverlayEntry' {
    BeforeAll {
        $definition = { param([string[]]$Id) $table = @{}; foreach ($i in $Id) { $table[$i] = @('x') }; $table }
        $script:Before = & $definition 'software\policies\sample!kept', 'software\policies\sample!gone', 'software\policies\sample\rules!*', 'software\policies\sample\oldrules!*'
        $script:After = & $definition 'software\policies\sample!kept', 'software\policies\sample\rules!*'
        $script:Entry = { param($Key, $ValueName) [pscustomobject]@{ Configuration = 'Computer'; Key = $Key; ValueName = $ValueName; Action = 'DWORD:1' } }
    }

    It 'reports an entry whose value the newer definitions dropped' {
        $lost = @(Find-UndefinedOverlayEntry -Reference $script:Before -Difference $script:After -Entry @(
                & $script:Entry 'Software\Policies\Sample' 'Kept'
                & $script:Entry 'Software\Policies\Sample' 'Gone'
            ))
        $lost.Count | Should -Be 1
        $lost[0].ValueName | Should -Be 'Gone'
    }

    It 'reports a list row only when the list itself is dropped' {
        $lost = @(Find-UndefinedOverlayEntry -Reference $script:Before -Difference $script:After -Entry @(
                & $script:Entry 'Software\Policies\Sample\Rules' 'row-1'
                & $script:Entry 'Software\Policies\Sample\OldRules' 'row-2'
            ))
        $lost.ValueName | Should -Be 'row-2'
    }

    It 'does not report an entry the older definitions never had' {
        @(Find-UndefinedOverlayEntry -Reference $script:Before -Difference $script:After -Entry (& $script:Entry 'Software\Elsewhere' 'Timeout')).Count | Should -Be 0
    }
}

Describe 'Get-PolicyCandidate' {
    It 'calls "<Name>" <Expected>' -ForEach @(
        @{ Name = 'Turn off Copilot in the sidebar'; Expected = 'Quiet' }
        @{ Name = 'Allow AI features'; Expected = 'Quiet' }
        @{ Name = 'Show suggested content'; Expected = 'Quiet' }
        @{ Name = 'Configure SmartScreen'; Expected = 'Protection' }
        @{ Name = 'Profile picker availability'; Expected = $null }
        @{ Name = 'Set the User-AI string'; Expected = $null }
        @{ Name = 'Block Remix on specified domains'; Expected = $null }
    ) {
        Get-PolicyCandidate -Policy ([pscustomobject]@{ Name = $Name; Policy = 'X' }) -Keyword $script:Keywords | Should -Be $Expected
    }
}

Describe 'ConvertTo-PolicyDefinitionIssue' {
    BeforeAll {
        $policy = { param($Name, $Id) [pscustomobject]@{ Name = $Name; Policy = $Id; Class = 'Both'; File = 'sample.admx' } }
        $script:Body = ConvertTo-PolicyDefinitionIssue -PinnedName 'Sample 1' -Keyword $script:Keywords -Release @{ Name = 'Sample 2'; Type = 'CabOfZip'; Url = 'https://example.invalid/2.cab'; Version = '2.0.0.0' } -NewPolicy @(
            & $policy 'Turn off Copilot' 'CopilotOff'
            & $policy 'Turn off Copilot' 'CopilotOff_recommended'
            & $policy 'Configure SmartScreen' 'SmartScreen'
            & $policy 'Set the proxy for @someone, see #12 <b>now</b>' 'Proxy'
        ) -LostEntry @([pscustomobject]@{ Configuration = 'Computer'; Key = 'Software\Policies\Sample'; ValueName = 'Gone'; Action = 'DWORD:1' })
    }

    It 'sorts new policies into Quiet, Protection and the rest' {
        $script:Body | Should -Match '(?s)## Likely Quiet candidates \(1\).*Turn off Copilot.*## Likely Protection candidates \(1\).*Configure SmartScreen.*## Other new policies \(1\).*Set the proxy'
    }

    It 'lists a policy that Edge defines twice once' {
        ([regex]::Matches($script:Body, 'Turn off Copilot')).Count | Should -Be 1
    }

    It 'keeps names from Microsoft''s files from becoming mentions, issue links or markup' {
        $script:Body | Should -Not -Match '@someone'
        $script:Body | Should -Not -Match '#12'
        $script:Body | Should -Not -Match '<b>'
    }

    It 'lists Overlay entries the new definitions dropped' {
        $script:Body | Should -Match 'no longer define'
        $script:Body | Should -Match 'Software\\Policies\\Sample!Gone'
    }

    It 'says how to adopt the new definitions' {
        $script:Body | Should -Match "Url = 'https://example.invalid/2.cab'"
        $script:Body | Should -Match "Version = '2.0.0.0'"
    }

    It 'stays within the size GitHub accepts however many policies are new' {
        $many = 1..5000 | ForEach-Object {
            $name = "$(@('Copilot', 'SmartScreen', 'Proxy')[$_ % 3]) policy with a long display name that goes on for a while, number $_"
            [pscustomobject]@{ Name = $name; Policy = "PolicyWithALongIdentifierToo$_"; Class = 'Machine'; File = 'sample.admx' }
        }
        $body = ConvertTo-PolicyDefinitionIssue -PinnedName 'Sample 1' -Keyword $script:Keywords -Release @{ Name = 'Sample 2' } -NewPolicy $many
        $body.Length | Should -BeLessThan 65536
        ([regex]::Matches($body, 'and \d+ more')).Count | Should -Be 3
    }
}
