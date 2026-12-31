# DRAAIT OP DE SERVER, onder Windows PowerShell 5.1. Staat volledig op zichzelf: gebruikt geen
# andere functies van de module, logt niet, en geeft een fout terug als data.
function Set-ConfigDriftRegistryState {
    <#
    .SYNOPSIS
        Zet één registerwaarde op de gewenste waarde.

    .DESCRIPTION
        Maakt de registersleutel aan als die nog niet bestaat. Heeft de bevinding Remove = True, zoals
        bij Restore-ConfigDrift, dan wordt de waarde verwijderd. Geeft één object terug:
        - Type en Id  de instelling
        - Changed     of er echt iets gewijzigd is
        - Error       de foutmelding als de correctie mislukte, anders leeg

    .PARAMETER Finding
        De bevinding die rechtgezet wordt, zoals Test-ConfigDriftRegistryState ze teruggeeft.

    .EXAMPLE
        Set-ConfigDriftRegistryState -Finding $finding -WhatIf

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
        # Terugzetten van een waarde die er voor de correctie niet was: verwijderen. Enkel
        # Restore-ConfigDrift zet Remove, dus een gewone correctie verwijdert nooit iets.
        if ($Finding.Remove -eq $true) {
            $current = $Finding.ActualValue
            if ($current.Path -notlike 'HKLM:\*' -or -not $current.Name -or $current.Name -eq '(Default)') {
                throw "De waarde '$($Finding.Id)' kan niet automatisch verwijderd worden."
            }
            $exists = (Test-Path -LiteralPath $current.Path -ErrorAction Stop) -and
                (Get-Item -LiteralPath $current.Path -ErrorAction Stop).GetValueNames() -contains $current.Name
            $target = '{0}\{1}' -f $current.Path, $current.Name
            if ($exists -and $PSCmdlet.ShouldProcess($target, 'Registerwaarde verwijderen')) {
                $removeParameters = @{
                    LiteralPath = $current.Path
                    Name        = $current.Name
                    Confirm     = $false
                    ErrorAction = 'Stop'
                }
                Remove-ItemProperty @removeParameters
                $result.Changed = $true
            }
            return [pscustomobject]$result
        }

        if ($desired.Path -notlike 'HKLM:\*') {
            throw "Het pad '$($desired.Path)' ligt niet onder HKLM:\."
        }
        if ($null -eq $desired.Value) {
            throw 'De configuratie geeft voor deze instelling geen Value op.'
        }

        $target = '{0}\{1}' -f $desired.Path, $desired.Name
        if ($PSCmdlet.ShouldProcess($target, "Registerwaarde zetten op '$($desired.Value -join ', ')'")) {
            # -Force maakt ook de tussenliggende sleutels aan. Op een BESTAANDE sleutel zou het
            # alle waarden wissen, daarom enkel als de sleutel er nog niet is.
            if (-not (Test-Path -LiteralPath $desired.Path -ErrorAction Stop)) {
                $null = New-Item -Path $desired.Path -Force -Confirm:$false -ErrorAction Stop
            }

            # Hier is -Force wel nodig: het overschrijft de waarde en haar type.
            $valueParameters = @{
                LiteralPath = $desired.Path
                Name        = $desired.Name
                Value       = $desired.Value
                Force       = $true
                Confirm     = $false
                ErrorAction = 'Stop'
            }
            if ($desired.ValueType) {
                $valueParameters.PropertyType = $desired.ValueType
            }
            $null = New-ItemProperty @valueParameters
            $result.Changed = $true
        }
    }
    catch {
        $result.Error = $_.Exception.Message
    }

    [pscustomobject]$result
}
