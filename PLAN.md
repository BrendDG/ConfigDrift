# ConfigDrift — architectuur, aanpak en stappenplan

Dit document is de uitgebreide versie. De uitleg bij de ontwerpbeslissingen is ook je materiaal voor de mondelinge verdediging en voor de README.

| Bestand | Waarvoor |
|---|---|
| `CLAUDE.md` | Context en contracten, wordt elke sessie automatisch meegelezen |
| `PLAN.md` | Architectuur, CI/CD, risico's, stappenplan, planning |
| `LAB.md` | De drie VM's: netwerk, adressen, beveiliging, snapshots, problemen oplossen |
| `VOORSTEL.md` | Het goedgekeurde werkstukvoorstel. Bindend: wat daar niet in staat, wordt niet gebouwd |
| `Docs/logboek.md` | Jouw eigen uitleg per onderdeel |

---

# Deel 1 — Hoe we samenwerken

## De rolverdeling

**Claude Code op je eigen machine** is de bouwplek. Daar staat de repo, daar draait Pester, en daar kan er echt tegen je VM's gepraat worden. Je plakt per keer één opdracht uit deel 5.

**Een gesprek in de app** is voor begrijpen en beslissen. Als een uitleg niet duidelijk is, als je twijfelt over een ontwerpkeuze, of als je je verdediging voorbereidt.

**Deze cloudsessie** kan code schrijven en nalezen, maar niet bij je VM's. Alles wat echt moet draaien, gebeurt op je eigen machine.

## Vaste regels per opdracht

1. Eén stap per keer. Niet vooruitlopen, ook niet als iets "er toch bij hoort".
2. **Al het werk gebeurt op `dev`.** `main` krijgt enkel afgewerkte stappen en blijft daardoor altijd groen. Er zijn geen andere branches, en `dev` en `main` worden nooit verwijderd.
3. Committen in kleine stukken met de vorm `type(bereik): beschrijving` uit `CLAUDE.md`, **enkel op jouw naam**, zonder co-auteur.
4. Na elke stap `./build.ps1 -Task CI` groen krijgen, controleren dat CI op `dev` groen staat, en dan `dev` in `main` mergen met `git merge --no-ff dev`, niet squashen. Daarna werk je gewoon verder op `dev`, die op dat moment gelijk is met `main`. Rood betekent dat de stap niet af is.
5. Na elke stap de uitleg die je krijgt in je eigen woorden in `Docs/logboek.md` zetten. Niet copy-pasten, hervertellen. Dat is het verschil tussen code die je kan verdedigen en code die je bezit.
6. Als een opdracht iets vraagt wat niet blijkt te kunnen, dat eerst melden in plaats van een omweg te bouwen.

## Wat je logboek moet bevatten

Per onderdeel drie dingen: wat het doet, waarom het zo gebouwd is, en welk alternatief je niet gekozen hebt. Die laatste is de vraag die een docent stelt. Een paar regels per onderdeel is genoeg, maar doe het meteen, niet in januari.

---

# Deel 2 — Architectuur

## Het idee in één alinea

Je legt in één bestand vast hoe je servers eruit horen te zien. De module haalt per server op hoe het er werkelijk aan toegaat, vergelijkt dat met wat er zou moeten zijn, en levert een lijst bevindingen op. Elke bevinding zegt welke instelling op welke server afwijkt, hoe erg dat is, en wat de gewenste en werkelijke waarde zijn. Op basis van die lijst kan de module de afwijkingen rechtzetten, in een volgorde die ze zelf berekent.

## De scheiding die alles bepaalt

Er zijn drie soorten code in dit project, en ze mogen niet door elkaar lopen.

**Code die op de server draait** doet enkel twee dingen: toestand uitlezen en toestand wijzigen. Ze neemt geen beslissingen. Ze gaat via een remote scriptblock en moet daarom werken op Windows PowerShell 5.1.

**Code die lokaal draait** doet alle beslissingen: configuratie inlezen en valideren, basis en rollen samenvoegen, vergelijken, ernst bepalen, volgorde berekenen, rapporteren. Deze code ziet nooit een server, enkel data.

**De orkestratie** verbindt die twee: sessies opzetten, per plugin de uitlezing uitvoeren, resultaten naar de lokale logica brengen, correcties terugsturen.

Waarom dit belangrijk is: alle logica waar punten op staan, zit in het middelste deel, en dat is pure functies op gewone data. Dat kan je volledig testen zonder dat er één VM aanstaat, en dus ook in een CI-pijplijn die geen lab heeft. Zet je het vergelijken binnen het remote scriptblock, dan is het niet te unit-testen en moet je lab aanstaan voor elke test.

## De gegevensstroom

```
Config/*.psd1
      |
      v
Get-ConfigDriftConfiguration        (lokaal)  inlezen + valideren
      |
      v
Merge-ConfigDriftDesiredState       (lokaal)  basis + rollen per server
      |
      v
New-ConfigDriftSession              (netwerk) sessie per bereikbare server
      |
      v
Get-ConfigDrift<Type>State          (server)  werkelijke toestand ophalen
      |
      v
Test-ConfigDrift<Type>State         (lokaal)  roept Compare-ConfigDriftResource
      |
      v
bevindingen  --->  Get-ConfigDriftReport      rapport + nalevingspercentage
      |
      v
Resolve-ConfigDriftOrder            (lokaal)  volgorde berekenen
      |
      v
Set-ConfigDrift<Type>State          (server)  rechtzetten, binnen ShouldProcess
      |
      v
nieuwe scan  --->  resultaat
```

