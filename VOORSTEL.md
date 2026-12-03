# Werkstukvoorstel: ConfigDrift --> Nieuw voorstel


## Analyse van de bestaande infrastructuur

Het scenario betreft een kleine organisatie met een Windows-serverpark waarin servers per rol zijn gegroepeerd (zoals webservers voor dezelfde applicatie en een fileserver) die allemaal dezelfde basisinstellingen horen te delen. In de praktijk groeien deze machines door jarenlange handmatige wijzigingen van verschillende beheerders uit elkaar: een firewallregel blijft tijdelijk openstaan, een service wordt manueel uitgeschakeld of software wordt slechts op één server bijgewerkt. Servers die identiek moeten zijn, wijken hierdoor na verloop van tijd van elkaar af. Dit fenomeen heet configuratiedrift.

De gevolgen zijn concreet: storingen op één specifieke server zijn moeilijk te verklaren zonder inzicht in de onderlinge verschillen, ongelijke beveiligingsinstellingen maken sommige machines kwetsbaarder dan gedacht, en bij het uitrollen van een nieuwe server ontbreekt een betrouwbaar referentiebeeld. Momenteel wordt dit hoogstens opgevangen door op elke machine apart in te loggen en handmatig te controleren, wat tijdrovend en foutgevoelig is.

Dit probleem wordt nagebouwd in een testlab met VirtualBox en Windows Server-evaluatieversies: drie servers met dezelfde basisinstellingen (waarvan twee met dezelfde rol en één met een andere rol), beheerd vanaf de eigen werkmachine en opzettelijk uit elkaar getrokken. Zo is zowel drift tussen identieke servers als het verschil tussen rollen aantoonbaar. De servers draaien als Server Core (zonder grafische schil), wat het geheugengebruik laag houdt, en worden volledig beheerd via PowerShell Remoting. Het lab is een schaalmodel; de tool werkt voor een willekeurig aantal servers en rollen. De servers staan in een workgroup en worden benaderd via TrustedHosts, zodat er geen domeincontroller nodig is en de oplossing ook werkt buiten een domein (waar centraal groepsbeleid niet reikt).

### SWOT-analyse van de huidige situatie

* Sterktes: Beheerders kennen hun eigen servers, een handmatige wijziging is snel uitgevoerd.

* Zwaktes: Geen totaaloverzicht van de serverstatus, verschillen komen pas aan het licht bij problemen; controles hangen af van het geheugen van de beheerder en zijn onwerkbaar bij groei.

* Opportuniteiten: Gewenste configuraties vastleggen in één leesbaar bestand; afwijkingen zichtbaar en meetbaar maken over het hele park en automatisch rechtzetten.

* Bedreigingen: Veiligheidsrisico's door ongelijke instellingen, een automatische tool kan bij een fout meerdere servers tegelijk ontregelen. Dit wordt opgevangen met een testmodus, bevestigingsvragen bij ingrijpende wijzigingen en een lijst met beschermde instellingen.

## Oplossing

ConfigDrift is een PowerShell-module waarin je in één bestand vastlegt hoe servers geconfigureerd moeten zijn. De tool haalt op elke server de huidige status op, vergelijkt deze met de gewenste staat, rapporteert de verschillen en kan ze rechtzetten. De werking is idempotent: enkel afwijkingen worden aangepast, waardoor herhaaldelijk uitvoeren geen extra wijzigingen veroorzaakt.

* Basis en rollen: Het configuratiebestand bevat een algemene basis en specifieke rollen die instellingen toevoegen of overschrijven. Het samenvoegen gebruikt eigen logica met duidelijke conflictregels (bijvoorbeeld wanneer de basis een service start, maar een rol deze uitschakelt).

* Wat telt als verschil: Per type instelling zijn twee vergelijkingsmodi instelbaar: *strikt* en *soepel* (bijvoorbeeld een firewallregel enkel op naam controleren, of ook op poort, protocol en richting, en bepalen of onbekende regels op de server als afwijking tellen). Elk verschil krijgt een ernstniveau om belangrijke van onbelangrijke afwijkingen te scheiden.

* Volgorde van rechtzetten: Software moet geïnstalleerd zijn vóór de bijbehorende service wordt geconfigureerd. Deze volgorde wordt dynamisch berekend op basis van opgegeven afhankelijkheden, inclusief een waarschuwing bij circulaire verwijzingen (A wacht op B, B wacht op A). Chocolatey valt buiten deze sortering: omdat het software-onderdeel Chocolatey zelf gebruikt, wordt dit in een aparte bootstrapstap gecontroleerd en indien nodig geïnstalleerd vóór de eigenlijke correctie start.

