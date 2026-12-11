function New-ConfigDriftSession {
    <#
    .SYNOPSIS
        Opent één remotingsessie per server.

    .DESCRIPTION
        Probeert alle servers tegelijk, met hoogstens ThrottleLimit verbindingen. Een server die
        niet bereikbaar is, laat de rest niet mislukken. Geeft per server één object terug:
        - ComputerName  de server
        - Session       de open sessie, of leeg als het niet lukte
        - Error         waarom het niet lukte, of leeg

        Wie deze functie aanroept, moet de sessies achteraf zelf sluiten met Remove-PSSession.

    .PARAMETER ComputerName
        De servers waarmee verbinding gemaakt wordt.

    .PARAMETER Credential
        De gebruikersnaam en het wachtwoord voor de servers.

    .PARAMETER ThrottleLimit
        Het hoogste aantal verbindingen tegelijk.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [string[]]$ComputerName,

        [Parameter(Mandatory)]
        [pscredential]$Credential,

        [int]$ThrottleLimit = 8
    )

    # Zonder deze grenzen wacht PowerShell minutenlang op een server die uitstaat.
    $sessionOption = New-PSSessionOption -OpenTimeout 15000 -MaxConnectionRetryCount 1

    $sessionParameters = @{
        ComputerName  = $ComputerName
        Credential    = $Credential
        ThrottleLimit = $ThrottleLimit
        SessionOption = $sessionOption
        ErrorAction   = 'SilentlyContinue'
        ErrorVariable = 'sessionErrors'
    }
    $sessions = @(New-PSSession @sessionParameters)

    foreach ($name in $ComputerName) {
        $session = $sessions | Where-Object -Property ComputerName -EQ $name | Select-Object -First 1

        $errorMessage = $null
        if ($null -eq $session) {
            $sessionError = $sessionErrors |
                Where-Object -FilterScript { $_.TargetObject.ConnectionInfo.ComputerName -eq $name } |
                Select-Object -First 1
            $errorMessage = "Geen verbinding met de server. $($sessionError.Exception.Message)".Trim()
            Write-ConfigDriftLog -Message "Server '$name' wordt overgeslagen: $errorMessage" -Level 'Warning'
        }

        [pscustomobject]@{
            ComputerName = $name
            Session      = $session
            Error        = $errorMessage
        }
    }
}
