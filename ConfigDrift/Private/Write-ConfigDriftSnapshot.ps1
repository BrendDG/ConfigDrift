function Write-ConfigDriftSnapshot {
    <#
    .SYNOPSIS
        Bewaart de toestand van één instelling in de momentopname, vóór ze gecorrigeerd wordt.

    .DESCRIPTION
        Voegt één regel JSON toe aan het bestand. Per correctie wordt er meteen weggeschreven, dus
        ook als er halverwege iets misloopt, staat alles wat al aangeraakt is erin.

        De vorige waarde komt uit de bevinding en wordt niet opnieuw opgevraagd. MeasuredAt zegt
        wanneer ze gemeten is. Geheimen worden verborgen, net zoals in het log, en kunnen daarom
        niet teruggezet worden.

        Anders dan het log gooit deze functie WEL een fout als schrijven mislukt: zonder
        momentopname mag de correctie niet doorgaan.

    .PARAMETER Path
        Het pad van de momentopname, van New-ConfigDriftSnapshotPath.

    .PARAMETER Finding
        De bevinding die zo meteen rechtgezet wordt.
    #>
    [CmdletBinding()]
    [OutputType([void])]
    param(
        [Parameter(Mandatory)]
        [string]$Path,

        [Parameter(Mandatory)]
        [object]$Finding
    )

    $culture = [cultureinfo]::InvariantCulture
    $measuredAt = $null
    if ($null -ne $Finding.Timestamp) {
        $measuredAt = $Finding.Timestamp.ToString('yyyy-MM-dd HH:mm:ss', $culture)
    }

    $line = ConvertTo-ConfigDriftRecordText -Field ([ordered]@{
            SavedAt       = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss', $culture)
            MeasuredAt    = $measuredAt
            ComputerName  = $Finding.ComputerName
            Key           = "$($Finding.Type):$($Finding.Id)"
            State         = $Finding.State
            Severity      = $Finding.Severity
            PreviousValue = $Finding.ActualValue
            NewValue      = $Finding.DesiredValue
        })

    $folder = Split-Path -Path $Path -Parent
    if ($folder -and -not (Test-Path -LiteralPath $folder -PathType Container)) {
        $null = New-Item -Path $folder -ItemType Directory -Force -ErrorAction Stop
    }
    Add-Content -LiteralPath $Path -Value $line -Encoding utf8 -ErrorAction Stop
}