* Modulaire opbouw: Elk type instelling is een los onderdeel met dezelfde drie functies: ophalen, vergelijken en rechtzetten. Een nieuw type toevoegen vereist geen aanpassingen aan de kern van de tool.

## MVP

1. Configuratiebestand (`.psd1`): Bevat de serverlijst, basisinstellingen, rollen en conflictregels voor het samenvoegen.

2. Vier soorten instellingen (als losse onderdelen): Services, software, firewallregels en registerwaarden (beperkt tot `HKLM`, omdat `HKCU` op afstand het profiel van het verbindingsaccount aanspreekt in plaats van de lokale gebruiker).

3. Scannen en vergelijken: Gelijktijdig over alle servers via `Invoke-Command` (met een limiet op gelijktijdige verbindingen), inclusief de twee vergelijkingsmodi en ernstniveaus. De scan loopt gewoon door als een server onbereikbaar is.

4. Rapportage: Uitvoer als PowerShell-objecten (filterbaar en exporteerbaar naar CSV of JSON), met het nalevingspercentage per server en voor het gehele park.

5. Rechtzetten: Uitvoering in de berekende afhankelijkheidsvolgorde, met waarschuwingen bij circulaire afhankelijkheden.

6. Veiligheidsmechanismes: `-WhatIf` (simuleert wijzigingen), `-Confirm` (vraagt bevestiging bij grote impact) en een beschermde lijst (bijvoorbeeld voor de WinRM-firewallregel, zodat een strikte correctie de eigen toegang niet afsluit).

7. Logging en foutafhandeling: Centrale logging van elke scan, correctie en fout. Vangt onder meer ongeldige configuratiebestanden, onbereikbare servers, onvoldoende rechten en mislukte correcties op.

8. Pester-tests: Unit- en logictests (samenvoegen, vergelijken, sorteren en de vier onderdelen) met nagebootste serverantwoorden, zodat tests draaien zonder actief lab.

## Extra's

* GitHub Actions-workflow die Pester-tests uitvoert bij elke push.

* Momentopname (snapshot) vóór elke correctie om wijzigingen te kunnen terugdraaien.

* Extra soorten instellingen: lokale gebruikers, geplande taken, Windows-onderdelen, bestanden en mappen.

* Scangeschiedenis met een evolutiegrafiek van het percentage correcte servers.

* HTML-rapportage per server en per rol.

* Automatisch genereren van een basisconfiguratie vanaf een referentieserver.

* WinRM beveiligen via HTTPS in plaats van `TrustedHosts`.

## Design

### Gebruikte technologieën

* PowerShell 7 (module) – De tool zelf: De basisscriptingtaal van het vak. Code die op de servers draait blijft compatibel met Windows PowerShell 5.1 (de standaard op Windows Server).
* PowerShell Remoting (WinRM) – Ophalen en rechtzetten: Standaard aanwezig op Windows Server, werkt buiten een domein en `Invoke-Command` benadert servers gelijktijdig.
* `.psd1`-bestand – Gewenste configuratie vastleggen: PowerShell-eigen formaat dat goed leesbaar is, geschikt is voor versiebeheer en zonder externe tools wordt ingelezen.
* Register (`Uninstall`-sleutels) – Geïnstalleerde software opsporen: Detecteert ook handmatig geïnstalleerde software, exact het soort drift dat we zoeken.
* Chocolatey – Software installeren en verwijderen: Ontworpen voor onbeheerde installaties, ondersteunt Server Core en werkt met PowerShell 5.1.
* NetSecurity-module – Firewallregels beheren: Officiële ingebouwde Windows-module zonder extra afhankelijkheden.
* Pester 5 – Eigen logica testen: Standaard testframework voor PowerShell met ondersteuning voor mocking (antwoorden nabootsen).
* VirtualBox – Testlab (3 Server Core-servers): Werkt op Windows Home (waar Hyper-V ontbreekt). Snapshots maken het eenvoudig om drift aan te brengen en terug te draaien.
* Git en GitHub – Versiebeheer en oplevering: Houdt de ontwikkelgeschiedenis bij, host de README en maakt CI via GitHub Actions mogelijk.

### Overwogen en niet weerhouden

