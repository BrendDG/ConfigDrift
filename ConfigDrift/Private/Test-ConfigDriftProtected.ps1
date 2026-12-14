function Test-ConfigDriftProtected {
    <#
    .SYNOPSIS
        Bepaalt of een bevinding beschermd is, zodat ze nooit gecorrigeerd wordt.

    .DESCRIPTION
        Een bevinding is beschermd als haar sleutel (Type:Id) in de beschermde lijst van de
        configuratie staat, of als ze een van de ingebouwde uitzonderingen is.

        De ingebouwde uitzondering zijn de firewallregels van WinRM: elke regel waarvan de naam
        begint met WINRM-HTTP-. Via die regels praat ConfigDrift met de server. Een correctie op
        zo'n regel sluit de eigen toegang af, en dan kan de tool zichzelf niet meer herstellen.
        Daarom staat deze uitzondering hier in de code en niet in een configuratiebestand: geen
        enkele configuratie kan ze uitschakelen. Het is de enige plek in de kern, naast de tabel
        met ernstniveaus, die een type bij naam noemt.

    .PARAMETER Finding
        De bevinding, met Type en Id.

    .PARAMETER ProtectedKey
        De beschermde lijst uit de configuratie, met sleutels van de vorm Type:Id.

    .EXAMPLE
        Test-ConfigDriftProtected -Finding $finding -ProtectedKey $configuration.Protected
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)]
        [object]$Finding,

        [AllowNull()]
        [AllowEmptyCollection()]
        [string[]]$ProtectedKey = @()
    )

    $builtInPatterns = @('Firewall:WINRM-HTTP-*')

    $key = '{0}:{1}' -f $Finding.Type, $Finding.Id

    # -like en -in letten niet op hoofdletters, net zoals Windows zelf.
    foreach ($pattern in $builtInPatterns) {
        if ($key -like $pattern) {
            return $true
        }
    }

    $key -in $ProtectedKey
}
