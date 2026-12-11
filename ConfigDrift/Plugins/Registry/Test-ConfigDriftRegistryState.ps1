# Draait lokaal, op de beheermachine, onder PowerShell 7.
function Test-ConfigDriftRegistryState {
    <#
    .SYNOPSIS
        Geeft bevindingen terug voor de registerinstellingen van één server.

    .DESCRIPTION
        Vergelijkt niet zelf, dat doet Compare-ConfigDriftResource. Deze functie zegt enkel wat
        eigen is aan het register: welke velden vergeleken worden, en dat bij de inhoud van een
        waarde hoofdletters tellen.

    .PARAMETER ComputerName
        De server waarvan de toestand komt.

    .PARAMETER DesiredState
        De gewenste registerinstellingen, zoals Merge-ConfigDriftDesiredState ze teruggeeft.

    .PARAMETER ActualState
        De werkelijke toestand, zoals Get-ConfigDriftRegistryState ze teruggeeft.

    .PARAMETER Comparison
        Het blok Comparison uit de configuratie: per type Strict of Lenient.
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

        [hashtable]$Comparison = @{}
    )

    $compareParameters = @{
        ComputerName          = $ComputerName
        DesiredState          = $DesiredState
        ActualState           = $ActualState
        Comparison            = $Comparison
        PropertyMessage       = [ordered]@{
            Value     = "Waarde is '{0}', verwacht '{1}'."
            ValueType = 'Type is {0}, verwacht {1}.'
        }
        CaseSensitiveProperty = @('Value')
    }
    Compare-ConfigDriftResource @compareParameters
}
