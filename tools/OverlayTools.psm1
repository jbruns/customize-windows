# Reads the Overlay's LGPO text files and checks them against Microsoft's policy definitions (ADMX/ADML).
# Nothing here changes the Overlay.

Set-StrictMode -Version 2

function Read-OverlayFile {
    <#
    .SYNOPSIS
        Returns the entries of an LGPO text file: Configuration, Key, ValueName and Action, plus the
        name of the file they came from.
    #>
    param([Parameter(Mandatory = $true)][string]$Path)

    $file = [System.IO.Path]::GetFileName($Path)

    $lines = @(Get-Content -LiteralPath $Path | Where-Object { $_.Trim() -and -not $_.StartsWith(';') })
    if ($lines.Count % 4 -ne 0) {
        throw "$Path has $($lines.Count) non-comment lines; entries must be four lines each."
    }
    for ($i = 0; $i -lt $lines.Count; $i += 4) {
        [pscustomobject]@{
            Configuration = $lines[$i]
            Key           = $lines[$i + 1]
            ValueName     = $lines[$i + 2]
            Action        = $lines[$i + 3]
            File          = $file
        }
    }
}

function Get-RegistryValueId {
    # The registry is case-insensitive, so the index is too.
    param([string]$Key, [string]$ValueName)
    ('{0}!{1}' -f $Key, $ValueName).ToLowerInvariant()
}

function Get-ChildElement {
    param($Node, [string]$Name)
    if (-not $Node) { return @() }
    @($Node.ChildNodes | Where-Object { $_.NodeType -eq 'Element' -and (-not $Name -or $_.LocalName -eq $Name) })
}

function Get-DefinedValue {
    # The value inside an ADMX <enabledValue>, <trueValue>, <item><value> and the like: its text and
    # registry type. Nothing for <delete/> (the state removes the value) or a missing node.
    param($Node)
    foreach ($child in (Get-ChildElement $Node)) {
        switch ($child.LocalName) {
            'decimal' { return @{ Data = $child.GetAttribute('value'); Type = 'DWORD' } }
            'longDecimal' { return @{ Data = $child.GetAttribute('value'); Type = 'QWORD' } }
            'string' { return @{ Data = $child.InnerText; Type = 'SZ' } }
        }
    }
    return $null
}

