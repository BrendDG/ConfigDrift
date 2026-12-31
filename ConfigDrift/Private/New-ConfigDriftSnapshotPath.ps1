function New-ConfigDriftSnapshotPath {
    <#
    .SYNOPSIS
        Bepaalt het pad van een nieuwe momentopname.

    .DESCRIPTION
        De map komt uit het blok Snapshot van de configuratie. Staat daar niets, dan is het de map
        snapshots naast het logbestand. De naam bevat een tijdstempel tot op de milliseconde, zodat
        opeenvolgende correctieronden elkaar niet overschrijven. Het bestand zelf ontstaat pas bij
        de eerste correctie.

    .PARAMETER Configuration
        De configuratie, zoals Get-ConfigDriftConfiguration ze teruggeeft.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [object]$Configuration
    )

    $folder = $Configuration.Snapshot.Path
    if (-not $folder) {
        $logFolder = Split-Path -Path (Get-ConfigDriftLogSetting).Path -Parent
        $folder = Join-Path -Path $logFolder -ChildPath 'snapshots'
    }

    $timestamp = (Get-Date).ToString('yyyyMMdd-HHmmss-fff', [cultureinfo]::InvariantCulture)
    Join-Path -Path $folder -ChildPath "snapshot-$timestamp.jsonl"
}
