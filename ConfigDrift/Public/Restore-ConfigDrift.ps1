function Restore-ConfigDrift {
    <#
    .SYNOPSIS
        Zet de toestand uit een momentopname terug op de servers.

    .DESCRIPTION
        Repair-ConfigDrift bewaart vlak vóór elke correctie de toestand in een momentopname. Deze
        functie leest zo'n bestand in en zet die toestand terug, met dezelfde plugins als het
        rechtzetten. Dat gebeurt in omgekeerde volgorde: de laatste correctie eerst.

        Bestond een instelling voor de correctie niet, dan is terugzetten: verwijderen.

        Enkel registerwaarden en firewallregels worden teruggezet. Al de rest wordt overgeslagen,
        met de reden in het resultaat:
        - Software: er is geen garantie op dezelfde versie of dezelfde installatiekeuzes.
        - Services: worden niet ondersteund. De vorige toestand staat wel in de momentopname.
        - Een beschermde instelling, zoals de firewallregels van WinRM.
        - Een waarde die als geheim herkend werd: die is bewust niet bewaard.
        - Een server die niet in de configuratie staat.

        LET OP: er wordt niet nagegaan of iemand de instelling intussen opnieuw gewijzigd heeft. Kijk
        dus eerst met -WhatIf. Een registersleutel die door de correctie ontstond, blijft leeg staan.

        Terugzetten maakt zelf geen momentopname, maar komt wel in het log. Een volgende scan meldt
        de teruggezette instellingen opnieuw als afwijking, want de configuratie is niet veranderd.

        Met -Confirm vraagt de functie bevestiging bij elke instelling.

    .PARAMETER SnapshotPath
        De momentopname: een bestand snapshot-<tijdstip>.jsonl. Repair-ConfigDrift geeft het pad
        terug als SnapshotPath.

    .PARAMETER Path
        Pad naar het configuratiebestand (.psd1). Nodig voor de servers, de beschermde lijst en het log.

    .PARAMETER Credential
        Een beheerdersaccount op de servers. Hetzelfde account wordt voor alle servers gebruikt.
        Geef het resultaat van Get-Credential mee, of enkel een gebruikersnaam: dan vraagt
        PowerShell het wachtwoord. Laat je dit weg, dan vraagt PowerShell allebei.

    .EXAMPLE
        $result = Repair-ConfigDrift -Path ./Config/lab.psd1 -Credential $credential
        Restore-ConfigDrift -SnapshotPath $result.SnapshotPath -Path ./Config/lab.psd1 -Credential $credential -WhatIf

        Toont wat er teruggezet zou worden, zonder iets te wijzigen.

    .EXAMPLE
        Restore-ConfigDrift -SnapshotPath $result.SnapshotPath -Path ./Config/lab.psd1 -Credential $credential |
            Format-Table -Property ComputerName, Id, Outcome, Reason

        Zet de toestand van voor de correctie terug, en toont per instelling hoe het afliep.

    .OUTPUTS
        Per bewaarde instelling een object met onder andere ComputerName, Id, Outcome (Restored, Failed,
        Skipped, Declined of WhatIf) en Reason.

    .LINK
        Repair-ConfigDrift
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$SnapshotPath,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$Path,

        [Parameter(Mandatory)]
        [System.Management.Automation.Credential()]
        [pscredential]$Credential
    )

    $configuration = Get-ConfigDriftConfiguration -Path $Path
    Initialize-ConfigDriftLog -Configuration $configuration
    $entries = @(Import-ConfigDriftSnapshot -Path $SnapshotPath)

    # De laatste correctie eerst: zo wordt een afhankelijkheid pas teruggezet na wat ervan afhing.
    [array]::Reverse($entries)

    $plugins = @{}
    foreach ($plugin in (Get-ConfigDriftPlugin)) {
        $plugins[$plugin.Type] = $plugin
    }

    # --- 1. Kiezen wat teruggezet wordt, en zichtbaar overslaan wat niet kan of mag ---
    $plan = [System.Collections.Generic.List[object]]::new()
    foreach ($entry in $entries) {
        $finding = [pscustomobject]@{
            ComputerName = $entry.ComputerName
            Type         = $entry.Type
            Id           = $entry.Id
            State        = $entry.State
            Severity     = $entry.Severity
            DesiredValue = $entry.PreviousValue
            # Wat de correctie instelde. Niet opnieuw gemeten, dus is er ook geen tijdstip.
            ActualValue  = $entry.State -eq 'Unexpected' ? 'uitgeschakeld of verwijderd' : $entry.NewValue
            Timestamp    = $null
            Protected    = $false
            Remove       = $null -eq $entry.PreviousValue
        }
        $previousText = ConvertTo-ConfigDriftValueText -Value $entry.PreviousValue
        $plugin = $plugins[$entry.Type]

        $reason = $null
        if ($entry.ComputerName -notin $configuration.Hosts.Name) {
            $reason = "De server '$($entry.ComputerName)' staat niet in de configuratie."
        }
        elseif (Test-ConfigDriftProtected -Finding $finding -ProtectedKey $configuration.Protected) {
            $reason = "Beschermd: '$($entry.Key)' wordt nooit gewijzigd."
        }
        elseif ($null -eq $plugin -or -not $plugin.RestoreFunction) {
            $reason = "Het type '$($entry.Type)' kan niet automatisch teruggezet worden. " +
                'De vorige toestand staat in de momentopname; zet ze met de hand terug.'
        }
        elseif ($previousText.Contains('***verborgen***')) {
            $reason = 'De vorige waarde is een geheim en werd daarom niet bewaard.'
        }
        elseif ($entry.PreviousValue.Value -is [datetime]) {
            # Enkel in oudere versies van PowerShell 7, zie Import-ConfigDriftSnapshot.
            $reason = 'De vorige waarde lijkt op een datum en kan met deze versie van PowerShell niet exact ' +
                'teruggelezen worden. Zet ze met de hand terug, of gebruik PowerShell 7.5 of nieuwer.'
        }
        else {
            $reason = & $plugin.RestoreFunction
        }

        $plan.Add([pscustomobject]@{ Finding = $finding; Plugin = $plugin; Reason = $reason; Text = $previousText })
    }

    # --- 2. Uitvoeren, of in een droogloop enkel tonen ---
    $isDryRun = [bool]$WhatIfPreference
    $connections = @()
    try {
        # In een droogloop wordt er zelfs geen verbinding geopend.
        $computerNames = @($plan | Where-Object -FilterScript { -not $_.Reason } |
                ForEach-Object -Process { $_.Finding.ComputerName } | Sort-Object -Unique)
        if (-not $isDryRun -and $computerNames.Count -gt 0) {
            $connections = @(New-ConfigDriftSession -ComputerName $computerNames -Credential $Credential)
        }

        foreach ($step in $plan) {
            $finding = $step.Finding
            $target = "$($finding.Type):$($finding.Id) op $($finding.ComputerName)"

            if ($step.Reason) {
                Write-ConfigDriftLog -Message "$target niet teruggezet: $($step.Reason)" -Level 'Warning'
                New-ConfigDriftCorrectionResult -Finding $finding -Outcome 'Skipped' -Reason $step.Reason
                continue
            }

            $action = $finding.Remove ? 'Verwijderen: bestond niet voor de correctie' : "Terugzetten naar $($step.Text)"
            $connection = $connections | Where-Object -Property ComputerName -EQ $finding.ComputerName
            $restoreParameters = @{
                Finding     = $finding
                Plugin      = $step.Plugin
                Session     = $connection.Session
                Initialized = @{}
                IsDryRun    = $isDryRun
                Proceed     = $PSCmdlet.ShouldProcess($target, $action)
            }
            $result = Invoke-ConfigDriftCorrection @restoreParameters
            if ($result.Outcome -eq 'Corrected') {
                $result.Outcome = 'Restored'
            }
            if ($result.Outcome -in 'Restored', 'Failed') {
                Write-ConfigDriftCorrectionLog -Correction $result -Action 'Terugzetten'
            }
            $result
        }
    }
    finally {
        $openSessions = @($connections.Session | Where-Object -FilterScript { $null -ne $_ })
        if ($openSessions.Count -gt 0) {
            Remove-PSSession -Session $openSessions -WhatIf:$false -Confirm:$false
        }
    }
}
