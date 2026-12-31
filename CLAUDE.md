# ConfigDrift — projectcontext

Dit bestand hoort in de hoofdmap van de repo en wordt automatisch meegelezen. Alles hieronder geldt voor elke opdracht in dit project. De uitgebreide toelichting en het stappenplan staan in `PLAN.md`, de labomgeving in `LAB.md`.

`VOORSTEL.md` is het goedgekeurde werkstukvoorstel en is **bindend**: er wordt niets gebouwd wat daar niet in staat. Dat bestand wordt niet aangepast. Als een ander document ermee in strijd lijkt, geldt het voorstel en wordt het andere document rechtgezet.

## Wat we bouwen

Een PowerShell-module die in één bestand vastlegt hoe een groep Windows-servers geconfigureerd moet zijn, per server de werkelijke toestand ophaalt, die vergelijkt met de gewenste toestand, de verschillen rapporteert en ze kan rechtzetten. De werking is idempotent: enkel afwijkingen worden aangepast.

Dit is een schoolproject dat mondeling verdedigd wordt, dus **elk stuk code moet uitgelegd kunnen worden**. Geef bij elke opdracht een korte uitleg in gewone taal van wat er gebouwd is en waarom die aanpak gekozen is, zonder dat ik erom moet vragen.

## Git: auteurschap, branches en commits

### Auteurschap

- Commits staan **uitsluitend op naam van de student**. Zet nooit een co-auteur, geen `Co-Authored-By`-regel, geen verwijzing naar een AI-assistent, geen "generated with"-regel, geen emoji-ondertekening. Niet in commitboodschappen, niet in pull requests, niet in bestandsheaders.
- De **README** heeft wel een deel "Gebruik van Claude Code", op vraag van de docent. De student schrijft dat zelf: vul er nooit iets in.
- Dit geldt ook bij een **merge, rebase of squash**: voeg bij het samenvoegen van commits geen auteurs toe en behoud enkel de student als auteur.

### Branches

Er zijn precies twee vaste branches, en ze worden **nooit verwijderd**:

| Branch | Rol |
|---|---|
| `main` | Altijd groen: de module importeert en `./build.ps1 -Task CI` slaagt. Bevat enkel afgewerkte stappen |
| `dev` | Hier gebeurt al het werk, stap na stap |

- Alle commits gebeuren op `dev`. Op `main` wordt nooit rechtstreeks gecommit.
- Een stap uit `PLAN.md` gaat naar `main` pas als de "klaar wanneer" van die stap gehaald is en CI op `dev` groen staat.
- Mergen gebeurt van `dev` naar `main` met een gewone merge zonder fast-forward (`git merge --no-ff dev`), dus **niet squashen**: de losse commits laten zien hoe het gegroeid is, en de mergecommit markeert waar elke stap af was. Dat is bij de verdediging je bewijs dat je gestaag gewerkt hebt.
- De mergecommit heeft de vorm `chore: voeg stap <nummer> <korte-naam> samen in main`, bijvoorbeeld `chore: voeg stap 03 ci-pijplijn samen in main`.
- Na de merge staan `dev` en `main` op dezelfde inhoud en werk je gewoon verder op `dev`. Er wordt niets verwijderd en er komen geen extra branches bij.
- Loopt een poging op `dev` mis, dan draai je ze terug op `dev` zelf: niet-gecommitte wijzigingen met `git restore`, gecommitte met `git revert`. Omdat `main` enkel afgewerkte stappen bevat, blijft die intact.
- Er wordt nooit geforceerd gepusht (`--force`) en de geschiedenis van `main` wordt nooit herschreven.

### Commitboodschappen

Vorm: `type(bereik): beschrijving`. Nederlands, gebiedende wijs, kleine letter, geen punt op het einde, maximaal ongeveer zeventig tekens. Nodig je meer uitleg, dan een lege regel en daarna de reden, niet de inhoud: wat er veranderd is staat al in de diff.

Toegelaten types:

| Type | Waarvoor |
|---|---|
| `feat` | nieuwe functionaliteit |
| `fix` | een fout herstellen |
| `test` | tests toevoegen of aanpassen |
| `docs` | documentatie, README, comment-based help, logboek |
| `refactor` | herstructureren zonder gedragsverandering |
| `ci` | de pijplijn of `build.ps1` |
| `chore` | onderhoud: mappenstructuur, `.gitignore`, manifest |

Toegelaten bereiken: `kern`, `registry`, `service`, `firewall`, `software`, `config`, `logging`, `rapport`, `correctie`, `ci`, `docs`, `tests`, `lab`. Het bereik mag weg als een wijziging het hele project raakt.

Voorbeelden:

```
feat(registry): lees registerwaarden uit via het plugincontract
feat(kern): voeg vergelijkingsmotor met strikte en soepele modus toe
fix(firewall): sluit de winrm-regel uit van correctie
test(config): dek ontbrekende en dubbele servernamen af
refactor(kern): haal het vergelijken uit de registerplugin
docs: vul comment-based help aan op de publieke functies
ci: sluit integratietests uit in de pijplijn
chore: voeg logbestanden toe aan gitignore
```

## Harde randvoorwaarden

- De module draait op **PowerShell 7**.
- Alle code die via remoting **op de servers** uitgevoerd wordt, moet werken op **Windows PowerShell 5.1**. Dus binnen remote scriptblocks geen ternary operator, geen `??`, geen `ForEach-Object -Parallel`, geen `Clean`-block.
- De doelservers zijn **Windows Server Core**. Niets mag een grafische schil of een aangemelde gebruiker veronderstellen.
- Er is **geen domein**. Workgroup, WinRM met TrustedHosts. Dus geen Active Directory, geen Group Policy, geen domeinaccounts.
- De ontwikkelmachine draait **Windows Home**, dus geen Hyper-V. Het lab loopt op VirtualBox.
- **Geen nieuwe afhankelijkheden.** De technologieën liggen vast in het goedgekeurde voorstel: PowerShell 7, PowerShell Remoting, `.psd1`, het register, Chocolatey op de doelservers, de NetSecurity-module, Pester 5, VirtualBox en Git/GitHub. Komt er iets anders in beeld, ook een hulpmiddel dat enkel bij het ontwikkelen gebruikt wordt: eerst vragen.

## De labservers

Dit zijn de drie servers waar alles tegen getest wordt. Gebruik deze namen in voorbeelden, configuratiebestanden en tests, en verzin er geen andere bij. De volledige opzet staat in `LAB.md`.

| Naam | Rol in de configuratie | Host-only adres | Waarvoor in het project |
|---|---|---|---|
| `web1` | `WebServer` | 192.168.56.11 | Samen met web2 aantonen dat twee identieke servers uit elkaar groeien |
| `web2` | `WebServer` | 192.168.56.12 | Idem, en de server waarop een pakket ontbreekt in de demonstratie |
| `file1` | `FileServer` | 192.168.56.21 | Aantonen dat een andere rol een andere gewenste toestand krijgt |

De beheermachine, dus de eigen pc, staat op 192.168.56.1 en draait de module. Alle drie de servers zijn Server Core in een workgroup, bereikbaar via WinRM met TrustedHosts. Elke server heeft naast de host-only adapter een NAT-adapter voor uitgaand internet.

## Waar wat draait

Dit is de belangrijkste architectuurregel van het project:

| Onderdeel | Draait waar |
|---|---|
| Toestand ophalen (`Get`) | **Op de server**, via een remote scriptblock |
| Samenvoegen, vergelijken, sorteren, rapporteren | **Lokaal**, op de beheermachine |
| Rechtzetten (`Set`) | **Op de server**, via een remote scriptblock |

Gevolg: alle beslissingslogica is pure functies op lokale data en dus volledig te unit-testen zonder lab. Enkel de `Get`- en `Set`-scriptblocks raken een echte server.

## Opbouw van de repo

De hoofdmap van de repo bevat de modulemap `ConfigDrift/` en daarnaast alles wat niet tot de module zelf behoort. Zo bevat de module die je importeert geen tests, voorbeelden of documentatie.

