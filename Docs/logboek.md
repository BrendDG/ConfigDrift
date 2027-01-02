# Logboek ConfigDrifthttps://canvas.ehb.be/

Dit logboek legt per onderdeel uit wat het doet, waarom het zo gebouwd is en wat ik niet gekozen heb. De teksten bij de onderdelen zijn opgesteld met Claude Code en door mij nagelezen. De uitgebreide documentatie staat in [README.md](../README.md), de opzet van het testlab in [LAB.md](../LAB.md). Hoe ik Claude Code gebruikt heb, staat in de README.

De grijze blokken met "Feitelijke gegevens" komen rechtstreeks uit de repo.

## 1. Moduleskelet

- Wat doet dit onderdeel?
  - De basis van de module: een manifest met naam en versie, en een `.psm1` die alle functies laadt. Enkel de functies uit `Public/` zijn zichtbaar voor de gebruiker.
- Waarom is het zo gebouwd?
  - Elke functie staat in een eigen bestand met dezelfde naam. De module kijkt zelf welke bestanden er zijn, dus een nieuwe functie toevoegen is enkel een bestand toevoegen.
- Welk alternatief heb ik niet gekozen, en waarom niet?
  - Een vaste lijst met functienamen in het manifest. Die moet je bij elke nieuwe functie bijwerken, en als je dat vergeet, bestaat de functie wel maar kan niemand ze gebruiken.

> **Feitelijke gegevens**
>
> Bestanden:
>
> - `.gitignore`
> - `ConfigDrift/ConfigDrift.psd1`
> - `ConfigDrift/ConfigDrift.psm1`
> - `Tests/Module.Tests.ps1`
>
> Commits:
>
> - 8 december: `chore: voeg mappenstructuur van de module toe`
> - 8 december: `chore: voeg gitignore toe voor logbestanden en geheimen`
> - 8 december: `chore(kern): laad functies uit Private en Public op basis van bestanden`
> - 8 december: `chore: voeg modulemanifest met versie 0.1.0 toe`
> - 8 december: `chore: verwijder gitkeep uit mappen die nu bestanden bevatten`
> - 11 december: `test(kern): bewaak dat enkel vier functies publiek zijn`

## 2. Centrale logging

- Wat doet dit onderdeel?
  - Schrijft elke melding met tijdstip en niveau (Info, Warning of Error) naar één logbestand en naar het scherm.
- Waarom is het zo gebouwd?
  - Alles loopt via één functie, dus elke regel ziet er hetzelfde uit. Op het scherm gaan de meldingen via de gewone kanalen van PowerShell, zodat de gebruiker ze kan tonen, verbergen of opvangen. Lukt het schrijven naar het bestand niet, dan komt er een waarschuwing en gaat de scan door.
- Welk alternatief heb ik niet gekozen, en waarom niet?
  - `Write-Host`. Die tekst kan je niet apart filteren per niveau, en een gebruiker kan ze niet opvangen als waarschuwing of fout.

> **Feitelijke gegevens**
>
> Bestanden:
>
> - `ConfigDrift/Private/Get-ConfigDriftLogSetting.ps1`
> - `ConfigDrift/Private/Initialize-ConfigDriftLog.ps1`
> - `ConfigDrift/Private/Set-ConfigDriftLogSetting.ps1`
> - `ConfigDrift/Private/Write-ConfigDriftLog.ps1`
> - `Tests/Private/Get-ConfigDriftLogSetting.Tests.ps1`
> - `Tests/Private/Set-ConfigDriftLogSetting.Tests.ps1`
> - `Tests/Private/Write-ConfigDriftLog.Tests.ps1`
>
> Commits:
>
> - 8 december: `feat(logging): voeg instelbaar logpad en minimumniveau toe`
> - 8 december: `feat(logging): voeg centrale logfunctie toe`
> - 8 december: `test(logging): dek het lezen en zetten van de loginstelling af`
> - 8 december: `test(logging): dek wegschrijven, minimumniveau en schrijffouten af`
> - 8 december: `docs: stem meldingsstromen en interne logfuncties af in claude.md`
> - 14 december: `fix(logging): blijf loggen tijdens een droogloop`
> - 31 december: `feat(logging): laat een regel altijd toe, los van het minimumniveau`
> - 31 december: `refactor(logging): neem de loginstelling op één plek over`

## 3. Buildscript en CI-pijplijn

- Wat doet dit onderdeel?
  - `build.ps1` controleert het manifest en draait alle tests. GitHub Actions voert hetzelfde script uit bij elke push en elke pull request.
- Waarom is het zo gebouwd?
  - Alle controles staan in `build.ps1` en niet in de workflow. Een rode build kan ik dus op mijn eigen pc naspelen met hetzelfde commando. Bij een fout eindigt het script met exitcode 1, want anders blijft de pijplijn groen terwijl er iets stuk is.
