function Measure-ConfigDriftFinding {
    <#
    .SYNOPSIS
        Telt bevindingen per toestand en berekent het nalevingspercentage.

    .DESCRIPTION
        Het nalevingspercentage is Compliant gedeeld door Compliant + Drifted + Missing +
        Unexpected. Error telt niet mee in de noemer, want van die instellingen is niet geweten
        of ze kloppen. Is er niets waarvan de toestand bekend is, dan is het percentage leeg:
        0 zou betekenen dat alles fout staat en 100 dat alles klopt, en geen van beide is geweten.

    .PARAMETER Finding
        De bevindingen die geteld worden.
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]]$Finding
    )

    $count = [ordered]@{ Total = $Finding.Count }
    foreach ($state in 'Compliant', 'Drifted', 'Missing', 'Unexpected', 'Error') {
        $count[$state] = @($Finding | Where-Object -Property State -EQ $state).Count
    }

    $known = $count.Compliant + $count.Drifted + $count.Missing + $count.Unexpected
    $count.CompliancePercentage = $null
    if ($known -gt 0) {
        $count.CompliancePercentage = [math]::Round(100 * $count.Compliant / $known, 2)
    }

    $count
}
