function Invoke-ConfigDriftScan {
    <#
    .SYNOPSIS
        Scant alle servers uit een configuratiebestand en geeft de bevindingen terug.

    .DESCRIPTION
        Leest op elke server uit hoe de instellingen staan en vergelijkt dat met het
        configuratiebestand. Er wordt niets gewijzigd. Geeft per gecontroleerde instelling één
        bevinding terug.

        Een server die niet bereikbaar is, stopt de scan niet: al zijn instellingen krijgen
        State Error, en de andere servers worden gewoon gescand.

    .PARAMETER Path
        Pad naar het configuratiebestand (.psd1).

    .PARAMETER Credential
        De gebruikersnaam en het wachtwoord voor de servers. Laat je dit weg, dan vraagt
        PowerShell erom.

    .PARAMETER ThrottleLimit
        Het hoogste aantal servers dat tegelijk gescand wordt. Standaard 8.

    .EXAMPLE
        $findings = Invoke-ConfigDriftScan -Path ./Config/lab.psd1 -Credential Administrator
        $findings | Where-Object -Property State -NE 'Compliant'

        Scant het lab en toont enkel wat niet in orde is.

    .EXAMPLE
        Invoke-ConfigDriftScan -Path ./Config/lab.psd1 | Export-Csv -Path ./scan.csv

        Scant het lab en bewaart alle bevindingen in een CSV-bestand.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$Path,

        [Parameter(Mandatory)]
        [System.Management.Automation.Credential()]
        [pscredential]$Credential,

        [ValidateRange(1, 64)]
        [int]$ThrottleLimit = 8
    )

    $configuration = Get-ConfigDriftConfiguration -Path $Path

    # Vanaf hier loggen zoals de configuratie het vraagt.
    $logParameters = @{}
    foreach ($field in 'Path', 'MinimumLevel') {
        if ($configuration.Logging[$field]) {
            $logParameters[$field] = $configuration.Logging[$field]
        }
    }
    if ($logParameters.Count -gt 0) {
        Set-ConfigDriftLogSetting @logParameters
    }

    $plugins = @(Get-ConfigDriftPlugin)
    $computerNames = @($configuration.Hosts.Name)
    Write-ConfigDriftLog -Message "Scan gestart voor: $($computerNames -join ', ')."

    # --- Lokaal: de gewenste toestand per server ---
    $targets = foreach ($name in $computerNames) {
        [pscustomobject]@{
            ComputerName = $name
            Session      = $null
            DesiredState = @(Merge-ConfigDriftDesiredState -Configuration $configuration -ComputerName $name)
        }
    }

    $connections = @()
    $findings = try {
        # --- Netwerk: één sessie per server, hergebruikt voor alle plugins ---
        $connectionParameters = @{
            ComputerName  = $computerNames
            Credential    = $Credential
            ThrottleLimit = $ThrottleLimit
        }
        $connections = @(New-ConfigDriftSession @connectionParameters)

        foreach ($target in $targets) {
            $connection = $connections | Where-Object -Property ComputerName -EQ $target.ComputerName
            $target.Session = $connection.Session

            if ($null -eq $target.Session) {
                $errorParameters = @{
                    ComputerName = $target.ComputerName
                    DesiredState = $target.DesiredState
                    Message      = $connection.Error
                }
                New-ConfigDriftErrorFinding @errorParameters
            }
        }
        $reachable = @($targets | Where-Object -FilterScript { $null -ne $_.Session })

        # --- Per soort instelling: ophalen op alle servers tegelijk, dan lokaal vergelijken ---
        $types = @($reachable.DesiredState.Type | Sort-Object -Unique)
        foreach ($type in $types) {
            $requests = @(
                foreach ($target in $reachable) {
                    $desiredOfType = @($target.DesiredState | Where-Object -Property Type -EQ $type)
                    if ($desiredOfType.Count -gt 0) {
                        [pscustomobject]@{
                            ComputerName = $target.ComputerName
                            Session      = $target.Session
                            DesiredState = $desiredOfType
                        }
                    }
                }
            )

            $plugin = $plugins | Where-Object -Property Type -EQ $type
            if ($null -eq $plugin) {
                $message = "Er bestaat nog geen plugin voor het type '$type'."
                Write-ConfigDriftLog -Message $message -Level 'Warning'
                foreach ($request in $requests) {
                    $errorParameters = @{
                        ComputerName = $request.ComputerName
                        DesiredState = $request.DesiredState
                        Message      = $message
                    }
                    New-ConfigDriftErrorFinding @errorParameters
                }
                continue
            }

            $stateParameters = @{
                FunctionName      = $plugin.GetFunction
                Request           = $requests
                IncludeUnexpected = $configuration.Comparison[$type] -eq 'Strict'
                ThrottleLimit     = $ThrottleLimit
            }
            foreach ($answer in (Get-ConfigDriftActualState @stateParameters)) {
                $request = $requests | Where-Object -Property ComputerName -EQ $answer.ComputerName

                if ($answer.Error) {
                    $message = "Uitlezen van '$type' op '$($answer.ComputerName)' mislukt: $($answer.Error)"
                    Write-ConfigDriftLog -Message $message -Level 'Warning'
                    $errorParameters = @{
                        ComputerName = $answer.ComputerName
                        DesiredState = $request.DesiredState
                        Message      = $answer.Error
                    }
                    New-ConfigDriftErrorFinding @errorParameters
                    continue
                }

                $testParameters = @{
                    ComputerName = $answer.ComputerName
                    DesiredState = $request.DesiredState
                    ActualState  = $answer.ActualState
                    Comparison   = $configuration.Comparison
                }
                foreach ($finding in (& $plugin.TestFunction @testParameters)) {
                    if ($finding.State -eq 'Error') {
                        $key = '{0}:{1}' -f $finding.Type, $finding.Id
                        $message = "'$key' op '$($finding.ComputerName)': $($finding.Difference)"
                        Write-ConfigDriftLog -Message $message -Level 'Warning'
                    }
                    $finding
                }
            }
        }
    }
    finally {
        # Altijd opruimen, ook als er halverwege iets misloopt of de gebruiker Ctrl+C drukt.
        $openSessions = @($connections.Session | Where-Object -FilterScript { $null -ne $_ })
        if ($openSessions.Count -gt 0) {
            Remove-PSSession -Session $openSessions
        }
    }

    Write-ConfigDriftLog -Message "Scan afgerond, aantal bevindingen: $(@($findings).Count)."

    # Gegroepeerd per server, in de volgorde van het configuratiebestand.
    foreach ($name in $computerNames) {
        $findings | Where-Object -Property ComputerName -EQ $name
    }
}
