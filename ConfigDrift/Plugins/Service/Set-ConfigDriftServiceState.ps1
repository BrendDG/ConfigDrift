# DRAAIT OP DE SERVER, onder Windows PowerShell 5.1. Staat volledig op zichzelf: gebruikt geen
# andere functies van de module, logt niet, en geeft een fout terug als data.
function Set-ConfigDriftServiceState {
    <#
    .SYNOPSIS
        Zet één service in de gewenste toestand: starten, stoppen of het opstarttype wijzigen.

    .DESCRIPTION
        Wijzigt enkel wat afwijkt. Eerst het opstarttype, dan pas starten of stoppen, want een
        service met opstarttype Disabled kan niet gestart worden.

        Een service die niet bestaat, kan niet aangemaakt worden. Dat komt terug als mislukte
        correctie; de aanroeper logt het en gaat door met de rest.

        Geeft één object terug:
        - Type en Id  de instelling
        - Changed     of er echt iets gewijzigd is
        - Error       de foutmelding als de correctie mislukte, anders leeg

    .PARAMETER Finding
        De bevinding die rechtgezet wordt, zoals Test-ConfigDriftServiceState ze teruggeeft.

    .EXAMPLE
        Set-ConfigDriftServiceState -Finding $finding -WhatIf

        Toont wat er zou wijzigen, zonder iets te wijzigen.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [object]$Finding
    )

    $desired = $Finding.DesiredValue
    $result = [ordered]@{
        Type    = $Finding.Type
        Id      = $Finding.Id
        Changed = $false
        Error   = $null
    }

    try {
        if ($null -eq $desired) {
            throw 'De configuratie geeft voor deze service geen gewenste toestand op.'
        }
        if ($null -ne $desired.Status -and @('Running', 'Stopped') -notcontains $desired.Status) {
            throw "De gewenste status '$($desired.Status)' kan niet ingesteld worden; enkel Running of Stopped."
        }

        $service = Get-Service -Name $desired.Name -ErrorAction SilentlyContinue
        if ($null -eq $service) {
            throw "De service '$($desired.Name)' bestaat niet op deze server en kan niet aangemaakt worden."
        }

        # Enkel wat afwijkt, wordt gewijzigd.
        $changeStartType = $null -ne $desired.StartType -and $service.StartType.ToString() -ne $desired.StartType
        $changeStatus = $null -ne $desired.Status -and $service.Status.ToString() -ne $desired.Status

        $actions = @()
        if ($changeStartType) {
            $actions += "opstarttype op $($desired.StartType) zetten"
        }
        if ($changeStatus -and $desired.Status -eq 'Running') {
            $actions += 'starten'
        }
        if ($changeStatus -and $desired.Status -eq 'Stopped') {
            $actions += 'stoppen'
        }

        if ($actions.Count -gt 0 -and $PSCmdlet.ShouldProcess("Service $($desired.Name)", ($actions -join ', '))) {
            if ($changeStartType) {
                Set-Service -Name $desired.Name -StartupType $desired.StartType -Confirm:$false -ErrorAction Stop
                $result.Changed = $true
            }
            if ($changeStatus -and $desired.Status -eq 'Running') {
                Start-Service -Name $desired.Name -Confirm:$false -ErrorAction Stop
                $result.Changed = $true
            }
            if ($changeStatus -and $desired.Status -eq 'Stopped') {
                # Zonder -Force: services die hiervan afhangen, worden niet stilletjes mee gestopt.
                Stop-Service -Name $desired.Name -Confirm:$false -ErrorAction Stop
                $result.Changed = $true
            }
        }
    }
    catch {
        $result.Error = $_.Exception.Message
    }

    [pscustomobject]$result
}