- Welk alternatief heb ik niet gekozen, en waarom niet?
  - De controles in het YAML-bestand zelf zetten. Dan kan ik ze niet op mijn pc draaien. Ook Linux viel af: Pester kan enkel commando's nabootsen die bestaan, en de plugins gebruiken Windows-commando's.

> **Feitelijke gegevens**
>
> Bestanden:
>
> - `.github/workflows/ci.yml`
> - `build.ps1`
>
> Commits:
>
> - 8 december: `docs: noem de ci-pijplijn als enige extra voor het mvp`
> - 8 december: `ci: voeg buildscript met taken voor manifest, tests en ci toe`
> - 8 december: `ci: voeg github actions-workflow toe die build.ps1 aanroept`
> - 8 december: `docs: voeg statusbadge van de ci-workflow toe aan de readme`

## 4. Configuratie inlezen en valideren

- Wat doet dit onderdeel?
  - Leest het `.psd1`-bestand in en controleert het. `Test-ConfigDriftConfiguration` toont alle fouten tegelijk, `Get-ConfigDriftConfiguration` geeft de configuratie terug of stopt met een fout.
- Waarom is het zo gebouwd?
  - Fouten komen boven voor er iets op een server gebeurt. PowerShell leest een `.psd1` als gegevens, dus er kan geen code uit het bestand uitgevoerd worden. Een sleutel zoals `Registry:HKLM:\SOFTWARE` wordt gesplitst op de eerste dubbele punt, omdat een registerpad er zelf ook een bevat.
- Welk alternatief heb ik niet gekozen, en waarom niet?
  - JSON of YAML. Die zijn even leesbaar, maar `.psd1` hoort bij PowerShell en heeft geen omzetting nodig. Ook stoppen bij de eerste fout viel af, want dan moet je het bestand telkens opnieuw controleren.

> **Feitelijke gegevens**
>
> Bestanden:
>
> - `Config/lab.psd1`
> - `ConfigDrift/Private/Get-ConfigDriftConfigurationProblem.ps1`
> - `ConfigDrift/Private/Get-ConfigDriftKeyProblem.ps1`
> - `ConfigDrift/Private/Get-ConfigDriftResourceProblem.ps1`
> - `ConfigDrift/Private/Import-ConfigDriftConfiguration.ps1`
> - `ConfigDrift/Private/New-ConfigDriftProblem.ps1`
> - `ConfigDrift/Private/Split-ConfigDriftKey.ps1`
> - `ConfigDrift/Public/Get-ConfigDriftConfiguration.ps1`
> - `ConfigDrift/Public/Test-ConfigDriftConfiguration.ps1`
> - `Tests/Private/Get-ConfigDriftConfigurationProblem.Tests.ps1`
> - `Tests/Private/Split-ConfigDriftKey.Tests.ps1`
> - `Tests/Public/Get-ConfigDriftConfiguration.Tests.ps1`
> - `Tests/Public/Test-ConfigDriftConfiguration.Tests.ps1`
> - `Tests/Fixtures/` (12 testconfiguraties)
>
> Commits:
>
> - 10 december: `docs(config): voeg voorbeeldconfiguratie van het lab toe`
> - 10 december: `feat(config): splits sleutels op de eerste dubbele punt`
> - 10 december: `test(config): dek het splitsen van sleutels af`
> - 10 december: `feat(config): voeg validatieregels voor de configuratie toe`
> - 10 december: `test(config): dek de validatieregels af`
> - 10 december: `feat(config): toon alle configuratieproblemen in één overzicht`
> - 10 december: `feat(config): lees een gevalideerde configuratie in als object`
> - 10 december: `test(config): voeg een geldig bestand en een bestand per fout toe`
> - 10 december: `test(config): dek de twee publieke configuratiefuncties af`
> - 10 december: `docs: vul de interne configuratiefuncties aan in claude.md`
> - 31 december: `docs(config): vul de help van de configuratiefuncties aan`

## 5. Basis en rollen samenvoegen

- Wat doet dit onderdeel?
  - Maakt voor één server de lijst met gewenste instellingen: eerst de basis, dan de rollen erbovenop. Bij elke instelling wordt bijgehouden waar ze vandaan komt.
- Waarom is het zo gebouwd?
  - De volgorde ligt vast: een rol wint van de basis, en bij twee botsende rollen wint de laatst vermelde. Zo kan je het resultaat aflezen uit het bestand. Botsen twee rollen, dan volgt een waarschuwing, want dat is vaak een vergissing.
- Welk alternatief heb ik niet gekozen, en waarom niet?
  - Veld per veld samenvoegen. Dan moet je in meerdere blokken kijken om te weten wat er geldt. Nu vervangt een rol de hele instelling. Ook stoppen bij een botsing viel af, want dan blokkeert één conflict de hele scan.

