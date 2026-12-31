function Repair-ConfigDrift {
    <#
    .SYNOPSIS
        Zet de afwijkingen op de servers recht, in de juiste volgorde.

    .DESCRIPTION
        Werkt in deze volgorde:
        1. Scant zelf de servers, of neemt bevindingen via de pijplijn aan.
        2. Kiest wat rechtgezet moet worden: Drifted, Missing en, als het type op Strict staat,
           Unexpected. Error wordt overgeslagen, want de toestand is onbekend. Een beschermde
           bevinding wordt overgeslagen; dat wordt hier opnieuw nagegaan, ook voor bevindingen
           die via de pijplijn binnenkomen.
        3. Bepaalt per server de volgorde met Resolve-ConfigDriftOrder.
        4. Roept per bevinding de Set-functie van de plugin aan, op de server. Een plugin met
           een voorbereidingsfunctie (bijvoorbeeld de Chocolatey-bootstrap) krijgt die eerst.
        5. Bewaart vlak vóór elke correctie de huidige toestand in een momentopname, die
           Restore-ConfigDrift kan terugzetten. Lukt dat niet, dan gaat de correctie niet door.
           Logt daarna de vorige en de nieuwe waarde; ze staan ook in het resultaat als
           PreviousValue en NewValue.
        6. Scant opnieuw, zodat het resultaat toont wat er nog openstaat.

        Een mislukte correctie stopt de rest niet. Een instelling die wacht op een correctie die
        niet gelukt is, wordt wel overgeslagen: ze zou anders zonder haar voorganger uitgevoerd
        worden.

        DROOGLOOP: met -WhatIf toont de functie wat ze zou doen, in de berekende volgorde, en
        opent ze zelfs geen verbinding om te corrigeren. Geen enkele Set-functie wordt dan
        opgeroepen, dus de droogloop hangt niet af van hoe een plugin met -WhatIf omgaat.

        BEVESTIGING: met -Confirm vraagt de functie per bevinding met ernst High of Critical om
        bevestiging. Low en Medium gaan zonder vraag door. Zonder -Confirm wordt er niets gevraagd.

        LET OP MET STRICT: staat de firewall op Strict, dan wordt elke inkomende regel die verkeer
        toelaat en niet in de configuratie staat, uitgeschakeld. Daar horen ook standaardregels
        van Windows bij. Gebruik dus altijd eerst -WhatIf.

    .PARAMETER Path
        Pad naar het configuratiebestand (.psd1).

    .PARAMETER Credential
        Een beheerdersaccount op de servers. Hetzelfde account wordt voor alle servers gebruikt.
        Geef het resultaat van Get-Credential mee, of enkel een gebruikersnaam: dan vraagt
        PowerShell het wachtwoord. Laat je dit weg, dan vraagt PowerShell allebei.

    .PARAMETER Finding
        Bevindingen van een eerdere scan, meestal via de pijplijn. Zonder dit scant de functie zelf.
        Gebruik een vers rapport: de vorige waarde in het log is de waarde uit deze bevindingen.

    .PARAMETER ThrottleLimit
        Het hoogste aantal servers dat tegelijk gescand wordt, van 1 tot 64. Standaard 8. De
        correcties zelf gebeuren één voor één.

    .EXAMPLE
        Repair-ConfigDrift -Path ./Config/lab.psd1 -Credential Administrator -WhatIf

        Toont wat er rechtgezet zou worden, in welke volgorde, zonder iets te wijzigen.

    .EXAMPLE
        $result = Repair-ConfigDrift -Path ./Config/lab.psd1 -Credential $credential -Confirm
        $result.Corrections | Format-Table
        $result.After.ByComputer | Format-Table

        Zet alles recht, met een vraag bij elke ingrijpende correctie, en toont daarna wat er
        gebeurd is en hoe de servers er nu voor staan.

    .EXAMPLE
        $report.Findings | Where-Object -Property ComputerName -EQ 'web1' |
            Repair-ConfigDrift -Path ./Config/lab.psd1 -Credential $credential

        Zet enkel de afwijkingen van web1 uit een eerder rapport recht.

    .OUTPUTS
        Eén object met drie delen:
        - Corrections: per bevinding onder andere Outcome (Corrected, Failed, Skipped, Declined of
          WhatIf), Reason, PreviousValue en NewValue
        - After: het rapport van de scan achteraf, of leeg bij -WhatIf
        - SnapshotPath: de momentopname van deze ronde, of leeg als er niets uitgevoerd is

    .LINK
        Restore-ConfigDrift

    .LINK
        Get-ConfigDriftReport
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$Path,

        [Parameter(Mandatory)]
        [System.Management.Automation.Credential()]
        [pscredential]$Credential,

        [Parameter(ValueFromPipeline)]
        [AllowNull()]
        [AllowEmptyCollection()]
        [object[]]$Finding,

        [ValidateRange(1, 64)]
        [int]$ThrottleLimit = 8
    )

    begin {
        $incoming = [System.Collections.Generic.List[object]]::new()
        $receivedFromPipeline = $false
    }

    process {
        if ($PSBoundParameters.ContainsKey('Finding')) {
            $receivedFromPipeline = $true
            foreach ($singleFinding in $Finding) {
                if ($null -ne $singleFinding) {
                    $incoming.Add($singleFinding)
                }
            }
        }
    }

    end {
        $configuration = Get-ConfigDriftConfiguration -Path $Path
        Initialize-ConfigDriftLog -Configuration $configuration
        $scanParameters = @{ Path = $Path; Credential = $Credential; ThrottleLimit = $ThrottleLimit }

        # --- 1. De bevindingen: meegegeven of zelf gescand ---
        $findings = @($incoming)
        if (-not $receivedFromPipeline) {
            $findings = @(Invoke-ConfigDriftScan @scanParameters)
        }

        $plugins = @{}
        foreach ($plugin in (Get-ConfigDriftPlugin)) {
            $plugins[$plugin.Type] = $plugin
        }

        # Eén resultaatregel per bevinding die niet Compliant is. $notCorrected onthoudt per server
        # welke sleutels niet rechtgezet worden: wat daarop wacht, wordt dan ook overgeslagen.
        $corrections = [System.Collections.Generic.List[object]]::new()
        $notCorrected = @{}

        # --- 2. Kiezen wat rechtgezet wordt, en zichtbaar overslaan wat niet kan of mag ---
        $toRepair = [System.Collections.Generic.List[object]]::new()
        foreach ($singleFinding in $findings) {
            $key = '{0}:{1}' -f $singleFinding.Type, $singleFinding.Id
            $protectedParameters = @{ Finding = $singleFinding; ProtectedKey = $configuration.Protected }
            $isStrict = $configuration.Comparison[$singleFinding.Type] -eq 'Strict'

            $reason = $null
            if ($singleFinding.State -eq 'Compliant') {
                continue
            }
            elseif ($singleFinding.State -eq 'Error') {
                $reason = "Toestand onbekend, dus niet te corrigeren: $($singleFinding.Difference)"
            }
            elseif (Test-ConfigDriftProtected @protectedParameters) {
                # Opnieuw nagegaan, ook als de bevinding via de pijplijn binnenkwam.
                $reason = "Beschermd: '$key' wordt nooit gecorrigeerd."
            }
            elseif ($singleFinding.State -eq 'Unexpected' -and -not $isStrict) {
                $reason = "Onverwacht, maar '$($singleFinding.Type)' staat niet op Strict."
            }
            elseif (-not $plugins.ContainsKey($singleFinding.Type)) {
                $reason = "Er bestaat geen plugin voor het type '$($singleFinding.Type)'."
            }

            if ($null -eq $reason) {
                $toRepair.Add($singleFinding)
                continue
            }
            $skipped = New-ConfigDriftCorrectionResult -Finding $singleFinding -Outcome 'Skipped' -Reason $reason
            $corrections.Add($skipped)
            $notCorrected["$($singleFinding.ComputerName)/$key"] = $true
            $message = "$key op '$($singleFinding.ComputerName)' overgeslagen: $reason"
            Write-ConfigDriftLog -Message $message -Level 'Warning'
        }

        # --- 3. Per server de volgorde ---
        $plan = [System.Collections.Generic.List[object]]::new()
        foreach ($group in ($toRepair | Group-Object -Property ComputerName)) {
            try {
                $desiredState = Merge-ConfigDriftDesiredState -Configuration $configuration -ComputerName $group.Name
                $dependsOn = @{}
                foreach ($setting in $desiredState) {
                    $dependsOn[$setting.Key] = @($setting.Properties['DependsOn'] | Where-Object -FilterScript { $_ })
                }
                foreach ($ordered in (Resolve-ConfigDriftOrder -Finding @($group.Group) -DependsOn $dependsOn)) {
                    $plan.Add([pscustomobject]@{ Finding = $ordered; DependsOn = $dependsOn })
                }
            }
            catch {
                # Een kring of een onbekende server: deze server overslaan, de andere niet.
                $reason = $_.Exception.Message
                foreach ($groupFinding in $group.Group) {
                    $skipped = New-ConfigDriftCorrectionResult -Finding $groupFinding -Outcome 'Skipped' -Reason $reason
                    $corrections.Add($skipped)
                }
                Write-ConfigDriftLog -Message "Server '$($group.Name)' overgeslagen: $reason" -Level 'Warning'
            }
        }

        # --- 4. Uitvoeren, of in een droogloop enkel tonen ---
        $isDryRun = [bool]$WhatIfPreference
        $connections = @()
        try {
            # In een droogloop wordt er zelfs geen verbinding geopend om te corrigeren.
            if (-not $isDryRun -and $plan.Count -gt 0) {
                $sessionParameters = @{
                    ComputerName  = @($plan.Finding.ComputerName | Sort-Object -Unique)
                    Credential    = $Credential
                    ThrottleLimit = $ThrottleLimit
                }
                $connections = @(New-ConfigDriftSession @sessionParameters)
            }

            $initialized = @{}
            $snapshotPath = New-ConfigDriftSnapshotPath -Configuration $configuration
            foreach ($step in $plan) {
                $current = $step.Finding
                $key = '{0}:{1}' -f $current.Type, $current.Id
                $serverKey = "$($current.ComputerName)/$key"
                $repairParameters = @{
                    Finding      = $current
                    Plugin       = $plugins[$current.Type]
                    Session      = $null
                    Initialized  = $initialized
                    IsDryRun     = $isDryRun
                    SnapshotPath = $snapshotPath
                    BlockedBy    = @($step.DependsOn[$key] | Where-Object -FilterScript {
                            $notCorrected.ContainsKey("$($current.ComputerName)/$_")
                        })
                }

                # In een droogloop altijd via ShouldProcess, zodat de stap getoond wordt. Anders
                # enkel bij High en Critical, zodat -Confirm enkel daar om bevestiging vraagt.
                $connection = $connections | Where-Object -Property ComputerName -EQ $current.ComputerName
                $repairParameters.Session = $connection.Session

                $repairParameters.Proceed = $true
                if ($repairParameters.BlockedBy.Count -eq 0 -and
                    ($isDryRun -or (Test-ConfigDriftHighImpact -Severity $current.Severity))) {
                    $target = "$key op $($current.ComputerName) (ernst $($current.Severity))"
                    $previousText = ConvertTo-ConfigDriftValueText -Value $current.ActualValue
                    $newText = ConvertTo-ConfigDriftValueText -Value $current.DesiredValue
                    if ($current.State -eq 'Unexpected') {
                        $newText = 'uitgeschakeld of verwijderd'
                    }
                    $action = "$($current.State) rechtzetten: van $previousText naar $newText"
                    $repairParameters.Proceed = $PSCmdlet.ShouldProcess($target, $action)
                }

                $result = Invoke-ConfigDriftCorrection @repairParameters
                $corrections.Add($result)

                if ($result.Outcome -ne 'Corrected' -and $result.Outcome -ne 'WhatIf') {
                    $notCorrected[$serverKey] = $true
                }
                if ($result.Outcome -in 'Corrected', 'Failed') {
                    Write-ConfigDriftCorrectionLog -Correction $result
                }
            }
        }
        finally {
            $openSessions = @($connections.Session | Where-Object -FilterScript { $null -ne $_ })
            if ($openSessions.Count -gt 0) {
                Remove-PSSession -Session $openSessions -WhatIf:$false -Confirm:$false
            }
        }

        # --- 5. Opnieuw scannen: wat staat er nu nog open? In een droogloop is er niets veranderd. ---
        $after = $null
        if (-not $isDryRun) {
            $after = Get-ConfigDriftReport -Finding @(Invoke-ConfigDriftScan @scanParameters)
        }

        [pscustomobject]@{
            Corrections  = $corrections.ToArray()
            After        = $after
            SnapshotPath = (Test-Path -LiteralPath $snapshotPath) ? $snapshotPath : $null
        }
    }
}
