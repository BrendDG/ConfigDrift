# Draait lokaal, op de beheermachine, onder PowerShell 7.
function Test-ConfigDriftRegistryState {
    <#
    .SYNOPSIS
        Vergelijkt gewenste en werkelijke registerinstellingen en geeft bevindingen terug.

    .DESCRIPTION
        Geeft per gewenste instelling één bevinding, met als State:
        - Compliant  de waarde klopt
        - Drifted    de waarde bestaat, maar de inhoud of het type wijkt af
        - Missing    de waarde bestaat niet
        - Error      de waarde kon niet gelezen worden

        Enkel wat de configuratie opgeeft wordt vergeleken: zonder ValueType telt het type niet
        mee. Tekst wordt hoofdlettergevoelig vergeleken.

    .PARAMETER ComputerName
        De server waarvan de toestand komt.

    .PARAMETER DesiredState
        De gewenste registerinstellingen, zoals Merge-ConfigDriftDesiredState ze teruggeeft.

    .PARAMETER ActualState
        De werkelijke toestand, zoals Get-ConfigDriftRegistryState ze teruggeeft.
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
        [object[]]$ActualState
    )

    # Voorlopig hier: in stap 7 verhuizen de ernstniveaus en het vergelijken naar de kern.
    $defaultSeverity = @{
        Compliant = 'Low'
        Drifted   = 'Medium'
        Missing   = 'Medium'
        Error     = 'High'
    }

    $actualByKey = @{}
    foreach ($actual in $ActualState) {
        $actualByKey[$actual.Key] = $actual
    }

    foreach ($setting in $DesiredState) {
        $desired = $setting.Properties
        $actual = $actualByKey[$setting.Key]
        $actualValue = $null

        if ($null -eq $actual) {
            $state = 'Error'
            $difference = 'De server gaf voor deze instelling geen antwoord.'
        }
        elseif ($actual.Error) {
            $state = 'Error'
            $difference = "Kon niet gelezen worden: $($actual.Error)"
        }
        elseif (-not $actual.Exists) {
            $state = 'Missing'
            $difference = "De waarde ontbreekt, verwacht '$($desired['Value'] -join ', ')'."
        }
        else {
            $actualValue = [pscustomobject]@{
                Value     = $actual.Value
                ValueType = $actual.ValueType
            }

            $differences = @()
            if ($desired.ContainsKey('Value')) {
                # Een waarde kan een lijst zijn (MultiString, Binary): vergelijk element per element.
                $desiredItems = @($desired['Value'])
                $actualItems = @($actual.Value)
                $isEqual = $desiredItems.Count -eq $actualItems.Count
                for ($index = 0; $isEqual -and $index -lt $desiredItems.Count; $index++) {
                    $isEqual = $desiredItems[$index] -ceq $actualItems[$index]
                }
                if (-not $isEqual) {
                    $differences += "Waarde is '$($actualItems -join ', ')', verwacht '$($desiredItems -join ', ')'."
                }
            }
            if ($desired.ContainsKey('ValueType') -and $desired['ValueType'] -ne $actual.ValueType) {
                $differences += "Type is $($actual.ValueType), verwacht $($desired['ValueType'])."
            }

            $state = $differences.Count -eq 0 ? 'Compliant' : 'Drifted'
            $difference = $differences.Count -eq 0 ? 'Komt overeen.' : ($differences -join ' ')
        }

        $severity = $defaultSeverity[$state]
        if ($desired.ContainsKey('Severity') -and $state -ne 'Compliant') {
            $severity = $desired['Severity']
        }

        # De velden die Set-ConfigDriftRegistryState nodig heeft om de waarde recht te zetten.
        $desiredValue = [ordered]@{}
        foreach ($field in 'Path', 'Name', 'Value', 'ValueType') {
            if ($desired.ContainsKey($field)) {
                $desiredValue[$field] = $desired[$field]
            }
        }

        [pscustomobject]@{
            ComputerName = $ComputerName
            Type         = $setting.Type
            Id           = $setting.Id
            State        = $state
            Severity     = $severity
            DesiredValue = [pscustomobject]$desiredValue
            ActualValue  = $actualValue
            Difference   = $difference
            Protected    = $false    # de beschermde lijst komt in stap 10
            Timestamp    = Get-Date
        }
    }
}