function Read-PolicyDefinition {
    <#
    .SYNOPSIS
        Indexes every registry value that the .admx files in a folder define, with names from en-US .adml files.

    .OUTPUTS
        A hashtable. Keys are "<registry key>!<value name>" in lower case, or "<registry key>!*" for list
        policies, which write value names the administrator supplies. Each holds an array of definitions.
    #>
    param([Parameter(Mandatory = $true)][string]$Path)

    $index = @{}
    $add = {
        param($Key, $ValueName, $Definition)
        $id = Get-RegistryValueId $Key $ValueName
        if (-not $index.ContainsKey($id)) { $index[$id] = @() }
        $index[$id] += [pscustomobject]$Definition
    }
    $addState = {
        param($Definition, $Defined, $Name)
        if ($Defined -and -not $Definition.States.ContainsKey($Defined.Data)) {
            $Definition.States[$Defined.Data] = $Name
            $Definition.Types[$Defined.Type] = $true
        }
    }

    # Ordinal order, so the same files give the same result on every platform.
    $admxPaths = [string[]]@(Get-ChildItem -LiteralPath $Path -Filter '*.admx' -File | ForEach-Object { $_.FullName })
    if (-not $admxPaths) { throw "No .admx files in $Path." }
    [array]::Sort($admxPaths, [System.StringComparer]::OrdinalIgnoreCase)

    foreach ($admxPath in $admxPaths) {
        $fileName = [System.IO.Path]::GetFileName($admxPath)
        $strings = @{}
        # Labels of the controls in each policy's dialog: "<presentation id>/<refId>" -> text.
        $labels = @{}
        $adml = Join-Path (Join-Path $Path 'en-US') ([System.IO.Path]::ChangeExtension($fileName, '.adml'))
        if (Test-Path -LiteralPath $adml) {
            $admlXml = New-Object System.Xml.XmlDocument
            $admlXml.Load($adml)
            foreach ($string in $admlXml.GetElementsByTagName('string')) {
                $strings[$string.GetAttribute('id')] = ($string.InnerText -replace '\s+', ' ').Trim()
            }
            foreach ($presentation in $admlXml.GetElementsByTagName('presentation')) {
                foreach ($control in (Get-ChildElement $presentation | Where-Object { $_.GetAttribute('refId') })) {
                    # Some labels end in footnote asterisks.
                    $label = ($control.InnerText -replace '\s+', ' ').Trim().TrimEnd('.', ':', '*', ' ')
                    if ($label) { $labels[('{0}/{1}' -f $presentation.GetAttribute('id'), $control.GetAttribute('refId'))] = $label }
                }
            }
        }
        $resolve = {
            param($Text)
            if ($Text -match '^\$\(string\.(.+)\)$' -and $strings.ContainsKey($Matches[1])) { return $strings[$Matches[1]] }
            return $Text
        }

        $admx = New-Object System.Xml.XmlDocument
        $admx.Load($admxPath)
        foreach ($policy in $admx.GetElementsByTagName('policy')) {
            $policyKey = $policy.GetAttribute('key')
            $presentationId = $policy.GetAttribute('presentation') -replace '^\$\(presentation\.(.+)\)$', '$1'
            $new = {
                param($Kind)
                @{
                    File = $fileName; Policy = $policy.GetAttribute('name'); Name = (& $resolve $policy.GetAttribute('displayName'))
                    Class = $policy.GetAttribute('class'); Kind = $Kind; Element = $null
                    # States: data -> what it means. Empty when any data is allowed. Types: registry types written.
                    States = @{}; Types = @{}; Min = $null; Max = $null
                }
            }

            if ($policy.GetAttribute('valueName')) {
                $definition = & $new 'Policy'
                $enabledNode = Get-ChildElement $policy 'enabledValue' | Select-Object -First 1
                if ($enabledNode) { & $addState $definition (Get-DefinedValue $enabledNode) 'Enabled' }
                else { & $addState $definition @{ Data = '1'; Type = 'DWORD' } 'Enabled' }   # the default when none is given
                & $addState $definition (Get-DefinedValue (Get-ChildElement $policy 'disabledValue' | Select-Object -First 1)) 'Disabled'
                & $add $policyKey $policy.GetAttribute('valueName') $definition
            }

            foreach ($listName in 'enabledList', 'disabledList') {
                foreach ($list in (Get-ChildElement $policy $listName)) {
                    foreach ($item in (Get-ChildElement $list 'item')) {
                        $definition = & $new 'Policy'
                        & $addState $definition (Get-DefinedValue (Get-ChildElement $item 'value' | Select-Object -First 1)) ($listName -replace 'List$', '' -replace '^e', 'E' -replace '^d', 'D')
                        $itemKey = $(if ($item.GetAttribute('key')) { $item.GetAttribute('key') } else { $policyKey })
                        & $add $itemKey $item.GetAttribute('valueName') $definition
                    }
                }
            }

            foreach ($elements in (Get-ChildElement $policy 'elements')) {
                foreach ($element in (Get-ChildElement $elements)) {
                    $definition = & $new 'Element'
                    $definition.Element = $element.GetAttribute('id')
                    $labelId = '{0}/{1}' -f $presentationId, $definition.Element
                    if ($labels.ContainsKey($labelId)) { $definition.Element = $labels[$labelId] }
                    $elementKey = $(if ($element.GetAttribute('key')) { $element.GetAttribute('key') } else { $policyKey })
                    $valueName = $element.GetAttribute('valueName')

                    switch ($element.LocalName) {
                        'list' {
                            # A list writes one value per row, under names the administrator supplies.
                            $definition.Kind = 'List'
                            $valueName = '*'
                        }
                        'boolean' {
                            $on = Get-DefinedValue (Get-ChildElement $element 'trueValue' | Select-Object -First 1)
                            $off = Get-DefinedValue (Get-ChildElement $element 'falseValue' | Select-Object -First 1)
                            & $addState $definition $(if ($on) { $on } else { @{ Data = '1'; Type = 'DWORD' } }) 'On'
                            & $addState $definition $(if ($off) { $off } else { @{ Data = '0'; Type = 'DWORD' } }) 'Off'
                        }
                        'enum' {
                            foreach ($item in (Get-ChildElement $element 'item')) {
                                & $addState $definition (Get-DefinedValue (Get-ChildElement $item 'value' | Select-Object -First 1)) (& $resolve $item.GetAttribute('displayName'))
                            }
                        }
                        'decimal' {
                            $definition.Types['DWORD'] = $true
                            if ($element.GetAttribute('minValue')) { $definition.Min = [long]$element.GetAttribute('minValue') }
                            if ($element.GetAttribute('maxValue')) { $definition.Max = [long]$element.GetAttribute('maxValue') }
                        }
                        'longDecimal' { $definition.Types['QWORD'] = $true }
                        'text' { $definition.Types['SZ'] = $true; $definition.Types['EXSZ'] = $true }
                        'multiText' { $definition.Types['MULTISZ'] = $true }
                    }
                    if ($valueName) { & $add $elementKey $valueName $definition }
                }
            }
        }
    }
    return $index
}

