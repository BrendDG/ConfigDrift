# DRAAIT OP DE SERVER, onder Windows PowerShell 5.1. Staat volledig op zichzelf: gebruikt geen
# andere functies van de module, logt niet, en geeft een fout terug als data.
function Get-ConfigDriftRegistryState {
    <#
    .SYNOPSIS
        Leest de werkelijke waarde van de gevraagde registerinstellingen.

    .DESCRIPTION
        Leest enkel de gevraagde waarden, niet de hele tak. Geeft per instelling één object:
        - Key        de sleutel van de instelling
        - Exists     of de waarde bestaat
        - Value      de waarde
        - ValueType  het registertype, bijvoorbeeld String of DWord
        - Error      de foutmelding als het lezen mislukte, anders leeg

    .PARAMETER DesiredState
        De gewenste registerinstellingen, zoals Merge-ConfigDriftDesiredState ze teruggeeft.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]]$DesiredState
    )

    foreach ($setting in $DesiredState) {
        $path = $setting.Properties.Path
        $name = $setting.Properties.Name

        $state = [ordered]@{
            Key       = $setting.Key
            Exists    = $false
            Value     = $null
            ValueType = $null
            Error     = $null
        }

        try {
            if ($path -notlike 'HKLM:\*') {
                throw "Het pad '$path' ligt niet onder HKLM:\."
            }

            if (Test-Path -LiteralPath $path -ErrorAction Stop) {
                $registryKey = Get-Item -LiteralPath $path -ErrorAction Stop

                if ($registryKey.GetValueNames() -contains $name) {
                    $state.Exists = $true
                    # Zonder deze optie zou %SystemRoot% al ingevuld zijn en nooit overeenkomen
                    # met wat er in de configuratie staat.
                    $state.Value = $registryKey.GetValue($name, $null, 'DoNotExpandEnvironmentNames')
                    $state.ValueType = $registryKey.GetValueKind($name).ToString()
                }
            }
        }
        catch {
            $state.Error = $_.Exception.Message
        }

        [pscustomobject]$state
    }
}
