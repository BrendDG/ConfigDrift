# VOORRANGSREGEL
#
# De gewenste toestand van een server wordt in deze volgorde opgebouwd:
#
#   1. Baseline
#   2. de rollen van de server, in de volgorde waarin ze bij die server vermeld staan
#
# Geven twee bronnen een instelling met dezelfde sleutel (Type:Id) op, dan wint de LAATSTE.
#
#   - Een rol wint dus altijd van de basis. Daar zijn rollen voor, dus dat gebeurt zonder melding.
#   - Bij twee rollen wint de rol die het laatst vermeld staat. Met Roles = @('A', 'B') wint B.
#     Geven ze verschillende waarden op, dan wordt er een waarschuwing gelogd.
#
# De winnaar vervangt de hele instelling. Velden van de verliezer worden niet overgenomen: wat
# in de winnende rol staat, is precies wat er geldt.
function Merge-ConfigDriftDesiredState {
    <#
    .SYNOPSIS
        Voegt de basis en de rollen samen tot de gewenste toestand van één server.

    .DESCRIPTION
        Geeft per instelling één object terug met:
        - Key         de sleutel Type:Id
        - Type en Id  de twee delen van die sleutel
        - Source      waar de instelling vandaan komt: Baseline of de naam van de rol
        - Properties  de velden uit de configuratie

        De voorrangsregel staat in het commentaar boven deze functie.

    .PARAMETER Configuration
        De configuratie, zoals Get-ConfigDriftConfiguration ze teruggeeft.

    .PARAMETER ComputerName
        De server waarvoor samengevoegd wordt.

    .EXAMPLE
        Merge-ConfigDriftDesiredState -Configuration $configuration -ComputerName 'web1'
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Configuration,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$ComputerName
    )

    $hostEntry = $Configuration.Hosts | Where-Object -Property Name -EQ $ComputerName
    if ($null -eq $hostEntry) {
        $knownNames = $Configuration.Hosts.Name -join ', '
        throw "De server '$ComputerName' staat niet in de configuratie. Bekende servers: $knownNames."
    }

    # De bronnen in volgorde van voorrang: de basis eerst, de laatst vermelde rol als laatste.
    $sources = @(
        @{ Name = 'Baseline'; Block = $Configuration.Baseline }
        foreach ($roleName in $hostEntry.Roles) {
            @{ Name = $roleName; Block = $Configuration.Roles[$roleName] }
        }
    )

    # Elke instelling komt hier onder haar sleutel terecht. Een latere bron met dezelfde sleutel
    # vervangt de vorige. Hoofdletters maken geen verschil, net zoals in Windows zelf.
    $merged = [ordered]@{}

    foreach ($source in $sources) {
        foreach ($type in ($source.Block.Keys | Sort-Object)) {
            foreach ($resource in @($source.Block[$type])) {
                $key = Get-ConfigDriftResourceKey -Type $type -Resource $resource
                $previous = $merged[$key]

                # Een rol die de basis overschrijft, is bedoeld. Elke andere botsing niet.
                $isOverride = $null -ne $previous -and
                    $previous.Source -eq 'Baseline' -and $source.Name -ne 'Baseline'

                if ($null -ne $previous -and -not $isOverride) {
                    $equalParameters = @{
                        ReferenceResource  = $previous.Properties
                        DifferenceResource = $resource
                    }
                    if (-not (Test-ConfigDriftResourceEqual @equalParameters)) {
                        $message = "Botsing voor server '$ComputerName' op '$key': '$($previous.Source)' en " +
                            "'$($source.Name)' geven verschillende waarden op. De laatste, '$($source.Name)', wint."
                        Write-ConfigDriftLog -Message $message -Level 'Warning'
                    }
                }

                $keyParts = Split-ConfigDriftKey -Key $key
                $merged[$key] = [pscustomobject]@{
                    Key        = $key
                    Type       = $keyParts.Type
                    Id         = $keyParts.Id
                    Source     = $source.Name
                    # Een kopie, zodat een wijziging bij de ene server niet in de andere opduikt.
                    Properties = $resource.Clone()
                }
            }
        }
    }

    $merged.Values
}