function Test-OverlayEntry {
    <#
    .SYNOPSIS
        Matches Overlay entries to policy definitions.

    .DESCRIPTION
        An entry is recognised when a policy definition sets that registry value, for that one of
        Computer and User, with that registry type, and (where the policy lists its values) that value.

    .OUTPUTS
        One object per entry: the entry's fields plus Known, Problem, PolicyName, Setting and Note.
    #>
    param(
        [Parameter(Mandatory = $true)][object[]]$Entry,
        [Parameter(Mandatory = $true)][hashtable]$Definition,
        # Values that are deliberately in the Overlay but are not template policies: Configuration, Key, ValueName, Name, Reason.
        [hashtable[]]$Exception = @(),
        # Value names and data allowed under a list policy's key, for lists whose rows Microsoft documents
        # elsewhere: Key, Names (name -> description) and Data (data -> meaning).
        [hashtable[]]$KnownList = @()
    )

    foreach ($item in $Entry) {
        $result = [ordered]@{
            Configuration = $item.Configuration; Key = $item.Key; ValueName = $item.ValueName; Action = $item.Action
            File = $(if ($item.PSObject.Properties['File']) { $item.File })
            Known = $false; Problem = $null; PolicyName = $null; Setting = $null; Note = $null
        }
        $type, $data = $item.Action -split ':', 2
        $data = "$data"
        $shownData = $(if ($type -eq 'MULTISZ') { $data -replace '\\0', ', ' } else { $data })
        $wantedClass = $(if ($item.Configuration -eq 'Computer') { 'Machine' } else { 'User' })

        $accepted = @($Exception | Where-Object { $_.Configuration -eq $item.Configuration -and $_.Key -eq $item.Key -and $_.ValueName -eq $item.ValueName }) | Select-Object -First 1
        # A value a policy names outright is judged by that policy; a list only vouches for names nothing else defines.
        $candidates = @($Definition[(Get-RegistryValueId $item.Key $item.ValueName)] | Where-Object { $_ })
        if (-not $candidates) { $candidates = @($Definition[(Get-RegistryValueId $item.Key '*')] | Where-Object { $_ }) }
        $sameClass = @($candidates | Where-Object { $_.Class -eq $wantedClass -or $_.Class -eq 'Both' })
        $sameType = @($sameClass | Where-Object { $_.Types.Count -eq 0 -or $_.Types.ContainsKey($type) })
        $fits = @($sameType | Where-Object {
                ($_.States.Count -eq 0 -or $_.States.ContainsKey($data)) -and
                ($null -eq $_.Min -or ($data -match '^\d+$' -and [long]$data -ge $_.Min)) -and
                ($null -eq $_.Max -or ($data -match '^\d+$' -and [long]$data -le $_.Max))
            })
        # A dialog control says more than the policy's bare on/off.
        $match = @(@($fits | Where-Object { $_.Kind -ne 'Policy' }) + @($fits | Where-Object { $_.Kind -eq 'Policy' })) | Select-Object -First 1

        if ($accepted) {
            $result.Known = $true
            $result.PolicyName = $accepted.Name
            $result.Setting = $shownData
            $result.Note = "Not a template policy: $($accepted.Reason)"
        }
        elseif (-not $candidates) {
            $result.Problem = 'No policy definition sets this registry value.'
        }
        elseif (-not $sameClass) {
            $result.Problem = "The policy '$($candidates[0].Name)' is $($candidates[0].Class)-only, but this entry is under $($item.Configuration)."
        }
        elseif ($type -in 'DELETE', 'DELETEALLVALUES', 'CLEAR') {
            $result.Known = $true
            $result.PolicyName = $sameClass[0].Name
            $result.Setting = 'Not configured (value removed)'
        }
        elseif (-not $sameType) {
            $wanted = @($sameClass | ForEach-Object { $_.Types.Keys }) | Sort-Object -Unique
            $result.Problem = "The policy '$($sameClass[0].Name)' writes $($wanted -join ' or '), not $type."
        }
        elseif (-not $match) {
            $allowed = @($sameType | ForEach-Object { $_.States.Keys }) | Sort-Object -Unique
            $range = $sameType | Where-Object { $null -ne $_.Min -or $null -ne $_.Max } | Select-Object -First 1
            $defined = $(if ($allowed) { $allowed -join ', ' } elseif ($range) { "$($range.Min) to $($range.Max)" })
            $result.Problem = "The policy '$($sameType[0].Name)' does not define the value '$data' (defined: $defined)."
        }
        elseif ($match.Kind -eq 'List') {
            $known = @($KnownList | Where-Object { $_.Key -eq $item.Key }) | Select-Object -First 1
            if (-not $known) {
                $result.Known = $true
                $result.PolicyName = $match.Name
                $result.Setting = "$($item.ValueName) = $shownData"
            }
            elseif (-not $known.Names.ContainsKey($item.ValueName)) {
                $result.Problem = "'$($item.ValueName)' is not a known row of the policy '$($match.Name)'."
            }
            elseif (-not $known.Data.ContainsKey($data)) {
                $result.Problem = "The policy '$($match.Name)' does not define the value '$data' (defined: $(($known.Data.Keys | Sort-Object) -join ', '))."
            }
            else {
                $result.Known = $true
                $result.PolicyName = $match.Name
                $result.Setting = "$($known.Names[$item.ValueName]): $($known.Data[$data])"
            }
        }
        else {
            $result.Known = $true
            $result.PolicyName = $match.Name
            $state = $(if ($match.States.ContainsKey($data)) { $match.States[$data] } else { $shownData })
            $result.Setting = $(if ($match.Kind -eq 'Element') { "$($match.Element): $state" } else { $state })
        }
        [pscustomobject]$result
    }
}