## Het configuratiebestand

Dit is de vorm waar alles aan hangt. Eén bestand per omgeving, in `Config/`.

```powershell
@{
    Meta = @{
        Name        = 'Labserverpark'
        Description = 'Drie servers: twee webservers en een fileserver'
    }

    Logging = @{
        Path         = 'C:\ConfigDrift\logs\configdrift.log'
        MinimumLevel = 'Info'
    }

    # Vergelijkingsmodus per soort instelling: Strict of Lenient
    Comparison = @{
        Service  = 'Lenient'
        Registry = 'Lenient'
        Firewall = 'Strict'
        Software = 'Strict'
    }

    # Instellingen die nooit gecorrigeerd mogen worden
    Protected = @(
        'Firewall:WINRM-HTTP-In-TCP'
    )

    Hosts = @(
        @{ Name = 'web1';  Roles = @('WebServer') }
        @{ Name = 'web2';  Roles = @('WebServer') }
        @{ Name = 'file1'; Roles = @('FileServer') }
    )

    # Geldt voor elke server
    Baseline = @{
        Service = @(
            @{ Name = 'W32Time'; Status = 'Running'; StartType = 'Automatic'; Severity = 'High' }
        )
        Registry = @(
            @{ Path = 'HKLM:\SOFTWARE\Contoso'; Name = 'Environment'; Value = 'Prod'; ValueType = 'String' }
        )
        Software = @(
            @{ Name = '7zip' }
        )
        Firewall = @()
    }

    # Komt bovenop de basis, mag waarden overschrijven
    Roles = @{
        WebServer = @{
            Service = @(
                @{ Name = 'W3SVC'; Status = 'Running'; StartType = 'Automatic'; Severity = 'Critical' }
            )
            Firewall = @(
                @{ Name = 'HTTP-In'; LocalPort = 80; Protocol = 'TCP'; Direction = 'Inbound'; Action = 'Allow' }
            )
            Software = @(
                @{ Name = 'git'; DependsOn = @('Software:7zip') }
            )
        }
        FileServer = @{
            Service = @(
                @{ Name = 'LanmanServer'; Status = 'Running'; StartType = 'Automatic' }
            )
            Firewall = @()
            Software = @()
            Registry = @()
        }
    }
}
```

Enkele keuzes die hierin zitten en die je moet kunnen uitleggen:

- **De basis is geen rol.** Ze geldt altijd en voor iedereen. Rollen zijn additief daarbovenop. Dat is eenvoudiger dan elke server een rol `Base` te laten dragen en voorkomt dat iemand die vergeet.
- **De vergelijkingsmodus staat per type, niet per instelling.** Firewall staat standaard op strikt omdat een onverwachte open poort een veiligheidsrisico is; services staan op soepel omdat er altijd services draaien die niemand beschreven heeft.
- **De beschermde lijst gebruikt sleutels in de vorm `Type:Id`**, dezelfde vorm als `DependsOn`. Eén notatie voor beide.
- **`Severity` is optioneel** per instelling en overschrijft het standaardniveau uit `CLAUDE.md`.

## Hoe plugins gevonden worden

De kern leest bij het laden de mappen onder `Plugins/` en verwacht per map drie functies, genoemd naar de map. Ontbreekt er één, dan volgt een duidelijke fout bij het importeren van de module, niet halverwege een scan. De kern bevat nergens de woorden Service, Registry, Firewall of Software behalve in de standaardwaarden voor ernst, en zelfs die staan in één tabel op één plek.

Dat is wat "uitbreidbaar" concreet betekent, en de proef erop is stap 9: als de serviceplugin erbij komt zonder dat er één regel in de kern verandert, klopt het contract. Moet er wel iets wijzigen, dan is dat het signaal dat het contract niet goed genoeg is, en dat los je dan eerst op.

## Sessies en gelijktijdigheid

Per server wordt één sessie geopend met `New-PSSession` en die wordt hergebruikt voor alle plugins op die server. Vervolgens wordt per plugin één `Invoke-Command` gedaan over alle sessies samen, met `-ThrottleLimit` om het aantal gelijktijdige verbindingen te begrenzen. Dat is sneller en netter dan per plugin per server een aparte verbinding opzetten. Omdat `Invoke-Command` naar elke server dezelfde argumenten stuurt, gaat er een tabel mee met de gewenste instellingen van alle servers, waaruit elke server de zijne haalt.

Een server die niet bereikbaar is, krijgt geen sessie, wordt gelogd en komt in het rapport terug als overgeslagen. De rest van de scan loopt gewoon door.

## De correctievolgorde

Afhankelijkheden staan per instelling in de configuratie als `DependsOn`, met sleutels in de vorm `Type:Id`. De module bouwt daar een graaf van en sorteert die met het algoritme van Kahn. Loopt de configuratie in een kring, dan volgt een fout die zegt welke instellingen erbij betrokken zijn.

Chocolatey valt buiten die sortering. De softwareplugin heeft Chocolatey nodig om iets te plaatsen, dus kan ze zichzelf niet installeren. Daarom is er een aparte bootstrapstap die vóór de eigenlijke correctie nagaat of Chocolatey aanwezig is en het indien nodig installeert.

