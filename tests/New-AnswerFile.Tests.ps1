BeforeAll {
    $script:Root = Split-Path $PSScriptRoot -Parent
    $script:Script = Join-Path $script:Root 'New-AnswerFile.ps1'
    $script:Template = Join-Path $script:Root 'AnswerFile/autounattend.template.xml'

    function Get-AnswerFileXml {
        param([string]$Path)
        $xml = New-Object System.Xml.XmlDocument
        $xml.Load($Path)
        $ns = New-Object System.Xml.XmlNamespaceManager $xml.NameTable
        $ns.AddNamespace('u', 'urn:schemas-microsoft-com:unattend')
        [pscustomobject]@{ Xml = $xml; Ns = $ns }
    }
}

Describe 'The answer file template' {
    BeforeAll { $script:T = Get-AnswerFileXml -Path $script:Template }

    It 'leaves the disk selection screen interactive' {
        $script:T.Xml.SelectNodes('//u:DiskConfiguration', $script:T.Ns).Count | Should -Be 0
        $script:T.Xml.SelectNodes('//u:ImageInstall', $script:T.Ns).Count | Should -Be 0
    }

    It 'holds no password' {
        $script:T.Xml.SelectNodes('//u:Password/u:Value', $script:T.Ns) | ForEach-Object { $_.InnerText | Should -BeNullOrEmpty }
    }

    It 'creates one local administrator and logs it on once' {
        $script:T.Xml.SelectNodes('//u:LocalAccount', $script:T.Ns).Count | Should -Be 1
        $script:T.Xml.SelectSingleNode('//u:LocalAccount/u:Group', $script:T.Ns).InnerText | Should -Be 'Administrators'
        $script:T.Xml.SelectSingleNode('//u:AutoLogon/u:LogonCount', $script:T.Ns).InnerText | Should -Be '1'
    }

    It 'uses US English language and keyboard' {
        $script:T.Xml.SelectSingleNode('//u:InputLocale', $script:T.Ns).InnerText | Should -Be '0409:00000409'
        $script:T.Xml.SelectSingleNode('//u:UserLocale', $script:T.Ns).InnerText | Should -Be 'en-US'
    }

    It 'runs FirstLogon.ps1 from the install media at first logon' {
        $script:T.Xml.OuterXml | Should -Match 'customize-windows\\FirstLogon\.ps1'
    }

    It 'adds no registry settings or app removal of its own: that is the Overlay''s job' {
        $script:T.Xml.OuterXml | Should -Not -Match 'reg(\.exe)? add|Remove-AppxProvisionedPackage|\.reg"'
    }
}