function ConvertTo-OverlayReport {
    <#
    .SYNOPSIS
        Renders checked Overlay entries as Markdown: policy name, setting, and the registry value behind it.
    #>
    param(
        [Parameter(Mandatory = $true)][object[]]$Result,
        [string]$DefinitionDescription,
        # A heading per Overlay file name, for entries that apply to one Windows version only.
        [hashtable]$FileHeading = @{}
    )

    $escape = { param($Text) ("$Text" -replace '\|', '\|') }
    $lines = @(
        '# Overlay report'
        ''
        'What the Overlay sets, in the words of Microsoft''s and Mozilla''s policy definitions. Generated by `tools/Test-Overlay.ps1`; do not edit by hand.'
        ''
    )
    if ($DefinitionDescription) { $lines += @("Policy names come from $DefinitionDescription.", '') }
    # Sections in the order first met: Computer, User, then one per Windows version.
    $sections = [ordered]@{}
    foreach ($row in $Result) {
        $heading = $(if ($row.File -and $FileHeading.ContainsKey($row.File)) { $FileHeading[$row.File] } else { "$($row.Configuration) policy" })
        if (-not $sections.Contains($heading)) { $sections[$heading] = @() }
        $sections[$heading] += $row
    }
    foreach ($heading in $sections.Keys) {
        $lines += @("## $heading", '', '| Policy | Setting | Registry value |', '| --- | --- | --- |')
        foreach ($row in $sections[$heading]) {
            $name = $(if ($row.Known) { $row.PolicyName } else { "**UNKNOWN**: $($row.Problem)" })
            if ($row.Note) { $name = "$name ($($row.Note.TrimEnd('.')))" }
            $registry = '`{0}!{1}` = `{2}`' -f $row.Key, $row.ValueName, $row.Action
            $lines += '| {0} | {1} | {2} |' -f (& $escape $name), (& $escape $row.Setting), (& $escape $registry)
        }
        $lines += ''
    }
    $lines -join "`n"
}

