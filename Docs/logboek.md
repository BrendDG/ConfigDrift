# Logboek ConfigDrift

## Stap 11 — Softwaredetectie: register voor aanwezigheid, Chocolatey voor de versie

Ontwerpbeslissing van de softwareplugin, gebaseerd op de spike uit stap 0 op web1.

### Wat de spike aantoonde

| | Chocolatey | Register (Uninstall-sleutel) |
|---|---|---|
| Naam van het pakket | `7zip` | `7-Zip 26.06 (x64)` |
| Versie | `26.6.0` | `26.06` |
| Wie schrijft het | de boekhouding van Chocolatey | de installer van 7-Zip zelf |

1. De namen komen niet overeen, en in het register zit de versie mee in de naam.
2. Dezelfde versie wordt in de twee bronnen anders geschreven: `26.6.0` tegenover `26.06`.
3. Niet elk Chocolatey-pakket verschijnt in het register: het registeritem komt van de installer,
   niet van Chocolatey.

### De beslissing

- **Het register bepaalt of een pakket aanwezig is.** Elke installer schrijft daar, ook bij een
  installatie met de hand. Enkel zo duikt met de hand geïnstalleerde software op, en dat is
  precies de drift die we zoeken.
- **Chocolatey bepaalt de versie**, en enkel voor de pakketten die het zelf beheert. Zo worden
  er nooit twee schrijfwijzen van een versie tegen elkaar gelegd.
- **De koppeling tussen beide staat expliciet in de configuratie**: `Name` is de naam bij
  Chocolatey, `RegistryName` het patroon in het register, bijvoorbeeld `7-Zip*`. Ze wordt nooit
  geraden of afgeleid uit de naam. Het patroon met een jokerteken blijft kloppen na een update,
  ook al verandert de naam in het register dan mee.

### Niet gekozen

- **Enkel Chocolatey** (`choco list`): toont enkel wat via Chocolatey geïnstalleerd is. Met de
  hand geïnstalleerde software blijft onzichtbaar, terwijl dat net de drift is die de tool moet
  vinden.
- **Enkel het register**: dan moeten de versies `26.06` en `26.6.0` met elkaar vergeleken
  worden, en die schrijfwijzen zijn per programma anders.