> **Feitelijke gegevens**
>
> Bestanden:
>
> - `ConfigDrift/Private/Get-ConfigDriftResourceKey.ps1`
> - `ConfigDrift/Private/Merge-ConfigDriftDesiredState.ps1`
> - `ConfigDrift/Private/Test-ConfigDriftResourceEqual.ps1`
> - `Tests/Private/Get-ConfigDriftResourceKey.Tests.ps1`
> - `Tests/Private/Merge-ConfigDriftDesiredState.Tests.ps1`
> - `Tests/Private/Test-ConfigDriftResourceEqual.Tests.ps1`
>
> Commits:
>
> - 10 december: `feat(config): leid de sleutel van een instelling af`
> - 10 december: `feat(config): vergelijk de inhoud van twee instellingen`
> - 10 december: `feat(config): voeg basis en rollen samen per server`
> - 10 december: `test(config): dek samenvoegen, voorrang en herkomst af`
> - 10 december: `docs(config): beschrijf de voorrangsregel in de voorbeeldconfiguratie`
> - 10 december: `docs: vul de interne samenvoegfuncties aan in claude.md`

## 6. Plugins vinden en controleren

- Wat doet dit onderdeel?
  - Zoekt in de map `Plugins/` welke soorten instellingen er zijn, en controleert of elke plugin de functies `Get`, `Test` en `Set` heeft.
- Waarom is het zo gebouwd?
  - De kern leidt de namen af uit de mapnaam en kent geen enkele plugin bij naam. Een nieuw type toevoegen vraagt dus geen wijziging aan de kern. Ontbreekt er een functie, dan mislukt het importeren meteen en niet pas halverwege een scan.
- Welk alternatief heb ik niet gekozen, en waarom niet?
  - Een vaste lijst met types in de kern. Die moet je bij elk nieuw type aanpassen, en dan is de module niet echt uitbreidbaar.

> **Feitelijke gegevens**
>
> Bestanden:
>
> - `ConfigDrift/Private/Get-ConfigDriftPlugin.ps1`
> - `Tests/Plugins/ServerFunction.Tests.ps1`
> - `Tests/Private/Get-ConfigDriftPlugin.Tests.ps1`
>
> Commits:
>
> - 11 december: `feat(kern): vind plugins via de mappen en controleer het contract`
> - 11 december: `test(kern): dek het vinden en controleren van plugins af`
> - 11 december: `test(kern): controleer dat serverfuncties onder powershell 5.1 werken`
> - 14 december: `feat(kern): vind een optionele voorbereidingsfunctie per plugin`

## 7. Registerplugin

- Wat doet dit onderdeel?
  - Leest registerwaarden uit, vergelijkt ze met de configuratie en kan ze rechtzetten. Beperkt tot `HKLM`.
- Waarom is het zo gebouwd?
  - Enkel de gevraagde waarden worden gelezen, en in modus Strict ook de andere waarden in dezelfde sleutel. Een leesfout stopt niets, maar komt terug als `Error`. Een registersleutel wordt enkel aangemaakt als ze nog niet bestaat, want ze opnieuw aanmaken met `-Force` wist alle waarden erin.
- Welk alternatief heb ik niet gekozen, en waarom niet?
  - Ook `HKCU` ondersteunen. Op afstand is dat het profiel van het account waarmee je verbindt, en niet dat van een gebruiker van de server.

> **Feitelijke gegevens**
>
> Bestanden:
>
> - `ConfigDrift/Plugins/Registry/Get-ConfigDriftRegistryState.ps1`
> - `ConfigDrift/Plugins/Registry/Set-ConfigDriftRegistryState.ps1`
> - `ConfigDrift/Plugins/Registry/Test-ConfigDriftRegistryState.ps1`
> - `Tests/Plugins/Registry/Get-ConfigDriftRegistryState.Tests.ps1`
> - `Tests/Plugins/Registry/RegistryStrict.Tests.ps1`
> - `Tests/Plugins/Registry/Set-ConfigDriftRegistryState.Tests.ps1`
> - `Tests/Plugins/Registry/Test-ConfigDriftRegistryState.Tests.ps1`
>
> Commits:
>
> - 11 december: `feat(registry): lees registerwaarden uit op de server`
> - 11 december: `feat(registry): zet gewenst en werkelijk om in bevindingen`
> - 11 december: `feat(registry): zet een registerwaarde recht met steun voor whatif`
> - 11 december: `test(registry): dek lezen, vergelijken en rechtzetten af`
> - 11 december: `refactor(registry): haal het vergelijken uit de registerplugin`
> - 11 december: `feat(registry): meld in strikte modus ook onverwachte waarden`
> - 11 december: `test(registry): dek de strikte modus af`

## 8. Vergelijkingsmotor en ernstniveaus

- Wat doet dit onderdeel?
  - Legt gewenst en werkelijk naast elkaar en geeft per instelling een toestand (`Compliant`, `Drifted`, `Missing`, `Unexpected` of `Error`), een ernst en één zin over het verschil.
