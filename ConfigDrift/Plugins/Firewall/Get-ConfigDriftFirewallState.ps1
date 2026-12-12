# DRAAIT OP DE SERVER, onder Windows PowerShell 5.1. Staat volledig op zichzelf: gebruikt geen
# andere functies van de module, logt niet, en geeft een fout terug als data.
function Get-ConfigDriftFirewallState {
    <#
    .SYNOPSIS
        Leest de gevraagde firewallregels uit, met de NetSecurity-module.

    .DESCRIPTION
        Geeft per regel één object:
        - Key        de sleutel van de instelling
        - Exists     of de regel bestaat
        - Name       de naam van de regel
        - Enabled    True of False
        - Direction  Inbound of Outbound
        - Action     Allow of Block
        - Protocol   bijvoorbeeld TCP, UDP of Any
        - LocalPort  bijvoorbeeld 80, of Any
        - Error      de foutmelding als het lezen mislukte, anders leeg

        Een regel die niet bestaat, is geen fout: Exists is dan False.

    .PARAMETER DesiredState
        De gewenste firewallregels, zoals Merge-ConfigDriftDesiredState ze teruggeeft.

    .PARAMETER IncludeUnexpected
        Geef ook de ingeschakelde inkomende regels met actie Allow terug die niet gevraagd zijn.
        Nodig voor de modus Strict. Dit is een bool en geen switch, omdat
        Invoke-Command -ArgumentList geen switch kan doorgeven.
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

    # Poort en protocol staan niet op de regel zelf, maar in een gekoppelde poortfilter met
    # hetzelfde InstanceID. Alle filters in één keer lezen en dan per regel opzoeken is veel
    # sneller dan regel per regel.
    # Een filter die niet leesbaar is, mag de andere niet tegenhouden: de fout wordt bewaard en
    # enkel gemeld bij een regel waarvan de filter ontbreekt.
    $portFilterById = @{}
    $portFilterError = $null
    try {
        $filterParameters = @{ All = $true; ErrorAction = 'SilentlyContinue'; ErrorVariable = 'filterErrors' }
        foreach ($portFilter in @(Get-NetFirewallPortFilter @filterParameters)) {
            $portFilterById[$portFilter.InstanceID] = $portFilter
        }
        if ($filterErrors.Count -gt 0) {
            $portFilterError = $filterErrors[0].Exception.Message
        }
    }
    catch {
        $portFilterError = $_.Exception.Message
    }

    foreach ($setting in $DesiredState) {
        $name = $setting.Properties.Name
        $requestedNames += $name

        $state = [ordered]@{
            Key       = $setting.Key
            Exists    = $false
            Name      = $name
            Enabled   = $null
            Direction = $null
            Action    = $null
            Protocol  = $null
            LocalPort = $null
            Error     = $null
        }

        try {
            $rule = Get-NetFirewallRule -Name $name -ErrorAction SilentlyContinue -ErrorVariable ruleErrors

            if ($null -ne $rule) {
                $portFilter = $portFilterById[$rule.InstanceID]
                if ($null -eq $portFilter) {
                    throw "De poort en het protocol van de regel konden niet gelezen worden. $portFilterError".Trim()
                }

                $state.Exists = $true
                $state.Enabled = $rule.Enabled.ToString()
                $state.Direction = $rule.Direction.ToString()
                $state.Action = $rule.Action.ToString()
                $state.Protocol = "$($portFilter.Protocol)"
                $state.LocalPort = @($portFilter.LocalPort)
            }
            elseif ($ruleErrors.Count -gt 0 -and
                    $ruleErrors[0].FullyQualifiedErrorId -notlike 'CmdletizationQuery_NotFound*') {
                # Een andere fout dan "bestaat niet", bijvoorbeeld ontbrekende rechten.
                throw $ruleErrors[0].Exception
            }
        }
        catch {
            $state.Error = $_.Exception.Message
        }

        [pscustomobject]$state
    }

    # Voor de modus Strict: elke ingeschakelde inkomende regel die verkeer toelaat en niet gevraagd is.
    if ($IncludeUnexpected) {
        try {
            $ruleParameters = @{
                Enabled     = 'True'
                Direction   = 'Inbound'
                Action      = 'Allow'
                ErrorAction = 'Stop'
            }
            $openRules = @(Get-NetFirewallRule @ruleParameters |
                Where-Object -FilterScript { $requestedNames -notcontains $_.Name })

            foreach ($rule in $openRules) {
                $portFilter = $portFilterById[$rule.InstanceID]
                [pscustomobject]@{
                    Key       = "Firewall:$($rule.Name)"
                    Exists    = $true
                    Name      = $rule.Name
                    Enabled   = $rule.Enabled.ToString()
                    Direction = $rule.Direction.ToString()
                    Action    = $rule.Action.ToString()
                    Protocol  = "$($portFilter.Protocol)"
                    LocalPort = @($portFilter.LocalPort)
                    Error     = $null
                }
            }
        }
        catch {
            # Niet ernstig voor de gevraagde regels, want die zijn hierboven al gelezen.
            return
        }
    }
}