Waarom een algemene sortering en niet gewoon een vaste volgorde per type: afhankelijkheden zitten niet op typeniveau. Een geplande taak kan een bestand nodig hebben, een service kan een registerwaarde nodig hebben, en een service die onder een lokaal account draait vereist dat dat account bestaat. Met een vaste volgorde per type moet je die volgorde herschrijven bij elk nieuw type; met een graaf niet.

---

# Deel 3 — CI

## Wat het voorstel belooft, en wanneer we het bouwen

Je voorstel noemt bij de extra's: "GitHub Actions-workflow die Pester-tests uitvoert bij elke push." Dat is precies wat we bouwen, niet meer en niet minder. Het blijft dus een extra en verandert niets aan de MVP-definitie.

Wat we wel anders doen dan bij de andere extra's: we bouwen deze **vroeg**, in stap 3, in plaats van op het einde. De reden is praktisch. Je bouwt zes weken aan een module met vier plugins en een kern die ze allemaal gebruikt. Zonder pijplijn merk je pas in januari dat iets wat in week twee werkte sindsdien stil kapot is. Met pijplijn merk je het bij de eerstvolgende push.

## Eén startpunt: `build.ps1`

De workflow bevat zelf geen logica. Alles zit in `build.ps1`, dat zowel jij lokaal als de workflow aanroept. Zo kan CI nooit iets anders doen dan wat jij op je eigen machine ziet, en kan je elke fout uit de pijplijn lokaal reproduceren.

| Taak | Doet |
|---|---|
| `-Task Test` | Pester, zonder de tag `Integration`, met testresultaten en code coverage als bestand |
| `-Task Manifest` | `Test-ModuleManifest` en een importtest van de module |
| `-Task CI` | Manifest en Test achter elkaar. Dit is wat de pijplijn draait |
| `-Task IntegrationTest` | Enkel de tests met de tag `Integration`, tegen het lab. Nooit in CI |

## De workflow

`.github/workflows/ci.yml`, bij elke push en elke pull request.

- Runner: **`windows-latest`**. Dat is geen detail: je module gebruikt Windows-cmdlets zoals die uit de NetSecurity-module, en Pester kan een commando enkel nabootsen als het bestaat. Op een Linux-runner zouden je plugintests niet draaien.
- Shell: `pwsh`, dus PowerShell 7, dat standaard op de runner staat.
- Stappen: Pester 5 installeren, dan `./build.ps1 -Task CI`, dan de testresultaten en het coveragebestand als artefact opladen zodat je ze kan inkijken bij een rode build.
- De tag `Integration` wordt uitgesloten. De pijplijn heeft geen VM's, en dat is net de reden waarom alle logica zonder lab testbaar moet zijn.
- Geen externe actions buiten de officiële van GitHub zelf, zodat er niets in je pijplijn zit dat je niet kan uitleggen.

Zet in de README een statusbadge van deze workflow. Dat is één regel en het is het eerste wat je docent ziet als hij je repo opent.

## Wat de pijplijn je oplevert bij de verdediging

Een groene badge en een commitgeschiedenis met per stap een groene build tonen samen aan dat je zes weken gestaag gebouwd en getest hebt in plaats van alles in de laatste week. Bij een project waar AI aan te pas komt is dat het beste tegenbewijs tegen de verdenking dat de code niet van jou is.

## Samen met `dev` en `main`

De workflow draait bij elke push, dus ook op `dev`. Je ziet daar of een stap klaar is om te mergen voor je `main` aanraakt. Een mislukte poging blijft op `dev` en wordt daar teruggedraaid met `git restore` of `git revert`; `main` merkt er niets van.

De keuze voor twee vaste branches in plaats van een branch per stap: voor één ontwikkelaar die stap na stap werkt, levert een branch per stap weinig op en kost ze beheer. De mergecommits op `main` (`chore: voeg stap 03 ci-pijplijn samen in main`) markeren toch waar elke stap af was, en de losse commits op `dev` tonen hoe ze gegroeid is.

Je kan in de instellingen van GitHub bovendien `main` beschermen, zodat er enkel gemerged kan worden als de workflow groen staat. Dat is voor een project waar je alleen aan werkt niet verplicht, maar het maakt de afspraak hard in plaats van iets wat je moet onthouden.

---

# Deel 4 — Risico's en hoe we ze opvangen

