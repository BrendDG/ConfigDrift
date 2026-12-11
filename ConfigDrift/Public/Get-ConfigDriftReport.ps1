function Get-ConfigDriftReport {
    <#
    .SYNOPSIS
        Vat de bevindingen van een scan samen.

    .DESCRIPTION
        Geeft één object terug met de totalen per toestand en het nalevingspercentage van het
        hele park. ByComputer en ByType bevatten dezelfde cijfers per server en per soort
        instelling.

        Error telt niet mee in het percentage, maar staat er altijd naast. Een hoog percentage
        met veel fouten betekent dat een deel van de servers niet gecontroleerd kon worden.
        Is er niets dat gecontroleerd kon worden, dan is het percentage leeg.

    .PARAMETER Finding
        De bevindingen van Invoke-ConfigDriftScan.

    .EXAMPLE
        $report = Invoke-ConfigDriftScan -Path ./Config/lab.psd1 | Get-ConfigDriftReport
        $report.ByComputer | Format-Table

        Scant het lab en toont de cijfers per server.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory, ValueFromPipeline)]
        [AllowNull()]
        [AllowEmptyCollection()]
        [object[]]$Finding
    )

    begin {
        $allFindings = [System.Collections.Generic.List[object]]::new()
    }

    process {
        foreach ($singleFinding in $Finding) {
            if ($null -ne $singleFinding) {
                $allFindings.Add($singleFinding)
            }
        }
    }

    end {
        $report = Measure-ConfigDriftFinding -Finding $allFindings.ToArray()

        # Dezelfde telling, telkens op een deel van de bevindingen.
        foreach ($field in 'ComputerName', 'Type') {
            $rows = foreach ($group in ($allFindings | Group-Object -Property $field)) {
                $row = [ordered]@{ $field = $group.Name }
                $row += Measure-ConfigDriftFinding -Finding @($group.Group)
                [pscustomobject]$row
            }
            $reportField = $field -eq 'ComputerName' ? 'ByComputer' : 'ByType'
            $report[$reportField] = @($rows)
        }

        [pscustomobject]$report
    }
}
