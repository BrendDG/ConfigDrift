function Get-ConfigDriftKeyProblem {
    <#
    .SYNOPSIS
        Controleert één sleutel uit de beschermde lijst of uit DependsOn.

    .DESCRIPTION
        Geeft een probleem terug als de sleutel niet de vorm Type:Id heeft of een onbekend type
        bevat. Een tikfout in de beschermde lijst zou anders ongemerkt de bescherming opheffen.

    .PARAMETER Key
        De sleutel die gecontroleerd wordt.

    .PARAMETER Location
        De plaats in het configuratiebestand, voor de melding.

    .PARAMETER KnownType
        De types die bestaan.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Key,

        [Parameter(Mandatory)]
        [string]$Location,

        [Parameter(Mandatory)]
        [string[]]$KnownType
    )

    $keyParts = Split-ConfigDriftKey -Key $Key

    if ($null -eq $keyParts) {
        $message = "Sleutel '$Key' heeft een verkeerd formaat. Verwacht: Type:Id, zonder spaties errond."
        New-ConfigDriftProblem -Location $Location -Message $message
    }
    elseif ($keyParts.Type -notin $KnownType) {
        $message = "Sleutel '$Key' begint met een onbekend type '$($keyParts.Type)'. Bekend: $($KnownType -join ', ')."
        New-ConfigDriftProblem -Location $Location -Message $message
    }
}