* PowerShell DSC: Getest. Detecteert drift (`Test-DscConfiguration`) en biedt rapportage via modules zoals DSCEA, maar controleert enkel wat gedeclareerd is (onbekende firewallregels blijven onzichtbaar). Mist strikte/soepele modi, ernstniveaus en samenvoeging van basis en rollen. Vereist bovendien gecompileerde MOF-bestanden per node en zit sinds PowerShell 7.2 niet meer standaard in het pakket.
* Group Policy (GPO): Wordt uitgetest. Centraal beheer vereist een Active Directory-domein (lokaal groepsbeleid bestaat wel, maar is niet centraal beheerbaar), beperkt software-uitrol tot MSI-pakketten en dwingt enkel af zonder te rapporteren welke servers afwijken.
* Ansible: Vereist een Linux-controlnode en valt buiten PowerShell als basistaal.
* winget: Getest. Twee blokkades: wordt geleverd als MSIX-pakket (App Installer) en werkt daardoor niet op Server Core. Bovendien wordt `winget.exe` per gebruiker geïnstalleerd en faalt het onder het systeemaccount in remotingsessies (de module `Microsoft.WinGet.Client` lost enkel dat tweede punt op).
* `choco list`: Toont enkel software die via Chocolatey is geïnstalleerd; handmatige installaties blijven onzichtbaar. Daarom gebruiken we het register.
* JSON of YAML: Even leesbaar, maar `.psd1` wordt direct door PowerShell ingelezen zonder conversie.

Veiligheid: `TrustedHosts` wordt beperkt tot de specifieke hostnamen van de labservers (nooit een wildcard). Wachtwoorden staan nooit in het configuratiebestand, maar worden opgevraagd via `Get-Credential`.

## Argumentatie per criterium

* Analyse: Concreet scenario van configuratiedrift in een serverpark, nagebouwd in een testlab en geanalyseerd met een SWOT.

* Design: Onderbouwde afweging van alternatieven (DSC, GPO, Ansible, winget, bestandsformaten en softwaredetectie) en eigen ontwerpkeuzes (basis/rollen, vergelijkingsmodi en afhankelijkheidssortering).

* Kennisverwerving: Bouwt voort op modules en remoting uit de les, aangevuld met nieuwe concepten: modulair contract, topologisch sorteren, Chocolatey, registeruitlezing, mocking in Pester en backward-compatibele code (PS 5.1).

* Usability: Gericht op systeembeheerders. Bruikbaar zonder codekennis dankzij `-WhatIf`, ernstniveaus, nalevingspercentages, exportopties en duidelijke foutmeldingen. Ondersteund door een README, voorbeeldconfiguratie en comment-based help.

* Robuustheid: Vangt onbereikbare servers, rechtenproblemen, ongeldige configuraties, rollenconflicten, circulaire afhankelijkheden en mislukte correcties op. De beschermde lijst voorkomt dat de tool zichzelf buitensluit.

* Uitbreidbaarheid: Nieuwe instellingstypes volgen een vast contract van drie functies; nieuwe serverrollen vereisen enkel een aanpassing in het `.psd1`-bestand.

* Best practices & structuur: Module met *approved verbs*, parametervalidatie, comment-based help en een overzichtelijke mappenstructuur in Git.

* Testing: Volledige Pester-testsuite met nagebootste antwoorden (draait zonder lab), met CI via GitHub Actions als uitbreiding.

## Bronnen

Alle bronnen geraadpleegd op 17 november 2026.

 1. Microsoft. *Invoke-Command*. Microsoft Learn. https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/invoke-command

 2. Microsoft. *about_Remote_Troubleshooting*. Microsoft Learn. https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_remote_troubleshooting

 3. Microsoft. *DSC overview*. Microsoft Learn. https://learn.microsoft.com/en-us/powershell/dsc/overview

 4. Microsoft. *Test-DscConfiguration*. Microsoft Learn. https://learn.microsoft.com/en-us/powershell/module/psdesiredstateconfiguration/test-dscconfiguration

 5. Kyttle, R. en Hitchcock, K. *DSCEA — DSC Environment Analyzer*. https://microsoft.github.io/DSCEA

 6. microsoft/winget-cli. *README — Installing the client*. GitHub. https://github.com/microsoft/winget-cli

 7. microsoft/winget-cli. *Issue 256: winget in een remote PowerShell-sessie*. GitHub. https://github.com/microsoft/winget-cli/issues/256

 8. Chocolatey. *Getting Started — Requirements*. https://community.chocolatey.org/courses/getting-started/requirements

 9. Chocolatey. *Installing Chocolatey*. https://chocolatey.org/install

10. Microsoft. *NetSecurity module*. Microsoft Learn. https://learn.microsoft.com/en-us/powershell/module/netsecurity/

11. Pester. *Pester documentation*. https://pester.dev

12. *Topological sorting (algoritme van Kahn)*. Wikipedia. https://en.wikipedia.org/wiki/Topological_sorting