- Waarom is het zo gebouwd?
  - Er is één motor voor alle plugins, dus de regels staan op één plek en betekenen overal hetzelfde. Een plugin zegt enkel welke velden vergeleken worden. Geeft een server geen antwoord, dan is dat `Error` en niet `Missing`, want geen antwoord bewijst niet dat iets ontbreekt.
- Welk alternatief heb ik niet gekozen, en waarom niet?
  - Elke plugin zelf laten vergelijken. Dan staan dezelfde regels vier keer in de code en kunnen ze uit elkaar groeien. Ook altijd Strict viel af, want dan verdwijnen de echte problemen tussen de standaardonderdelen van Windows.

> **Feitelijke gegevens**
>
> Bestanden:
>
> - `ConfigDrift/Private/Compare-ConfigDriftResource.ps1`
> - `ConfigDrift/Private/Get-ConfigDriftDefaultSeverity.ps1`
> - `ConfigDrift/Private/Test-ConfigDriftValueEqual.ps1`
> - `Tests/Private/Compare-ConfigDriftResource.Tests.ps1`
> - `Tests/Private/Get-ConfigDriftDefaultSeverity.Tests.ps1`
> - `Tests/Private/Test-ConfigDriftValueEqual.Tests.ps1`
>
> Commits:
>
> - 11 december: `feat(kern): leg de standaard ernstniveaus vast in één tabel`
> - 11 december: `feat(kern): vergelijk een gewenste met een werkelijke waarde`
> - 11 december: `feat(kern): voeg vergelijkingsmotor met strikte en soepele modus toe`
> - 11 december: `test(kern): dek de vergelijkingsmotor af los van elke plugin`
> - 11 december: `docs: beschrijf de vergelijkingsmotor in claude.md`
> - 11 december: `fix(kern): laat het jobnummer van remoting weg uit de waarden`

## 9. Scan over meerdere servers

- Wat doet dit onderdeel?
  - Leest de configuratie, maakt verbinding met alle servers, haalt per type de werkelijke toestand op en laat die vergelijken.
- Waarom is het zo gebouwd?
  - Per server is er één sessie die voor alle types hergebruikt wordt. Per type is er één `Invoke-Command` over alle servers tegelijk, met een limiet. Een server die uitstaat, stopt de scan niet: zijn instellingen krijgen `Error`. De sessies worden altijd gesloten, ook na een fout.
- Welk alternatief heb ik niet gekozen, en waarom niet?
  - De servers één voor één scannen, want dat wordt traag bij veel servers. Eerst was er ook een versie met een aparte job per server. Die is vervangen door één `Invoke-Command`, waarbij elke server zijn eigen lijst uit een meegestuurde tabel haalt.

> **Feitelijke gegevens**
>
> Bestanden:
>
> - `ConfigDrift/Private/Get-ConfigDriftActualState.ps1`
> - `ConfigDrift/Private/Invoke-ConfigDriftScan.ps1`
> - `ConfigDrift/Private/New-ConfigDriftErrorFinding.ps1`
> - `ConfigDrift/Private/New-ConfigDriftSession.ps1`
> - `Tests/Integration/Scan.Tests.ps1`
> - `Tests/Private/Get-ConfigDriftActualState.Tests.ps1`
> - `Tests/Private/Invoke-ConfigDriftScan.Tests.ps1`
>
> Commits:
>
> - 11 december: `feat(kern): open één sessie per server en vang uitval op`
> - 11 december: `feat(kern): haal de toestand van alle servers tegelijk op`
> - 11 december: `feat(kern): maak bevindingen voor wat niet gecontroleerd is`
> - 11 december: `feat(kern): voeg de scan over alle servers toe`
> - 11 december: `test(kern): dek de scan af met nagebootste servers`
> - 11 december: `test(lab): voeg integratietest van de scan toe`
> - 11 december: `docs: beschrijf de scan en het rapport`
> - 11 december: `refactor(kern): doe per soort één invoke-command over alle sessies`
> - 11 december: `refactor(kern): maak de scan een interne functie`
> - 11 december: `docs: stem de scan en het rapport af op vier publieke functies`
> - 14 december: `fix(kern): sluit sessies ook tijdens een droogloop`

## 10. Rapport en nalevingspercentage

- Wat doet dit onderdeel?
  - `Get-ConfigDriftReport` start de scan en geeft een rapport terug: aantallen per toestand, per server en per type, het nalevingspercentage en alle bevindingen.
- Waarom is het zo gebouwd?
  - Het rapport bestaat uit objecten, zodat je het kan filteren of bewaren als CSV of JSON. `Error` telt niet mee in het percentage, want van die instellingen is niet geweten of ze kloppen. Het aantal staat er wel apart bij. Zijn er enkel fouten, dan blijft het percentage leeg.
