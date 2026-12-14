function New-ConfigDriftCorrectionResult {
    <#
    .SYNOPSIS
        Maakt de resultaatregel van één correctie: wat er geprobeerd is en hoe het afliep.

    .DESCRIPTION
        Outcome is een van:
        - Corrected  rechtgezet
        - Failed     geprobeerd, maar mislukt; de reden staat in Reason
        - Skipped    bewust niet geprobeerd; de reden staat in Reason
        - Declined   niet bevestigd bij -Confirm
        - WhatIf     droogloop: getoond, niet uitgevoerd

    .PARAMETER Finding
        De bevinding waarover het gaat.

    .PARAMETER Outcome
        Hoe het afliep.

    .PARAMETER Reason
        Waarom, bij alles behalve Corrected.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [object]$Finding,

        [Parameter(Mandatory)]
        [ValidateSet('Corrected', 'Failed', 'Skipped', 'Declined', 'WhatIf')]
        [string]$Outcome,

        [AllowNull()]
        [AllowEmptyString()]
        [string]$Reason
    )

    [pscustomobject]@{
        ComputerName = $Finding.ComputerName
        Type         = $Finding.Type
        Id           = $Finding.Id
        State        = $Finding.State
        Severity     = $Finding.Severity
        Outcome      = $Outcome
        Reason       = $Reason
    }
}
