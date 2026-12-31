function Write-ConfigDriftCorrectionLog {
    <#
    .SYNOPSIS
        Logt één uitgevoerde of mislukte correctie, met de vorige en de nieuwe waarde.

    .DESCRIPTION
        Schrijft één regel, waarmee een correctie met de hand teruggedraaid kan worden:

        2026-12-31 14:03:12 [Info] Correctie gelukt: {"ComputerName":"web1","Key":"Service:W32Time",...}

        Na de dubbele punt staat JSON, dus ConvertFrom-Json maakt er weer een object van. Velden:
        - ComputerName en Key  welke instelling op welke server
        - PreviousValue        de waarde voor de correctie; null = de instelling bestond niet
        - NewValue             de waarde die ingesteld werd; null = de instelling is verwijderd
        - MeasuredAt           wanneer de vorige waarde uitgelezen werd
        - Changed              of er iets gewijzigd is. True bij een mislukte correctie betekent dat
                               ze halverwege stopte; null dat het niet geweten is
        - Reason               waarom ze mislukte, anders null

        De regel komt altijd in het logbestand, ook als het minimumniveau hoger staat: zonder die
        regel is terugdraaien onmogelijk.

    .PARAMETER Correction
        De resultaatregel, zoals New-ConfigDriftCorrectionResult ze teruggeeft.
    #>
    [CmdletBinding()]
    [OutputType([void])]
    param(
        [Parameter(Mandatory)]
        [object]$Correction
    )

    $previousText = ConvertTo-ConfigDriftValueText -Value $Correction.PreviousValue
    $newText = ConvertTo-ConfigDriftValueText -Value $Correction.NewValue

    # Een foutmelding van Windows kan de waarde herhalen. Bevat de instelling een geheim, dan
    # komt de melding daarom niet in het log; ze staat wel in de uitvoer van Repair-ConfigDrift.
    $reason = $Correction.Reason ? $Correction.Reason : $null
    if ($reason -and "$previousText$newText".Contains('***verborgen***')) {
        $reason = 'Verborgen, want deze instelling bevat een geheim. Zie de uitvoer van Repair-ConfigDrift.'
    }

    $measuredAt = $null
    if ($null -ne $Correction.MeasuredAt) {
        $measuredAt = $Correction.MeasuredAt.ToString('yyyy-MM-dd HH:mm:ss', [cultureinfo]::InvariantCulture)
    }

    # Elk stuk is al geldige JSON, dus aan elkaar gezet is het geheel dat ook.
    $fields = [ordered]@{
        ComputerName  = ConvertTo-ConfigDriftValueText -Value $Correction.ComputerName
        Key           = ConvertTo-ConfigDriftValueText -Value "$($Correction.Type):$($Correction.Id)"
        PreviousValue = $previousText
        NewValue      = $newText
        MeasuredAt    = ConvertTo-ConfigDriftValueText -Value $measuredAt
        Changed       = ConvertTo-ConfigDriftValueText -Value $Correction.Changed
        Reason        = ConvertTo-ConfigDriftValueText -Value $reason
    }
    $pairs = foreach ($name in $fields.Keys) {
        '"{0}":{1}' -f $name, $fields[$name]
    }
    $json = '{' + ($pairs -join ',') + '}'

    if ($Correction.Outcome -eq 'Corrected') {
        Write-ConfigDriftLog -Message "Correctie gelukt: $json" -Level 'Info' -Force
    }
    else {
        Write-ConfigDriftLog -Message "Correctie mislukt: $json" -Level 'Warning' -Force
    }
}
