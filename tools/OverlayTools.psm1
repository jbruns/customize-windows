# Reads the Overlay's LGPO text files and checks them against Microsoft's policy definitions (ADMX/ADML).
# Nothing here changes the Overlay.

Set-StrictMode -Version 2

function Read-OverlayFile {
    <#
    .SYNOPSIS
        Returns the entries of an LGPO text file: Configuration, Key, ValueName and Action.
    #>
    param([Parameter(Mandatory = $true)][string]$Path)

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
        [string]$DefinitionDescription
    )

    $escape = { param($Text) ("$Text" -replace '\|', '\|') }
    $lines = @(
        '# Overlay report'
        ''
        'What the Overlay sets, in the words of Microsoft''s policy definitions. Generated by `tools/Test-Overlay.ps1`; do not edit by hand.'
        ''
    )
    if ($DefinitionDescription) { $lines += @("Policy names come from $DefinitionDescription.", '') }
    foreach ($configuration in 'Computer', 'User') {
        $group = @($Result | Where-Object { $_.Configuration -eq $configuration })
        if (-not $group) { continue }
        $lines += @("## $configuration policy", '', '| Policy | Setting | Registry value |', '| --- | --- | --- |')
        foreach ($row in $group) {
            $name = $(if ($row.Known) { $row.PolicyName } else { "**UNKNOWN**: $($row.Problem)" })
            if ($row.Note) { $name = "$name ($($row.Note.TrimEnd('.')))" }
            $registry = '`{0}!{1}` = `{2}`' -f $row.Key, $row.ValueName, $row.Action
            $lines += '| {0} | {1} | {2} |' -f (& $escape $name), (& $escape $row.Setting), (& $escape $registry)
        }
        $lines += ''
    }
    $lines -join "`n"
}

Export-ModuleMember -Function Read-OverlayFile, Read-PolicyDefinition, Test-OverlayEntry, ConvertTo-OverlayReport
