# ConfigDrift.psm1
#
# Dit is het hoofdbestand van de module. Het bevat zelf geen functies, maar laadt ze
# uit de losse bestanden in Private/, Public/ en Plugins/. Elke functie staat in een eigen
# bestand dat exact zo heet als de functie, bijvoorbeeld Public/Get-ConfigDriftReport.ps1.
#
# Hoe het werkt:
# 1. Alle .ps1-bestanden in Private/, Public/ en de submappen van Plugins/ worden opgezocht.
# 2. Elk bestand wordt gedot-sourced (". pad"). Dat voert het bestand uit binnen de
#    scope van de module, zodat de functie die erin staat deel wordt van de module.
#    Private/ komt eerst, zodat de interne hulpfuncties bestaan voor de publieke
#    functies geladen worden.
# 3. Enkel de functies uit Public/ worden geëxporteerd. De naam van een functie is de
#    bestandsnaam zonder .ps1, dus de lijst volgt rechtstreeks uit de bestanden die er
#    staan. Functies uit Private/ en Plugins/ blijven onzichtbaar voor de gebruiker.
# 4. Tot slot wordt gecontroleerd of elke plugin de drie functies van het contract levert.
#    Zo niet, dan mislukt het importeren, met een melding die zegt wat er ontbreekt.
#
# Er staat nergens een vaste lijst met functienamen. Een nieuwe functie toevoegen is
# dus enkel een nieuw bestand in Private/ of Public/ zetten, en een nieuwe plugin enkel een
# nieuwe map in Plugins/. Hier en in het manifest hoeft niets bijgewerkt te worden.

$privateFolder = Join-Path -Path $PSScriptRoot -ChildPath 'Private'
$publicFolder = Join-Path -Path $PSScriptRoot -ChildPath 'Public'
$pluginFolder = Join-Path -Path $PSScriptRoot -ChildPath 'Plugins'

# Sorteren op naam maakt de laadvolgorde voorspelbaar, op elke machine dezelfde.
$privateFiles = @(
    Get-ChildItem -Path $privateFolder -Filter '*.ps1' -File -ErrorAction SilentlyContinue |
        Sort-Object -Property Name
)
$publicFiles = @(
    Get-ChildItem -Path $publicFolder -Filter '*.ps1' -File -ErrorAction SilentlyContinue |
        Sort-Object -Property Name
)

# Elke plugin staat in een eigen submap: Plugins/<Type>/*.ps1.
$pluginFiles = @(
    Get-ChildItem -Path $pluginFolder -Directory -ErrorAction SilentlyContinue |
        Get-ChildItem -Filter '*.ps1' -File |
        Sort-Object -Property FullName
)

foreach ($scriptFile in ($privateFiles + $publicFiles + $pluginFiles)) {
    try {
        . $scriptFile.FullName
    }
    catch {
        # Een bestand dat niet laadt, maakt de module onbruikbaar: meteen stoppen,
        # met een melding die zegt welk bestand het probleem is.
        throw "ConfigDrift kan '$($scriptFile.FullName)' niet laden: $($_.Exception.Message)"
    }
}

# Stopt het importeren als een plugin onvolledig is.
$null = Get-ConfigDriftPlugin

# Enkel de publieke functies worden zichtbaar voor wie de module importeert.
$publicFunctionNames = @($publicFiles | ForEach-Object -MemberName BaseName)
Export-ModuleMember -Function $publicFunctionNames