```
<hoofdmap van de repo>/
  ConfigDrift/                # de module zelf: Import-Module ./ConfigDrift
    ConfigDrift.psd1          # modulemanifest
    ConfigDrift.psm1          # laadt Private/ en Public/, exporteert enkel Public
    Public/
    Private/
    Plugins/
      Registry/
      Service/
      Firewall/
      Software/
  Tests/                      # spiegelt de structuur van ConfigDrift/
    Fixtures/                 # configuratiebestanden die enkel voor de tests dienen
    Integration/              # tests tegen het echte lab, nooit in CI
  Config/                     # voorbeeldconfiguraties (.psd1)
  Docs/
    logboek.md
  .github/workflows/
    ci.yml
  build.ps1
  README.md
  CLAUDE.md
  PLAN.md
  LAB.md
  VOORSTEL.md                 # het goedgekeurde voorstel, bindend, niet aanpassen
```

## Functienamen

Publiek. De eerste vier vormen het MVP; de vijfde hoort bij extra 1 uit het voorstel, de momentopname:

| Functie | Doet |
|---|---|
| `Get-ConfigDriftConfiguration` | Leest en valideert een `.psd1`-configuratie |
| `Test-ConfigDriftConfiguration` | Valideert zonder te scannen, voor snelle controle |
| `Get-ConfigDriftReport` | Scant de servers en geeft een rapport terug: de bevindingen, met totalen per server en per type en het nalevingspercentage. Kan ook bestaande bevindingen samenvatten |
| `Repair-ConfigDrift` | Zet afwijkingen recht, in de juiste volgorde, en bewaart vooraf een momentopname |
| `Restore-ConfigDrift` | Zet een momentopname terug. Hoort bij **extra 1**. Enkel register en firewall |

Intern (`Private/`):

`Write-ConfigDriftLog`, `Get-ConfigDriftLogSetting`, `Set-ConfigDriftLogSetting`, `Initialize-ConfigDriftLog`, `Import-ConfigDriftConfiguration`, `Get-ConfigDriftConfigurationProblem`, `Get-ConfigDriftResourceProblem`, `Get-ConfigDriftKeyProblem`, `New-ConfigDriftProblem`, `Split-ConfigDriftKey`, `Get-ConfigDriftResourceKey`, `Test-ConfigDriftResourceEqual`, `Merge-ConfigDriftDesiredState`, `Compare-ConfigDriftResource`, `Test-ConfigDriftValueEqual`, `Get-ConfigDriftDefaultSeverity`, `Resolve-ConfigDriftOrder`, `Get-ConfigDriftPlugin`, `Test-ConfigDriftProtected`, `New-ConfigDriftSession`, `Invoke-ConfigDriftScan`, `Get-ConfigDriftActualState`, `New-ConfigDriftErrorFinding`, `Measure-ConfigDriftFinding`, `Invoke-ConfigDriftCorrection`, `New-ConfigDriftCorrectionResult`, `Test-ConfigDriftHighImpact`, `ConvertTo-ConfigDriftValueText`, `ConvertTo-ConfigDriftRecordText`, `Write-ConfigDriftCorrectionLog`, `New-ConfigDriftSnapshotPath`, `Write-ConfigDriftSnapshot`, `Import-ConfigDriftSnapshot`.

Per plugin, waarbij `<Type>` gelijk is aan de mapnaam:

`Get-ConfigDrift<Type>State`, `Test-ConfigDrift<Type>State`, `Set-ConfigDrift<Type>State`.

## Het plugincontract

- `Get-ConfigDrift<Type>State` krijgt de gewenste instellingen mee en geeft de werkelijke toestand terug als objecten. Draait op de server.
  - Elk object heeft `Key`, `Exists` en `Error`, en daarnaast de uitgelezen velden, met dezelfde namen als in de configuratie.
  - Met `-IncludeUnexpected $true` geeft ze ook terug wat niet gevraagd is. Dat is nodig voor de modus Strict.
