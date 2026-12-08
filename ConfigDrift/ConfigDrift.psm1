# ConfigDrift.psm1
#
# Dit is het hoofdbestand van de module. Het bevat zelf geen functies, maar laadt ze
# uit de losse bestanden in Private/ en Public/. Elke functie staat in een eigen
# bestand dat exact zo heet als de functie, bijvoorbeeld Public/Get-ConfigDriftReport.ps1.
#
# Hoe het werkt:
# 1. Alle .ps1-bestanden in Private/ en daarna die in Public/ worden opgezocht.
# 2. Elk bestand wordt gedot-sourced (". pad"). Dat voert het bestand uit binnen de
#    scope van de module, zodat de functie die erin staat deel wordt van de module.
#    Private/ komt eerst, zodat de interne hulpfuncties bestaan voor de publieke
#    functies geladen worden.
# 3. Enkel de functies uit Public/ worden geëxporteerd. De naam van een functie is de
#    bestandsnaam zonder .ps1, dus de lijst volgt rechtstreeks uit de bestanden die er
#    staan. Functies uit Private/ blijven onzichtbaar voor de gebruiker van de module.
#
# Er staat nergens een vaste lijst met functienamen. Een nieuwe functie toevoegen is
# dus enkel een nieuw bestand in Private/ of Public/ zetten; hier en in het manifest
# hoeft niets bijgewerkt te worden.

$privateFolder = Join-Path -Path $PSScriptRoot -ChildPath 'Private'
$publicFolder = Join-Path -Path $PSScriptRoot -ChildPath 'Public'

# Sorteren op naam maakt de laadvolgorde voorspelbaar, op elke machine dezelfde.
$privateFiles = @(
    Get-ChildItem -Path $privateFolder -Filter '*.ps1' -File -ErrorAction SilentlyContinue |
        Sort-Object -Property Name
)
$publicFiles = @(
    Get-ChildItem -Path $publicFolder -Filter '*.ps1' -File -ErrorAction SilentlyContinue |
        Sort-Object -Property Name
)

foreach ($scriptFile in ($privateFiles + $publicFiles)) {
    try {
        . $scriptFile.FullName
    }
    catch {
        # Een bestand dat niet laadt, maakt de module onbruikbaar: meteen stoppen,
        # met een melding die zegt welk bestand het probleem is.
        throw "ConfigDrift kan '$($scriptFile.FullName)' niet laden: $($_.Exception.Message)"
    }
}

# Enkel de publieke functies worden zichtbaar voor wie de module importeert.
$publicFunctionNames = @($publicFiles | ForEach-Object -MemberName BaseName)
Export-ModuleMember -Function $publicFunctionNames
