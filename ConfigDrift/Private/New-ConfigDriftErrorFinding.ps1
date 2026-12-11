function New-ConfigDriftErrorFinding {
    <#
    .SYNOPSIS
        Maakt voor elke gewenste instelling een bevinding met State Error en Severity High.

    .DESCRIPTION
        Voor als een hele reeks instellingen niet gecontroleerd kon worden, bijvoorbeeld omdat
        de server niet bereikbaar is. Elke instelling krijgt een eigen bevinding, zodat in het
        rapport zichtbaar blijft hoeveel er niet gecontroleerd is.

    .PARAMETER ComputerName
        De server.

    .PARAMETER DesiredState
        De instellingen die niet gecontroleerd konden worden.

    .PARAMETER Message
        De reden.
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
        [string]$Message
    )

    # Doen alsof elke instelling een leesfout gaf; de vergelijkingsmotor maakt er bevindingen van.
    $actualState = foreach ($desired in $DesiredState) {
        [pscustomobject]@{
            Key    = $desired.Key
            Exists = $false
            Error  = $Message
        }
    }

    $compareParameters = @{
        ComputerName    = $ComputerName
        DesiredState    = $DesiredState
        ActualState     = @($actualState)
        PropertyMessage = @{}
    }
    foreach ($finding in (Compare-ConfigDriftResource @compareParameters)) {
        # Altijd High, ook als de configuratie voor deze instelling een lagere ernst opgeeft.
        $finding.Severity = 'High'
        $finding
    }
}