Describe 'New-AnswerFile.ps1' {
    BeforeAll {
        # Runs the script with valid values, changed by whatever the test passes in.
        function Invoke-NewAnswerFile {
            param([hashtable]$With = @{})
            $arguments = @{ ComputerName = 'TEST-PC'; AccountName = 'tester'; TimeZone = 'UTC'; OutFile = $script:Out }
            foreach ($key in $With.Keys) { $arguments[$key] = $With[$key] }
            & $script:Script @arguments
        }
    }

    BeforeEach {
        $script:Out = Join-Path $TestDrive 'autounattend.xml'
        Remove-Item -LiteralPath $script:Out -ErrorAction SilentlyContinue
    }

    It 'fills in the computer name, account name and time zone' {
        Invoke-NewAnswerFile -With @{ TimeZone = 'Central Europe Standard Time' }
        $a = Get-AnswerFileXml -Path $script:Out
        $a.Xml.SelectSingleNode('//u:ComputerName', $a.Ns).InnerText | Should -Be 'TEST-PC'
        $a.Xml.SelectSingleNode('//u:TimeZone', $a.Ns).InnerText | Should -Be 'Central Europe Standard Time'
        $a.Xml.SelectSingleNode('//u:LocalAccount/u:Name', $a.Ns).InnerText | Should -Be 'tester'
        $a.Xml.SelectSingleNode('//u:AutoLogon/u:Username', $a.Ns).InnerText | Should -Be 'tester'
    }

    It 'changes nothing else in the template' {
        Invoke-NewAnswerFile -With @{ ComputerName = 'CW-COMPUTERNAME'; AccountName = 'CW-ACCOUNT' }
        [System.IO.File]::ReadAllText($script:Out) | Should -BeExactly ([System.IO.File]::ReadAllText($script:Template))
    }

    It 'reads values from a machine file, and parameters win over it' {
        $machine = Join-Path $TestDrive 'machine.psd1'
        Set-Content -LiteralPath $machine -Value "@{ ComputerName = 'FILE-PC'; AccountName = 'fileuser'; TimeZone = 'UTC' }"
        $arguments = @{ MachineFile = $machine; ComputerName = 'PARAM-PC'; OutFile = $script:Out }
        & $script:Script @arguments
        $a = Get-AnswerFileXml -Path $script:Out
        $a.Xml.SelectSingleNode('//u:ComputerName', $a.Ns).InnerText | Should -Be 'PARAM-PC'
        $a.Xml.SelectSingleNode('//u:LocalAccount/u:Name', $a.Ns).InnerText | Should -Be 'fileuser'
    }

    It 'reads the committed example machine file' {
        & $script:Script -MachineFile (Join-Path $script:Root 'machine.example.psd1') -OutFile $script:Out
        (Get-AnswerFileXml -Path $script:Out).Xml | Should -Not -BeNullOrEmpty
    }

    It 'escapes characters that are special in XML' {
        Invoke-NewAnswerFile -With @{ AccountName = "o'brien & co" }
        $a = Get-AnswerFileXml -Path $script:Out
        $a.Xml.SelectSingleNode('//u:LocalAccount/u:Name', $a.Ns).InnerText | Should -Be "o'brien & co"
    }

    It 'rejects computer name <_> and writes nothing' -ForEach 'THIS-NAME-IS-TOO-LONG', '-LEADING', 'has space', '12345' {
        { Invoke-NewAnswerFile -With @{ ComputerName = $_ } } | Should -Throw '*ComputerName*'
        Test-Path $script:Out | Should -BeFalse
    }

    It 'rejects account name <_>' -ForEach 'Administrator', 'bad/name', 'name.', 'an-account-name-over-twenty' {
        { Invoke-NewAnswerFile -With @{ AccountName = $_ } } | Should -Throw '*AccountName*'
    }

    It 'rejects time zone <_>' -ForEach '</TimeZone>', 'Nonsense Standard Time', 'Europe/Berlin' {
        { Invoke-NewAnswerFile -With @{ TimeZone = $_ } } | Should -Throw '*TimeZone*'
    }

    It 'rejects an account name equal to the computer name' {
        { Invoke-NewAnswerFile -With @{ AccountName = 'test-pc' } } | Should -Throw '*both*'
    }

    It 'writes a relative output path under the current location' {
        Push-Location $TestDrive
        try { Invoke-NewAnswerFile -With @{ OutFile = 'relative.xml' } } finally { Pop-Location }
        Test-Path (Join-Path $TestDrive 'relative.xml') | Should -BeTrue
    }

    It 'stops on a mistake in the machine file''s Office block, before any media is built' {
        $machine = Join-Path $TestDrive 'machine.psd1'
        Set-Content -LiteralPath $machine -Value "@{ Office = @{ Apps = 'Clippy' } }"
        { Invoke-NewAnswerFile -With @{ MachineFile = $machine } } | Should -Throw "*'Clippy'*"
        Test-Path $script:Out | Should -BeFalse
    }

    It 'fails when the template no longer has the expected placeholders' {
        $broken = Join-Path $TestDrive 'template.xml'
        Set-Content -LiteralPath $broken -Value '<unattend><ComputerName>SOMETHING-ELSE</ComputerName></unattend>'
        { Invoke-NewAnswerFile -With @{ TemplatePath = $broken } } | Should -Throw '*Expected*'
    }
}