- `Test-ConfigDrift<Type>State` krijgt gewenste en werkelijke toestand mee en geeft bevindingen terug. Draait lokaal, gebruikt `Compare-ConfigDriftResource`, vergelijkt niet zelf.
- `Set-ConfigDrift<Type>State` zet één bevinding recht. Draait op de server. Heeft `SupportsShouldProcess` zodat `-WhatIf` en `-Confirm` werken.
  - Geeft `Changed` en `Error` terug. Stelt ze iets in dat niet in de bevinding staat, zoals bij een onverwachte firewallregel, dan ook `NewValue`.
- Optioneel `Initialize-ConfigDrift<Type>State`: bereidt een server voor, vóór er iets van dat type gecorrigeerd wordt. Draait op de server. De softwareplugin installeert er Chocolatey mee.
- Optioneel `Get-ConfigDrift<Type>RestoreLimit`: zegt of `Restore-ConfigDrift` dit type kan terugzetten. Geeft niets terug als dat kan, en anders de reden. Draait lokaal. Zonder deze functie kan het niet. De `Set`-functie moet dan ook een bevinding met `Remove = $true` aankunnen: de instelling verwijderen.

De kern mag **nooit** een plugin bij naam kennen. Plugins worden gevonden via de mapstructuur. Bij het laden wordt gecontroleerd dat elke pluginmap de drie functies levert; ontbreekt er één, dan volgt een duidelijke fout. Een nieuw type toevoegen mag geen wijziging aan de kern vereisen.

### Regels voor de functies die op de server draaien

`Get-ConfigDrift<Type>State` en `Set-ConfigDrift<Type>State` worden als scriptblock naar de server gestuurd. Daar is de module niet geladen. Daarom:

- Ze staan **volledig op zichzelf**: ze roepen geen andere functies uit de module aan, ook niet `Write-ConfigDriftLog`, en gebruiken enkel cmdlets die standaard op Windows Server Core met PowerShell 5.1 aanwezig zijn.
- Ze loggen niet zelf. Een fout wordt opgevangen met `try`/`catch` en als **data** teruggegeven: het resultaatobject voor die instelling krijgt een eigenschap `Error` met de foutmelding. Lokaal maakt de `Test`-functie daar een bevinding met `State = Error` van, en de orkestratie logt ze via `Write-ConfigDriftLog`.
- Ze nemen geen beslissingen: `Get` leest uit wat gevraagd wordt, `Set` voert uit wat gevraagd wordt.

## Identiteit van een instelling

Elke instelling heeft een sleutel `Type:Id`. De `Id` komt uit de configuratie als die er staat, anders wordt ze afgeleid:

| Type | Afgeleide Id |
|---|---|
| Service | servicenaam |
| Registry | pad plus waardenaam |
| Firewall | regelnaam |
| Software | pakketnaam |

Een sleutel wordt gesplitst op de **eerste** dubbele punt, zodat registerpaden geen probleem vormen. Deze sleutel wordt gebruikt voor het samenvoegen van basis en rollen, voor `DependsOn` en voor de beschermde lijst.

## De bevinding (het centrale object)

Elke gecontroleerde instelling levert één object op met deze eigenschappen:

```
ComputerName   string
Type           string      Service | Registry | Firewall | Software
Id             string
State          string      Compliant | Drifted | Missing | Unexpected | Error
Severity       string      Low | Medium | High | Critical
DesiredValue   object
ActualValue    object
Difference     string      één leesbare regel
Protected      bool
Timestamp      datetime
```

Betekenis van `State`:

- `Compliant` — komt overeen
- `Drifted` — bestaat, maar de waarde wijkt af
- `Missing` — staat in de configuratie, ontbreekt op de server
- `Unexpected` — staat op de server, niet in de configuratie (enkel in strikte modus)
- `Error` — kon niet bepaald worden, bijvoorbeeld door ontbrekende rechten

Het nalevingspercentage is `Compliant` gedeeld door de som van `Compliant`, `Drifted`, `Missing` en `Unexpected`. Bevindingen met `Error` zitten **niet** in die noemer maar worden apart gerapporteerd, omdat een onbekende toestand geen afwijking is.

## Vergelijken

### Wat telt als verschil

