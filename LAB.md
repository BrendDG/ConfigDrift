# ConfigDrift — labomgeving: opzet, netwerk, beveiliging en snapshots

Dit document hoort in de repo. Het beschrijft hoe het testlab opgezet wordt, hoe het netwerk eruitziet, welke beveiligingskeuzes gemaakt zijn en waarom, en wanneer je een snapshot neemt. Volg het van boven naar onder; elke stap veronderstelt dat de vorige af is.

---

# 1. Ontwerpprincipes

Het lab moet drie dingen tegelijk zijn:

1. **Bereikbaar vanaf de beheermachine**, want zonder remoting werkt de tool niet.
2. **Verbonden met internet**, want de evaluatieversie moet online geactiveerd worden en Chocolatey haalt zijn pakketten van internet.
3. **Afgeschermd van het thuisnetwerk**, want het zijn testservers waarop met opzet foute instellingen aangebracht worden, en ze horen niets op het echte netwerk te kunnen zien of te kunnen bereiken.

Die drie eisen botsen als je één netwerkadapter gebruikt. De oplossing is twee adapters per server, elk met een eigen taak.

| Adapter | Type | Taak | Bereikbaar van buiten |
|---|---|---|---|
| Adapter 1 | Host-only | Beheer: remoting van de beheermachine naar de servers | Enkel vanaf de beheermachine |
| Adapter 2 | NAT | Uitgaand internet: activatie en pakketten ophalen | Niet |

Waarom dit werkt: host-only verbindt enkel de host en de VM's onderling, zonder route naar het internet of naar je thuisnetwerk. NAT geeft uitgaand internet, en daarbij kunnen de virtuele machines elkaar via die adapter niet bereiken, wat de beveiliging ten goede komt. Zonder poortdoorverwijzing is er via NAT ook geen enkele inkomende verbinding mogelijk.

**Gebruik geen bridged adapter.** Dan staan je servers rechtstreeks op je thuisnetwerk, met een adres van je router, zichtbaar voor elk toestel in huis. Dat is precies wat we niet willen, en het maakt je adressen ook onvoorspelbaar.

---

# 2. Netwerkontwerp

```
   jouw thuisnetwerk / internet
              ^
              | uitgaand, via NAT
              |
   +----------+----------+----------+
   |          |          |          |
 [web1]    [web2]    [file1]    (NAT per VM, geen inkomend verkeer)

   beheermachine (jouw Windows-pc)
   192.168.56.1
        |
        |  host-only netwerk 192.168.56.0/24  (geen internet, geen thuisnetwerk)
        |
   +----+---------+-------------+
   |              |             |
 web1           web2          file1
 192.168.56.11  192.168.56.12 192.168.56.21
```

| Naam | Rol in het project | Host-only adres |
|---|---|---|
| beheermachine | jouw pc, draait de module | 192.168.56.1 |
| web1 | rol WebServer | 192.168.56.11 |
| web2 | rol WebServer | 192.168.56.12 |
| file1 | rol FileServer | 192.168.56.21 |

Het subnetmasker is 255.255.255.0 (prefix 24). **Op de host-only adapter wordt géén standaardgateway ingesteld.** De route naar internet loopt via de NAT-adapter; zet je ook op host-only een gateway, dan weet Windows niet meer waar het verkeer heen moet en breekt het internet in de VM.

De webservers krijgen .11 en .12, de fileserver .21. Die opdeling per tiental is geen eis maar maakt later meteen duidelijk welke rol een adres heeft.

---

# 3. Voorbereiding op de beheermachine

## 3.1 Software

Installeer: VirtualBox, PowerShell 7, Git, Node.js (voor Claude Code), en Pester 5 met `Install-Module -Name Pester -Force`.

## 3.2 Schijfruimte

Reken op 25 tot 35 GB per server inclusief snapshots, dus **minstens 120 GB vrij**. Een Server Core-installatie is ongeveer 10 GB, maar elke snapshot bewaart de wijzigingen sindsdien en groeit mee. Loop je later toch vast, verwijder dan de snapshot `03-chocolatey`; die is handig maar niet noodzakelijk.

## 3.3 Het host-only netwerk aanmaken

Bij een verse installatie van VirtualBox bestaat er nog geen host-only netwerk; maak je het eerste aan, dan krijgt het standaard het bereik 192.168.56.0/24 met de host op .1.