function Select-EdgePolicyRelease {
    <#
    .SYNOPSIS
        From Microsoft's Edge release feed, the policy templates of the newest Stable major version, when
        that is newer than the pinned one. Nothing otherwise.
    #>
    param(
        # The parsed JSON of https://edgeupdates.microsoft.com/api/products?view=enterprise
        [Parameter(Mandatory = $true)][object[]]$Product,
        [Parameter(Mandatory = $true)][string]$PinnedVersion
    )

    $stableReleases = @($Product | Where-Object { $_.Product -eq 'Stable' } | ForEach-Object { $_.Releases })
    $policyReleases = @($Product | Where-Object { $_.Product -eq 'Policy' } | ForEach-Object { $_.Releases })
    $stable = @($stableReleases | ForEach-Object { [version]$_.ProductVersion } | Sort-Object -Descending) | Select-Object -First 1
    if (-not $stable -or $stable.Major -le ([version]$PinnedVersion).Major) { return }

    $templates = @($policyReleases |
            Where-Object { ([version]$_.ProductVersion).Major -eq $stable.Major -and [version]$_.ProductVersion -le $stable } |
            Sort-Object { [version]$_.ProductVersion } -Descending) | Select-Object -First 1
    if (-not $templates) { return }
    # Only a plain address on a Microsoft host is passed on; it ends up in an issue and in a download.
    $cab = @($templates.Artifacts | Where-Object { $_.Location -match '^https://[a-z0-9.-]+\.microsoft\.com/[A-Za-z0-9._/-]+\.cab$' }) | Select-Object -First 1
    if (-not $cab) { return }
    @{ Name = "Microsoft Edge $($stable.Major)"; Type = 'CabOfZip'; Url = $cab.Location; Version = "$([version]$templates.ProductVersion)" }
}

function Select-DownloadCenterId {
    <#
    .SYNOPSIS
        The Download Center ids mentioned in some pages that are higher (so newer) than the pinned one, highest first.
    #>
    param([string[]]$Html, [Parameter(Mandatory = $true)][int]$After)

    @($Html | ForEach-Object { [regex]::Matches("$_", 'details\.aspx\?id=(\d+)') } | ForEach-Object { [int]$_.Groups[1].Value } |
            Where-Object { $_ -gt $After } | Sort-Object -Unique -Descending)
}