Er zijn twee vragen, en ze worden apart beantwoord:

1. **Welke eigenschappen van een instelling worden vergeleken?** Altijd de eigenschappen die de configuratie voor die instelling opgeeft, en enkel die. Een firewallregel met enkel `Name` wordt enkel op naam gecontroleerd; geeft de configuratie ook `LocalPort`, `Protocol` en `Direction` op, dan worden ook die vergeleken. Zo bepaalt de configuratie per instelling hoe streng de vergelijking is, zoals het voorstel het beschrijft ("enkel op naam, of ook op poort, protocol en richting").
2. **Tellen instellingen die op de server staan maar niet in de configuratie als afwijking?** Dat is de vergelijkingsmodus, instelbaar per type. Staat er voor een type niets in de configuratie, dan geldt Lenient:
   - **Strict** — ja, die instellingen worden gemeld met `State = Unexpected`.
   - **Lenient** — nee, enkel wat in de configuratie staat wordt gecontroleerd.

Wat Strict per type bekijkt om onverwachte instellingen te vinden:

| Type | Wat in strikte modus als `Unexpected` kan opduiken |
|---|---|
| Service | Elke service op de server die niet in de configuratie staat en draait |
| Registry | Elke waarde onder een registersleutel die in de configuratie voorkomt, maar zelf niet in de configuratie staat. Andere sleutels en subsleutels worden niet bekeken |
| Firewall | Elke ingeschakelde inkomende regel met actie `Allow` die niet in de configuratie staat |
| Software | Elk pakket in de Uninstall-sleutels (64- en 32-bit) dat niet in de configuratie staat |

Strict levert op een verse server veel `Unexpected` op, vooral bij services en firewallregels: Windows brengt er standaard zelf een hele reeks mee. Dat is de bedoeling van die modus, en de reden waarom services standaard op Lenient staan.

### Ernstniveaus

Elke bevinding krijgt een ernstniveau. Geeft de instelling in de configuratie zelf een `Severity` op, dan geldt die. Anders geldt deze tabel. Ze staat in de kern als **één tabel op één plek**; de plugins bevatten geen eigen ernstniveaus.

| Type | `Missing` | `Drifted` | `Unexpected` |
|---|---|---|---|
| Service | High | Medium | Low |
| Registry | Medium | Medium | Low |
| Firewall | Medium | Medium | High |
| Software | Medium | Low | Low |

Daarnaast:

| Geval | Ernst |
|---|---|
| Elke `Error` | High |
| `Compliant` | Low (heeft geen betekenis, maar het veld is nooit leeg) |
| Een type dat niet in de tabel staat, bijvoorbeeld een nieuwe plugin | Medium |

Bij services betekent `Missing` dat de service niet bestaat, en `Drifted` dat ze bestaat maar niet in de gewenste toestand staat (gestopt terwijl ze moet draaien, of een verkeerd opstarttype). Een onbestaande service is ernstiger omdat je ze niet zomaar kan starten.

## Veiligheid

- Een **beschermde lijst** in de configuratie sluit instellingen uit van correctie. De WinRM-firewallregel is een ingebouwde uitzondering die zelfs niet overschreven kan worden. Zonder die lijst kan een strikte correctie de eigen toegang tot de server afsluiten.
- `-WhatIf` werkt vanaf de eerste `Set`-functie.
- Wachtwoorden staan **nooit** in een configuratiebestand, in de code, in een test of in een commit. Credentials komen via `Get-Credential` of een parameter.
- TrustedHosts beperkt tot de hostnamen van het lab, nooit een wildcard.

## Foutafhandeling

| Situatie | Gedrag |
|---|---|
| Ongeldige configuratie | Afbreken voor er iets draait, met een melding die zegt wat en waar |
| Server onbereikbaar | Loggen, server overslaan, scan loopt door. Elke instelling van die server wordt een bevinding met `State = Error` en `Severity = High` |
| Type zonder plugin | Loggen, bevindingen met `State = Error`, scan loopt door |
| Instelling niet leesbaar | Bevinding met `State = Error`, scan loopt door |
| Momentopname niet te schrijven | De correctie gaat niet door en staat als mislukt in de uitvoer |
| Correctie mislukt | Loggen, volgende correctie gaat door, resultaat in de uitvoer |
| Beschermde instelling | Overslaan met reden, zichtbaar in de uitvoer |