1. Open VirtualBox, ga naar **File, Tools, Network Manager**, tabblad **Host-only Networks**, en maak er één aan als die nog niet bestaat.
2. Controleer dat het adres van de host **192.168.56.1** is met masker 255.255.255.0. Staat er iets anders, pas het aan of onthoud het echte adres en gebruik dat consequent.
3. Ga naar het tabblad **DHCP Server** en **zet die uit**. Standaard staat er een DHCP-server die de adressen in het host-only netwerk uitdeelt; zonder die server stel je alle adressen zelf in. Dat willen we hier, want vaste adressen maken je configuratiebestand en TrustedHosts stabiel.
4. Controleer achteraf met `ipconfig` op je pc dat er een adapter "VirtualBox Host-Only Network" bestaat met 192.168.56.1.

## 3.4 De WinRM-dienst op je eigen machine

Om TrustedHosts te kunnen instellen moet de WinRM-dienst op je eigen machine draaien, ook al ontvang je zelf geen verbindingen. Open PowerShell **als administrator**:

```powershell
Start-Service WinRM
Set-Service WinRM -StartupType Automatic
```

---

# 4. De virtuele machines aanmaken

Doe dit drie keer. De instellingen zijn identiek op de naam en het IP-adres na.

## 4.1 De ISO ophalen

Download de evaluatie-ISO van Windows Server via het Microsoft Evaluation Center. Je hebt één ISO nodig voor alle drie de VM's.

## 4.2 Instellingen per VM

| Instelling | Waarde |
|---|---|
| Naam | web1, web2 of file1 |
| Type | Microsoft Windows, Windows 2022/2025 (64-bit) |
| Geheugen | 2048 MB |
| Processoren | 2 |
| Schijf | VDI, dynamisch toegewezen, 40 GB |
| Adapter 1 | Host-only, het netwerk uit stap 3.3 |
| Adapter 2 | NAT |
| Audio | uit |
| Gedeeld klembord | uitgeschakeld |
| Drag-and-drop | uitgeschakeld |
| Gedeelde mappen | geen |

Windows Server vraagt geen TPM en geen Secure Boot, in tegenstelling tot Windows 11, dus de standaardinstellingen van VirtualBox zijn goed.

Klembord, drag-and-drop en gedeelde mappen staan uit omdat ze een brug vormen tussen je echte machine en de testservers. Je hebt ze niet nodig: alles gaat via remoting.

**Installeer geen Guest Additions.** Op Server Core hebben ze geen nut, want je werkt niet in de console, en het is extra software op een machine die je juist schoon wil houden.

## 4.3 Windows installeren

1. Start de VM met de ISO aangekoppeld.
2. Kies bij de editie **Windows Server Standard Evaluation**, dus de versie **zonder** "(Desktop Experience)". Dat is Server Core.
3. Kies "Custom" en installeer op de lege schijf.
4. Stel bij de eerste aanmelding het beheerderswachtwoord in. Gebruik een lang, uniek wachtwoord en bewaar het in een wachtwoordbeheerder, niet in de repo.

## 4.4 Activeren

De evaluatie moet **binnen tien dagen online geactiveerd** worden, anders sluit de server zichzelf automatisch af. De NAT-adapter zorgt voor internet, dus dit lukt meteen na de installatie. Controleer de status met:

```powershell
slmgr /xpr
```

**Neem nu snapshot `01-base`** (zie deel 7).

---

# 5. Elke server configureren

Alles hieronder gebeurt in de console van de VM. Op Server Core krijg je een opdrachtprompt; typ `powershell` om in PowerShell te komen.

## 5.1 Computernaam

Gebruik `sconfig`, optie 2, om de naam te zetten (web1, web2 of file1) en herstart wanneer het gevraagd wordt. Of in PowerShell:

```powershell
Rename-Computer -NewName 'web1' -Restart
```

## 5.2 De juiste adapter vinden

Je hebt twee adapters en moet weten welke de host-only is. Omdat je de DHCP-server hebt uitgezet, heeft de host-only adapter nog geen bruikbaar adres, terwijl de NAT-adapter er al een van VirtualBox heeft gekregen in het bereik 10.0.2.x.

```powershell
Get-NetIPConfiguration
```