function Read-DownloadCenterPage {
    <#
    .SYNOPSIS
        From a Download Center details page for Windows 11 administrative templates: the release name and
        the .msi address. Nothing for any other page.
    #>
    param([string]$Html, [Parameter(Mandatory = $true)][int]$Id)

    # The patterns admit only plain characters: both values end up in an issue, and the address in a download.
    if ("$Html" -notmatch '<title>\s*Download Administrative Templates \(\.admx\) for (Windows 11[A-Za-z0-9 .,()-]*?)\s+from Official Microsoft Download Center') { return }
    $release = $Matches[1]
    if ("$Html" -notmatch 'https://download\.microsoft\.com/[A-Za-z0-9 ._()%/-]+?\.msi') { return }
    @{ Name = $release; Type = 'Msi'; Url = ($Matches[0] -replace ' ', '%20'); DownloadId = $Id }
}

function Select-FirefoxTemplateRelease {
    <#
    .SYNOPSIS
        From GitHub's description of the latest release of Mozilla's policy templates, that release when it is
        newer than the pinned one. Nothing when it is not. Throws when it is not such a release.
    #>
    param([Parameter(Mandatory = $true)]$Release, [Parameter(Mandatory = $true)][string]$PinnedTag)

    # The patterns admit only plain characters: both values end up in an issue, and the address in a download.
    $tag = [string]$Release.tag_name
    $asset = @($Release.assets | Where-Object { $_.browser_download_url -match '^https://github\.com/mozilla/policy-templates/releases/download/[A-Za-z0-9._/-]+\.zip$' }) | Select-Object -First 1
    if ($tag -notmatch '^v\d+(\.\d+)+$' -or -not $asset) { throw "Mozilla's latest policy templates release does not name a version and a zip file." }
    if ([version]$tag.Substring(1) -le [version]$PinnedTag.Substring(1)) { return }
    @{ Name = "Mozilla Firefox $tag"; Type = 'Zip'; Url = $asset.browser_download_url; Tag = $tag }
}

function Read-OfficeTemplatePage {
    <#
    .SYNOPSIS
        From the Download Center page for Office's administrative templates: the release on it, when that
        is higher than the pinned one. Nothing when it is not. Throws when the page is not that page.
    #>
    param([string]$Html, [Parameter(Mandatory = $true)][int]$Id, [Parameter(Mandatory = $true)][string]$PinnedRelease)

    # The patterns admit only plain characters: both values end up in an issue, and the address in a download.
    $isPage = "$Html" -match '<title>\s*Download Administrative Template files \(ADMX/ADML\) for Microsoft Office\b'
    if (-not $isPage -or "$Html" -notmatch 'https://download\.microsoft\.com/[A-Za-z0-9._/-]+/admintemplates_x64_(\d+)_(\d+)_en-us\.exe') {
        throw "Download Center page $Id does not name Office's administrative templates."
    }
    $url = $Matches[0]
    $release = '{0}.{1}' -f $Matches[1], $Matches[2]
    if ([version]$release -le [version]$PinnedRelease) { return }
    @{ Name = "Office $release"; Type = 'SelfExtractor'; Url = $url; PageId = $Id; Release = $release }
}

