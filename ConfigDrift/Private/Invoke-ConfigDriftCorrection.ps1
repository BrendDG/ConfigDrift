function Invoke-ConfigDriftCorrection {
    <#
    .SYNOPSIS
        Voert één correctie uit op de server, en geeft terug hoe het afliep.

    .DESCRIPTION
        Bepaalt eerst of de correctie mag gebeuren. In deze volgorde:
        - wacht ze op iets dat niet rechtgezet is: overslaan
        - droogloop: tonen, en NIETS naar de server sturen
        - niet bevestigd: overslaan
        - geen verbinding: mislukt
        Daarna, enkel als alles goed is: eventueel de voorbereiding van de plugin (één keer per
        server en type), de momentopname, en dan de Set-functie van de plugin op de server.

        Een fout van de server komt terug als mislukte correctie, nooit als afgebroken functie,
        zodat de volgende correctie gewoon doorgaat.

    .PARAMETER Finding
        De bevinding die rechtgezet wordt.

    .PARAMETER Plugin
        De plugin van dat type, zoals Get-ConfigDriftPlugin ze teruggeeft.

    .PARAMETER Session
        De open sessie naar de server, of leeg als die er niet is.

    .PARAMETER Initialized
        Onthoudt per server en type het resultaat van de voorbereiding, over alle correcties heen.

    .PARAMETER IsDryRun
        Droogloop: niets uitvoeren.

    .PARAMETER Proceed
        Of de gebruiker de correctie bevestigde (of er niet om gevraagd werd).

    .PARAMETER BlockedBy
        De sleutels waarop deze instelling wacht en die niet rechtgezet zijn.

    .PARAMETER SnapshotPath
        Het bestand waarin de huidige toestand bewaard wordt vóór de correctie. Leeg: niet bewaren.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [object]$Finding,

        [Parameter(Mandatory)]
        [object]$Plugin,

        [AllowNull()]
        [object]$Session,

        [Parameter(Mandatory)]
        [hashtable]$Initialized,

        [bool]$IsDryRun = $false,

        [bool]$Proceed = $true,

        [AllowEmptyCollection()]
        [string[]]$BlockedBy = @(),

        [AllowEmptyString()]
        [string]$SnapshotPath
    )

    $resultParameters = @{ Finding = $Finding }

    if ($BlockedBy.Count -gt 0) {
        return New-ConfigDriftCorrectionResult @resultParameters -Outcome 'Skipped' -Reason (
            "Wacht op '$($BlockedBy -join "', '")', dat niet rechtgezet is.")
    }
    if ($IsDryRun) {
        $reason = 'Droogloop: niets gewijzigd.'
        return New-ConfigDriftCorrectionResult @resultParameters -Outcome 'WhatIf' -Reason $reason
    }
    if (-not $Proceed) {
        return New-ConfigDriftCorrectionResult @resultParameters -Outcome 'Declined' -Reason 'Niet bevestigd.'
    }
    if ($null -eq $Session) {
        $reason = 'Geen verbinding met de server.'
        return New-ConfigDriftCorrectionResult @resultParameters -Outcome 'Failed' -Reason $reason
    }

    # Draait op de server: de functie van de plugin, met -Confirm:$false omdat de bevestiging al
    # hierboven gevraagd is.
    $remoteScript = {
        param($FunctionText, $Argument)
        $pluginFunction = [scriptblock]::Create($FunctionText)
        if ($null -eq $Argument) {
            & $pluginFunction -Confirm:$false
        }
        else {
            & $pluginFunction -Finding $Argument -Confirm:$false
        }
    }

    # Eén keer per server en type: de voorbereiding, als de plugin er een heeft.
    $initializeKey = "$($Finding.ComputerName)/$($Finding.Type)"
    if ($Plugin.InitializeFunction -and -not $Initialized.ContainsKey($initializeKey)) {
        $functionText = (Get-Item -Path "Function:\$($Plugin.InitializeFunction)").ScriptBlock.ToString()
        try {
            # Het laatste object is het resultaat; ervoor kan uitvoer van een installer staan.
            $invokeParameters = @{
                Session      = $Session
                ScriptBlock  = $remoteScript
                ArgumentList = @($functionText, $null)
                ErrorAction  = 'Stop'
            }
            $Initialized[$initializeKey] = Invoke-Command @invokeParameters | Select-Object -Last 1
        }
        catch {
            $Initialized[$initializeKey] = [pscustomobject]@{ Error = $_.Exception.Message }
        }
    }
    if ($Initialized.ContainsKey($initializeKey) -and $Initialized[$initializeKey].Error) {
        return New-ConfigDriftCorrectionResult @resultParameters -Outcome 'Failed' -Reason (
            "Voorbereiding mislukt: $($Initialized[$initializeKey].Error)")
    }

    # De toestand bewaren, vlak vóór er iets wijzigt. Lukt dat niet, dan gaat de correctie niet
    # door: anders zou er iets gewijzigd worden dat niet meer teruggedraaid kan worden.
    if ($SnapshotPath) {
        try {
            Write-ConfigDriftSnapshot -Path $SnapshotPath -Finding $Finding
        }
        catch {
            $reason = "De momentopname kon niet geschreven worden, dus is er niets gewijzigd: $($_.Exception.Message)"
            return New-ConfigDriftCorrectionResult @resultParameters -Outcome 'Failed' -Reason $reason
        }
    }

    # De eigenlijke correctie.
    $functionText = (Get-Item -Path "Function:\$($Plugin.SetFunction)").ScriptBlock.ToString()
    try {
        $invokeParameters = @{
            Session      = $Session
            ScriptBlock  = $remoteScript
            ArgumentList = @($functionText, $Finding)
            ErrorAction  = 'Stop'
        }
        $answer = Invoke-Command @invokeParameters | Select-Object -Last 1
    }
    catch {
        # De verbinding viel weg of de functie crashte: niet geweten of er al iets gewijzigd is.
        $answer = [pscustomobject]@{ Changed = $null; Error = $_.Exception.Message }
    }

    # Een plugin mag zelf zeggen wat ze ingesteld heeft. Dat is nodig als de configuratie geen
    # gewenste waarde heeft, zoals bij een onverwachte firewallregel die uitgeschakeld wordt.
    $resultParameters.Changed = $answer.Changed
    if ($null -ne $answer.NewValue) {
        $resultParameters.NewValue = $answer.NewValue
    }

    if ($answer.Error) {
        return New-ConfigDriftCorrectionResult @resultParameters -Outcome 'Failed' -Reason $answer.Error
    }
    New-ConfigDriftCorrectionResult @resultParameters -Outcome 'Corrected' -Reason $null
}
