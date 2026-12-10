function New-ConfigDriftProblem {
    <#
    .SYNOPSIS
        Maakt één configuratieprobleem aan: waar het zit en wat er mis is.

    .PARAMETER Location
        De plaats in het configuratiebestand, bijvoorbeeld Hosts[0].

    .PARAMETER Message
        Wat er mis is, in het Nederlands.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [string]$Location,

        [Parameter(Mandatory)]
        [string]$Message
    )

    [pscustomobject]@{
        Location = $Location
        Message  = $Message
    }
}
