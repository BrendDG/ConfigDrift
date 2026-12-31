# DRAAIT OP DE SERVER, onder Windows PowerShell 5.1. Staat volledig op zichzelf: gebruikt geen
# andere functies van de module, logt niet, en geeft een fout terug als data.
function Get-ConfigDriftSoftwareState {
    <#
    .SYNOPSIS
        Spoort geïnstalleerde software op: het register voor de aanwezigheid, Chocolatey voor de versie.

    .DESCRIPTION
        Twee bronnen, elk voor waar ze sterk in is:
        - Het REGISTER (de Uninstall-sleutels, 64- en 32-bit) bepaalt of een pakket aanwezig is.
          Elke installer schrijft daar, ook bij een installatie met de hand.
        - CHOCOLATEY bepaalt de versie, enkel voor de pakketten die het zelf beheert. De versie
          komt uit het .nuspec-bestand dat Chocolatey per pakket bewaart.

        Een pakket wordt in het register herkend met het patroon RegistryName uit de configuratie,
        bijvoorbeeld 7-Zip*. Er wordt nooit gegokt: zonder RegistryName volgt een fout.

        Geeft per pakket één object:
        - Key          de sleutel van de instelling
        - Exists       of het pakket in het register gevonden is
        - Name         de pakketnaam van Chocolatey
        - DisplayName  de naam in het register
        - Version      de versie volgens Chocolatey, of 'onbekend' als Chocolatey het niet beheert
        - RegistryVersion  de versie volgens het register. Wordt nooit vergeleken, maar is bij een
                       correctie de enige aanwijzing welke versie er stond als Version onbekend is
        - Error        de foutmelding als het niet bepaald kon worden, anders leeg

    .PARAMETER DesiredState
        De gewenste pakketten, zoals Merge-ConfigDriftDesiredState ze teruggeeft.

    .PARAMETER IncludeUnexpected
        Geef ook de software in het register terug die bij geen enkel gewenst pakket hoort. Nodig
        voor de modus Strict. Dit is een bool en geen switch, omdat Invoke-Command -ArgumentList
        geen switch kan doorgeven.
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

    # --- Het register: beide locaties, elk apart, zodat een fout op de ene de andere niet stillegt ---
    $uninstallLocations = @(
        'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall'
        'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall'
    )
    $installed = @()
    $locationErrors = @()
    foreach ($location in $uninstallLocations) {
        try {
            if (Test-Path -LiteralPath $location) {
                $entries = Get-ItemProperty -Path "$location\*" -ErrorAction Stop
                foreach ($entry in $entries) {
                    # Updates en verborgen onderdelen van Windows zelf tellen niet als software.
                    $isSoftware = $entry.DisplayName -and $entry.SystemComponent -ne 1 -and -not $entry.ParentKeyName
                    if ($isSoftware) {
                        $installed += $entry
                    }
                }
            }
        }
        catch {
            $locationErrors += "$location kon niet gelezen worden: $($_.Exception.Message)"
        }
    }

    # --- Chocolatey: de versie staat in het .nuspec-bestand van elk pakket dat het beheert ---
    $chocolateyRoot = $env:ChocolateyInstall
    if (-not $chocolateyRoot) {
        $chocolateyRoot = Join-Path -Path $env:ProgramData -ChildPath 'chocolatey'
    }

    $patterns = @()
    foreach ($setting in $DesiredState) {
        $name = $setting.Properties.Name
        $pattern = $setting.Properties.RegistryName
        $patterns += $pattern

        $state = [ordered]@{
            Key             = $setting.Key
            Exists          = $false
            Name            = $name
            DisplayName     = $null
            Version         = $null
            RegistryVersion = $null
            Error           = $null
        }

        try {
            if (-not $pattern) {
                $message = "De configuratie geeft voor '$name' geen RegistryName op. Zonder dat patroon " +
                    'kan het pakket niet in het register herkend worden.'
                throw $message
            }

            $match = $installed | Where-Object -FilterScript { $_.DisplayName -like $pattern } | Select-Object -First 1

            if ($null -ne $match) {
                $state.Exists = $true
                $state.DisplayName = $match.DisplayName
                $state.Version = 'onbekend'
                $state.RegistryVersion = $match.DisplayVersion

                $nuspecPath = Join-Path -Path $chocolateyRoot -ChildPath "lib\$name\$name.nuspec"
                if (Test-Path -LiteralPath $nuspecPath) {
                    $nuspec = [xml](Get-Content -LiteralPath $nuspecPath -Raw -ErrorAction Stop)
                    $state.Version = $nuspec.package.metadata.version
                }
            }
            elseif ($locationErrors.Count -gt 0) {
                # Niet gevonden, maar een deel van het register was onleesbaar: dan is niet zeker
                # dat het pakket ontbreekt.
                throw ($locationErrors -join ' ')
            }
        }
        catch {
            $state.Error = $_.Exception.Message
        }

        [pscustomobject]$state
    }

    # --- Voor de modus Strict: alles in het register dat bij geen enkel gewenst pakket hoort ---
    if ($IncludeUnexpected) {
        $seen = @()
        foreach ($entry in $installed) {
            $matchesDesired = $false
            foreach ($pattern in $patterns) {
                if ($pattern -and $entry.DisplayName -like $pattern) {
                    $matchesDesired = $true
                }
            }
            if ($matchesDesired -or $seen -contains $entry.DisplayName) {
                continue
            }
            $seen += $entry.DisplayName

            [pscustomobject]@{
                Key             = "Software:$($entry.DisplayName)"
                Exists          = $true
                Name            = $entry.DisplayName
                DisplayName     = $entry.DisplayName
                Version         = $entry.DisplayVersion
                RegistryVersion = $entry.DisplayVersion
                Error           = $null
            }
        }
    }
}
