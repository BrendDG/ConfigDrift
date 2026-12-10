function Test-ConfigDriftConfiguration {
    <#
    .SYNOPSIS
        Controleert een configuratiebestand en toont alle problemen in één keer.

    .DESCRIPTION
        Geeft per probleem één object terug, met de plaats (Location) en wat er mis is (Message).
        Is het bestand in orde, dan komt er niets terug. De functie gooit geen fout, ook niet
        als het bestand ontbreekt of onleesbaar is: dat wordt als probleem gemeld.

    .PARAMETER Path
        Pad naar het .psd1-bestand.

    .EXAMPLE
        Test-ConfigDriftConfiguration -Path ./Config/lab.psd1

        Toont alle problemen, of niets als het bestand klopt.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$Path
    )

    try {
        $configuration = Import-ConfigDriftConfiguration -Path $Path
        $problems = @(Get-ConfigDriftConfigurationProblem -Configuration $configuration)
    }
    catch {
        # Een onleesbaar bestand valt niet verder te controleren: dit is dan het enige probleem.
        $problems = @(New-ConfigDriftProblem -Location 'Bestand' -Message $_.Exception.Message)
    }

    Write-ConfigDriftLog -Message "Configuratie '$Path' gecontroleerd, aantal problemen: $($problems.Count)."
    $problems
}
