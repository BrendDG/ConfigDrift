# DRAAIT OP DE SERVER, onder Windows PowerShell 5.1. Staat volledig op zichzelf: gebruikt geen
# andere functies van de module, logt niet, en geeft een fout terug als data.
function Set-ConfigDriftSoftwareState {
    <#
    .SYNOPSIS
        Plaatst of verwijdert één pakket met Chocolatey.

    .DESCRIPTION
        Wat er gebeurt, hangt af van de bevinding:
        - het pakket ontbreekt of heeft een andere versie: choco upgrade, met de gewenste versie
          als de configuratie er een opgeeft. Upgrade installeert ook wat nog ontbreekt.
        - het pakket staat niet in de configuratie (modus Strict): choco uninstall, maar enkel als
          Chocolatey het pakket zelf beheert. Met de hand geïnstalleerde software kan Chocolatey
          niet verwijderen; dat komt terug als mislukte correctie.

        Een beschermde bevinding wordt altijd geweigerd, met de reden in Error. Chocolatey moet al
        op de server staan: daarvoor dient Initialize-ConfigDriftSoftwareState.

        Geeft één object terug:
        - Type en Id  de instelling
        - Changed     of er echt iets gewijzigd is
        - Error       waarom de correctie niet gebeurde of mislukte, anders leeg

    .PARAMETER Finding
        De bevinding die rechtgezet wordt, zoals Test-ConfigDriftSoftwareState ze teruggeeft.

    .EXAMPLE
        Set-ConfigDriftSoftwareState -Finding $finding -WhatIf

        Toont wat er zou gebeuren, zonder iets te installeren of te verwijderen.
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
            throw "Overgeslagen: het pakket '$($Finding.Id)' is beschermd en wordt nooit gecorrigeerd."
        }

        # Chocolatey bewaart zichzelf en elk pakket dat het beheert onder deze map.
        $chocolateyRoot = $env:ChocolateyInstall
        if (-not $chocolateyRoot) {
            $chocolateyRoot = Join-Path -Path $env:ProgramData -ChildPath 'chocolatey'
        }

        # Na een verse installatie kent deze sessie choco soms nog niet via PATH: dan het volledige pad.
        $chocolatey = Get-Command -Name 'choco' -ErrorAction SilentlyContinue
        if ($null -eq $chocolatey) {
            $chocolateyExe = Join-Path -Path $chocolateyRoot -ChildPath 'bin\choco.exe'
            if (-not (Test-Path -LiteralPath $chocolateyExe)) {
                throw 'Chocolatey staat niet op deze server. Voer eerst Initialize-ConfigDriftSoftwareState uit.'
            }
            $chocolatey = $chocolateyExe
        }

        if ($null -eq $desired) {
            # Staat op de server, maar niet in de configuratie.
            $libraryFolder = Join-Path -Path $chocolateyRoot -ChildPath "lib\$($Finding.Id)"
            if (-not (Test-Path -LiteralPath $libraryFolder)) {
                throw "'$($Finding.Id)' is niet via Chocolatey geïnstalleerd: verwijder het met de hand."
            }
            $arguments = @('uninstall', $Finding.Id, '--yes', '--no-progress', '--limit-output')
            $action = 'Verwijderen'
            $target = $Finding.Id
        }
        else {
            $arguments = @('upgrade', $desired.Name, '--yes', '--no-progress', '--limit-output')
            if ($desired.Version) {
                $arguments += @('--version', $desired.Version, '--allow-downgrade')
            }
            $action = 'Installeren of bijwerken'
            if ($desired.Version) {
                $action += " naar versie $($desired.Version)"
            }
            $target = $desired.Name
        }

        if ($PSCmdlet.ShouldProcess("Pakket $target", $action)) {
            $output = & $chocolatey @arguments 2>&1

            # 0 is gelukt; 1641 en 3010 betekenen gelukt, maar de server moet herstarten.
            if (@(0, 1641, 3010) -notcontains $LASTEXITCODE) {
                $lastLines = @($output | Select-Object -Last 3) -join ' '
                throw "Chocolatey gaf foutcode ${LASTEXITCODE}: $lastLines"
            }
            $result.Changed = $true
        }
    }
    catch {
        $result.Error = $_.Exception.Message
    }

    [pscustomobject]$result
}
