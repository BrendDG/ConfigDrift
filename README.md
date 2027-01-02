[![CI](https://github.com/BrendDG/ConfigDrift/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/BrendDG/ConfigDrift/actions/workflows/ci.yml)

# ConfigDrift

Servers die hetzelfde horen te zijn, groeien na verloop van tijd uit elkaar: iemand zet een poort open, stopt een service of installeert iets met de hand. Dat heet *configuratiedrift*.

ConfigDrift is een PowerShell-module die dat opspoort en rechtzet. Je beschrijft in één bestand hoe je Windows-servers eruit moeten zien. De module kijkt op elke server hoe het er werkelijk uitziet, toont de verschillen en kan ze rechtzetten. Enkel wat afwijkt, wordt aangepast.

Ze controleert vier soorten instellingen: **services**, **registerwaarden** (onder `HKLM`), **firewallregels** en **software**.

## Inhoud

- [Vereisten](#vereisten)
- [Installeren](#installeren)
- [Je eerste scan](#je-eerste-scan)
- [Het configuratiebestand](#het-configuratiebestand)
- [Gebruik](#gebruik)
- [Strict en Lenient](#strict-en-lenient)
- [Een correctie terugdraaien](#een-correctie-terugdraaien)
- [Een nieuwe plugin toevoegen](#een-nieuwe-plugin-toevoegen)
- [Testen en de pijplijn](#testen-en-de-pijplijn)
- [Het testlab](#het-testlab)
- [Analyse en ontwerpkeuzes](#analyse-en-ontwerpkeuzes)
- [Bekende beperkingen](#bekende-beperkingen)
- [Gebruik van Claude Code](#gebruik-van-claude-code)
- [Bronnen](#bronnen)

## Vereisten

| Waar | Wat | Waarom |
|---|---|---|
| Beheermachine | PowerShell 7 | De module zelf draait hier en gebruikt schrijfwijzen die pas in versie 7 bestaan. |
| Doelservers | Windows PowerShell 5.1 | Dat zit standaard in Windows Server. Je hoeft op de servers dus geen PowerShell te installeren. |
| Doelservers | PowerShell Remoting (WinRM) aan, en een beheerdersaccount | De module leest en wijzigt op afstand. |
| Beheermachine | Pester 5 | Enkel nodig om de tests te draaien, niet om de module te gebruiken. |

Alles wat op een server uitgevoerd wordt, is bewust in de oudere schrijfwijze van 5.1 geschreven. Een test controleert dat voor elke plugin.

Er is geen domein nodig: ConfigDrift werkt met servers in een werkgroep.

Enkel als je software laat rechtzetten, moet een server ook internet hebben. Pakketten komen dan van Chocolatey. Ontbreekt Chocolatey op een server, dan installeert `Repair-ConfigDrift` het eerst.

## Installeren

Open PowerShell 7 (`pwsh`), haal de code op en importeer de module:

```powershell
git clone https://github.com/BrendDG/ConfigDrift.git
Set-Location ConfigDrift
Import-Module ./ConfigDrift
```

Heb je de code als ZIP-bestand gedownload, dan blokkeert Windows de scripts. Hef dat eerst op, in de uitgepakte map:

```powershell
Get-ChildItem -Recurse | Unblock-File
```

Controleer of het gelukt is. Je hoort deze vijf functies te zien:

```powershell
Get-Command -Module ConfigDrift
```

| Functie | Wat ze doet |
|---|---|
| `Test-ConfigDriftConfiguration` | Controleert een configuratiebestand en toont alle fouten |
| `Get-ConfigDriftConfiguration` | Leest een configuratiebestand in als object |
| `Get-ConfigDriftReport` | Scant de servers en geeft een rapport terug |
| `Repair-ConfigDrift` | Zet de afwijkingen recht |
| `Restore-ConfigDrift` | Zet de toestand van voor een correctie terug |

Uitleg bij een functie vraag je op met `Get-Help Repair-ConfigDrift -Full`.

## Je eerste scan

Een scan leest enkel uit en wijzigt niets.

**1. Laat je pc de servers vertrouwen.** Zonder domein kan Windows niet nagaan of een server is wie hij zegt te zijn. Je geeft daarom zelf op welke servers je vertrouwt. Voer dit één keer uit in PowerShell **als administrator**, met de namen van je eigen servers. Let op: dit vervangt een bestaande lijst.

```powershell
Start-Service WinRM
Set-Item WSMan:\localhost\Client\TrustedHosts -Value 'web1,web2,file1'
```

Gebruik nooit `*`, want dan vertrouw je elke machine.

**2. Controleer of een server antwoordt:**

```powershell
Test-WSMan -ComputerName web1
```

Krijg je een fout, kijk dan in [LAB.md, deel 9](LAB.md#9-problemen-oplossen). Daar staan de meest voorkomende oorzaken.

**3. Maak je eigen configuratiebestand.** Vertrek van het voorbeeld en pas minstens het blok `Hosts` aan:

```powershell
Copy-Item -Path ./Config/lab.psd1 -Destination ./Config/mijn-servers.psd1
```

**4. Controleer het bestand.** Komt er niets terug, dan is het in orde:

```powershell
Test-ConfigDriftConfiguration -Path ./Config/mijn-servers.psd1
```

**5. Scan.** PowerShell vraagt om het wachtwoord. Hetzelfde account wordt voor alle servers gebruikt.

```powershell
$report = Get-ConfigDriftReport -Path ./Config/mijn-servers.psd1 -Credential Administrator
$report.ByComputer | Format-Table
```

## Het configuratiebestand

Een configuratie is een `.psd1`-bestand. PowerShell leest dat als gegevens, dus er kan geen code uit uitgevoerd worden. **Zet er nooit een wachtwoord in.**

Dit voorbeeld bevat elk blok en elk veld. Het volledige bestand van het testlab staat in [Config/lab.psd1](Config/lab.psd1).

```powershell
@{
    # ---- Meta (optioneel) -----------------------------------------------------------
    # Een naam en een beschrijving voor de lezer. ConfigDrift doet er niets mee.
    Meta = @{
        Name        = 'Mijn servers'
        Description = 'Twee webservers en een fileserver'
    }

    # ---- Logging (optioneel) --------------------------------------------------------
    # Path          het logbestand op je eigen pc; de map wordt zo nodig aangemaakt
    # MinimumLevel  wat er minstens gelogd wordt: Info, Warning of Error
    # Correcties worden altijd gelogd, ook als MinimumLevel hoger staat.
    # Zonder dit blok komt het log in %TEMP%\ConfigDrift\configdrift.log.
    Logging = @{
        Path         = 'C:\ConfigDrift\logs\configdrift.log'
        MinimumLevel = 'Info'
    }

    # ---- Snapshot (optioneel) -------------------------------------------------------
    # Path  de map waarin Repair-ConfigDrift de toestand van voor elke correctie bewaart.
    # Zonder dit blok is het de map snapshots naast het logbestand.
    Snapshot = @{
        Path = 'C:\ConfigDrift\logs\snapshots'
    }

    # ---- Comparison (verplicht) -----------------------------------------------------
    # De vergelijkingsmodus per type:
    #   Lenient  controleer enkel wat in dit bestand staat
    #   Strict   meld ook wat op de server staat maar niet in dit bestand
    # Een type dat je hier niet opgeeft, is Lenient.
    Comparison = @{
        Service  = 'Lenient'
        Registry = 'Lenient'
        Firewall = 'Strict'
        Software = 'Strict'
    }

    # ---- Protected (optioneel): de beschermde lijst ---------------------------------
    # Instellingen die gescand worden, maar NOOIT gecorrigeerd. Elke sleutel heeft de vorm
    # Type:Id. De Id is:
    #   Service   de servicenaam                  Service:WinRM
    #   Registry  het pad, een \ en de naam       Registry:HKLM:\SOFTWARE\Contoso\Environment
    #   Firewall  de naam van de regel            Firewall:FPS-SMB-In-TCP
    #   Software  de pakketnaam                   Software:7zip
    # De firewallregels van WinRM (WINRM-HTTP-*) zijn altijd beschermd, ook als je ze hier
    # weglaat. Anders zou een correctie je eigen toegang tot de server kunnen afsluiten.
    Protected = @(
        'Service:WinRM'
    )

    # ---- Hosts (verplicht) ----------------------------------------------------------
    # Name   de naam waarmee je verbinding maakt; elke naam mag maar één keer voorkomen
    # Roles  optioneel: de rollen van deze server, uit het blok Roles hieronder
    Hosts = @(
        @{ Name = 'web1'; Roles = @('WebServer') }
        @{ Name = 'web2'; Roles = @('WebServer') }
        @{ Name = 'file1' }
    )

    # ---- Baseline (verplicht) -------------------------------------------------------
    # Geldt voor elke server. Per type een lijst instellingen.
    #
    # Deze velden mag je bij ELKE instelling zetten:
    #   Severity   de ernst als ze afwijkt: Low, Medium, High of Critical. Zonder dit veld
    #              geldt een standaard per type.
    #   DependsOn  sleutels (Type:Id) van instellingen die eerst rechtgezet moeten worden.
    Baseline = @{

        # Name       de servicenaam, niet de weergavenaam
        # Status     optioneel: Running of Stopped
        # StartType  optioneel: Automatic, Manual of Disabled
        Service = @(
            @{ Name = 'W32Time'; Status = 'Running'; StartType = 'Automatic'; Severity = 'High' }
            @{ Name = 'WinRM'; Status = 'Running' }
        )

        # Path       de registersleutel, altijd onder HKLM:\
        # Name       de naam van de waarde
        # Value      de gewenste inhoud; hoofdletters tellen mee
        # ValueType  optioneel: het type, zoals String, ExpandString, MultiString, DWord of QWord
        Registry = @(
            @{ Path = 'HKLM:\SOFTWARE\Contoso'; Name = 'Environment'; Value = 'Prod'; ValueType = 'String' }
        )

        # Name          de pakketnaam bij Chocolatey
        # RegistryName  verplicht: het patroon waaronder het programma in het register staat,
        #               met * als jokerteken. Chocolatey zegt 7zip, het register zegt
        #               "7-Zip 26.06 (x64)". Die namen worden nooit van elkaar afgeleid.
        # Version       optioneel: de gewenste versie, zoals Chocolatey ze schrijft
        #
        # Het register bepaalt of iets geïnstalleerd is, ook als dat met de hand gebeurde.
        # Chocolatey bepaalt de versie en doet de installatie.
        Software = @(
            @{ Name = '7zip'; RegistryName = '7-Zip*'; Version = '26.6.0' }
        )
    }

    # ---- Roles (verplicht, mag leeg zijn: @{}) --------------------------------------
    # Een rol komt bovenop de basis. Staat dezelfde instelling in allebei, dan vervangt die
    # van de rol de hele instelling: herhaal dus ook de velden die gelijk blijven.
    # Spreken twee rollen van een server elkaar tegen, dan wint de laatst vermelde, met een
    # waarschuwing.
    Roles = @{
        WebServer = @{

            # Name       de naam van de regel (niet de weergavenaam)
            # Direction  Inbound of Outbound
            # Action     Allow of Block
            # Protocol   bijvoorbeeld TCP of UDP
            # LocalPort  de poort
            # Met enkel een Name wordt er enkel op naam vergeleken. De andere vier zijn nodig om
            # een ontbrekende regel te kunnen aanmaken. Een uitgeschakelde regel is een afwijking.
            Firewall = @(
                @{
                    Name = 'ConfigDrift-HTTP-In'; Direction = 'Inbound'; Action = 'Allow'
                    Protocol = 'TCP'; LocalPort = 80
                }
            )

            # git wordt pas geïnstalleerd nadat 7zip in orde is.
            Software = @(
                @{ Name = 'git'; RegistryName = 'Git'; DependsOn = @('Software:7zip') }
            )
        }
    }
}
```

## Gebruik

### Een configuratie valideren

```powershell
Test-ConfigDriftConfiguration -Path ./Config/lab.psd1
```

Je krijgt **niets** terug als het bestand klopt. Anders krijg je per fout de plaats en de uitleg, alle fouten tegelijk. Bijvoorbeeld, voor een bestand met drie fouten:

```text
Location                             Message
--------                             -------
Comparison.Firewall                  Onbekende vergelijkingsmodus 'Streng'. Toegelaten: Strict, Lenient.
Roles.WebServer.Service[0].DependsOn Sleutel '7zip' heeft een verkeerd formaat. Verwacht: Type:Id, zonder spaties errond.
Hosts[1]                             De server 'web1' staat er meer dan één keer in.
```

`Hosts[1]` is de **tweede** server: PowerShell telt vanaf 0.

Een scan en een correctie doen deze controle ook. Bij een fout stoppen ze voor er iets met een server gebeurt.

### Scannen

```powershell
$credential = Get-Credential
$report = Get-ConfigDriftReport -Path ./Config/lab.psd1 -Credential $credential
```

Je krijgt één rapport terug met:

| Onderdeel | Inhoud |
|---|---|
| `Total`, `Compliant`, `Drifted`, `Missing`, `Unexpected`, `Error` | hoeveel instellingen er in elke toestand zijn |
| `CompliancePercentage` | welk deel van de gecontroleerde instellingen klopt |
| `ByComputer`, `ByType` | dezelfde cijfers per server en per type |
| `Findings` | elke instelling apart, met `DesiredValue`, `ActualValue` en `Difference` |

De toestanden betekenen:

| Toestand | Betekenis |
|---|---|
| `Compliant` | klopt |
| `Drifted` | bestaat, maar wijkt af |
| `Missing` | staat in de configuratie, maar niet op de server |
| `Unexpected` | staat op de server, maar niet in de configuratie (enkel in modus Strict) |
| `Error` | kon niet gelezen worden, bijvoorbeeld omdat de server uitstaat |

`Error` telt niet mee in het percentage, want van die instellingen is niet geweten of ze kloppen. Kijk dus altijd ook naar het aantal Errors. Een server die uitstaat, stopt de scan van de andere niet.

Het rapport bestaat uit objecten. Je kan ze filteren of bewaren:

```powershell
# Alles wat niet in orde is, in een tabel
$report.Findings | Where-Object -Property State -NE 'Compliant' |
    Format-Table -Property ComputerName, Type, Id, State, Severity, Difference

# Alles naar een CSV-bestand, of naar JSON
$report.Findings | Export-Csv -Path ./scan.csv
$report.Findings | ConvertTo-Json -Depth 5 | Set-Content -Path ./scan.json
```

### Rechtzetten

> **Begin altijd met `-WhatIf`.** Staat de firewall op Strict, dan schakelt een correctie **elke** inkomende regel uit die verkeer toelaat en niet in je configuratie staat. Daar horen ook standaardregels van Windows bij. Enkel de regels van WinRM en je beschermde lijst blijven staan.

**Eerst kijken.** Dit toont elke stap, met de huidige en de nieuwe waarde, zonder iets te wijzigen:

```powershell
Repair-ConfigDrift -Path ./Config/lab.psd1 -Credential $credential -WhatIf
```

**Dan uitvoeren.** Met `-Confirm` vraagt ConfigDrift bevestiging bij elke afwijking met ernst High of Critical. Zonder `-Confirm` vraagt het niets.

```powershell
$result = Repair-ConfigDrift -Path ./Config/lab.psd1 -Credential $credential -Confirm
```

**Of enkel wat jij kiest.** Geef bevindingen uit een vers rapport door, bijvoorbeeld enkel de services van web1:

```powershell
$result = $report.Findings |
    Where-Object -FilterScript { $_.ComputerName -eq 'web1' -and $_.Type -eq 'Service' } |
    Repair-ConfigDrift -Path ./Config/lab.psd1 -Credential $credential
```

Je krijgt één object terug met drie delen:

```powershell
$result.Corrections | Format-Table -Property ComputerName, Id, Outcome, Reason   # wat er gebeurd is
$result.After.ByComputer | Format-Table                                          # een nieuwe scan achteraf
$result.SnapshotPath                                                             # om terug te draaien
```

| `Outcome` | Betekenis |
|---|---|
| `Corrected` | rechtgezet |
| `Failed` | geprobeerd, maar mislukt; de reden staat in `Reason` |
| `Skipped` | bewust overgeslagen: beschermd, onleesbaar, of wacht op iets dat niet rechtgezet is |
| `Declined` | je antwoordde nee bij `-Confirm` |
| `WhatIf` | droogloop: getoond, niet uitgevoerd |

In een droogloop gebeurt er geen nieuwe scan en is `After` leeg.

Een mislukte correctie stopt de andere niet. De volgorde volgt uit `DependsOn`. Wachten instellingen in een kring op elkaar, dan slaat ConfigDrift alle correcties van die server over en noemt het de betrokken sleutels.

## Strict en Lenient

De modus beslist over één vraag: **wat doen we met iets dat op de server staat, maar niet in de configuratie?**

- **Lenient** negeert het.
- **Strict** meldt het als `Unexpected`.

**Voorbeeld.** In je configuratie staat enkel de registerwaarde `Environment` onder `HKLM:\SOFTWARE\Contoso`. Iemand zet daar met de hand een waarde `Extra` bij.

| Op de server | Lenient | Strict |
|---|---|---|
| `Environment` = `Prod` | `Compliant` | `Compliant` |
| `Extra` = `Vreemd` | *niet gemeld* | `Unexpected` |

Wat Strict per type bekijkt:

| Type | Wordt gemeld als het niet in de configuratie staat |
|---|---|
| Service | elke service die draait |
| Registry | elke andere waarde in een sleutel die in je configuratie voorkomt; subsleutels niet |
| Firewall | elke ingeschakelde inkomende regel die verkeer toelaat |
| Software | elk programma in het register, behalve updates en verborgen onderdelen |

Strict bekijkt een type enkel op servers waarvoor de configuratie minstens één instelling van dat type bevat. Een server zonder firewallregels in de configuratie krijgt dus ook geen meldingen over onverwachte firewallregels.

## Een correctie terugdraaien

### Met een momentopname

Vlak vóór elke correctie bewaart `Repair-ConfigDrift` de toestand in een momentopname. Elke ronde krijgt een eigen bestand, zoals `snapshot-20270104-153012-418.jsonl`. Het pad staat in het resultaat. Kan het bestand niet geschreven worden, dan gaat de correctie niet door.

```powershell
$result = Repair-ConfigDrift -Path ./Config/lab.psd1 -Credential $credential
$result.SnapshotPath
```

Kijk eerst wat er teruggezet zou worden, en doe het dan echt:

```powershell
$restore = @{
    SnapshotPath = $result.SnapshotPath
    Path         = './Config/lab.psd1'
    Credential   = $credential
}
Restore-ConfigDrift @restore -WhatIf
Restore-ConfigDrift @restore | Format-Table -Property ComputerName, Id, Outcome, Reason
```

Je krijgt per bewaarde instelling een regel. `Restored` betekent teruggezet, `Skipped` overgeslagen, met de reden erbij. Bestond een registerwaarde of firewallregel voor de correctie niet, dan wordt ze verwijderd.

| Type | Terugzetten |
|---|---|
| Registry, Firewall | ja |
| Software | nee, zie hieronder |
| Service | nee; de vorige toestand staat wel in de momentopname |

**Waarom geen software?** De momentopname kent enkel de naam en de versie van een pakket. Dat volstaat niet om het te herstellen: de oude versie is misschien niet meer te krijgen, en welke opties er bij de installatie gekozen werden, is nergens bewaard. Terugzetten zou dus een andere toestand kunnen geven dan voordien. ConfigDrift weigert het daarom, met die reden.

Beschermde instellingen worden ook hier overgeslagen. Een volgende scan meldt wat je terugzette opnieuw als afwijking, want je configuratie is niet veranderd.

### Met de hand

Van elke correctie staat de vorige waarde ook in het logbestand, op één regel. Dat werkt voor alle types. Zo vind je ze terug:

```powershell
Select-String -Path C:\ConfigDrift\logs\configdrift.log -Pattern 'Correctie (gelukt|mislukt): (.*)$' |
    ForEach-Object -Process { $_.Matches[0].Groups[2].Value | ConvertFrom-Json } |
    Select-Object -Property ComputerName, Key, PreviousValue, NewValue
```

`PreviousValue` is wat er stond en wat je dus moet terugzetten. Is ze leeg, dan bestond de instelling niet en betekent terugdraaien: verwijderen.

Waarden waarvan de naam op een geheim wijst, zoals `Password` of `Token`, staan als `***verborgen***` in het log. Die kan je niet uit het log terugzetten.

## Een nieuwe plugin toevoegen

Elk type instelling is een plugin: een map onder `ConfigDrift/Plugins/` met drie functies, elk in een eigen bestand. De mapnaam is het type. Voor geplande taken wordt dat bijvoorbeeld `ConfigDrift/Plugins/ScheduledTask/`:

| Functie | Draait op | Wat ze doet |
|---|---|---|
| `Get-ConfigDriftScheduledTaskState` | de server | Leest uit. Krijgt `-DesiredState` en `-IncludeUnexpected`, en geeft objecten terug met `Key`, `Exists`, `Error` en de uitgelezen velden. |
| `Test-ConfigDriftScheduledTaskState` | je pc | Geeft aan `Compare-ConfigDriftResource` door welke velden vergeleken worden, en geeft de bevindingen terug. |
| `Set-ConfigDriftScheduledTaskState` | de server | Zet één `-Finding` recht en geeft `Changed` en `Error` terug. Heeft `SupportsShouldProcess`. |

Moet een server eerst voorbereid worden, dan mag je een vierde functie toevoegen: `Initialize-ConfigDriftScheduledTaskState`. De softwareplugin installeert er Chocolatey mee.

Wil je dat `Restore-ConfigDrift` het type kan terugzetten, voeg dan `Get-ConfigDriftScheduledTaskRestoreLimit` toe. Die geeft niets terug als het kan, en anders de reden waarom niet. De `Set`-functie moet dan ook een bevinding met `Remove = $true` aankunnen, want een instelling die er voordien niet was, moet verwijderd worden.

De functies die op de server draaien, moeten werken in Windows PowerShell 5.1 en mogen geen andere functies van de module gebruiken, want die staat daar niet.

**Wat moet er in de kern veranderen? Niets.** ConfigDrift vindt plugins via de mappen. Bij het importeren wordt gecontroleerd of de drie functies er zijn; ontbreekt er één, dan stopt het importeren met een melding. Daarna mag het nieuwe type meteen in een configuratiebestand staan. De ernst van een afwijking is dan standaard Medium.

De registerplugin in [ConfigDrift/Plugins/Registry](ConfigDrift/Plugins/Registry) is een goed voorbeeld om van te vertrekken.

## Testen en de pijplijn

Installeer eenmalig Pester 5:

```powershell
Install-Module -Name Pester -RequiredVersion 5.7.1 -Scope CurrentUser -Force -SkipPublisherCheck
```

Alles loopt via `build.ps1`:

| Commando | Wat het doet |
|---|---|
| `./build.ps1 -Task CI` | controleert het manifest en draait alle unit-tests; dit is wat de pijplijn doet |
| `./build.ps1 -Task Manifest` | enkel het manifest en het importeren |
| `./build.ps1 -Task Test` | enkel de unit-tests, met code coverage |
| `./build.ps1 -Task IntegrationTest` | de tests tegen het echte lab |

De unit-tests hebben geen servers nodig: hun antwoorden zijn nagebootst. De resultaten komen in de map `TestResults`.

De **integratietests** dragen de tag `Integration`. Ze vragen om een wachtwoord, scannen het echte lab en wijzigen niets. Ze zijn standaard uitgesloten en draaien dus nooit in de pijplijn.

De pijplijn staat in [.github/workflows/ci.yml](.github/workflows/ci.yml) en draait bij elke push en elke pull request. Ze roept enkel `build.ps1` aan. Een rode build kan je dus op je eigen pc naspelen met hetzelfde commando.

## Het testlab

ConfigDrift is uitgeprobeerd op drie virtuele machines in VirtualBox met Windows Server Core, in een werkgroep:

| Server | Rol | Adres |
|---|---|---|
| `web1` | WebServer | 192.168.56.11 |
| `web2` | WebServer | 192.168.56.12 |
| `file1` | FileServer | 192.168.56.21 |

Elke server heeft een netwerk dat enkel de beheermachine bereikt, en een aparte verbinding voor uitgaand internet. De volledige opzet, met de beveiligingskeuzes en oplossingen voor veelvoorkomende problemen, staat in [LAB.md](LAB.md).

## Analyse en ontwerpkeuzes

Het goedgekeurde voorstel staat in [VOORSTEL.md](VOORSTEL.md). Daar vind je:

- de [analyse van de bestaande situatie](VOORSTEL.md#analyse-van-de-bestaande-infrastructuur), met een SWOT;
- de [gebruikte technologieën](VOORSTEL.md#gebruikte-technologieën) en waarom ze gekozen zijn;
- de [alternatieven die niet weerhouden zijn](VOORSTEL.md#overwogen-en-niet-weerhouden), zoals PowerShell DSC, Group Policy, Ansible en winget.

De keuzes tijdens het bouwen staan per onderdeel in het [logboek](Docs/logboek.md).

## Bekende beperkingen

- Automatisch terugzetten kan enkel voor registerwaarden en firewallregels. Er wordt niet nagegaan of iemand de instelling intussen opnieuw wijzigde. Een geheim wordt niet bewaard en dus ook niet teruggezet. Een registersleutel die door een correctie ontstond, blijft leeg staan.
- De vorige waarde in het log en in de momentopname is die van de scan. Corrigeer je met een oud rapport, dan kan ze intussen veranderd zijn. `MeasuredAt` zegt wanneer ze gemeten is.
- Met de hand geïnstalleerde software wordt gemeld, maar niet automatisch verwijderd.
- Onverwachte services en registerwaarden worden gemeld, maar niet automatisch gestopt of verwijderd.
- Het opstarttype "Automatisch (vertraagd)" wordt gezien als `Automatic`.
- De validatie aanvaardt een veld `Id` om een eigen sleutel te kiezen. Gebruik dat niet bij firewallregels: de correctie zoekt de regel op via de `Id` en vindt hem dan niet.

## Gebruik van Claude Code

Ik heb dit project gebouwd met Claude Code. Hieronder staat hoe.

**Hoe we werkten.** Het project is opgedeeld in stappen. Per stap schreef ik een opdracht met wat er gebouwd moest worden en wanneer het klaar was. Die opdrachten stelde ik op vanuit mijn goedgekeurde voorstel, deels zelf en deels met hulp van Claude. Ik vroeg bij elke stap om uitleg in gewone taal over wat er gemaakt was en waarom die aanpak gekozen was. Die uitleg staat in het [logboek](Docs/logboek.md).

**Wat ik zelf deed.** Ik testte na elke stap zelf of het werkte: eerst de Pester-tests, daarna de module tegen mijn eigen labservers. Pas als dat lukte, ging de stap naar `main`. Ik besliste zelf over de opzet van het lab, over de aanpak in stappen en over de manier van werken met twee branches.

**Wat het lab leerde dat de tests niet zagen.** Twee keer waren alle tests groen en liep het toch mis op een echte server:

- De service Spooler uit de voorbeeldconfiguratie bestaat niet op mijn servers. Ik controleerde op de server welke services er wel zijn en koos RemoteRegistry.
- Het installatiescript van Chocolatey overschreef een variabele van onze eigen functie. Dat kwam pas boven bij het installeren op web2. Nu draait dat script afgeschermd, en er is een test die het afdekt.

## Bronnen

Geraadpleegd op 17 november 2026, voor het voorstel:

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
