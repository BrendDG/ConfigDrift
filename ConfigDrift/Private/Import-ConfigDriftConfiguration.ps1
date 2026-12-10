function Import-ConfigDriftConfiguration {
    <#
    .SYNOPSIS
        Leest een .psd1-bestand in als hashtable, zonder de inhoud te valideren.

    .DESCRIPTION
        Gebruikt Import-PowerShellDataFile. Die leest enkel data en voert geen code uit, zodat
        een configuratiebestand nooit iets op de pc kan aanrichten. Gooit een fout als het
        bestand niet bestaat of niet leesbaar is als .psd1.

    .PARAMETER Path
        Pad naar het configuratiebestand.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$Path
    )

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        throw "Het configuratiebestand '$Path' bestaat niet."
    }

    if ([System.IO.Path]::GetExtension($Path) -ne '.psd1') {
        throw "Het configuratiebestand '$Path' is geen .psd1-bestand."
    }

    try {
        Import-PowerShellDataFile -LiteralPath $Path -ErrorAction Stop
    }
    catch {
        throw "Het configuratiebestand '$Path' is geen geldig .psd1-bestand: $($_.Exception.Message)"
    }
}