## Testen

- Pester 5.
- Alle eigen logica wordt getest met **nagebootste antwoorden**. `Invoke-Pester` moet groen zijn op een machine zonder VM's. Dat is een harde eis, ook omdat de CI-pijplijn geen lab heeft.
- Tests die een echte server nodig hebben, krijgen `-Tag Integration` en worden standaard uitgesloten.
- Nieuwe functionaliteit zonder test is niet af.

## CI

- **`build.ps1` is het enige startpunt** voor testen en controleren, zowel lokaal als in de pijplijn. De workflow roept `build.ps1` aan en bevat zelf geen logica. Zo doet CI exact hetzelfde als wat jij lokaal draait.
- `.github/workflows/ci.yml` draait bij elke push en pull request op `windows-latest`: controle van het modulemanifest, een importtest, en Pester zonder de tag `Integration`.
- **Code die de pijplijn rood maakt, is niet af.** Een opdracht is pas klaar als `./build.ps1 -Task CI` lokaal groen is.
- De runner is `windows-latest` en niet Linux, want Pester kan een commando enkel nabootsen als het bestaat en de plugins gebruiken Windows-cmdlets.

## Naamgeving en codestijl

Deze afspraken staan vast zodat er geen twee stijlen door elkaar lopen. Wijk er niet van af zonder het te vragen.

### Taal

Engels in functienamen, parameternamen, variabelen en hashtablesleutels. Nederlands in commentaar, comment-based help, foutmeldingen, logregels en documentatie. Dus `Get-ConfigDriftReport -ComputerName web1` met Nederlandse uitleg erboven.

### Functies

- `Verb-Noun`, met een verb uit `Get-Verb`. Verzin geen eigen werkwoorden.
- Elke functie draagt het voorvoegsel `ConfigDrift` in het zelfstandig naamwoord: `Get-ConfigDriftReport`, niet `Get-Report`.
- Het zelfstandig naamwoord is enkelvoud, ook als de functie meerdere objecten teruggeeft.
- Eén functie per bestand, en het bestand heet exact zoals de functie: `Public/Get-ConfigDriftReport.ps1`.
- `[CmdletBinding()]` op elke functie, zonder uitzondering.
- Een functie die iets wijzigt, krijgt `SupportsShouldProcess`.
- `[OutputType()]` waar het type vaststaat.

### Parameters

- PascalCase: `ComputerName`, `ConfigurationPath`, `ThrottleLimit`.
- Gebruik de standaardnamen die PowerShell al kent waar dat kan: `ComputerName`, `Path`, `Credential`, `Force`, `PassThru`. Verzin geen `ServerName` als `ComputerName` bestaat.
- Validatie op elke publieke parameter: `[Parameter(Mandatory)]`, `[ValidateNotNullOrEmpty()]`, `[ValidateSet()]` waar de waarden vastliggen.
- Geen schakelaar met een ontkenning erin: `-IncludeCompliant`, niet `-NoCompliant`.

### Variabelen

- camelCase voor lokale variabelen: `$desiredState`, `$findings`.
- Namen die zeggen wat erin zit, geen `$x`, `$tmp` of `$data`.
- In een pijplijn van meer dan één regel geen `$_` maar een benoemde variabele via `ForEach-Object { param($finding) ... }` of een `foreach`-lus.

### Schrijfwijze

- Volledige cmdletnamen en volledige parameternamen. Geen aliassen zoals `?`, `%`, `gci` of `select`, ook niet in tests.
- Geen positionele parameters in code: `Get-ChildItem -Path $pad`, niet `Get-ChildItem $pad`.
- Enkele aanhalingstekens tenzij er iets ingevuld moet worden.
- Bij een vergelijking met `$null` komt `$null` links: `if ($null -eq $value)`.
- Vier spaties indentatie, geen tabs. Openingsaccolade op dezelfde regel.
- Regels blijven onder ongeveer 120 tekens; gebruik splatting met een hashtable in plaats van lange regels met backticks.

