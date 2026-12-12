# Draait lokaal, op de beheermachine, onder PowerShell 7.
function Test-ConfigDriftFirewallState {
    <#
    .SYNOPSIS
        Geeft bevindingen terug voor de firewallregels van één server.

    .DESCRIPTION
        Vergelijkt niet zelf, dat doet Compare-ConfigDriftResource. Deze functie zegt enkel wat
        eigen is aan firewallregels:
        - welke velden vergeleken worden: richting, actie, protocol en poort, telkens enkel als
          de configuratie ze opgeeft. Met enkel een naam wordt er dus enkel op naam vergeleken.
        - dat een regel ingeschakeld moet zijn, ook als de configuratie dat niet uitdrukkelijk
          zegt. Een uitgeschakelde regel doet niets, en dat is zelden wat iemand bedoelt.

    .PARAMETER ComputerName
        De server waarvan de toestand komt.

    .PARAMETER DesiredState
        De gewenste firewallregels, zoals Merge-ConfigDriftDesiredState ze teruggeeft.

    .PARAMETER ActualState
        De werkelijke toestand, zoals Get-ConfigDriftFirewallState ze teruggeeft.

    .PARAMETER Comparison
        Het blok Comparison uit de configuratie: per type Strict of Lenient.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [string]$ComputerName,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]]$DesiredState,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]]$ActualState,

        [hashtable]$Comparison = @{}
    )

    # Een kopie met Enabled = True erbij waar de configuratie niets zegt; het origineel blijft ongemoeid.
    $desiredWithDefault = foreach ($setting in $DesiredState) {
        $properties = $setting.Properties.Clone()
        if (-not $properties.ContainsKey('Enabled')) {
            $properties.Enabled = 'True'
        }
        [pscustomobject]@{
            Key        = $setting.Key
            Type       = $setting.Type
            Id         = $setting.Id
            Source     = $setting.Source
            Properties = $properties
        }
    }

    $compareParameters = @{
        ComputerName    = $ComputerName
        DesiredState    = @($desiredWithDefault)
        ActualState     = $ActualState
        Comparison      = $Comparison
        PropertyMessage = [ordered]@{
            Enabled   = 'Ingeschakeld is {0}, verwacht {1}.'
            Direction = 'Richting is {0}, verwacht {1}.'
            Action    = 'Actie is {0}, verwacht {1}.'
            Protocol  = 'Protocol is {0}, verwacht {1}.'
            LocalPort = 'Poort is {0}, verwacht {1}.'
        }
    }
    Compare-ConfigDriftResource @compareParameters
}
