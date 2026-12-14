# Draait lokaal, op de beheermachine, onder PowerShell 7.
function Test-ConfigDriftSoftwareState {
    <#
    .SYNOPSIS
        Geeft bevindingen terug voor de software van één server.

    .DESCRIPTION
        Vergelijkt niet zelf, dat doet Compare-ConfigDriftResource. Een pakket wordt vergeleken op
        aanwezigheid en, als de configuratie een Version opgeeft, ook op versie. Die versie komt
        altijd van Chocolatey, in de schrijfwijze van Chocolatey, zodat er nooit twee
        schrijfwijzen tegen elkaar gelegd worden.

    .PARAMETER ComputerName
        De server waarvan de toestand komt.

    .PARAMETER DesiredState
        De gewenste pakketten, zoals Merge-ConfigDriftDesiredState ze teruggeeft.

    .PARAMETER ActualState
        De werkelijke toestand, zoals Get-ConfigDriftSoftwareState ze teruggeeft.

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
        ComputerName    = $ComputerName
        DesiredState    = $DesiredState
        ActualState     = $ActualState
        Comparison      = $Comparison
        PropertyMessage = [ordered]@{
            Version = 'Versie is {0}, verwacht {1}.'
        }
    }
    Compare-ConfigDriftResource @compareParameters
}