function Compare-PolicyDefinition {
    <#
    .SYNOPSIS
        The policies that set registry values in -Difference that nothing in -Reference sets.

    .OUTPUTS
        One object per new policy: Policy, Name, Class, File and RegistryValues.
    #>
    param(
        [Parameter(Mandatory = $true)][hashtable]$Reference,
        [Parameter(Mandatory = $true)][hashtable]$Difference
    )

    $new = [ordered]@{}
    $ids = [string[]]@($Difference.Keys | Where-Object { -not $Reference.ContainsKey($_) })
    [array]::Sort($ids, [System.StringComparer]::Ordinal)
    foreach ($id in $ids) {
        foreach ($definition in $Difference[$id]) {
            $policyId = '{0}/{1}' -f $definition.File, $definition.Policy
            if (-not $new.Contains($policyId)) {
                $new[$policyId] = [pscustomobject]@{
                    Policy = $definition.Policy; Name = $definition.Name; Class = $definition.Class; File = $definition.File
                    RegistryValues = New-Object System.Collections.Generic.List[string]
                }
            }
            if (-not $new[$policyId].RegistryValues.Contains($id)) { $new[$policyId].RegistryValues.Add($id) }
        }
    }
    @($new.Values)
}

function Find-UndefinedOverlayEntry {
    <#
    .SYNOPSIS
        The Overlay entries that -Reference defines and -Difference does not: policies renamed or removed.
    #>
    param(
        [object[]]$Entry = @(),
        [Parameter(Mandatory = $true)][hashtable]$Reference,
        [Parameter(Mandatory = $true)][hashtable]$Difference
    )

    $defines = {
        param($Definition, $Item)
        $Definition.ContainsKey((Get-RegistryValueId $Item.Key $Item.ValueName)) -or $Definition.ContainsKey((Get-RegistryValueId $Item.Key '*'))
    }
    @($Entry | Where-Object { (& $defines $Reference $_) -and -not (& $defines $Difference $_) })
}

function Get-PolicyCandidate {
    <#
    .SYNOPSIS
        'Quiet', 'Protection' or nothing: a guess from keywords in a policy's display name. A prompt for the owner, not a decision.
    #>
    param([Parameter(Mandatory = $true)]$Policy, [Parameter(Mandatory = $true)][hashtable]$Keyword)

    foreach ($kind in 'Quiet', 'Protection') {
        foreach ($word in $Keyword[$kind]) {
            # Abbreviations must match exactly ("AI" is not in "availability"); other words match where a word starts.
            $found = $(if ($word -cmatch '^[A-Z]+$') { $Policy.Name -cmatch "(?<![A-Za-z-])$word(?![A-Za-z])" }
                else { $Policy.Name -match "(?<![A-Za-z-])$([regex]::Escape($word))" })
            if ($found) { return $kind }
        }
    }
}

