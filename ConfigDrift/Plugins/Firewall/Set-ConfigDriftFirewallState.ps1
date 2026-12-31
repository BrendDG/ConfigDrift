# DRAAIT OP DE SERVER, onder Windows PowerShell 5.1. Staat volledig op zichzelf: gebruikt geen
# andere functies van de module, logt niet, en geeft een fout terug als data.
function Set-ConfigDriftFirewallState {
    <#
    .SYNOPSIS
        Zet één firewallregel recht.

    .DESCRIPTION
        Wat er gebeurt, hangt af van de bevinding:
        - de regel ontbreekt: ze wordt aangemaakt
        - de regel wijkt af: ze wordt aangepast en ingeschakeld
        - de regel staat niet in de configuratie (modus Strict): ze wordt UITGESCHAKELD, niet
          verwijderd. Zo kan ze met één commando terug aangezet worden als het een vergissing was.

        - de bevinding heeft Remove = True, zoals bij Restore-ConfigDrift: de regel wordt verwijderd

        Een beschermde bevinding wordt altijd geweigerd, met de reden in Error. Dat is een
        tweede slot bovenop de scan, die al aangeeft welke bevindingen beschermd zijn.

        Geeft één object terug:
        - Type en Id  de instelling
        - Changed     of er echt iets gewijzigd is
        - Error       waarom de correctie niet gebeurde of mislukte, anders leeg
        - NewValue    enkel bij het uitschakelen van een onverwachte regel: de nieuwe toestand

    .PARAMETER Finding
        De bevinding die rechtgezet wordt, zoals Test-ConfigDriftFirewallState ze teruggeeft.

    .EXAMPLE
        Set-ConfigDriftFirewallState -Finding $finding -WhatIf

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
        if ($Finding.Protected -eq $true) {
            throw "Overgeslagen: de regel '$($Finding.Id)' is beschermd en wordt nooit gecorrigeerd."
        }

        $rule = Get-NetFirewallRule -Name $Finding.Id -ErrorAction SilentlyContinue

        if ($Finding.Remove -eq $true) {
            # Terugzetten van een regel die er voor de correctie niet was: verwijderen. Enkel
            # Restore-ConfigDrift zet Remove, dus een gewone correctie verwijdert nooit een regel.
            if ($Finding.Id -match '[\*\?\[\]]') {
                throw "De regelnaam '$($Finding.Id)' bevat jokertekens en wordt daarom niet verwijderd."
            }
            if ($null -ne $rule -and $PSCmdlet.ShouldProcess("Firewallregel $($Finding.Id)", 'Verwijderen')) {
                Remove-NetFirewallRule -Name $Finding.Id -Confirm:$false -ErrorAction Stop
                $result.Changed = $true
            }
        }
        elseif ($null -eq $desired) {
            # Staat op de server, maar niet in de configuratie.
            if ($null -ne $rule -and $PSCmdlet.ShouldProcess("Firewallregel $($Finding.Id)", 'Uitschakelen')) {
                Disable-NetFirewallRule -Name $Finding.Id -Confirm:$false -ErrorAction Stop
                $result.Changed = $true
                # De configuratie kent deze regel niet, dus zegt de plugin zelf wat ze ingesteld heeft.
                $result.NewValue = [pscustomobject]@{ Name = $Finding.Id; Enabled = 'False' }
            }
        }
        elseif ($null -eq $rule) {
            # Zonder deze velden zou er een regel ontstaan die alle poorten openzet.
            $missingFields = @('Direction', 'Action', 'Protocol', 'LocalPort') |
                Where-Object -FilterScript { $null -eq $desired.$_ }
            if ($missingFields) {
                throw "De regel kan niet aangemaakt worden: de configuratie geeft geen $($missingFields -join ', ') op."
            }

            if ($PSCmdlet.ShouldProcess("Firewallregel $($desired.Name)", 'Aanmaken')) {
                $newParameters = @{
                    Name        = $desired.Name
                    DisplayName = $desired.Name
                    Direction   = $desired.Direction
                    Action      = $desired.Action
                    Protocol    = $desired.Protocol
                    LocalPort   = $desired.LocalPort
                    Enabled     = if ($desired.Enabled) { "$($desired.Enabled)" } else { 'True' }
                    ErrorAction = 'Stop'
                }
                $null = New-NetFirewallRule @newParameters
                $result.Changed = $true
            }
        }
        elseif ($PSCmdlet.ShouldProcess("Firewallregel $($desired.Name)", 'Aanpassen en inschakelen')) {
            # Enkel de velden die de configuratie opgeeft; de rest van de regel blijft zoals hij is.
            $setParameters = @{
                Name        = $desired.Name
                Enabled     = 'True'
                Confirm     = $false
                ErrorAction = 'Stop'
            }
            foreach ($field in 'Direction', 'Action', 'Protocol', 'LocalPort') {
                if ($null -ne $desired.$field) {
                    $setParameters[$field] = $desired.$field
                }
            }
            if ($null -ne $desired.Enabled) {
                $setParameters.Enabled = "$($desired.Enabled)"
            }
            Set-NetFirewallRule @setParameters
            $result.Changed = $true
        }
    }
    catch {
        $result.Error = $_.Exception.Message
    }

    [pscustomobject]$result
}
