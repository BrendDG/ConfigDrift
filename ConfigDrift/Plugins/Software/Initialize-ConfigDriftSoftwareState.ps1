# DRAAIT OP DE SERVER, onder Windows PowerShell 5.1. Staat volledig op zichzelf: gebruikt geen
# andere functies van de module, logt niet, en geeft een fout terug als data.
function Initialize-ConfigDriftSoftwareState {
    <#
    .SYNOPSIS
        Bootstrap: zorgt dat Chocolatey op de server staat, en installeert het zo nodig.

    .DESCRIPTION
        De softwareplugin installeert met Chocolatey, dus Chocolatey kan zichzelf niet via die
        plugin installeren. Daarom is dit een aparte stap die vóór alle softwarecorrecties loopt,
        buiten de afhankelijkheidssortering.

        Staat Chocolatey er al, dan gebeurt er niets. Anders wordt het geïnstalleerd volgens de
        officiële instructies op https://chocolatey.org/install: het installatiescript downloaden
        over TLS 1.2 en uitvoeren, met een uitvoeringsbeleid dat enkel voor deze sessie geldt.

        Geeft één object terug:
        - Installed  of Chocolatey nu op de server staat
        - Changed    of het in deze aanroep geïnstalleerd is
        - Error      waarom het niet lukte, anders leeg

        Dit is de optionele vierde functie van het plugincontract: Get-ConfigDriftPlugin vindt ze
        op dezelfde manier als de andere drie, zonder dat de kern de softwareplugin bij naam kent.

    .EXAMPLE
        Initialize-ConfigDriftSoftwareState -WhatIf

        Toont of Chocolatey geïnstalleerd zou worden, zonder iets te doen.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType([pscustomobject])]
    param()

    $result = [ordered]@{
        Installed = $false
        Changed   = $false
        Error     = $null
    }

    $chocolateyRoot = $env:ChocolateyInstall
    if (-not $chocolateyRoot) {
        $chocolateyRoot = Join-Path -Path $env:ProgramData -ChildPath 'chocolatey'
    }
    $chocolateyExe = Join-Path -Path $chocolateyRoot -ChildPath 'bin\choco.exe'

    try {
        if (Test-Path -LiteralPath $chocolateyExe) {
            $result.Installed = $true
        }
        elseif ($PSCmdlet.ShouldProcess('Chocolatey', 'Installeren volgens de officiële instructies')) {
            # Rechtstreeks uit de officiële instructies van Chocolatey.
            Set-ExecutionPolicy -ExecutionPolicy Bypass -Scope Process -Force
            [System.Net.ServicePointManager]::SecurityProtocol =
                [System.Net.ServicePointManager]::SecurityProtocol -bor 3072
            $installScript = Invoke-RestMethod -Uri 'https://community.chocolatey.org/install.ps1' -UseBasicParsing

            # De officiële instructies gebruiken Invoke-Expression, maar dat voert het script uit
            # met de variabelen van deze functie: het installatiescript overschreef zo $result.
            # Invoke-Command geeft het script een eigen ruimte, zodat het daar niet aan kan.
            Invoke-Command -ScriptBlock ([scriptblock]::Create($installScript))

            $result.Installed = Test-Path -LiteralPath $chocolateyExe
            $result.Changed = $result.Installed
            if (-not $result.Installed) {
                throw "De installatie liep af, maar $chocolateyExe bestaat niet."
            }
        }
    }
    catch {
        $result.Error = $_.Exception.Message
    }

    [pscustomobject]$result
}
