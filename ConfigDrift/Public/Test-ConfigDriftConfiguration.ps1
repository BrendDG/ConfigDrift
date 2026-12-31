function Test-ConfigDriftConfiguration {
    <#
    .SYNOPSIS
        Controleert een configuratiebestand en toont alle problemen in één keer.

    .DESCRIPTION
        Geeft per probleem één object terug, met de plaats (Location) en wat er mis is (Message).
        Is het bestand in orde, dan komt er niets terug. De functie gooit geen fout, ook niet
        als het bestand ontbreekt of onleesbaar is: dat wordt als probleem gemeld.

        Er wordt geen verbinding gemaakt met een server. Gecontroleerd wordt of alle verplichte
        blokken er zijn, of elke server naar bestaande rollen verwijst, of er geen dubbele
        servernamen zijn, en of types, modi, ernstniveaus en sleutels (Type:Id) kloppen. Velden
        die eigen zijn aan één type, zoals een registerpad, komen pas bij een scan aan bod.

    .PARAMETER Path
        Pad naar het configuratiebestand. Het moet de extensie .psd1 hebben.

    .EXAMPLE
        Test-ConfigDriftConfiguration -Path ./Config/lab.psd1

        Toont alle problemen, of niets als het bestand klopt.

    .EXAMPLE
        Test-ConfigDriftConfiguration -Path ./Config/lab.psd1 | Format-Table -Wrap

        Toont de problemen in een tabel waarin lange meldingen niet afgekapt worden.

    .OUTPUTS
        Per probleem een object met Location en Message. Niets als het bestand klopt.

    .LINK
        Get-ConfigDriftConfiguration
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
