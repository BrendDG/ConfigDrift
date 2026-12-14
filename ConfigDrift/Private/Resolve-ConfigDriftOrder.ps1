function Resolve-ConfigDriftOrder {
    <#
    .SYNOPSIS
        Bepaalt in welke volgorde de bevindingen van één server rechtgezet worden.

    .DESCRIPTION
        Gebruikt het algoritme van Kahn. Elke bevinding is een knoop; een DependsOn is een pijl
        van de instelling waarvan afgehangen wordt naar de instelling die erop wacht.

        1. Tel per knoop op hoeveel andere knopen hij wacht.
        2. Zet alle knopen die op niets wachten in een wachtrij, in de volgorde waarin ze binnenkwamen.
        3. Neem de eerste uit de wachtrij en zet hem in het resultaat. Voor elke knoop die op hem
           wachtte, gaat de teller één omlaag. Komt die op nul, dan mag die knoop in de wachtrij.
        4. Herhaal tot de wachtrij leeg is.

        Blijven er knopen over, dan wachten ze op elkaar: een kring. Die wordt gezocht en in de
        foutmelding genoemd, bijvoorbeeld Software:a -> Software:b -> Software:a.

        Een afhankelijkheid van een instelling die al in orde is (en dus geen bevinding heeft) is
        vervuld en telt niet mee. Een afhankelijkheid van een sleutel die nergens in de configuratie
        staat, is een fout.

        De functie kent geen enkele plugin: ze werkt enkel met sleutels van de vorm Type:Id.

    .PARAMETER Finding
        De bevindingen van één server die rechtgezet moeten worden.

    .PARAMETER DependsOn
        Voor elke instelling van die server in de configuratie: haar sleutel, met als waarde de
        sleutels waarvan ze afhangt (leeg als ze nergens van afhangt). Komt uit de samengevoegde
        gewenste toestand. Het bevindingsobject zelf heeft geen DependsOn.

    .EXAMPLE
        $dependsOn = @{ 'Software:git' = @('Software:7zip'); 'Software:7zip' = @() }
        Resolve-ConfigDriftOrder -Finding $findings -DependsOn $dependsOn

        Geeft de bevinding voor 7zip vóór die voor git.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]]$Finding,

        [hashtable]$DependsOn = @{}
    )

    $computerNames = @($Finding.ComputerName | Sort-Object -Unique)
    if ($computerNames.Count -gt 1) {
        throw "De volgorde wordt per server bepaald, maar er zijn bevindingen van: $($computerNames -join ', ')."
    }

    # --- De knopen: één per bevinding, onder haar sleutel Type:Id ---
    $nodeKeys = [System.Collections.Generic.List[string]]::new()
    $findingByKey = @{}
    foreach ($singleFinding in $Finding) {
        $key = '{0}:{1}' -f $singleFinding.Type, $singleFinding.Id
        if (-not $findingByKey.ContainsKey($key)) {
            $nodeKeys.Add($key)
            $findingByKey[$key] = $singleFinding
        }
    }

    # --- De pijlen, en per knoop het aantal knopen waarop hij wacht ---
    $waitingCount = @{}
    $waitingOnMe = @{}
    foreach ($key in $nodeKeys) {
        $waitingCount[$key] = 0
        $waitingOnMe[$key] = [System.Collections.Generic.List[string]]::new()
    }

    foreach ($key in $nodeKeys) {
        foreach ($dependencyKey in @($DependsOn[$key])) {
            if ([string]::IsNullOrWhiteSpace($dependencyKey)) {
                continue
            }
            if ($null -eq (Split-ConfigDriftKey -Key $dependencyKey)) {
                throw "'$key' hangt af van '$dependencyKey', maar dat is geen sleutel van de vorm Type:Id."
            }
            if (-not $DependsOn.ContainsKey($dependencyKey) -and -not $findingByKey.ContainsKey($dependencyKey)) {
                throw "'$key' hangt af van '$dependencyKey', maar die instelling bestaat niet in de configuratie."
            }
            # Enkel wachten op wat zelf nog rechtgezet moet worden; de rest is al in orde.
            if ($findingByKey.ContainsKey($dependencyKey)) {
                $waitingCount[$key]++
                $waitingOnMe[$dependencyKey].Add($key)
            }
        }
    }

    # --- Kahn: telkens een knoop die op niets meer wacht ---
    $queue = [System.Collections.Generic.Queue[string]]::new()
    foreach ($key in $nodeKeys) {
        if ($waitingCount[$key] -eq 0) {
            $queue.Enqueue($key)
        }
    }

    $ordered = [System.Collections.Generic.List[string]]::new()
    while ($queue.Count -gt 0) {
        $key = $queue.Dequeue()
        $ordered.Add($key)
        foreach ($waitingKey in $waitingOnMe[$key]) {
            $waitingCount[$waitingKey]--
            if ($waitingCount[$waitingKey] -eq 0) {
                $queue.Enqueue($waitingKey)
            }
        }
    }

    # --- Over? Dan is er een kring: zoek ze, zodat de melding de betrokken sleutels noemt ---
    if ($ordered.Count -lt $nodeKeys.Count) {
        $remaining = @($nodeKeys | Where-Object -FilterScript { $_ -notin $ordered })

        # Elke overgebleven knoop wacht op minstens één andere overgebleven knoop. Volg die
        # wachtrelatie tot een knoop terugkomt: dat stuk is de kring.
        $path = [System.Collections.Generic.List[string]]::new()
        $current = $remaining[0]
        while ($current -notin $path) {
            $path.Add($current)
            $current = @($DependsOn[$current]) | Where-Object -FilterScript { $_ -in $remaining } |
                Select-Object -First 1
        }
        $cycle = @($path | Select-Object -Skip $path.IndexOf($current)) + $current

        $message = "Kring in de afhankelijkheden: $($cycle -join ' -> '). " +
            'Deze instellingen wachten op elkaar en kunnen in geen enkele volgorde rechtgezet worden.'
        $blocked = @($remaining | Where-Object -FilterScript { $_ -notin $cycle })
        if ($blocked.Count -gt 0) {
            $message += " Daardoor ook geblokkeerd: $($blocked -join ', ')."
        }

        Write-ConfigDriftLog -Message $message -Level 'Warning'
        throw $message
    }

    foreach ($key in $ordered) {
        $findingByKey[$key]
    }
}