- Welk alternatief heb ik niet gekozen, en waarom niet?
  - `Error` meetellen als fout. Dan daalt de score omdat een server uitstaat, terwijl die misschien helemaal in orde is.

> **Feitelijke gegevens**
>
> Bestanden:
>
> - `ConfigDrift/Private/Measure-ConfigDriftFinding.ps1`
> - `ConfigDrift/Public/Get-ConfigDriftReport.ps1`
> - `Tests/Public/Get-ConfigDriftReport.Tests.ps1`
>
> Commits:
>
> - 11 december: `feat(rapport): vat bevindingen samen met nalevingspercentage`
> - 11 december: `test(rapport): dek de samenvatting en het percentage af`
> - 11 december: `feat(rapport): maak het rapport de publieke ingang van de scan`
> - 31 december: `docs(rapport): vul de help van het rapport aan`

## 11. Serviceplugin

- Wat doet dit onderdeel?
  - Controleert of een service draait en welk opstarttype ze heeft, en kan ze starten, stoppen of het opstarttype wijzigen.
- Waarom is het zo gebouwd?
  - Een service die anders staat dan gewenst is `Drifted`, een service die niet bestaat is `Missing`. Het eerste kan de tool herstellen, het tweede niet. Voor deze plugin moest er niets in de kern wijzigen, en dat bewijst dat het plugincontract werkt.
- Welk alternatief heb ik niet gekozen, en waarom niet?
  - `Win32_Service` om het opstarttype te lezen. Die zegt `Auto`, terwijl `Set-Service` het woord `Automatic` verwacht. `Get-Service` gebruikt dezelfde woorden als `Set-Service`. Services die van een andere afhangen, worden ook niet mee gestopt, want dat zou meer stilleggen dan gevraagd.

> **Feitelijke gegevens**
>
> Bestanden:
>
> - `ConfigDrift/Plugins/Service/Get-ConfigDriftServiceState.ps1`
> - `ConfigDrift/Plugins/Service/Set-ConfigDriftServiceState.ps1`
> - `ConfigDrift/Plugins/Service/Test-ConfigDriftServiceState.ps1`
> - `Tests/Plugins/Service/Get-ConfigDriftServiceState.Tests.ps1`
> - `Tests/Plugins/Service/Set-ConfigDriftServiceState.Tests.ps1`
> - `Tests/Plugins/Service/Test-ConfigDriftServiceState.Tests.ps1`
>
> Commits:
>
> - 12 december: `feat(service): zet gewenst en werkelijk om in bevindingen`
> - 12 december: `feat(service): start, stop en wijzig het opstarttype met whatif`
> - 12 december: `test(service): dek lezen, vergelijken en rechtzetten af`
> - 12 december: `docs(config): gebruik services die op server core bestaan`
> - 12 december: `feat(service): lees status en opstarttype uit op de server`
> - 12 december: `fix(config): vervang spooler door remoteregistry, die op server core bestaat`

## 12. Beschermde lijst

- Wat doet dit onderdeel?
  - Bepaalt welke instellingen nooit gecorrigeerd mogen worden. Ze worden wel gescand en gemeld.
- Waarom is het zo gebouwd?
  - De controle gebeurt op één plek voor alle types, dus elke nieuwe plugin krijgt ze vanzelf. De firewallregels van WinRM zijn in de code zelf beschermd. Via die regels bereikt de tool de server: schakelt ze die uit, dan kan ze haar eigen fout niet meer herstellen.
- Welk alternatief heb ik niet gekozen, en waarom niet?
  - WinRM enkel in het configuratiebestand beschermen. Eén vergeten regel of tikfout zou dan volstaan om alle servers tegelijk af te sluiten.

> **Feitelijke gegevens**
>
> Bestanden:
>
> - `ConfigDrift/Private/Test-ConfigDriftProtected.ps1`
> - `Tests/Private/Test-ConfigDriftProtected.Tests.ps1`
>
> Commits:
>
> - 12 december: `feat(kern): bepaal welke bevindingen beschermd zijn, winrm altijd`
> - 12 december: `feat(kern): vul protected centraal in voor elke bevinding`

## 13. Firewallplugin

- Wat doet dit onderdeel?
  - Controleert of firewallregels bestaan en ingeschakeld zijn, en of richting, actie, protocol en poort kloppen. Kan regels aanmaken, aanpassen en uitschakelen.
- Waarom is het zo gebouwd?
  - Enkel wat in de configuratie staat, wordt vergeleken. Met enkel een naam telt dus enkel de naam, en of de regel aanstaat. Een ontbrekende regel wordt pas aangemaakt als richting, actie, protocol en poort opgegeven zijn, want anders zou er te veel opengezet worden.
- Welk alternatief heb ik niet gekozen, en waarom niet?
  - Onverwachte regels verwijderen. Ze worden enkel uitgeschakeld, zodat je een vergissing met één commando kan terugdraaien.