| Risico | Waarom het speelt | Aanpak |
|---|---|---|
| Remoting met een lokaal account in een workgroup faalt | Windows beperkt standaard de rechten van lokale accounts over het netwerk | `LocalAccountTokenFilterPolicy` op 1 zetten, zie `LAB.md` stap 5.6. Een bekende hindernis, niet iets wat je code moet oplossen |
| De servers staan op je thuisnetwerk | Een bridged adapter geeft ze een adres van je router en maakt ze zichtbaar voor elk toestel in huis | Twee adapters: host-only voor beheer, NAT voor uitgaand internet. Zie `LAB.md` deel 1 en 2. Nooit bridged |
| Een foute correctie kost je een avond | Je test `Set`-functies tegen echte servers | Snapshot `02-remoting` voor elke eerste `Set`-run. Zie `LAB.md` deel 7 |
| Software betrouwbaar detecteren | De informatie zit verspreid over de 32- en 64-bit Uninstall-sleutels, en wat Chocolatey bijhoudt komt niet altijd overeen met wat er werkelijk staat | Spike in stap 0. Als het te rommelig blijkt, de scope van dat ene type beperken tot pakketten die Chocolatey beheert, en dat expliciet documenteren |
| Je sluit je eigen toegang af | In strikte modus is de WinRM-firewallregel een onverwachte regel die de tool wil opruimen | Beschermde lijst eerst bouwen, met WinRM als ingebouwde uitzondering. Snapshot voor de eerste echte firewallcorrectie |
| Iets wat werkte is stil kapot | Zes weken bouwen aan een module met vier plugins en een kern die ze allemaal gebruikt | CI vanaf stap 3, niet op het einde. Elke stap moet de pijplijn groen laten |
| Tests draaien enkel bij jou | Code die een echte server nodig heeft om getest te worden | De architectuurregel uit deel 2: alle beslissingslogica lokaal en op gewone data. CI bewijst dat elke dag |
| Evaluatieversie valt stil | De evaluatie moet binnen tien dagen online geactiveerd worden | NAT-adapter zodat de VM's internet hebben, en meteen activeren in stap 0 |
| Pakketten van een netwerkshare halen | Dat zou een tweede hop vragen, wat met basisauthenticatie niet werkt | Chocolatey haalt zijn pakketten rechtstreeks van internet op de server zelf. Geen share gebruiken |
| Niet alle Windows-onderdelen bestaan op Server Core | Een deel van de features ontbreekt | Het extra type "Windows-onderdelen" staat bij de extra's; test het met features die op Core bestaan of kies een ander extra type |
| Scope loopt uit | Er is veel bedacht en de verleiding is groot | MVP eerst, volledig af en getest, voor er één extra bijkomt. Een onvolledig MVP kost veel meer dan een ontbrekende extra |

---

# Deel 5 — Stappenplan

Per stap staat het doel, de opdracht die je in Claude Code kan plakken, waaraan je ziet dat ze af is, en waar je moet opletten.

## Stap 0 — Lab en voorwerk

Doe je zelf, zonder Claude Code. Dit is geen opwarming: je wil weten of het risicovolste onderdeel werkt voor je er architectuur op bouwt.

**Het lab opzetten:** volg `LAB.md` van begin tot eind, inclusief de checklist onderaan. Daar staan het netwerkontwerp, de adressen, de instellingen per VM, de beveiligingskeuzes en de snapshots. Niet improviseren op dat deel: de netwerkopzet bepaalt of remoting werkt en of je servers afgeschermd staan.

**De spike, wegwerpwerk dat niet in de repo komt:** één vuil scriptje dat via remoting Chocolatey installeert op één server, daar een klein pakket plaatst, en dat pakket daarna via de Uninstall-sleutels in het register terugvindt. Installeer ook iets met de hand en kijk of je dat ook ziet. Dit is je zwaarste onderdeel en je wil nu weten hoe betrouwbaar de detectie is. Neem na een geslaagde spike snapshot `03-chocolatey`.

**Het voorwerk dat je voorstel belooft:** je voorstel zegt dat DSC en `winget` getest zijn en dat Group Policy "wordt uitgetest". Herhaal de DSC- en winget-proef kort op het lab zodat je de bevindingen uit je voorstel zelf gezien hebt, en speel een avond met lokaal groepsbeleid. Noteer per stuk in je logboek wat je zag en wat je miste, en waarom Ansible afvalt (geen Linux-controlnode, buiten PowerShell). Dit is wat de docent bij Design verwacht.

**Klaar wanneer:** de checklist in `LAB.md` volledig afgevinkt is, de spike gelukt is, en je bevindingen over de drie alternatieven in je logboek staan.

*Richttijd: twee tot drie avonden voor het lab, één avond voor de spike en het voorwerk.*

---

## Stap 1 — Repo en moduleskelet

Vooraf, eenmalig: de git-repo bestaat al. Zet `CLAUDE.md`, `PLAN.md`, `LAB.md` en `VOORSTEL.md` in de hoofdmap, maak daarmee de eerste commit op `main` (`docs: voeg projectdocumenten toe`), en maak daarna `dev` aan vanaf `main`. Vanaf dan gebeurt alles op `dev`.

> Zet het skelet van de module op zoals beschreven in CLAUDE.md. Maak de mappenstructuur, een modulemanifest met de juiste metadata en versie 0.1.0, en een `.psm1` die alle `.ps1`-bestanden uit `Private/` en `Public/` inleest en enkel de publieke functies exporteert. Maak een `.gitignore` voor PowerShell-projecten die ook logbestanden uitsluit, een `Docs/logboek.md` met enkel een kop, en een README met de titel en één zin uitleg. Voeg nog geen functionaliteit toe.

**Klaar wanneer:** `Import-Module ./ConfigDrift -Force` werkt zonder fouten, de repo staat op GitHub met `main` en `dev`, en stap 1 is in `main` gemerged.

*Richttijd: een avond.*

---

## Stap 2 — Centrale logging

> Bouw `Write-ConfigDriftLog`. Ze schrijft een boodschap met tijdstempel en niveau (Info, Warning, Error) naar een logbestand en naar het scherm, met een instelbaar pad en een instelbaar minimumniveau. Naar het scherm gaat via de meldingsstromen van PowerShell zoals beschreven in CLAUDE.md onder "Uitvoer en meldingen", niet via `Write-Host`. Maak het logpad en het niveau instelbaar via een modulebrede instelling zodat latere functies het niet elke keer moeten meegeven. Schrijf Pester-tests die naar een tijdelijk bestand loggen en de inhoud nakijken, inclusief een test die aantoont dat een boodschap onder het minimumniveau niet weggeschreven wordt.

