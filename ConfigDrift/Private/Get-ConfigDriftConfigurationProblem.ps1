function Get-ConfigDriftConfigurationProblem {
    <#
    .SYNOPSIS
        Zoekt alle problemen in een ingelezen configuratie.

    .DESCRIPTION
        Hier staan alle regels waaraan een configuratie moet voldoen. De functie werkt op gewone
        data, leest geen bestand en stopt niet bij de eerste fout. Ze geeft per probleem één
        object terug, en niets als alles klopt.

    .PARAMETER Configuration
        De configuratie als hashtable, zoals Import-ConfigDriftConfiguration ze teruggeeft.

    .PARAMETER KnownType
        De types die bestaan. Standaard zijn dat de mapnamen onder Plugins/, zodat een nieuwe
        plugin hier niets doet wijzigen.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [hashtable]$Configuration,

        [ValidateNotNullOrEmpty()]
        [string[]]$KnownType = (Get-ChildItem -Path "$PSScriptRoot\..\Plugins" -Directory).Name
    )

    $requiredBlocks = @('Comparison', 'Hosts', 'Baseline', 'Roles')
    $optionalBlocks = @('Meta', 'Logging', 'Snapshot', 'Protected')
    $modes = @('Strict', 'Lenient')
    $levels = @('Info', 'Warning', 'Error')

    # --- Blokken: alle verplichte aanwezig, geen onbekende ---
    foreach ($blockName in $requiredBlocks) {
        if (-not $Configuration.ContainsKey($blockName)) {
            New-ConfigDriftProblem -Location $blockName -Message "Het verplichte blok '$blockName' ontbreekt."
        }
    }

    # Een tikfout in een bloknaam (Protcted) zou anders ongemerkt het hele blok uitschakelen.
    foreach ($blockName in ($Configuration.Keys | Sort-Object)) {
        if ($blockName -notin ($requiredBlocks + $optionalBlocks)) {
            New-ConfigDriftProblem -Location $blockName -Message "Onbekend blok '$blockName'."
        }
    }

    # --- Comparison: per type Strict of Lenient ---
    if ($Configuration.ContainsKey('Comparison')) {
        $comparison = $Configuration['Comparison']
        if ($comparison -isnot [hashtable]) {
            New-ConfigDriftProblem -Location 'Comparison' -Message 'Dit blok moet een hashtable zijn: @{ ... }.'
        }
        else {
            foreach ($type in ($comparison.Keys | Sort-Object)) {
                $location = "Comparison.$type"
                if ($type -notin $KnownType) {
                    $message = "Onbekend type '$type'. Bekend: $($KnownType -join ', ')."
                    New-ConfigDriftProblem -Location $location -Message $message
                }
                if ($comparison[$type] -notin $modes) {
                    $message = "Onbekende vergelijkingsmodus '$($comparison[$type])'. Toegelaten: $($modes -join ', ')."
                    New-ConfigDriftProblem -Location $location -Message $message
                }
            }
        }
    }

    # --- Roles en Baseline: de instellingen zelf ---
    $roleNames = @()
    if ($Configuration.ContainsKey('Roles')) {
        $roles = $Configuration['Roles']
        if ($roles -isnot [hashtable]) {
            New-ConfigDriftProblem -Location 'Roles' -Message 'Dit blok moet een hashtable zijn: @{ ... }.'
        }
        else {
            $roleNames = @($roles.Keys | Sort-Object)
            foreach ($roleName in $roleNames) {
                $blockParameters = @{
                    Block     = $roles[$roleName]
                    Location  = "Roles.$roleName"
                    KnownType = $KnownType
                }
                Get-ConfigDriftResourceProblem @blockParameters
            }
        }
    }

    if ($Configuration.ContainsKey('Baseline')) {
        $blockParameters = @{
            Block     = $Configuration['Baseline']
            Location  = 'Baseline'
            KnownType = $KnownType
        }
        Get-ConfigDriftResourceProblem @blockParameters
    }

    # --- Hosts: elke server een unieke naam en enkel bestaande rollen ---
    if ($Configuration.ContainsKey('Hosts')) {
        $hostEntries = @($Configuration['Hosts'])
        if ($hostEntries.Count -eq 0) {
            New-ConfigDriftProblem -Location 'Hosts' -Message 'Er staat geen enkele server in de lijst.'
        }

        $seenNames = @()
        for ($index = 0; $index -lt $hostEntries.Count; $index++) {
            $location = "Hosts[$index]"
            $hostEntry = $hostEntries[$index]

            if ($hostEntry -isnot [hashtable] -or [string]::IsNullOrWhiteSpace($hostEntry['Name'])) {
                $message = 'Elke server moet een hashtable met een Name zijn: @{ Name = ... }.'
                New-ConfigDriftProblem -Location $location -Message $message
                continue
            }

            $hostName = $hostEntry['Name']
            if ($hostName -in $seenNames) {
                $message = "De server '$hostName' staat er meer dan één keer in."
                New-ConfigDriftProblem -Location $location -Message $message
            }
            $seenNames += $hostName

            # Een server zonder rollen is toegelaten: die krijgt enkel de basis.
            if ($hostEntry.ContainsKey('Roles')) {
                foreach ($roleName in @($hostEntry['Roles'])) {
                    if ($roleName -notin $roleNames) {
                        $message = "De server '$hostName' verwijst naar de rol '$roleName', die niet bestaat."
                        New-ConfigDriftProblem -Location $location -Message $message
                    }
                }
            }
        }
    }

    # --- Protected: elke sleutel in de vorm Type:Id ---
    if ($Configuration.ContainsKey('Protected')) {
        $index = 0
        foreach ($key in @($Configuration['Protected'])) {
            Get-ConfigDriftKeyProblem -Key ([string]$key) -Location "Protected[$index]" -KnownType $KnownType
            $index++
        }
    }

    # --- Snapshot: een map als tekst ---
    if ($Configuration.ContainsKey('Snapshot')) {
        $snapshot = $Configuration['Snapshot']
        if ($snapshot -isnot [hashtable]) {
            New-ConfigDriftProblem -Location 'Snapshot' -Message 'Dit blok moet een hashtable zijn: @{ ... }.'
        }
        elseif ($snapshot['Path'] -isnot [string] -or [string]::IsNullOrWhiteSpace($snapshot['Path'])) {
            $message = 'Geef met Path de map op waarin de momentopnamen komen.'
            New-ConfigDriftProblem -Location 'Snapshot.Path' -Message $message
        }
    }

    # --- Logging: een bekend minimumniveau ---
    if ($Configuration.ContainsKey('Logging')) {
        $logging = $Configuration['Logging']
        if ($logging -isnot [hashtable]) {
            New-ConfigDriftProblem -Location 'Logging' -Message 'Dit blok moet een hashtable zijn: @{ ... }.'
        }
        elseif ($logging.ContainsKey('MinimumLevel') -and $logging['MinimumLevel'] -notin $levels) {
            $message = "Onbekend logniveau '$($logging['MinimumLevel'])'. Toegelaten: $($levels -join ', ')."
            New-ConfigDriftProblem -Location 'Logging.MinimumLevel' -Message $message
        }
    }
}