> **Feitelijke gegevens**
>
> Bestanden:
>
> - `ConfigDrift/Plugins/Firewall/Get-ConfigDriftFirewallState.ps1`
> - `ConfigDrift/Plugins/Firewall/Set-ConfigDriftFirewallState.ps1`
> - `ConfigDrift/Plugins/Firewall/Test-ConfigDriftFirewallState.ps1`
> - `Tests/Plugins/Firewall/Get-ConfigDriftFirewallState.Tests.ps1`
> - `Tests/Plugins/Firewall/Set-ConfigDriftFirewallState.Tests.ps1`
> - `Tests/Plugins/Firewall/Test-ConfigDriftFirewallState.Tests.ps1`
>
> Commits:
>
> - 12 december: `feat(firewall): lees regels met poort en protocol uit op de server`
> - 12 december: `feat(firewall): zet gewenst en werkelijk om in bevindingen`
> - 12 december: `feat(firewall): zet een regel recht en weiger beschermde regels`
> - 12 december: `test(firewall): dek bescherming, ontbrekende, afwijkende en onverwachte regels af`
> - 12 december: `docs(config): voeg firewallregels en beschermde service toe`
> - 31 december: `feat(firewall): geef de nieuwe toestand van een uitgeschakelde regel terug`

## 14. Softwareplugin en Chocolatey

- Wat doet dit onderdeel?
  - Controleert welke programma's geïnstalleerd zijn en in welke versie, en installeert of verwijdert ze met Chocolatey. Ontbreekt Chocolatey op een server, dan wordt het eerst geïnstalleerd.
- Waarom is het zo gebouwd?
  - Het register bepaalt of iets aanwezig is, want daar staat ook wat met de hand geïnstalleerd is. Chocolatey bepaalt de versie. De namen verschillen, dus staat de koppeling in de configuratie. Bij het testen op web2 overschreef het installatiescript van Chocolatey een variabele van de functie. Daarom draait het nu afgeschermd.
- Welk alternatief heb ik niet gekozen, en waarom niet?
  - Enkel Chocolatey gebruiken. Dan blijft software die met de hand geïnstalleerd is onzichtbaar, en dat is net de drift die de tool moet vinden. Enkel het register viel af omdat elk programma zijn versie anders schrijft.

> **Feitelijke gegevens**
>
> Bestanden:
>
> - `ConfigDrift/Plugins/Software/Get-ConfigDriftSoftwareState.ps1`
> - `ConfigDrift/Plugins/Software/Initialize-ConfigDriftSoftwareState.ps1`
> - `ConfigDrift/Plugins/Software/Set-ConfigDriftSoftwareState.ps1`
> - `ConfigDrift/Plugins/Software/Test-ConfigDriftSoftwareState.ps1`
> - `Tests/Plugins/Software/Get-ConfigDriftSoftwareState.Tests.ps1`
> - `Tests/Plugins/Software/Initialize-ConfigDriftSoftwareState.Tests.ps1`
> - `Tests/Plugins/Software/Set-ConfigDriftSoftwareState.Tests.ps1`
> - `Tests/Plugins/Software/Test-ConfigDriftSoftwareState.Tests.ps1`
>
> Commits:
>
> - 14 december: `feat(software): spoor software op via het register, versie via chocolatey`
> - 14 december: `feat(software): zet gewenst en werkelijk om in bevindingen`
> - 14 december: `feat(software): installeer en verwijder pakketten met chocolatey`
> - 14 december: `feat(software): installeer chocolatey als bootstrapstap`
> - 14 december: `test(software): dek register, chocolatey, bescherming en whatif af`
> - 14 december: `docs(config): koppel chocolatey-namen aan registerpatronen`
> - 14 december: `fix(software): voer het installatiescript van chocolatey afgeschermd uit`
> - 31 december: `feat(software): lees ook de versie uit het register, enkel ter informatie`
>
> Gemeten tijdens de spike op web1:
>
> - Naam bij Chocolatey: `7zip`. Naam in het register: `7-Zip 26.06 (x64)`.
> - Versie bij Chocolatey: `26.6.0`. Versie in het register: `26.06`.

## 15. Volgorde van de correcties

- Wat doet dit onderdeel?
  - Bepaalt per server in welke volgorde de afwijkingen rechtgezet worden, op basis van `DependsOn` in de configuratie.
- Waarom is het zo gebouwd?
  - Dit gebeurt met het algoritme van Kahn. Wat op niets wacht, komt eerst. Daarna komt wat daarop wachtte. Blijft er iets over, dan wachten instellingen op elkaar: een kring. De melding noemt dan de sleutels in die kring.
- Welk alternatief heb ik niet gekozen, en waarom niet?
  - Een vaste volgorde per type, bijvoorbeeld altijd eerst software. Afhankelijkheden zitten tussen instellingen en niet tussen types. Een kring automatisch doorbreken viel ook af, want de tool kan niet weten welke afhankelijkheid fout is.

