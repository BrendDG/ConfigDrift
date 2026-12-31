# Voorbeeldconfiguratie van ConfigDrift: de gewenste toestand van het testlab.
#
# Dit bestand bevat enkel data, geen code: PowerShell leest het in zonder iets uit te voeren.
# Zet hier NOOIT een wachtwoord in. Credentials geef je mee bij het uitvoeren.
#
# Controleren of het bestand klopt:  Test-ConfigDriftConfiguration -Path ./Config/lab.psd1
@{
    # ---- Meta (optioneel): beschrijving voor de lezer ------------------------------------
    Meta = @{
        Name        = 'Labserverpark'
        Description = 'Drie servers: twee webservers en een fileserver'
    }

    # ---- Logging (optioneel): waar de logregels heen gaan --------------------------------
    # MinimumLevel is het laagste niveau dat nog gelogd wordt: Info, Warning of Error.
    Logging = @{
        Path         = 'C:\ConfigDrift\logs\configdrift.log'
        MinimumLevel = 'Info'
    }

    # ---- Snapshot (optioneel): waar de momentopnamen komen --------------------------------
    # Vlak voor elke correctie bewaart Repair-ConfigDrift hier de vorige toestand. Zonder dit blok
    # is het de map snapshots naast het logbestand.
    Snapshot = @{
        Path = 'C:\ConfigDrift\logs\snapshots'
    }

    # ---- Comparison (verplicht): vergelijkingsmodus per type -----------------------------
    # Lenient: enkel wat in dit bestand staat, wordt gecontroleerd.
    # Strict:  wat op de server staat maar niet in dit bestand, telt ook als afwijking.
    Comparison = @{
        Service  = 'Lenient'    # op elke server draaien services die hier niet beschreven zijn
        Registry = 'Lenient'
        Firewall = 'Strict'     # een onverwachte open poort is een veiligheidsrisico
        Software = 'Strict'     # ook met de hand geïnstalleerde software moet opvallen
    }

    # ---- Protected (optioneel): instellingen die nooit gecorrigeerd worden ---------------
    # Elke sleutel heeft de vorm Type:Id. De WinRM-regel staat erin omdat een correctie op die
    # regel de verbinding met de server zou verbreken.
    # Bovendien zijn alle firewallregels van WinRM (WINRM-HTTP-*) ALTIJD beschermd, ook als ze hier
    # niet staan: dat zit in de code en kan via dit bestand niet uitgeschakeld worden.
    # Een beschermde instelling wordt wel gescand en gerapporteerd, maar nooit gecorrigeerd.
    Protected = @(
        'Firewall:WINRM-HTTP-In-TCP'
        # De WinRM-service zelf: zonder die service is de server even onbereikbaar als zonder regel.
        'Service:WinRM'
    )

    # ---- Hosts (verplicht): de servers en hun rollen -------------------------------------
    # Elke rol moet hieronder in het blok Roles bestaan.
    Hosts = @(
        @{ Name = 'web1';  Roles = @('WebServer') }
        @{ Name = 'web2';  Roles = @('WebServer') }
        @{ Name = 'file1'; Roles = @('FileServer') }
    )

    # ---- Baseline (verplicht): geldt voor elke server ------------------------------------
    # Per type een lijst instellingen. Elke instelling mag ook deze velden hebben:
    #   Severity   Low, Medium, High of Critical; overschrijft het standaard ernstniveau
    #   DependsOn  sleutels (Type:Id) van instellingen die eerst in orde moeten zijn
    Baseline = @{
        # Services: Status is Running of Stopped, StartType is Automatic, Manual of Disabled.
        # Een service die niet bestaat, wordt Missing; een die bestaat maar anders staat, Drifted.
        Service = @(
            # De tijdsynchronisatie: certificaten en logbestanden rekenen op een juiste klok.
            @{ Name = 'W32Time'; Status = 'Running'; StartType = 'Automatic'; Severity = 'High' }
            # Remoting zelf: zonder WinRM kan ConfigDrift de server niet meer bereiken.
            @{ Name = 'WinRM'; Status = 'Running'; StartType = 'Automatic'; Severity = 'Critical' }
        )

        # Enkel HKLM: HKCU zou op afstand het profiel van het verbindingsaccount aanspreken.
        Registry = @(
            @{ Path = 'HKLM:\SOFTWARE\Contoso'; Name = 'Environment'; Value = 'Prod'; ValueType = 'String' }
        )

        # Software: twee bronnen, elk voor waar ze sterk in is.
        #
        # - Het REGISTER bepaalt of software aanwezig is. Daar staat alles in, ook wat iemand
        #   met de hand geïnstalleerd heeft.
        # - CHOCOLATEY bepaalt de versie van de pakketten die wij zelf beheren.
        #
        # Versies uit beide bronnen worden nooit met elkaar vergeleken, want ze schrijven
        # dezelfde versie anders: Chocolatey zegt 26.6.0, het register zegt 26.06.
        #
        # Velden:
        #   Name          de pakketnaam zoals Chocolatey die kent
        #   RegistryName  VERPLICHT: het patroon waaronder het pakket in het register staat,
        #                 jokertekens toegelaten. Er wordt nooit gegokt: de namen verschillen echt.
        #                 7zip heet er "7-Zip 26.06 (x64)"; het patroon "7-Zip*" blijft ook na een
        #                 update kloppen, want de versie zit mee in die naam.
        #   Version       optioneel: de gewenste versie, in de schrijfwijze van Chocolatey
        #
        # Voor het installeren moet Chocolatey op de server staan. Ontbreekt het, dan installeert
        # ConfigDrift het eerst zelf, buiten de gewone volgorde van correcties om.
        Software = @(
            @{ Name = '7zip'; RegistryName = '7-Zip*'; Version = '26.6.0' }
        )

        Firewall = @()
    }

    # ---- Roles (verplicht): komen bovenop de basis ---------------------------------------
    # Een rol mag instellingen toevoegen en instellingen uit de basis overschrijven. Overschrijven
    # vervangt de hele instelling: herhaal dus ook de velden die gelijk blijven, zoals Severity.
    # Botsen twee rollen van een server, dan wint de laatst vermelde, met een waarschuwing.
    Roles = @{
        WebServer = @{
            # Op een webserver hoort niemand op afstand het register te lezen: Remote Registry uit.
            # ConfigDrift heeft die service niet nodig, want het werkt via WinRM.
            Service = @(
                @{ Name = 'RemoteRegistry'; Status = 'Stopped'; StartType = 'Disabled'; Severity = 'High' }
            )
            # Firewall: een regel met enkel Name wordt enkel op naam gecontroleerd. Met LocalPort,
            # Protocol, Direction en Action worden ook die vergeleken. Een regel moet altijd
            # ingeschakeld zijn. Om een ontbrekende regel aan te maken, zijn die vier velden nodig.
            Firewall = @(
                @{
                    Name = 'ConfigDrift-HTTP-In'; LocalPort = 80; Protocol = 'TCP'
                    Direction = 'Inbound'; Action = 'Allow'
                }
            )
            Software = @(
                # Git for Windows staat in het register als "Git", zonder versie in de naam.
                @{ Name = 'git'; RegistryName = 'Git'; DependsOn = @('Software:7zip') }
            )
        }

        FileServer = @{
            # De fileserver deelt mappen via de Server-service (SMB).
            Service = @(
                @{ Name = 'LanmanServer'; Status = 'Running'; StartType = 'Automatic'; Severity = 'Critical' }
            )
            # De ingebouwde Windows-regel die SMB (poort 445) doorlaat, zodat de shares bereikbaar zijn.
            Firewall = @(
                @{ Name = 'FPS-SMB-In-TCP'; LocalPort = 445; Protocol = 'TCP'; Direction = 'Inbound'; Action = 'Allow' }
            )
        }
    }
}