**Opletten:** alle latere lokale code gebruikt enkel deze functie. Geen `Write-Host` in de rest van het project. De `Get`- en `Set`-functies van de plugins draaien op de server, waar deze functie niet bestaat; zij geven fouten als data terug en loggen niet zelf.

**Klaar wanneer:** de tests groen zijn en het logbestand leesbare regels bevat met tijdstempel en niveau.

*Richttijd: een avond.*

---

## Stap 3 — Buildscript en CI-pijplijn

> Bouw `build.ps1` met de taken Test, Manifest, CI en IntegrationTest zoals beschreven in PLAN.md deel 3. Maak `.github/workflows/ci.yml` die bij elke push en pull request op windows-latest draait, Pester 5 installeert, en dan `./build.ps1 -Task CI` aanroept, waarbij de testresultaten en het coveragebestand als artefact opgeladen worden. De workflow bevat zelf geen logica, enkel het aanroepen van het buildscript, en gebruikt geen externe actions buiten de officiële van GitHub. De tag `Integration` wordt in CI uitgesloten. Voeg de statusbadge van de workflow toe aan de README.

**Opletten:** windows-latest, niet ubuntu. Pester kan een commando enkel nabootsen als het bestaat, en je plugins gebruiken Windows-cmdlets.

**Klaar wanneer:** `./build.ps1 -Task CI` lokaal groen is, de workflow op GitHub groen is, en de badge in de README groen staat.

*Richttijd: een avond. Vanaf nu moet elke stap de pijplijn groen laten.*

---

## Stap 4 — Configuratie inlezen en valideren

> Maak in `Config/` een voorbeeldconfiguratie volgens het formaat in PLAN.md deel 2, met drie servers, twee rollen, een basis, een vergelijkingsmodus per type en een beschermde lijst. Bouw daarna `Get-ConfigDriftConfiguration` die zo'n bestand inleest met `Import-PowerShellDataFile` en de structuur valideert, en `Test-ConfigDriftConfiguration` die enkel valideert en een leesbaar overzicht van problemen teruggeeft. Gevallen die opgevangen moeten worden: bestand bestaat niet, verplichte blokken ontbreken, een server verwijst naar een rol die niet bestaat, dubbele servernamen, een onbekend type in Baseline of Roles, een onbekende vergelijkingsmodus, een beschermde sleutel of DependsOn-sleutel in een verkeerd formaat. Elke fout zegt wat er mis is en waar. Schrijf Pester-tests met één geldig bestand en een fout bestand per geval.

**Opletten:** splits een sleutel als `Registry:HKLM:\SOFTWARE\...` op de eerste dubbele punt, niet op elke.

**Klaar wanneer:** het geldige bestand correct inleest, elk fout bestand een begrijpelijke fout geeft, en de tests dat afdekken.

*Richttijd: een avond.*

---

## Stap 5 — Basis en rollen samenvoegen

> Bouw `Merge-ConfigDriftDesiredState`: ze krijgt de volledige configuratie en één servernaam, en geeft de samengevoegde gewenste toestand voor die server terug als een lijst instellingen met hun sleutel `Type:Id`. Regels: de basis geldt altijd; een rol mag een instelling uit de basis overschrijven op basis van dezelfde sleutel; een rol mag instellingen toevoegen. Bij twee rollen die dezelfde sleutel met verschillende waarden opgeven moet er een vaste, voorspelbare regel zijn in plaats van toeval, en moet er een waarschuwing gelogd worden met beide rollen erin. Documenteer die voorrangsregel in commentaar boven de functie. Schrijf uitgebreide Pester-tests: basis alleen, basis plus één rol, rol die overschrijft, rol die toevoegt, twee rollen die botsen, server zonder rollen, en een server met twee rollen die elkaar niet raken.

**Opletten:** dit is pure logica en dus je makkelijkste testwinst. Het is ook een stuk waar de docent op zal doorvragen, dus neem er de tijd voor en zorg dat je de voorrangsregel in je eigen woorden kan verdedigen.

**Klaar wanneer:** de voorrangsregel in de code beschreven staat, alle zeven gevallen getest zijn, en een botsing een waarschuwing oplevert.

*Richttijd: een of twee avonden.*

---

## Stap 6 — Plugincontract en de eerste plugin

> Bouw `Get-ConfigDriftPlugin`, die de mappen onder `Plugins/` leest en per map controleert dat de drie contractfuncties bestaan, met een duidelijke fout bij het importeren van de module als er één ontbreekt. Bouw daarna de registerplugin, beperkt tot HKLM: `Get-ConfigDriftRegistryState` leest de gewenste waarden uit op de server, `Test-ConfigDriftRegistryState` zet gewenst en werkelijk om in bevindingen volgens het bevindingsobject uit CLAUDE.md, en `Set-ConfigDriftRegistryState` zet één bevinding recht met `SupportsShouldProcess`. Vergelijk voorlopig rechtstreeks in de Test-functie; de algemene motor komt in stap 7. Schrijf Pester-tests met nagebootste registerantwoorden, zodat ze draaien zonder lab.