> **Feitelijke gegevens**
>
> Bestanden:
>
> - `ConfigDrift/Private/Resolve-ConfigDriftOrder.ps1`
> - `Tests/Private/Resolve-ConfigDriftOrder.Tests.ps1`
>
> Commits:
>
> - 14 december: `feat(kern): bepaal de correctievolgorde met het algoritme van kahn`
> - 14 december: `test(kern): dek de zeven gevallen van de sortering af`

## 16. Afwijkingen rechtzetten

- Wat doet dit onderdeel?
  - `Repair-ConfigDrift` zet afwijkingen recht in de juiste volgorde, toont per instelling hoe het afliep en scant daarna opnieuw.
- Waarom is het zo gebouwd?
  - Bij `-WhatIf` wordt geen enkele `Set`-functie opgeroepen. De droogloop hangt dus niet af van hoe een plugin geschreven is. Met `-Confirm` komt er enkel een vraag bij ernst High en Critical. Mislukt een correctie, dan gaan de andere door, behalve wat op de mislukte wacht.
- Welk alternatief heb ik niet gekozen, en waarom niet?
  - `-WhatIf` gewoon doorgeven aan de plugins. Eén plugin die het vergeet, zou dan toch iets wijzigen.

> **Feitelijke gegevens**
>
> Bestanden:
>
> - `ConfigDrift/Private/Invoke-ConfigDriftCorrection.ps1`
> - `ConfigDrift/Private/New-ConfigDriftCorrectionResult.ps1`
> - `ConfigDrift/Private/Test-ConfigDriftHighImpact.ps1`
> - `ConfigDrift/Public/Repair-ConfigDrift.ps1`
> - `Tests/Private/Test-ConfigDriftHighImpact.Tests.ps1`
> - `Tests/Public/Repair-ConfigDrift.Tests.ps1`
>
> Commits:
>
> - 14 december: `feat(correctie): bepaal welke correcties bevestiging vragen`
> - 14 december: `feat(correctie): beschrijf de uitkomst van elke correctie als object`
> - 14 december: `feat(correctie): voer één correctie uit via de plugin op de server`
> - 14 december: `feat(correctie): zet afwijkingen recht in de berekende volgorde`
> - 14 december: `test(correctie): dek volgorde, bescherming, fouten, whatif en pijplijn af`
> - 14 december: `docs: vul de correctiefuncties en de voorbereidingsfunctie aan in claude.md`
> - 31 december: `docs(correctie): vul de help van het rechtzetten aan`

## 17. Vorige waarde loggen

- Wat doet dit onderdeel?
  - Schrijft bij elke correctie de vorige en de nieuwe waarde in het log, samen met server, instelling en resultaat. Zo kan je ze met de hand terugdraaien.
- Waarom is het zo gebouwd?
  - De waarden staan er als JSON: leesbaar voor een mens, en PowerShell kan ze weer inlezen. Deze regels komen altijd in het log, ook als het minimumniveau hoger staat. Waarden waarvan de naam op een wachtwoord wijst, worden verborgen.
- Welk alternatief heb ik niet gekozen, en waarom niet?
  - Een gewone zin zoals "gewijzigd van Test naar Prod". Daaruit weet je het type niet meer, en bij een firewallregel met meerdere velden is het onduidelijk wat er precies stond.

> **Feitelijke gegevens**
>
> Bestanden:
>
> - `ConfigDrift/Private/ConvertTo-ConfigDriftValueText.ps1`
> - `ConfigDrift/Private/Write-ConfigDriftCorrectionLog.ps1`
> - `Tests/Private/ConvertTo-ConfigDriftValueText.Tests.ps1`
>
> Commits:
>
> - 31 december: `feat(logging): zet een waarde om naar eenduidige tekst zonder geheimen`
> - 31 december: `feat(correctie): log de vorige en de nieuwe waarde van elke correctie`
> - 31 december: `test(correctie): dek de vorige waarde in log, uitvoer en droogloop af`

## 18. Momentopname en terugzetten

- Wat doet dit onderdeel?
  - `Repair-ConfigDrift` bewaart vlak vóór elke correctie de vorige toestand in een momentopname. `Restore-ConfigDrift` leest dat bestand in en zet registerwaarden en firewallregels terug.
- Waarom is het zo gebouwd?
  - Er wordt eerst bewaard en dan pas gewijzigd. Lukt het bewaren niet, dan gaat de correctie niet door, want ze zou niet terug te draaien zijn. De waarden komen uit dezelfde hulpfunctie als het log. Terugzetten gebeurt in omgekeerde volgorde en via de bestaande `Set`-functies van de plugins, en respecteert ook de beschermde lijst.
