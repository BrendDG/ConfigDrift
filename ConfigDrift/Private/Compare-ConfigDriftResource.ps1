function Compare-ConfigDriftResource {
    <#
    .SYNOPSIS
        De vergelijkingsmotor: legt gewenste en werkelijke instellingen naast elkaar.

    .DESCRIPTION
        Geeft per instelling één bevinding terug. De functie kent geen enkele soort instelling:
        ze koppelt op de sleutel Type:Id en vergelijkt de velden die de plugin opgeeft.

        De toestand van elke instelling:
        - Compliant   gewenst en werkelijk zijn gelijk
        - Drifted     de instelling bestaat, maar wijkt af
        - Missing     ze staat in de configuratie, maar niet op de server
        - Unexpected  ze staat op de server, maar niet in de configuratie (enkel in modus Strict)
        - Error       ze kon niet gelezen worden, of de server gaf er geen antwoord op

        De modus komt per type uit de configuratie. Staat er niets, dan geldt Lenient.

    .PARAMETER ComputerName
        De server waarvan de toestand komt.

    .PARAMETER DesiredState
        De gewenste instellingen, zoals Merge-ConfigDriftDesiredState ze teruggeeft.

    .PARAMETER ActualState
        De werkelijke instellingen. Elk object heeft Key, Exists en Error, en daarnaast de velden
        die de plugin uitgelezen heeft.

    .PARAMETER PropertyMessage
        De velden die vergeleken worden, elk met de zin voor Difference. In die zin staat {0}
        voor de werkelijke en {1} voor de gewenste waarde. Enkel velden die de configuratie voor
        een instelling ook echt opgeeft, worden vergeleken.

    .PARAMETER CaseSensitiveProperty
        De velden waarbij hoofdletters tellen. Standaard geen enkel.

    .PARAMETER Comparison
        Het blok Comparison uit de configuratie: per type Strict of Lenient.

    .EXAMPLE
        Compare-ConfigDriftResource -ComputerName 'web1' -DesiredState $desired -ActualState $actual `
            -PropertyMessage @{ Status = 'Status is {0}, verwacht {1}.' }
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [string]$ComputerName,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]]$DesiredState,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]]$ActualState,

        [Parameter(Mandatory)]
        [System.Collections.IDictionary]$PropertyMessage,

        [string[]]$CaseSensitiveProperty = @(),

        [hashtable]$Comparison = @{}
    )

    # Geen waarden van de instelling zelf: stuurinformatie uit de configuratie, het antwoord
    # van de plugin, en velden die PowerShell Remoting er zelf aan toevoegt.
    $desiredMetadata = @('Id', 'Severity', 'DependsOn')
    $actualMetadata = @(
        'Key', 'Exists', 'Error',
        'PSComputerName', 'RunspaceId', 'PSShowComputerName', 'PSSourceJobInstanceId'
    )

    # Een hashtable zoekt zonder op hoofdletters te letten, net zoals Windows zelf.
    $desiredByKey = @{}
    foreach ($desired in $DesiredState) {
        $desiredByKey[$desired.Key] = $desired
    }
    $actualByKey = @{}
    foreach ($actual in $ActualState) {
        $actualByKey[$actual.Key] = $actual
    }

    # Alles wat gewenst is, plus in modus Strict ook wat de server daarbovenop heeft.
    $keys = @(
        foreach ($desired in $DesiredState) {
            $desired.Key
        }
        foreach ($actual in $ActualState) {
            $type = ($actual.Key -split ':', 2)[0]
            if ($Comparison[$type] -eq 'Strict' -and -not $desiredByKey.ContainsKey($actual.Key)) {
                $actual.Key
            }
        }
    )

    foreach ($key in $keys) {
        # Splitsen op de eerste dubbele punt: de Id mag er zelf ook bevatten.
        $type, $id = $key -split ':', 2
        $desired = $desiredByKey[$key]
        $actual = $actualByKey[$key]

        # --- De waarden zelf ---
        $desiredValue = $null
        if ($null -ne $desired) {
            $desiredFields = [ordered]@{}
            foreach ($field in ($desired.Properties.Keys | Sort-Object)) {
                if ($field -notin $desiredMetadata) {
                    $desiredFields[$field] = $desired.Properties[$field]
                }
            }
            $desiredValue = [pscustomobject]$desiredFields
        }

        $actualValue = $null
        if ($actual.Exists) {
            $actualFields = [ordered]@{}
            foreach ($property in $actual.PSObject.Properties) {
                if ($property.Name -notin $actualMetadata) {
                    $actualFields[$property.Name] = $property.Value
                }
            }
            $actualValue = [pscustomobject]$actualFields
        }

        # --- De toestand, en één zin die het verschil beschrijft ---
        if ($null -eq $actual) {
            # Geen antwoord is geen bewijs dat de instelling ontbreekt, dus geen Missing.
            $state = 'Error'
            $difference = 'De server gaf voor deze instelling geen antwoord.'
        }
        elseif ($actual.Error) {
            $state = 'Error'
            $difference = "Kon niet gelezen worden: $($actual.Error)"
        }
        elseif ($null -eq $desired) {
            $state = 'Unexpected'
            $difference = 'Staat op de server, maar niet in de configuratie.'
        }
        elseif (-not $actual.Exists) {
            $state = 'Missing'
            $expected = foreach ($field in $PropertyMessage.Keys) {
                if ($desired.Properties.ContainsKey($field)) {
                    "$field = '$($desired.Properties[$field] -join ', ')'"
                }
            }
            $difference = 'Ontbreekt op de server.'
            if ($expected) {
                $difference += " Verwacht: $($expected -join ', ')."
            }
        }
        else {
            $differences = foreach ($field in $PropertyMessage.Keys) {
                if (-not $desired.Properties.ContainsKey($field)) {
                    continue
                }
                $equalParameters = @{
                    DesiredValue  = $desired.Properties[$field]
                    ActualValue   = $actual.$field
                    CaseSensitive = $field -in $CaseSensitiveProperty
                }
                if (-not (Test-ConfigDriftValueEqual @equalParameters)) {
                    $PropertyMessage[$field] -f ($actual.$field -join ', '), ($desired.Properties[$field] -join ', ')
                }
            }

            $state = $differences ? 'Drifted' : 'Compliant'
            $difference = $differences ? ($differences -join ' ') : 'Komt overeen.'
        }

        # --- De ernst: die uit de configuratie gaat voor op de tabel ---
        $severity = Get-ConfigDriftDefaultSeverity -Type $type -State $state
        if ($state -ne 'Compliant' -and $null -ne $desired -and $desired.Properties['Severity']) {
            $severity = $desired.Properties['Severity']
        }

        [pscustomobject]@{
            ComputerName = $ComputerName
            Type         = $type
            Id           = $id
            State        = $state
            Severity     = $severity
            DesiredValue = $desiredValue
            ActualValue  = $actualValue
            Difference   = $difference
            Protected    = $false    # de beschermde lijst komt in stap 10
            Timestamp    = Get-Date
        }
    }
}
