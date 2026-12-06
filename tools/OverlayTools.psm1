# Reads the Overlay's LGPO text files and checks them against Microsoft's policy definitions (ADMX/ADML).
# Nothing here changes the Overlay.

Set-StrictMode -Version 2

function Read-OverlayFile {
    <#
    .SYNOPSIS
        Returns the entries of an LGPO text file: Configuration, Key, Value (the value's name) and Action.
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
            Value         = $lines[$i + 2]
            Action        = $lines[$i + 3]
        }
    }
}

function Get-DefinedValue {
    # The value inside an ADMX <enabledValue>, <trueValue>, <item><value> and the like, as text.
    param($Node)
    if (-not $Node) { return $null }
    foreach ($child in $Node.ChildNodes) {
        if ($child.LocalName -eq 'decimal' -or $child.LocalName -eq 'longDecimal') { return $child.GetAttribute('value') }
        if ($child.LocalName -eq 'string') { return $child.InnerText }
    }
    return $null
}

function Read-PolicyDefinition {
    <#
    .SYNOPSIS
        Indexes every registry value that the .admx files in a folder define, with names from en-US .adml files.

    .OUTPUTS
        A hashtable. Keys are "<registry key>!<value name>" in lower case, or "<registry key>!*" for list
        policies that accept any value name. Each holds an array of definitions.
    #>
    param([Parameter(Mandatory = $true)][string]$Path)

    $index = @{}
    $add = {
        param($Key, $ValueName, $Definition)
        $id = ('{0}!{1}' -f $Key, $ValueName).ToLowerInvariant()
        if (-not $index.ContainsKey($id)) { $index[$id] = @() }
        $index[$id] += [pscustomobject]$Definition
    }

    $admxFiles = @(Get-ChildItem -LiteralPath $Path -Filter '*.admx' -File | Sort-Object Name)
    if (-not $admxFiles) { throw "No .admx files in $Path." }

    foreach ($file in $admxFiles) {
        $strings = @{}
        # Labels of the controls in each policy's dialog: "<presentation id>/<refId>" -> text.
        $labels = @{}
        $adml = Join-Path (Join-Path $Path 'en-US') ([System.IO.Path]::ChangeExtension($file.Name, '.adml'))
        if (Test-Path -LiteralPath $adml) {
            $admlXml = New-Object System.Xml.XmlDocument
            $admlXml.Load($adml)
            foreach ($string in $admlXml.GetElementsByTagName('string')) {
                $strings[$string.GetAttribute('id')] = ($string.InnerText -replace '\s+', ' ').Trim()
            }
            foreach ($presentation in $admlXml.GetElementsByTagName('presentation')) {
                foreach ($control in ($presentation.ChildNodes | Where-Object { $_.NodeType -eq 'Element' -and $_.GetAttribute('refId') })) {
                    $label = ($control.InnerText -replace '\s+', ' ').Trim().TrimEnd('.', ':')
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
        $admx.Load($file.FullName)
        foreach ($policy in $admx.GetElementsByTagName('policy')) {
            $common = @{
                File    = $file.Name
                Policy  = $policy.GetAttribute('name')
                Name    = (& $resolve $policy.GetAttribute('displayName'))
                Class   = $policy.GetAttribute('class')
                Element = $null
                AnyName = $false
                Kind    = 'Policy'
                States  = @{}
            }
            $policyKey = $policy.GetAttribute('key')
            $presentationId = $policy.GetAttribute('presentation') -replace '^\$\(presentation\.(.+)\)$', '$1'

            if ($policy.GetAttribute('valueName')) {
                $definition = $common.Clone()
                $definition.States = @{}
                $enabled = Get-DefinedValue ($policy.ChildNodes | Where-Object { $_.LocalName -eq 'enabledValue' })
                $disabled = Get-DefinedValue ($policy.ChildNodes | Where-Object { $_.LocalName -eq 'disabledValue' })
                # With no explicit values, Enabled writes 1.
                if ($null -eq $enabled) { $enabled = '1' }
                $definition.States[$enabled] = 'Enabled'
                if ($null -ne $disabled) { $definition.States[$disabled] = 'Disabled' }
                & $add $policyKey $policy.GetAttribute('valueName') $definition
            }

            foreach ($listName in 'enabledList', 'disabledList') {
                foreach ($list in ($policy.ChildNodes | Where-Object { $_.LocalName -eq $listName })) {
                    foreach ($item in ($list.ChildNodes | Where-Object { $_.LocalName -eq 'item' })) {
                        $definition = $common.Clone()
                        $definition.Kind = 'ListItem'
                        $definition.States = @{}
                        $value = Get-DefinedValue ($item.ChildNodes | Where-Object { $_.LocalName -eq 'value' })
                        if ($null -ne $value) { $definition.States[$value] = $(if ($listName -eq 'enabledList') { 'Enabled' } else { 'Disabled' }) }
                        $itemKey = $(if ($item.GetAttribute('key')) { $item.GetAttribute('key') } else { $policyKey })
                        & $add $itemKey $item.GetAttribute('valueName') $definition
                    }
                }
            }

            foreach ($elements in ($policy.ChildNodes | Where-Object { $_.LocalName -eq 'elements' })) {
                foreach ($element in ($elements.ChildNodes | Where-Object { $_.NodeType -eq 'Element' })) {
                    $definition = $common.Clone()
                    $definition.Kind = 'Element'
                    $definition.Element = $element.GetAttribute('id')
                    $labelId = '{0}/{1}' -f $presentationId, $definition.Element
                    if ($labels.ContainsKey($labelId)) { $definition.Element = $labels[$labelId] }
                    $definition.AnyName = ($element.LocalName -eq 'list')
                    $definition.States = @{}
                    $elementKey = $(if ($element.GetAttribute('key')) { $element.GetAttribute('key') } else { $policyKey })

                    switch ($element.LocalName) {
                        'list' {
                            # A list writes one value per row, under names the administrator supplies.
                            & $add $elementKey '*' $definition
                        }
                        'boolean' {
                            $true_ = Get-DefinedValue ($element.ChildNodes | Where-Object { $_.LocalName -eq 'trueValue' })
                            $false_ = Get-DefinedValue ($element.ChildNodes | Where-Object { $_.LocalName -eq 'falseValue' })
                            $definition.States[$(if ($null -ne $true_) { $true_ } else { '1' })] = 'On'
                            $definition.States[$(if ($null -ne $false_) { $false_ } else { '0' })] = 'Off'
                        }
                        'enum' {
                            foreach ($item in ($element.ChildNodes | Where-Object { $_.LocalName -eq 'item' })) {
                                $value = Get-DefinedValue ($item.ChildNodes | Where-Object { $_.LocalName -eq 'value' })
                                if ($null -ne $value) { $definition.States[$value] = (& $resolve $item.GetAttribute('displayName')) }
                            }
                        }
                    }
                    if ($element.LocalName -ne 'list' -and $element.GetAttribute('valueName')) {
                        & $add $elementKey $element.GetAttribute('valueName') $definition
                    }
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

    .OUTPUTS
        One object per entry: the entry's fields plus Known, Problem, PolicyName, Setting and Source.
    #>
    param(
        [Parameter(Mandatory = $true)][object[]]$Entry,
        [Parameter(Mandatory = $true)][hashtable]$Definition,
        # Values that are deliberately in the Overlay but are not ADMX policies: hashtables with Key, Value, Name, Reason.
        [hashtable[]]$Exception = @()
    )

    foreach ($e in $Entry) {
        $result = [ordered]@{
            Configuration = $e.Configuration; Key = $e.Key; Value = $e.Value; Action = $e.Action
            Known = $false; Problem = $null; PolicyName = $null; Setting = $null; Source = $null
        }
        $type, $data = $e.Action -split ':', 2
        $wantedClass = $(if ($e.Configuration -eq 'Computer') { 'Machine' } else { 'User' })

        $accepted = @($Exception | Where-Object { $_.Key -eq $e.Key -and $_.Value -eq $e.Value }) | Select-Object -First 1
        $exact = @($Definition[('{0}!{1}' -f $e.Key, $e.Value).ToLowerInvariant()])
        $list = @($Definition[('{0}!*' -f $e.Key).ToLowerInvariant()])
        $candidates = @(@($exact) + @($list) | Where-Object { $_ })

        if ($accepted) {
            $result.Known = $true
            $result.PolicyName = $accepted.Name
            $result.Setting = $data
            $result.Source = "Not an ADMX policy: $($accepted.Reason)"
        }
        elseif (-not $candidates) {
            $result.Problem = 'No policy definition sets this registry value.'
        }
        else {
            $sameClass = @($candidates | Where-Object { $_.Class -eq $wantedClass -or $_.Class -eq 'Both' })
            # A definition that lists its values only matches when this entry's value is one of them.
            $match = $sameClass | Where-Object { $_.States.Count -eq 0 -or $_.States.ContainsKey("$data") } | Select-Object -First 1
            if (-not $sameClass) {
                $result.Problem = "The policy '$($candidates[0].Name)' is $($candidates[0].Class)-only, but this entry is under $($e.Configuration)."
            }
            elseif (-not $match) {
                $allowed = @($sameClass | ForEach-Object { $_.States.Keys }) | Sort-Object -Unique
                $result.Problem = "The policy '$($sameClass[0].Name)' does not define the value '$data' (defined: $($allowed -join ', '))."
            }
            else {
                $result.Known = $true
                $result.PolicyName = $match.Name
                $result.Source = $match.File
                $state = $(if ($match.States.ContainsKey("$data")) { $match.States["$data"] } else { $data })
                $result.Setting = $(
                    if ($match.AnyName) { "$($e.Value) = $data" }
                    elseif ($match.Kind -eq 'Element') { "$($match.Element): $state" }
                    else { $state }
                )
            }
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
        'Generated from `Overlay/Machine.txt` and `Overlay/User.txt` by `tools/Test-Overlay.ps1`. Do not edit by hand.'
        ''
    )
    if ($DefinitionDescription) { $lines += @("Policy names come from $DefinitionDescription.", '') }
    foreach ($group in ($Result | Group-Object Configuration | Sort-Object Name)) {
        $lines += @("## $($group.Name) policy", '', '| Policy | Setting | Registry value |', '| --- | --- | --- |')
        foreach ($r in $group.Group) {
            $name = $(if ($r.Known) { $r.PolicyName } else { "**UNKNOWN**: $($r.Problem)" })
            $registry = '`{0}!{1}` = `{2}`' -f $r.Key, $r.Value, $r.Action
            $lines += '| {0} | {1} | {2} |' -f (& $escape $name), (& $escape $r.Setting), (& $escape $registry)
        }
        $lines += ''
    }
    $lines -join "`n"
}

Export-ModuleMember -Function Read-OverlayFile, Read-PolicyDefinition, Test-OverlayEntry, ConvertTo-OverlayReport