- Welk alternatief heb ik niet gekozen, en waarom niet?
  - Ook software terugzetten. De momentopname kent enkel naam en versie. De oude versie is misschien niet meer te krijgen, en de installatiekeuzes zijn nergens bewaard. Het resultaat kan dus anders zijn dan voordien. Software wordt wel bewaard, maar terugzetten wordt geweigerd met die reden.

> **Feitelijke gegevens**
>
> Bestanden:
>
> - `ConfigDrift/Public/Restore-ConfigDrift.ps1`
> - `ConfigDrift/Private/New-ConfigDriftSnapshotPath.ps1`
> - `ConfigDrift/Private/Write-ConfigDriftSnapshot.ps1`
> - `ConfigDrift/Private/Import-ConfigDriftSnapshot.ps1`
> - `ConfigDrift/Private/ConvertTo-ConfigDriftRecordText.ps1`
> - `ConfigDrift/Plugins/Registry/Get-ConfigDriftRegistryRestoreLimit.ps1`
> - `ConfigDrift/Plugins/Firewall/Get-ConfigDriftFirewallRestoreLimit.ps1`
> - `ConfigDrift/Plugins/Software/Get-ConfigDriftSoftwareRestoreLimit.ps1`
> - `Tests/Public/Restore-ConfigDrift.Tests.ps1`

## DSC, Group Policy en winget

In mijn [voorstel](../VOORSTEL.md#overwogen-en-niet-weerhouden) staat waarom ik deze drie tools niet gebruik. Op 2 januari 2027, na het bouwen, heb ik ze op web1 nagekeken om die keuze te toetsen.

### PowerShell DSC

- Wat heb ik geprobeerd?
  - Op 2 januari 2027 beschreef ik in DSC twee instellingen voor web1: de service W32Time en de registerwaarde Environment met waarde Prod. Daarna zette ik Environment op web1 op Test en opende ik poort 4444 met een firewallregel die ik nergens beschreven had. Ik liet DSC controleren met `Test-DscConfiguration`, en daarna ConfigDrift met `Config/lab.psd1`.
- Wat zag ik?
  - DSC gaf `InDesiredState: False`, met één instelling in orde en één niet. Bij het omzetten naar een MOF-bestand kwam er een foutmelding over een ontbrekend taalbestand, maar het bestand werd wel gemaakt. ConfigDrift meldde Environment als `Drifted` (waarde is 'Test', verwacht 'Prod'), W32Time als `Compliant` en de firewallregel als `Unexpected` met ernst High. In de lijst van `Get-DscResource` op web1 stond niets voor de firewall.
- Wat miste ik tegenover deze module?
  - DSC zag de foute registerwaarde, maar meldde de open poort niet: het controleert enkel wat beschreven is. ConfigDrift meldt ze wel, omdat de firewall in `lab.psd1` op Strict staat. Ik moest ook eerst een MOF-bestand maken, en ik kreeg geen ernstniveau. DSC kan met extra modules uitgebreid worden, maar dat heb ik niet geprobeerd.

### Group Policy

- Wat heb ik geprobeerd?
  - Op 2 januari 2027 keek ik op web1 na of de server in een domein zit, welk beleid er toegepast is (`gpresult /r /scope computer`) en welke beheertools er zijn. Ik heb zelf geen beleid ingesteld.
- Wat zag ik?
  - Web1 zit niet in een domein, maar in de werkgroep WORKGROUP. Er was geen enkel beleid toegepast: het lokale beleid bestaat, maar is leeg. Het bestand `gpedit.msc` staat op de server, maar ik heb niet geprobeerd het te openen. Het commando `Get-GPO` is er niet.
- Wat miste ik tegenover deze module?
  - Group Policy centraal verdelen over meerdere servers gaat via een domein, en dat heb ik niet. Zonder domein blijft enkel het lokale beleid over, dat je per server apart instelt. ConfigDrift beheert alle servers vanuit één bestand, ook in een werkgroep, en rapporteert per server wat afwijkt.

### winget

- Wat heb ik geprobeerd?
  - Op 2 januari 2027 vroeg ik op web1 (Windows Server 2025, Server Core) via remoting de versie van winget op, en zocht ik het pakket waar winget in zit. Ter vergelijking vroeg ik ook de versie van winget op mijn eigen pc en die van Chocolatey op web1.
- Wat zag ik?
  - Op mijn pc antwoordde winget met versie 1.30.320. Op web1 werd `winget` niet herkend als commando. Ook `Get-AppxPackage`, waarmee je zulke pakketten opvraagt, gaf daar een fout (`TypeInitializationException`). Chocolatey werkte op web1 wel, met versie 2.8.0.
- Wat miste ik tegenover deze module?
  - Winget was op web1 niet beschikbaar, dus ik kon er zonder extra stappen niets mee installeren. Ik heb niet geprobeerd om het er alsnog op te zetten. Chocolatey werkte wel via remoting. Dat bevestigt de keuze voor Chocolatey uit mijn voorstel.