### Uitvoer en meldingen

- Functies geven **objecten** terug, nooit opgemaakte tekst. Opmaken doet de gebruiker met `Format-Table` of `Export-Csv`.
- Logging loopt altijd via `Write-ConfigDriftLog`. Geen `Write-Host`, en geen `Write-Output` om iets te melden. `Write-ConfigDriftLog` schrijft naar het logbestand én naar het scherm, en is de enige functie die de meldingsstromen van PowerShell gebruikt: `Info` via `Write-Verbose`, `Warning` via `Write-Warning`, `Error` via `Write-Error` als niet-afbrekende fout. Zo kan de gebruiker de meldingen met de gewone PowerShell-mechanismen tonen, verbergen of opvangen. Uitzondering: de functies die op de server draaien loggen niet, zie het plugincontract.
- Een fout die het verder werken onmogelijk maakt, gooi je met `throw` en een melding die zegt wat en waar. Alles wat opgevangen kan worden, wordt gelogd en de uitvoering gaat door.
- Hashtablesleutels in configuratiebestanden en in bevindingen zijn PascalCase, zoals `ComputerName` en `DesiredValue`.

## MVP tegenover extra's

Dit is overgenomen uit het goedgekeurde voorstel en wijkt daar niet van af. Bouw **niets** uit de extra's tot het MVP volledig werkt en getest is, met één uitzondering: de CI-pijplijn (extra 1 hieronder) is de enige extra die vóór het MVP gebouwd wordt, in stap 3. De reden is dat ze vanaf dan bij elke push alle tests draait en zo de kwaliteit van alle volgende stappen bewaakt; achteraf gebouwd zou ze die bescherming net missen.

MVP, de acht punten uit het voorstel:

1. Configuratiebestand (`.psd1`) met serverlijst, basisinstellingen, rollen en conflictregels.
2. Vier soorten instellingen als losse onderdelen: services, software, firewallregels en registerwaarden, beperkt tot HKLM.
3. Scannen en vergelijken, gelijktijdig over alle servers met een limiet op gelijktijdige verbindingen, met de twee vergelijkingsmodi en ernstniveaus, en doorlopend bij een onbereikbare server.
4. Rapportage als PowerShell-objecten, exporteerbaar naar CSV of JSON, met het nalevingspercentage per server en voor het hele park.
5. Rechtzetten in de berekende afhankelijkheidsvolgorde, met een waarschuwing bij circulaire afhankelijkheden.
6. Veiligheidsmechanismen: `-WhatIf`, `-Confirm` en een beschermde lijst.
7. Centrale logging en foutafhandeling.
8. Pester-tests met nagebootste serverantwoorden, die draaien zonder actief lab.

Extra's, de zeven uit het voorstel:

1. GitHub Actions-workflow die de Pester-tests uitvoert bij elke push. **Deze bouwen we vroeg**, in stap 3, omdat ze de rest van het project beschermt. Ze blijft wel een extra: ze maakt geen deel uit van de MVP-definitie hierboven.
2. Momentopname voor elke correctie, om wijzigingen te kunnen terugdraaien.
3. Extra soorten instellingen: lokale gebruikers, geplande taken, Windows-onderdelen, bestanden en mappen.
4. Scangeschiedenis met de evolutie van het percentage correcte servers.
5. HTML-rapportage per server en per rol.
6. Basisconfiguratie automatisch genereren vanaf een referentieserver.
7. WinRM beveiligen via HTTPS in plaats van TrustedHosts.

## Werkwijze

Werk per opdracht, niet vooruit. Als iets uit een latere stap nodig lijkt, zeg dat en wacht. Na elke afgewerkte opdracht: `./build.ps1 -Task CI` groen krijgen, committen op `dev` met een duidelijke boodschap, en een korte uitleg geven die in `Docs/logboek.md` kan. Mergen naar `main` gebeurt pas als de hele stap af is, en enkel als de student erom vraagt.
