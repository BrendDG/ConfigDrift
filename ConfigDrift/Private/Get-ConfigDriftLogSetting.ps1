function Get-ConfigDriftLogSetting {
    <#
    .SYNOPSIS
        Geeft de modulebrede loginstelling terug: het logpad en het minimumniveau.

    .DESCRIPTION
        De instelling staat in één variabele op moduleniveau ($script:ConfigDriftLogSetting),
        zodat Write-ConfigDriftLog ze kan lezen zonder dat elke aanroeper het pad en het
        niveau moet meegeven. Is er nog niets ingesteld, dan worden de standaardwaarden
        gebruikt: een logbestand in de tijdelijke map van de gebruiker en niveau Info.
        De tijdelijke map is gekozen omdat daar altijd geschreven mag worden, ook zonder
        beheerdersrechten.

    .EXAMPLE
        Get-ConfigDriftLogSetting

        Toont het huidige logpad en minimumniveau.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param()

    if ($null -eq $script:ConfigDriftLogSetting) {
        $defaultFolder = Join-Path -Path ([System.IO.Path]::GetTempPath()) -ChildPath 'ConfigDrift'
        $script:ConfigDriftLogSetting = @{
            Path         = Join-Path -Path $defaultFolder -ChildPath 'configdrift.log'
            MinimumLevel = 'Info'
        }
    }

    # Een kopie teruggeven, zodat een aanroeper de instelling niet per ongeluk wijzigt
    # door het teruggegeven object aan te passen. Wijzigen kan enkel via Set-ConfigDriftLogSetting.
    [pscustomobject]@{
        Path         = $script:ConfigDriftLogSetting.Path
        MinimumLevel = $script:ConfigDriftLogSetting.MinimumLevel
    }
}
