# Draait lokaal, op de beheermachine, onder PowerShell 7.
function Test-ConfigDriftServiceState {
    <#
    .SYNOPSIS
        Geeft bevindingen terug voor de services van één server.

    .DESCRIPTION
        Vergelijkt niet zelf, dat doet Compare-ConfigDriftResource. Deze functie zegt enkel wat
        eigen is aan services: welke velden vergeleken worden. Een service die niet bestaat, wordt
        daardoor Missing; een service die bestaat maar niet in de gewenste toestand staat, Drifted.

    .PARAMETER ComputerName
        De server waarvan de toestand komt.

    .PARAMETER DesiredState
        De gewenste services, zoals Merge-ConfigDriftDesiredState ze teruggeeft.

    .PARAMETER ActualState
        De werkelijke toestand, zoals Get-ConfigDriftServiceState ze teruggeeft.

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
            Status    = 'Status is {0}, verwacht {1}.'
            StartType = 'Opstarttype is {0}, verwacht {1}.'
        }
    }
    Compare-ConfigDriftResource @compareParameters
}
