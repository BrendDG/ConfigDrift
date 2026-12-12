# DRAAIT OP DE SERVER, onder Windows PowerShell 5.1. Staat volledig op zichzelf: gebruikt geen
# andere functies van de module, logt niet, en geeft een fout terug als data.
function Get-ConfigDriftServiceState {
    <#
    .SYNOPSIS
        Leest de toestand en het opstarttype van de gevraagde services.

    .DESCRIPTION
        Gebruikt Get-Service. Die geeft het opstarttype (StartType) als Automatic, Manual of
        Disabled: precies de namen die Set-Service -StartupType verwacht, en dezelfde onder
        Windows PowerShell 5.1 en PowerShell 7. Win32_Service via Get-CimInstance zegt 'Auto'
        in plaats van Automatic, zodat het eerst vertaald zou moeten worden.

        Geeft per service één object:
        - Key        de sleutel van de instelling
        - Exists     of de service bestaat
        - Name       de naam van de service
        - Status     bijvoorbeeld Running of Stopped
        - StartType  Automatic, Manual of Disabled
        - Error      de foutmelding als het lezen mislukte, anders leeg

        Een service die niet bestaat, is geen fout: Exists is dan False.

    .PARAMETER DesiredState
        De gewenste services, zoals Merge-ConfigDriftDesiredState ze teruggeeft.

    .PARAMETER IncludeUnexpected
        Geef ook de draaiende services terug die niet gevraagd zijn. Nodig voor de modus Strict.
        Dit is een bool en geen switch, omdat Invoke-Command -ArgumentList geen switch kan
        doorgeven.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory, Position = 0)]
        [AllowEmptyCollection()]
        [object[]]$DesiredState,

        [Parameter(Position = 1)]
        [bool]$IncludeUnexpected = $false
    )

    $requestedNames = @()

    foreach ($setting in $DesiredState) {
        $name = $setting.Properties.Name
        $requestedNames += $name

        $state = [ordered]@{
            Key       = $setting.Key
            Exists    = $false
            Name      = $name
            Status    = $null
            StartType = $null
            Error     = $null
        }

        try {
            # Get-Service ziet * en ? als jokertekens en zou dan meerdere services teruggeven.
            if ("$name" -match '[\*\?\[\]]') {
                throw "De servicenaam '$name' bevat jokertekens."
            }

            $service = Get-Service -Name $name -ErrorAction SilentlyContinue -ErrorVariable serviceErrors

            if ($null -ne $service) {
                $state.Exists = $true
                $state.Status = $service.Status.ToString()
                $state.StartType = $service.StartType.ToString()
            }
            elseif ($serviceErrors.Count -gt 0 -and
                    $serviceErrors[0].FullyQualifiedErrorId -notlike 'NoServiceFoundForGivenName*') {
                # Een andere fout dan "bestaat niet", bijvoorbeeld ontbrekende rechten.
                throw $serviceErrors[0].Exception
            }
        }
        catch {
            $state.Error = $_.Exception.Message
        }

        [pscustomobject]$state
    }

    # Voor de modus Strict: elke draaiende service die niet gevraagd is.
    if ($IncludeUnexpected) {
        try {
            $runningServices = Get-Service -ErrorAction SilentlyContinue |
                Where-Object -FilterScript { $_.Status -eq 'Running' -and $requestedNames -notcontains $_.Name }

            foreach ($service in $runningServices) {
                [pscustomobject]@{
                    Key       = "Service:$($service.Name)"
                    Exists    = $true
                    Name      = $service.Name
                    Status    = $service.Status.ToString()
                    StartType = $service.StartType.ToString()
                    Error     = $null
                }
            }
        }
        catch {
            # Niet ernstig: de gevraagde services zijn hierboven al gelezen.
            return
        }
    }
}
