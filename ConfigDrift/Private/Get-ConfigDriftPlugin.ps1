function Get-ConfigDriftPlugin {
    <#
    .SYNOPSIS
        Zoekt welke plugins er zijn en controleert of ze het contract naleven.

    .DESCRIPTION
        Elke map onder Plugins/ is een plugin, en de mapnaam is het type. Een plugin moet drie
        functies leveren: Get-, Test- en Set-ConfigDrift<Type>State. Ontbreekt er één, dan volgt
        een fout. ConfigDrift.psm1 roept deze functie aan bij het importeren, zodat zo'n fout
        meteen bovenkomt en niet pas tijdens een scan.

        Een plugin mag daarnaast een vierde functie leveren: Initialize-ConfigDrift<Type>State.
        Die bereidt een server voor, vóór er iets van dat type gecorrigeerd wordt. Ze is optioneel:
        InitializeFunction is leeg als de plugin ze niet heeft.

        Een vijfde, ook optionele functie is Get-ConfigDrift<Type>RestoreLimit. Ze draait lokaal en
        zegt of een momentopname van dit type teruggezet kan worden: ze geeft niets terug als dat
        kan, en anders de reden waarom niet. Heeft een plugin ze niet, dan kan het niet.

        Een map zonder enig .ps1-bestand is een plugin die nog gebouwd moet worden. Die wordt
        overgeslagen.

    .PARAMETER Path
        De map met de plugins. Standaard Plugins/ van deze module.

    .EXAMPLE
        Get-ConfigDriftPlugin

        Geeft per plugin het type en de namen van de drie functies.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [ValidateNotNullOrEmpty()]
        [string]$Path = (Join-Path -Path $PSScriptRoot -ChildPath '..\Plugins')
    )

    foreach ($folder in (Get-ChildItem -Path $Path -Directory | Sort-Object -Property Name)) {
        if (-not (Get-ChildItem -Path $folder.FullName -Filter '*.ps1' -File)) {
            continue
        }

        $type = $folder.Name
        $plugin = [pscustomobject]@{
            Type               = $type
            GetFunction        = "Get-ConfigDrift${type}State"
            TestFunction       = "Test-ConfigDrift${type}State"
            SetFunction        = "Set-ConfigDrift${type}State"
            InitializeFunction = $null
            RestoreFunction    = $null
        }

        if (Test-Path -Path "Function:\Initialize-ConfigDrift${type}State") {
            $plugin.InitializeFunction = "Initialize-ConfigDrift${type}State"
        }
        if (Test-Path -Path "Function:\Get-ConfigDrift${type}RestoreLimit") {
            $plugin.RestoreFunction = "Get-ConfigDrift${type}RestoreLimit"
        }

        $missing = foreach ($functionName in $plugin.GetFunction, $plugin.TestFunction, $plugin.SetFunction) {
            if (-not (Test-Path -Path "Function:\$functionName")) {
                $functionName
            }
        }
        if ($missing) {
            throw "De plugin '$type' in '$($folder.FullName)' is onvolledig. Ontbreekt: $($missing -join ', ')."
        }

        $plugin
    }
}