**Opletten:** de `Get`- en `Set`-functies draaien als remote scriptblock en moeten dus 5.1-compatibel blijven en volledig op zichzelf staan, zonder andere modulefuncties aan te roepen (zie "Regels voor de functies die op de server draaien" in CLAUDE.md). De `Test`-functie draait lokaal en mag PowerShell 7 gebruiken. Strikte modus bestaat in deze stap nog niet; die komt met de motor in stap 7.

**Klaar wanneer:** je op één server een registerwaarde kan uitlezen en als bevinding terugkrijgt, de plugin gevonden wordt zonder dat ze in de kern vermeld staat, `-WhatIf` werkt, en de tests groen zijn zonder VM.

*Richttijd: een tot twee dagen.*

---

## Stap 7 — De vergelijkingsmotor

> Haal het vergelijken uit de registerplugin en maak er `Compare-ConfigDriftResource` van: één algemene functie die gewenste en werkelijke instellingen tegen elkaar legt en bevindingen teruggeeft. Ze vergelijkt per instelling enkel de eigenschappen die de configuratie opgeeft. Ze ondersteunt per soort instelling de modus Strict of Lenient, waarbij Strict ook instellingen meldt die op de server staan zonder in de configuratie te zitten, met `State = Unexpected`; welke instellingen de plugin daarvoor aanlevert, staat per type in CLAUDE.md onder "Wat telt als verschil". Ze kent per geval een ernstniveau toe volgens de ernsttabel in CLAUDE.md, tenzij de instelling zelf een `Severity` opgeeft. Ze vult `Difference` met één leesbare regel. Pas de registerplugin aan zodat ze de motor gebruikt in plaats van zelf te vergelijken. Test beide modi met Pester, inclusief een instelling die enkel op de server bestaat, een instelling die enkel in de configuratie staat, een gelijke instelling en een afwijkende waarde.

**Opletten:** dit is de kern van je project en het antwoord op de vraag "wat telt als een verschil". Zorg dat de keuze per type uitlegbaar is.

**Klaar wanneer:** dezelfde server in Strict meer bevindingen oplevert dan in Lenient, de tests dat aantonen, en elke bevinding een ernstniveau en een leesbare `Difference` heeft.

*Richttijd: ongeveer een dag.*

---

## Stap 8 — Scan over meerdere servers en rapport

> Bouw `New-ConfigDriftSession`, die voor elke server in de configuratie een sessie opent, onbereikbare servers logt en overslaat, en teruggeeft welke sessies er zijn en welke servers overgeslagen zijn. Bouw daarna `Get-ConfigDriftReport`: ze leest de configuratie, voegt per server basis en rollen samen, opent de sessies, voert per plugin één `Invoke-Command` uit over alle sessies samen met een instelbare `-ThrottleLimit`, en laat de resultaten door de vergelijkingsmotor gaan. De uitvoer bestaat uit de bevindingsobjecten, dus filterbaar en met `Export-Csv` of `ConvertTo-Json` weg te schrijven. Voeg een samenvatting toe met per server en voor het hele park het nalevingspercentage volgens de definitie in CLAUDE.md, en met de overgeslagen servers erin. Sluit de sessies netjes af, ook bij een fout. Test met Pester door de remoting-aanroep na te bootsen, inclusief één onbereikbare server en één instelling die een leesfout geeft.

**Opletten:** het percentage rekent bevindingen met `State = Error` niet mee in de noemer. Zorg dat de sessies ook afgesloten worden als er halverwege iets mislukt.

**Klaar wanneer:** je een rapport krijgt over je drie labservers, je één server kan uitzetten en nog steeds een rapport met een vermelding van die server krijgt, en je de uitvoer naar CSV kan wegschrijven.

*Richttijd: ongeveer een dag.*

---

## Stap 9 — Plugin voor services

> Bouw de serviceplugin volgens het contract: draaiende toestand en opstarttype ophalen, via de motor vergelijken, en rechtzetten. Maak onderscheid tussen een service die niet draait en een service die niet bestaat: de eerste is `Drifted` (standaard Medium), de tweede is `Missing` (standaard High), volgens de ernsttabel in CLAUDE.md. De `Set`-functie kan een service starten, stoppen en het opstarttype wijzigen. Pester-tests met nagebootste antwoorden.

**Opletten:** dit is de proef op het plugincontract. Als er voor deze plugin iets in de kern moet wijzigen, is het contract niet goed genoeg. Los dat dan eerst op in plaats van een uitzondering te maken.

**Klaar wanneer:** de plugin werkt zonder enige wijziging in de kern, en de tests dekken bestaand-maar-gestopt, onbestaand, en een verkeerd opstarttype.

*Richttijd: een avond.*

---

## Stap 10 — Beschermde lijst en de firewallplugin

> Bouw eerst `Test-ConfigDriftProtected`: ze bepaalt of een bevinding beschermd is op basis van de lijst in de configuratie, met de WinRM-firewallregel als ingebouwde uitzondering die niet overschreven kan worden, ook niet door de configuratie. Zet `Protected` op de bevinding. Bouw daarna de firewallplugin met de NetSecurity-module, waarbij de vergelijking gebeurt op naam en, als de configuratie dat opgeeft, ook op poort, protocol en richting. Pester-tests die aantonen dat een correctie op een beschermde regel geweigerd en gelogd wordt, en dat de WinRM-regel beschermd blijft ook als de configuratie het tegendeel beweert.

