function Initialize-ConfigDriftLog {
    <#
    .SYNOPSIS
        Neemt het logpad en het minimumniveau uit de configuratie over.

    .DESCRIPTION
        Wat de configuratie niet opgeeft, blijft zoals het was. De scan en Repair-ConfigDrift
        roepen dit allebei aan voor ze beginnen, zodat alles in hetzelfde logbestand komt.

    .PARAMETER Configuration
        De configuratie, zoals Get-ConfigDriftConfiguration ze teruggeeft.
    #>
    [CmdletBinding()]
    [OutputType([void])]
    param(
        [Parameter(Mandatory)]
        [object]$Configuration
    )

    $logParameters = @{}
    foreach ($field in 'Path', 'MinimumLevel') {
        if ($Configuration.Logging[$field]) {
            $logParameters[$field] = $Configuration.Logging[$field]
        }
    }
    if ($logParameters.Count -gt 0) {
        # -WhatIf:$false: ook in een droogloop moet er op de juiste plaats gelogd worden.
        Set-ConfigDriftLogSetting @logParameters -WhatIf:$false -Confirm:$false
    }
}