De adapter **zonder** 10.0.2.x-adres is de host-only adapter. Noteer de `InterfaceIndex`.

## 5.3 Vast IP-adres zetten

Vervang `<index>` door de index uit de vorige stap en het adres door dat van deze server.

```powershell
New-NetIPAddress -InterfaceIndex <index> -IPAddress 192.168.56.11 -PrefixLength 24
```

Let op: **geen** `-DefaultGateway` op deze adapter, en ook geen DNS-server. Dat loopt via NAT.

Controleer daarna dat de NAT-adapter nog altijd internet heeft:

```powershell
Test-NetConnection -ComputerName chocolatey.org -Port 443
```

## 5.4 Het netwerkprofiel op privé zetten

Dit is een stap die vaak overgeslagen wordt en dan uren kost. Windows classificeert een nieuw netwerk als openbaar, en `Enable-PSRemoting` weigert dan de firewallregels aan te maken.

```powershell
Set-NetConnectionProfile -InterfaceIndex <index> -NetworkCategory Private
```

## 5.5 Remoting aanzetten

```powershell
Enable-PSRemoting -Force
```

Dit start de WinRM-dienst, zet ze op automatisch en maakt de firewallregels aan. Weigert het commando alsnog door het netwerkprofiel, gebruik dan `Enable-PSRemoting -Force -SkipNetworkProfileCheck`.

## 5.6 Lokale beheerder over het netwerk toelaten

Windows beperkt standaard de rechten van een lokaal beheerdersaccount dat van buiten komt, waardoor remoting faalt met "Access is denied" ook als het wachtwoord juist is. In een workgroup zonder domein moet je dat expliciet toestaan:

```powershell
New-ItemProperty -Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System' `
                 -Name 'LocalAccountTokenFilterPolicy' `
                 -PropertyType DWord -Value 1 -Force
```

Dit is een bewuste versoepeling. Zie deel 8.2 voor waarom ze hier aanvaardbaar is en wat je in een echte omgeving zou doen. Dat is ook een vraag die je op je verdediging kan krijgen.

## 5.7 Controleren en vastleggen

```powershell
Get-NetIPConfiguration
Get-Service WinRM
```

Als het adres klopt en WinRM draait, is deze server klaar. **Neem snapshot `02-remoting`.**

---

# 6. De beheermachine naar de servers laten wijzen

Doe dit één keer, nadat alle drie de servers hun adres hebben.

## 6.1 Namen laten werken

Op het host-only netwerk is er geen DNS. Voeg daarom de drie namen toe aan het hosts-bestand, zodat je overal met namen kan werken in plaats van met adressen. Dat maakt je configuratiebestand leesbaar en lijkt op een echte omgeving. PowerShell **als administrator**:

```powershell
$hosts = "$env:SystemRoot\System32\drivers\etc\hosts"
Add-Content -Path $hosts -Value "192.168.56.11`tweb1"
Add-Content -Path $hosts -Value "192.168.56.12`tweb2"
Add-Content -Path $hosts -Value "192.168.56.21`tfile1"
```

Controleer met `ping web1` dat de naam herleid wordt. Dat `ping` zelf geen antwoord krijgt is normaal; het gaat erom dat er een adres getoond wordt.

## 6.2 TrustedHosts

Omdat er geen domein is, kan Windows de identiteit van de servers niet verifiëren met Kerberos. Je moet de drie namen daarom expliciet vertrouwen. PowerShell **als administrator**:

```powershell
Set-Item WSMan:\localhost\Client\TrustedHosts -Value 'web1,web2,file1' -Force
Get-Item WSMan:\localhost\Client\TrustedHosts
```

**Nooit een wildcard.** `Set-Item ... -Value '*'` laat je verbinden met elke machine die zich als iets voordoet, en dat is precies het risico dat TrustedHosts hoort te beperken.

Let op: de naam in TrustedHosts moet exact de naam zijn waarmee je verbindt. Verbind je met een IP-adres, dan moet dat adres in de lijst staan.

## 6.3 Testen

```powershell
Test-WSMan -ComputerName web1

