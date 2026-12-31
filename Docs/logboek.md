# Logboek ConfigDrift

Dit logboek bevat per onderdeel mijn eigen uitleg. De uitgebreide documentatie staat in [README.md](../README.md), de opzet van het testlab in [LAB.md](../LAB.md). Hoe ik Claude Code gebruikt heb, staat in de README.

De grijze blokken met "Feitelijke gegevens" zijn opgezocht in de repo en zijn geen deel van mijn uitleg.

## 1. Moduleskelet

- Wat doet dit onderdeel?
  - ...
- Waarom is het zo gebouwd?
  - ...
- Welk alternatief heb ik niet gekozen, en waarom niet?
  - ...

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
  - ...
- Waarom is het zo gebouwd?
  - ...
- Welk alternatief heb ik niet gekozen, en waarom niet?
  - ...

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
  - ...
- Waarom is het zo gebouwd?
  - ...
- Welk alternatief heb ik niet gekozen, en waarom niet?
  - ...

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
  - ...
- Waarom is het zo gebouwd?
  - ...
- Welk alternatief heb ik niet gekozen, en waarom niet?
  - ...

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
  - ...
- Waarom is het zo gebouwd?
  - ...
- Welk alternatief heb ik niet gekozen, en waarom niet?
  - ...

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
  - ...
- Waarom is het zo gebouwd?
  - ...
- Welk alternatief heb ik niet gekozen, en waarom niet?
  - ...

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
  - ...
- Waarom is het zo gebouwd?
  - ...
- Welk alternatief heb ik niet gekozen, en waarom niet?
  - ...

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
  - ...
- Waarom is het zo gebouwd?
  - ...
- Welk alternatief heb ik niet gekozen, en waarom niet?
  - ...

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
  - ...
- Waarom is het zo gebouwd?
  - ...
- Welk alternatief heb ik niet gekozen, en waarom niet?
  - ...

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
  - ...
- Waarom is het zo gebouwd?
  - ...
- Welk alternatief heb ik niet gekozen, en waarom niet?
  - ...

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
  - ...
- Waarom is het zo gebouwd?
  - ...
- Welk alternatief heb ik niet gekozen, en waarom niet?
  - ...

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
  - ...
- Waarom is het zo gebouwd?
  - ...
- Welk alternatief heb ik niet gekozen, en waarom niet?
  - ...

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
  - ...
- Waarom is het zo gebouwd?
  - ...
- Welk alternatief heb ik niet gekozen, en waarom niet?
  - ...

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
  - ...
- Waarom is het zo gebouwd?
  - ...
- Welk alternatief heb ik niet gekozen, en waarom niet?
  - ...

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
  - ...
- Waarom is het zo gebouwd?
  - ...
- Welk alternatief heb ik niet gekozen, en waarom niet?
  - ...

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
  - ...
- Waarom is het zo gebouwd?
  - ...
- Welk alternatief heb ik niet gekozen, en waarom niet?
  - ...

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
  - ...
- Waarom is het zo gebouwd?
  - ...
- Welk alternatief heb ik niet gekozen, en waarom niet?
  - ...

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

Nog uit te testen en in te vullen.

### PowerShell DSC

- Wat heb ik geprobeerd?
  - ...
- Wat zag ik?
  - ...
- Wat miste ik tegenover deze module?
  - ...

### Group Policy

- Wat heb ik geprobeerd?
  - ...
- Wat zag ik?
  - ...
- Wat miste ik tegenover deze module?
  - ...

### winget

- Wat heb ik geprobeerd?
  - ...
- Wat zag ik?
  - ...
- Wat miste ik tegenover deze module?
  - ...
