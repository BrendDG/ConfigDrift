function Set-ConfigDriftLogSetting {
    <#
    .SYNOPSIS
        Stelt het modulebrede logpad en minimumniveau in.

    .DESCRIPTION
        Wijzigt enkel wat meegegeven wordt: geef je alleen -MinimumLevel op, dan blijft het
        logpad zoals het was. Alle latere aanroepen van Write-ConfigDriftLog gebruiken de
        nieuwe instelling.

    .PARAMETER Path
        Volledig pad naar het logbestand. De map wordt pas aangemaakt bij de eerste logregel.

    .PARAMETER MinimumLevel
        Het laagste niveau dat nog weggeschreven wordt: Info, Warning of Error.

    .EXAMPLE
        Set-ConfigDriftLogSetting -Path 'C:\ConfigDrift\logs\configdrift.log' -MinimumLevel 'Warning'

        Logt voortaan naar dat bestand, en enkel waarschuwingen en fouten.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType([void])]
    param(
        [ValidateNotNullOrEmpty()]
        [string]$Path,

        [ValidateSet('Info', 'Warning', 'Error')]
        [string]$MinimumLevel
    )

    # Eerst de huidige instelling ophalen; daarmee bestaan ook de standaardwaarden.
    $currentSetting = Get-ConfigDriftLogSetting

    $newPath = $currentSetting.Path
    if ($PSBoundParameters.ContainsKey('Path')) {
        $newPath = $Path
    }

    $newMinimumLevel = $currentSetting.MinimumLevel
    if ($PSBoundParameters.ContainsKey('MinimumLevel')) {
        $newMinimumLevel = $MinimumLevel
    }

    $description = "logpad '{0}', minimumniveau {1}" -f $newPath, $newMinimumLevel
    if ($PSCmdlet.ShouldProcess($description, 'Loginstelling wijzigen')) {
        $script:ConfigDriftLogSetting = @{
            Path         = $newPath
            MinimumLevel = $newMinimumLevel
        }
    }
}