**Opletten, dit is de gevaarlijkste stap van het project:** test de `Set`-functie van deze plugin pas tegen een echte VM nadat de beschermde lijst werkt en getest is, en maak eerst een snapshot. In strikte modus wil de tool de WinRM-regel opruimen en sluit ze daarmee je eigen toegang af.

**Klaar wanneer:** de beschermde lijst aantoonbaar werkt, en je in strikte modus een firewallcorrectie op een VM kan uitvoeren zonder je toegang te verliezen.

*Richttijd: ongeveer een dag.*

---

## Stap 11 — Plugin voor software

> Bouw de softwareplugin. Het opsporen gebeurt via de Uninstall-sleutels in het register, zowel de 64-bit als de 32-bit locatie, zodat ook met de hand geïnstalleerde software gevonden wordt. Het plaatsen en verwijderen gebeurt via Chocolatey. Bouw daarbij een aparte bootstrapfunctie die nagaat of Chocolatey aanwezig is en het indien nodig installeert volgens de officiële instructies, en die buiten de gewone afhankelijkheidssortering valt. Vergelijken gebeurt op pakketnaam en, als de configuratie een versie opgeeft, ook op versie. Pester-tests met nagebootste registerinhoud en nagebootste Chocolatey-uitvoer.

**Opletten:** je spike uit stap 0 vertelt je hoe betrouwbaar de detectie is. Als pakketnamen in het register niet overeenkomen met de namen die Chocolatey gebruikt, bouw dan een expliciete koppeling in de configuratie in plaats van te gokken, en documenteer die keuze.

**Klaar wanneer:** je via de configuratie een pakket kan laten installeren op een labserver, het terugvindt in het rapport, en een met de hand geïnstalleerd pakket in strikte modus als `Unexpected` opduikt.

*Richttijd: twee dagen. Het zwaarste onderdeel.*

---

## Stap 12 — Afhankelijkheidssortering

> Bouw `Resolve-ConfigDriftOrder`: ze krijgt een lijst bevindingen met hun `DependsOn`-sleutels, bouwt daar een graaf van en geeft de uitvoeringsvolgorde terug met het algoritme van Kahn. Bij een kring volgt een fout die zegt welke sleutels erbij betrokken zijn. Een verwijzing naar een sleutel die niet bestaat, levert een duidelijke fout op. De functie kent geen enkele plugin bij naam. Pester-tests: lege lijst, één instelling, rechte keten van drie, twee onafhankelijke ketens, een kring van twee, een kring van drie, en een verwijzing naar iets wat niet bestaat.

**Klaar wanneer:** alle zeven gevallen getest zijn en de foutmelding bij een kring de betrokken sleutels noemt.

*Richttijd: een avond tot een dag.*

---

## Stap 13 — Rechtzetten, met droogloop en bevestiging

> Bouw `Repair-ConfigDrift`. Ze voert een scan uit of neemt bevindingen via de pijplijn, filtert op afwijkingen die niet beschermd zijn, bepaalt de volgorde met `Resolve-ConfigDriftOrder`, en roept per bevinding de juiste `Set`-functie van de plugin aan via de bestaande sessie. Ze ondersteunt `-WhatIf` als droogloop die precies toont wat er zou veranderen zonder iets aan te passen, en `-Confirm` die bevestiging vraagt bij bevindingen met ernst High of Critical. Een mislukte correctie stopt de rest niet maar wordt gelogd en komt in de uitvoer terug met de reden. Beschermde bevindingen worden overgeslagen met een zichtbare reden. Na de correcties volgt automatisch een nieuwe scan, zodat de uitvoer toont wat er nog openstaat. Pester-tests op de volgorde, op het overslaan van beschermde bevindingen, op het doorgaan na een mislukte correctie, en op `-WhatIf` dat niets wijzigt.

**Opletten:** `-WhatIf` moet echt niets wijzigen, ook niet via een plugin die er stiekem omheen werkt. Test dat expliciet.

**Klaar wanneer:** `-WhatIf` een volledig overzicht geeft zonder wijzigingen, een echte correctie op het lab werkt, en de scan erna aantoont dat de afwijking weg is.

*Richttijd: een tot twee dagen.*

---

## Stap 14 — Volledige test tegen het lab

Dit is geen Claude Code-opdracht maar jouw werk, want dit is wat je in januari moet kunnen laten zien.

Rol de snapshots terug naar `02-remoting` of `03-chocolatey`. Breng met de hand drift aan: zet een service uit op web1, voeg op web2 een firewallregel toe die niet in de configuratie staat, verander een registerwaarde op file1, installeer met de hand een pakket op web1, en laat op web2 een pakket ontbreken dat in de configuratie staat. Neem dan snapshot `04-drift`.

Draai je scan in Lenient en in Strict en bekijk het verschil. Zet alles recht en scan opnieuw.

Schrijf dit scenario uit als script in `Docs/` zodat je het in vijf minuten kan demonstreren zonder te zoeken. Tests die hierbij horen krijgen de tag `Integration`, zodat ze via `./build.ps1 -Task IntegrationTest` lopen en niet in CI.

**Klaar wanneer:** je van schone snapshot naar drift naar rapport naar correctie naar groen rapport kan gaan in één vloeiende demonstratie.

*Richttijd: ongeveer een dag.*

---

## Stap 15 — Documentatie