function ConvertTo-PolicyDefinitionIssue {
    <#
    .SYNOPSIS
        The Markdown body of the issue that announces newly published policy definitions.
    #>
    param(
        [Parameter(Mandatory = $true)][hashtable]$Release,
        [Parameter(Mandatory = $true)][string]$PinnedName,
        [object[]]$NewPolicy = @(),
        # Overlay entries (Configuration, Key, ValueName, Action) that the new definitions no longer define.
        [object[]]$LostEntry = @(),
        [Parameter(Mandatory = $true)][hashtable]$Keyword,
        # GitHub rejects issue bodies above 65536 characters, so each of the three lists is cut off here.
        [int]$MaxPerList = 100
    )

    # Names come from Microsoft's files. Keep them from rendering as markup, mentions or issue links.
    $plain = {
        param($Text)
        ("$Text" -replace '\s+', ' ' -replace '[<>`\[\]|]', '' -replace '([@#])', ('$1' + [char]0x200B)).Trim()
    }
    $list = {
        param($Policies, $Limit)
        @($Policies | Select-Object -First $Limit | ForEach-Object { & $describe $_ })
        if (@($Policies).Count -gt $Limit) { "- ...and $(@($Policies).Count - $Limit) more." }
    }

    $describe = {
        param($Policy)
        $scope = switch ($Policy.Class) { 'Machine' { 'Computer' } 'User' { 'User' } default { 'Computer or User' } }
        '- **{0}** ({1}; `{2}` in `{3}`)' -f (& $plain $Policy.Name), $scope, (& $plain $Policy.Policy), (& $plain $Policy.File)
    }
    $byKind = @{ Quiet = @(); Protection = @(); Other = @() }
    # Edge defines each policy twice (mandatory and recommended); one line per name is enough.
    $seen = @{}
    foreach ($policy in $NewPolicy) {
        $nameId = '{0}/{1}' -f $policy.File, $policy.Name
        if ($seen.ContainsKey($nameId)) { continue }
        $seen[$nameId] = $true
        $kind = Get-PolicyCandidate -Policy $policy -Keyword $Keyword
        if (-not $kind) { $kind = 'Other' }
        $byKind[$kind] += $policy
    }

    $lines = @(
        "New policy definitions are out for **$(& $plain $Release.Name)**. The Overlay is currently checked against $PinnedName."
        ''
        "$($seen.Count) policies set registry values that $PinnedName did not define. The groups below are keyword guesses to prompt a decision, nothing more. This issue was opened by the watch workflow, which never changes the Overlay."
        ''
    )
    foreach ($kind in 'Quiet', 'Protection') {
        $lines += @("## Likely $kind candidates ($($byKind[$kind].Count))", '')
        if ($byKind[$kind]) { $lines += @(& $list $byKind[$kind] $MaxPerList) } else { $lines += 'None spotted.' }
        $lines += ''
    }
    $lines += @("## Other new policies ($($byKind.Other.Count))", '')
    if ($byKind.Other) { $lines += @(& $list $byKind.Other $MaxPerList) } else { $lines += 'None.' }
    $lines += ''
    if ($LostEntry) {
        $lines += @('## Overlay entries the new definitions no longer define', '', 'These may have been renamed or removed, and need a decision before the new definitions are adopted.', '')
        $lines += @($LostEntry | ForEach-Object { '- {0}: `{1}!{2}` = `{3}`' -f $_.Configuration, $_.Key, $_.ValueName, $_.Action })
        $lines += ''
    }
    $lines += @(
        '## To finish'
        ''
        '1. Decide which of these belong in the Overlay, and add them.'
        '2. In `tools/PolicyDefinitions.psd1`, point the source at the new definitions:'
        ''
        '   ```powershell'
    )
    $lines += @($Release.Keys | Sort-Object | ForEach-Object {
            $value = $(if ($Release[$_] -is [int]) { $Release[$_] } else { "'$("$($Release[$_])" -replace "'", "''" -replace '[`\r\n]', '')'" })
            "   $_ = $value"
        })
    $lines += @('   ```', '', '3. Refresh `docs/overlay-report.md` from the Validate run, and close this issue.')
    $lines -join "`n"
}

function Read-Overlay {
    <#
    .SYNOPSIS
        Every entry of every Overlay file in a folder: Machine.txt, User.txt, the per-Windows files, then any others by name.
    #>
    param([Parameter(Mandatory = $true)][string]$Path)

    $names = [string[]]@(Get-ChildItem -LiteralPath $Path -Filter '*.txt' -File | ForEach-Object { $_.Name })
    $first = @('Machine.txt', 'User.txt', 'Windows11.txt', 'Windows10.txt' | Where-Object { $names -contains $_ })
    $rest = [string[]]@($names | Where-Object { $first -notcontains $_ })
    [array]::Sort($rest, [System.StringComparer]::Ordinal)
    foreach ($name in @($first) + @($rest)) { Read-OverlayFile -Path (Join-Path $Path $name) }
}

Export-ModuleMember -Function Read-Overlay, Read-OverlayFile, Read-PolicyDefinition, Test-OverlayEntry, ConvertTo-OverlayReport,
    Select-EdgePolicyRelease, Select-DownloadCenterId, Read-DownloadCenterPage, Select-FirefoxTemplateRelease, Read-OfficeTemplatePage, Compare-PolicyDefinition, Find-UndefinedOverlayEntry, Get-PolicyCandidate, ConvertTo-PolicyDefinitionIssue
