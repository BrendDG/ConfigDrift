function New-ConfigDriftCorrectionResult {
    <#
    .SYNOPSIS
        Maakt de resultaatregel van één correctie: wat er geprobeerd is en hoe het afliep.

    .DESCRIPTION
        Outcome is een van:
        - Corrected  rechtgezet
        - Restored   teruggezet door Restore-ConfigDrift
        - Failed     geprobeerd, maar mislukt; de reden staat in Reason
        - Skipped    bewust niet geprobeerd; de reden staat in Reason
        - Declined   niet bevestigd bij -Confirm
        - WhatIf     droogloop: getoond, niet uitgevoerd

        PreviousValue en NewValue zijn de volledige objecten, niet de tekst ervan. Zo kan het log
        ze omzetten, en kan een latere momentopname ze bewaren, zonder ze opnieuw te verzamelen.
        $null betekent: de instelling bestaat niet (vorige waarde) of verdwijnt (nieuwe waarde).

    .PARAMETER Finding
        De bevinding waarover het gaat.

    .PARAMETER Outcome
        Hoe het afliep.

    .PARAMETER Reason
        Waarom, bij alles behalve Corrected.

    .PARAMETER Changed
        Of er op de server iets gewijzigd is. Leeg als dat niet geweten is, bijvoorbeeld omdat de
        verbinding tijdens de correctie wegviel.

    .PARAMETER NewValue
        De ingestelde waarde, als die niet gewoon de gewenste waarde uit de bevinding is.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [object]$Finding,

        [Parameter(Mandatory)]
        [ValidateSet('Corrected', 'Restored', 'Failed', 'Skipped', 'Declined', 'WhatIf')]
        [string]$Outcome,

        [AllowNull()]
        [AllowEmptyString()]
        [string]$Reason,

        [AllowNull()]
        [Nullable[bool]]$Changed = $false,

        [AllowNull()]
        [object]$NewValue = $Finding.DesiredValue
    )

    [pscustomobject]@{
        ComputerName  = $Finding.ComputerName
        Type          = $Finding.Type
        Id            = $Finding.Id
        State         = $Finding.State
        Severity      = $Finding.Severity
        Outcome       = $Outcome
        Reason        = $Reason
        PreviousValue = $Finding.ActualValue
        NewValue      = $NewValue
        Changed       = $Changed
        MeasuredAt    = $Finding.Timestamp
    }
}
