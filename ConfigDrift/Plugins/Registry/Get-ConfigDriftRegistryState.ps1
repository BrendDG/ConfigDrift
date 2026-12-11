# DRAAIT OP DE SERVER, onder Windows PowerShell 5.1. Staat volledig op zichzelf: gebruikt geen
# andere functies van de module, logt niet, en geeft een fout terug als data.
function Get-ConfigDriftRegistryState {
    <#
    .SYNOPSIS
        Leest de werkelijke waarde van de gevraagde registerinstellingen.

    .DESCRIPTION
        Leest enkel de gevraagde waarden, niet de hele tak. Met -IncludeUnexpected komen daar de
        andere waarden bij die rechtstreeks in dezelfde registersleutels staan. Subsleutels
        worden nooit bekeken. Geeft per waarde één object:
        - Key            de sleutel van de instelling
        - Exists         of de waarde bestaat
        - Path en Name   waar de waarde staat
        - Value          de waarde
        - ValueType      het registertype, bijvoorbeeld String of DWord
        - Error          de foutmelding als het lezen mislukte, anders leeg

    .PARAMETER DesiredState
        De gewenste registerinstellingen, zoals Merge-ConfigDriftDesiredState ze teruggeeft.

    .PARAMETER IncludeUnexpected
        Geef ook de waarden terug die niet gevraagd zijn. Nodig voor de modus Strict. Dit is een
        bool en geen switch, omdat Invoke-Command -ArgumentList geen switch kan doorgeven.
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

    # De lijst van alles wat gelezen moet worden: eerst wat gevraagd is.
    $targets = @()
    $requestedNames = @{}
    foreach ($setting in $DesiredState) {
        $path = $setting.Properties.Path
        $name = $setting.Properties.Name
        $targets += [pscustomobject]@{ Key = $setting.Key; Path = $path; Name = $name }

        # Per registersleutel onthouden welke namen gevraagd zijn.
        $cleanPath = "$path".TrimEnd('\')
        $requestedNames[$cleanPath] = @($requestedNames[$cleanPath]) + $name
    }

    # Daarna, indien gevraagd, wat er verder nog in diezelfde sleutels staat.
    if ($IncludeUnexpected) {
        foreach ($path in $requestedNames.Keys) {
            try {
                if ($path -like 'HKLM:\*' -and (Test-Path -LiteralPath $path -ErrorAction Stop)) {
                    $registryKey = Get-Item -LiteralPath $path -ErrorAction Stop
                    foreach ($valueName in $registryKey.GetValueNames()) {
                        $name = $valueName
                        if ($name -eq '') {
                            $name = '(Default)'
                        }
                        if ($requestedNames[$path] -notcontains $name) {
                            $targets += [pscustomobject]@{ Key = "Registry:$path\$name"; Path = $path; Name = $name }
                        }
                    }
                }
            }
            catch {
                # Een onleesbare sleutel komt hieronder vanzelf als fout terug, bij de waarde
                # die erin gevraagd is. Hier nog eens melden zou dubbel zijn.
                continue
            }
        }
    }

    foreach ($target in $targets) {
        $state = [ordered]@{
            Key       = $target.Key
            Exists    = $false
            Path      = $target.Path
            Name      = $target.Name
            Value     = $null
            ValueType = $null
            Error     = $null
        }

        try {
            if ($target.Path -notlike 'HKLM:\*') {
                throw "Het pad '$($target.Path)' ligt niet onder HKLM:\."
            }

            if (Test-Path -LiteralPath $target.Path -ErrorAction Stop) {
                $registryKey = Get-Item -LiteralPath $target.Path -ErrorAction Stop

                # De standaardwaarde van een sleutel heeft in Windows een lege naam.
                $valueName = $target.Name
                if ($valueName -eq '(Default)') {
                    $valueName = ''
                }

                if ($registryKey.GetValueNames() -contains $valueName) {
                    $state.Exists = $true
                    # Zonder deze optie zou %SystemRoot% al ingevuld zijn en nooit overeenkomen
                    # met wat er in de configuratie staat.
                    $state.Value = $registryKey.GetValue($valueName, $null, 'DoNotExpandEnvironmentNames')
                    $state.ValueType = $registryKey.GetValueKind($valueName).ToString()
                }
            }
        }
        catch {
            $state.Error = $_.Exception.Message
        }

        [pscustomobject]$state
    }
}
