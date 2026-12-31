function Get-ConfigDriftConfiguration {
    <#
    .SYNOPSIS
        Leest een configuratiebestand in en geeft het terug als bruikbaar object.

    .DESCRIPTION
        Valideert het bestand eerst met dezelfde regels als Test-ConfigDriftConfiguration. Is er
        iets mis, dan stopt de functie met een fout die elk probleem en zijn plaats noemt. Wie
        een object terugkrijgt, mag er dus op rekenen dat de configuratie klopt.

        Optionele blokken die ontbreken, worden leeg ingevuld, zodat latere code daar niet
        telkens op moet controleren.

        Get-ConfigDriftReport en Repair-ConfigDrift lezen het bestand zelf in. Deze functie heb je
        enkel nodig om de inhoud te bekijken of in een eigen script te gebruiken.

    .PARAMETER Path
        Pad naar het configuratiebestand. Het moet de extensie .psd1 hebben.

    .EXAMPLE
        $configuration = Get-ConfigDriftConfiguration -Path ./Config/lab.psd1
        $configuration.Hosts

        Leest de configuratie in en toont de servers met hun rollen.

    .EXAMPLE
        (Get-ConfigDriftConfiguration -Path ./Config/lab.psd1).Baseline.Service

        Toont welke services op elke server gecontroleerd worden.

    .OUTPUTS
        Een object met Path, Meta, Logging, Snapshot, Comparison, Protected, Hosts, Baseline
        en Roles.

    .LINK
        Test-ConfigDriftConfiguration
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$Path
    )

    $problems = @(Test-ConfigDriftConfiguration -Path $Path)

    if ($problems.Count -gt 0) {
        $problemLines = foreach ($problem in $problems) {
            '  - {0}: {1}' -f $problem.Location, $problem.Message
        }
        $message = "De configuratie '$Path' is ongeldig:`n" + ($problemLines -join "`n")

        # Enkel naar het logbestand: op het scherm verschijnt de throw hieronder al.
        Write-ConfigDriftLog -Message $message -Level 'Error' -ErrorAction SilentlyContinue
        throw $message
    }

    $configuration = Import-ConfigDriftConfiguration -Path $Path

    $hostObjects = foreach ($hostEntry in @($configuration['Hosts'])) {
        [pscustomobject]@{
            Name  = [string]$hostEntry['Name']
            Roles = [string[]]@($hostEntry['Roles'] | Where-Object -FilterScript { $_ })
        }
    }

    $meta = @{}
    if ($configuration.ContainsKey('Meta')) {
        $meta = $configuration['Meta']
    }

    $logging = @{}
    if ($configuration.ContainsKey('Logging')) {
        $logging = $configuration['Logging']
    }

    $snapshot = @{}
    if ($configuration.ContainsKey('Snapshot')) {
        $snapshot = $configuration['Snapshot']
    }

    $protectedKeys = @()
    if ($configuration.ContainsKey('Protected')) {
        $protectedKeys = @($configuration['Protected'])
    }

    [pscustomobject]@{
        Path       = (Resolve-Path -LiteralPath $Path).ProviderPath
        Meta       = $meta
        Logging    = $logging
        Snapshot   = $snapshot
        Comparison = $configuration['Comparison']
        Protected  = [string[]]$protectedKeys
        Hosts      = @($hostObjects)
        Baseline   = $configuration['Baseline']
        Roles      = $configuration['Roles']
    }
}