> Schrijf de README: wat de tool doet, de statusbadge van de CI-workflow, de vereisten, hoe je ze installeert, de opzet van het lab in enkele regels met een verwijzing naar LAB.md, een volledig becommentarieerde voorbeeldconfiguratie, gebruiksvoorbeelden voor valideren, scannen en rechtzetten, een korte uitleg van het verschil tussen Strict en Lenient, een stukje over hoe je een nieuwe plugin toevoegt, en hoe je de tests en de pijplijn lokaal draait. Vul daarna de comment-based help aan op elke publieke functie met een beschrijving, elke parameter, en minstens één voorbeeld.

**Klaar wanneer:** iemand die de code niet kent de module kan installeren en een eerste scan kan doen met enkel de README, en `Get-Help` op elke publieke functie iets nuttigs geeft.

*Richttijd: ongeveer een dag.*

---

## Stap 16 — De overige extra's, in deze volgorde

Dit zijn de zes extra's uit je voorstel die nog openstaan; de GitHub Actions-workflow is de zevende en die is in stap 3 al gebouwd. Pas hieraan beginnen als stap 1 tot 15 af zijn. Elke extra die werkt levert punten op; een onvolledig MVP kost er veel.

1. **Momentopname voor elke correctie**, zodat een wijziging teruggedraaid kan worden. Begin bij register en firewall, waar dat netjes kan. Software terugdraaien is rommelig; laat dat eventueel buiten en documenteer waarom.
2. **Een extra soort instelling**: lokale gebruikers, geplande taken, Windows-onderdelen, of bestanden en mappen. Dit is tegelijk het beste bewijs dat je plugincontract werkt. Let op dat niet alle Windows-onderdelen op Server Core bestaan.
3. **HTML-rapportage** per server en per rol.
4. **Scangeschiedenis** met de evolutie van het percentage correcte servers.
5. **Basisconfiguratie genereren** vanaf een referentieserver.
6. **WinRM over HTTPS** in plaats van TrustedHosts.

---

## Stap 17 — Eindcontrole, een week voor 8 januari

- Elk van de acht MVP-punten uit het voorstel werkt en is aantoonbaar.
- `./build.ps1 -Task CI` is groen, en de CI-workflow op GitHub staat groen op `main`.
- De badge in de README staat groen.
- De README laat iemand anders de tool gebruiken.
- `Get-Help` werkt op elke publieke functie.
- De commitgeschiedenis is leesbaar en staat volledig op jouw naam, zonder co-auteurs. `main` toont per stap een mergecommit vanuit `dev`.
- `Docs/logboek.md` bevat per onderdeel je eigen uitleg, inclusief het alternatief dat je niet koos.
- Je bevindingen over DSC, Group Policy en winget staan opgeschreven.
- Het demonstratiescenario uit stap 14 werkt nog op de huidige code.
- Je kan van elk stuk code uitleggen wat het doet en waarom het zo gebouwd is.
- Er is niets gebouwd dat niet in het goedgekeurde voorstel staat.

---

# Deel 6 — Dekking van het voorstel

| Belofte uit het voorstel | Stap |
|---|---|
| Configuratiebestand met serverlijst, basis, rollen, conflictregels | 4, 5 |
| Vier soorten instellingen met ophalen, vergelijken, rechtzetten | 6, 9, 10, 11 |
| Register beperkt tot HKLM | 6 |
| Scan over alle servers tegelijk, met limiet, loopt door bij uitval | 8 |
| Twee vergelijkingsmodi, instelbaar per type | 7 |
| Ernstniveau per verschil | 7 |
| Rapport als objecten, exporteerbaar, met nalevingspercentage | 8 |
| Rechtzetten in berekende volgorde | 12, 13 |
| Waarschuwing bij circulaire afhankelijkheden | 12 |
| Chocolatey buiten de sortering via een bootstrapstap | 11 |
| `-WhatIf` | 6, 13 |
| `-Confirm` bij grote impact | 13 |
| Beschermde lijst met WinRM als uitzondering | 10 |
| Centrale logging | 2, en in elke stap |
| Foutafhandeling: ongeldige configuratie, onbereikbare server, rechten, mislukte correctie | 4, 8, 10, 13 |
| Pester-tests die draaien zonder lab | elke stap, bewezen door CI vanaf 3 |
| Nieuw type zonder wijziging aan de kern | 6, bewezen in 9 |
| Documentatie en comment-based help | 15 |
| Git en GitHub | 1 |
| Extra: GitHub Actions die de Pester-tests draait bij elke push | 3, vroeg gebouwd maar blijft een extra |
| Testlab met drie Server Core-servers | 0, volledig uitgewerkt in `LAB.md` |
| Workgroup met TrustedHosts, geen domeincontroller | `LAB.md` deel 6 |
| Extra: WinRM over HTTPS in plaats van TrustedHosts | 16, onderbouwd in `LAB.md` deel 8.3 |
| Afweging van DSC, Group Policy, Ansible, winget | 0 |
| De overige vijf extra's uit het voorstel | 16 |

---

# Deel 7 — Planning

| Week | Stappen |
|---|---|
| 1 december | 0, 1, 2, 3 |
| 8 december | 4, 5, 6 |
| 15 december | 7, 8, 9 |
| 22 december | 10, 11 |
| 29 december | 12, 13 |
| 5 januari | 14, 15, 17 |
| Overloop | 16, zodra er ruimte is |

Deze indeling houdt de laatste week vrij voor de documentatie en de controle in plaats van voor bouwen. Als iets uitloopt, schuif dan de extra's op en niet de documentatie: daar staat een strafpunt op.