$cred = Get-Credential          # gebruikersnaam: web1\Administrator
Invoke-Command -ComputerName web1 -Credential $cred -ScriptBlock { $env:COMPUTERNAME }
```

Herhaal voor web2 en file1. Werkt dit voor alle drie, dan is het lab klaar en kan je aan stap 1 van `PLAN.md` beginnen.

---

# 7. Snapshots

Snapshots zijn je terugweg. Zonder snapshot kan één foute correctie je een avond kosten; met snapshot ben je in dertig seconden terug.

## 7.1 De vaste reeks

| Naam | Wanneer | Waarom je ze wil |
|---|---|---|
| `01-base` | Na installatie en activatie, voor elke configuratie | De absolute terugweg. Verwijder deze nooit |
| `02-remoting` | Na naam, IP, netwerkprofiel, remoting en de registersleutel | **Je werksnapshot.** Hier keer je het vaakst naar terug. Verwijder deze nooit |
| `03-chocolatey` | Nadat Chocolatey geïnstalleerd en getest is | Spaart tijd, want Chocolatey installeren duurt enkele minuten. Mag weg bij plaatsnood |
| `04-drift` | Na het aanbrengen van de drift voor de demonstratie | Laat je in één klik naar de demonstratietoestand springen in januari |

## 7.2 Wanneer je verplicht een snapshot neemt

- **Voor de eerste keer dat je een `Set`-functie tegen een VM laat draaien.** Dit geldt voor elke plugin, maar het is kritiek bij de firewallplugin in stap 10 van `PLAN.md`.
- Voor je met de hand drift aanbrengt in stap 14 van `PLAN.md`.
- Voor je iets uitprobeert waarvan je niet weet wat het doet.

## 7.3 Regels

- Snapshots nemen en terugzetten doe je met de VM **afgesloten**, niet in de pauzestand. Dat houdt de toestand voorspelbaar en vermijdt halve schrijfacties.
- Zet alle drie de servers samen terug, niet één. Een rapport over een park waarin één server uit een andere tijd komt, is onbruikbaar.
- Geef elke snapshot die je zelf extra neemt een naam met datum en reden, bijvoorbeeld `2026-12-14-voor-firewalltest`. "Snapshot 7" zegt je in januari niets meer.
- Ruim je eigen tussentijdse snapshots op zodra je ze niet meer nodig hebt. De vier uit de vaste reeks laat je staan.

---

# 8. Beveiliging

## 8.1 Wat de opzet oplevert

| Maatregel | Wat ze voorkomt |
|---|---|
| Beheer via host-only in plaats van bridged | De servers staan niet op je thuisnetwerk; niets in huis kan ze bereiken en zij kunnen je thuisnetwerk niet zien |
| NAT enkel voor uitgaand verkeer, geen poortdoorverwijzing | Geen enkele inkomende verbinding van internet naar de servers |
| Geen gedeeld klembord, geen gedeelde mappen, geen Guest Additions | Geen brug tussen je echte machine en de testservers |
| Firewall op de servers blijft aan | `Enable-PSRemoting` opent enkel wat WinRM nodig heeft |
| TrustedHosts met expliciete namen | Je verbindt enkel met de drie machines die je zelf benoemd hebt |
| Vaste adressen in plaats van DHCP | Je weet altijd met welke machine je praat |
| Geen echte gegevens in het lab | Ook als er iets misloopt, staat er niets op het spel |

## 8.2 De versoepeling die we bewust doen

`LocalAccountTokenFilterPolicy` op 1 zetten haalt een beveiliging weg: het geeft een lokaal beheerdersaccount zijn volle rechten wanneer het van het netwerk komt. Dat doe je niet zomaar.

Hier is het aanvaardbaar om drie redenen: het beheernetwerk is geïsoleerd en enkel vanaf je eigen machine bereikbaar, de servers bevatten geen echte gegevens, en er is geen alternatief zonder domein.

In een echte omgeving zou je dit niet zo doen. Daar is er een domein, gebruik je domeinaccounts met Kerberos, en is deze sleutel niet nodig. Dat is ook het eerlijke antwoord als je docent ernaar vraagt: de keuze volgt uit het ontbreken van een domein, en dat ontbreken is zelf een bewuste keuze omdat je oplossing ook buiten een domein moet werken.

## 8.3 WinRM zonder versleuteling

In het lab loopt WinRM over HTTP. Dat is verdedigbaar omdat het verkeer het host-only netwerk nooit verlaat: het gaat van je eigen machine naar een virtuele machine op diezelfde machine, zonder fysiek netwerk ertussen. WinRM over HTTPS staat als extra in `PLAN.md` stap 16, punt 6, en is de juiste oplossing zodra er een echt netwerk tussen zit.

## 8.4 Wachtwoorden en de repo

- Gebruik per server hetzelfde lokale beheerderswachtwoord voor het gemak, maar maak het lang en uniek voor dit lab.
- Haal credentials altijd op met `Get-Credential`, nooit uit een bestand en nooit uit de code.
- Zet in `.gitignore` een regel voor alles wat geheimen kan bevatten, en commit nooit een configuratiebestand met een wachtwoord erin. Een configuratiebestand van ConfigDrift hoort er ook geen te kunnen bevatten; als je merkt dat je er een in wil zetten, is dat een ontwerpfout.
- Commit geen logbestanden. Ze bevatten servernamen en foutmeldingen die niemand buiten het project nodig heeft.

## 8.5 Extra afscherming, optioneel

Heb je de NAT-adapter een tijd niet nodig, bijvoorbeeld tijdens het testen van de vergelijkingsmotor, dan kan je die in de VM-instellingen tijdelijk loskoppelen. De servers blijven dan bereikbaar via host-only maar hebben geen internet meer. Vergeet niet ze weer aan te zetten voor je met Chocolatey werkt.

---

# 9. Problemen oplossen

| Symptoom | Oorzaak | Oplossing |
|---|---|---|
| `Invoke-Command` geeft "Access is denied" terwijl het wachtwoord juist is | `LocalAccountTokenFilterPolicy` ontbreekt | Stap 5.6 op die server uitvoeren |
| "WinRM cannot process the request" met een verwijzing naar TrustedHosts | De naam staat niet in TrustedHosts op je eigen machine | Stap 6.2, en controleer dat de naam exact overeenkomt met wat je gebruikt |
| `Set-Item WSMan:\...` geeft een fout over de provider | De WinRM-dienst draait niet op je eigen machine | Stap 3.4 |
| `Enable-PSRemoting` klaagt over het netwerkprofiel | Het netwerk is als openbaar geclassificeerd | Stap 5.4, of `-SkipNetworkProfileCheck` |
| `Test-WSMan` geeft geen antwoord | Verkeerd adres, host-only adapter niet ingesteld, of de VM staat uit | `Get-NetIPConfiguration` in de VM, en `ping web1` op je pc |
| Geen internet in de VM | NAT-adapter ontbreekt, of er staat een gateway op de host-only adapter | Adapter 2 nakijken; gateway van host-only verwijderen |
| De server sluit zichzelf af | De evaluatie is niet binnen tien dagen geactiveerd | Internet nakijken en `slmgr /xpr` |
| `ping web1` kent de naam niet | Het hosts-bestand mist de regel | Stap 6.1, en open de editor als administrator |
| De VM start traag of de pc wordt onbruikbaar | Te veel geheugen of kernen toegekend | Terug naar 2048 MB en 2 kernen per VM; niet alle drie tegelijk draaien als het niet moet |

---

# 10. Checklist

Vink dit af voor je aan stap 1 van `PLAN.md` begint.

- [ ] VirtualBox, PowerShell 7, Git, Node.js en Pester 5 staan op de beheermachine
- [ ] Minstens 120 GB vrije schijfruimte
- [ ] Host-only netwerk bestaat, host staat op 192.168.56.1, DHCP staat uit
- [ ] WinRM-dienst draait op de beheermachine en staat op automatisch
- [ ] Drie VM's aangemaakt met twee adapters, host-only en NAT
- [ ] Server Core geïnstalleerd, dus zonder Desktop Experience
- [ ] Alle drie geactiveerd, `slmgr /xpr` geeft een geldige datum
- [ ] Namen gezet: web1, web2, file1
- [ ] Vaste adressen gezet, zonder gateway op de host-only adapter
- [ ] Netwerkprofiel op privé
- [ ] Remoting aan, WinRM draait
- [ ] `LocalAccountTokenFilterPolicy` op 1
- [ ] Hosts-bestand op de beheermachine aangevuld
- [ ] TrustedHosts gezet met de drie namen, geen wildcard
- [ ] `Invoke-Command` werkt naar alle drie
- [ ] Snapshots `01-base` en `02-remoting` staan op alle drie
- [ ] Internet werkt in de VM's, getest richting chocolatey.org
