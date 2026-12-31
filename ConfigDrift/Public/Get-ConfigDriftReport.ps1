function Get-ConfigDriftReport {
    <#
    .SYNOPSIS
        Scant alle servers en geeft er een rapport over.

    .DESCRIPTION
        Leest op elke server uit hoe de instellingen staan, vergelijkt dat met het
        configuratiebestand en geeft één rapport terug. Er wordt niets gewijzigd. Het rapport bevat:
        - de totalen per toestand en het nalevingspercentage van het hele park
        - ByComputer en ByType: dezelfde cijfers per server en per soort instelling
        - Findings: alle bevindingen, om te filteren of te bewaren

        Een server die niet bereikbaar is, stopt de scan niet: al zijn instellingen krijgen
        State Error, en de andere servers worden gewoon gescand.

        Error telt niet mee in het percentage, maar staat er altijd naast. Een hoog percentage
        met veel fouten betekent dat een deel van de servers niet gecontroleerd kon worden.
        Kon er niets gecontroleerd worden, dan is het percentage leeg.

        Met -Finding wordt er niet gescand, maar worden bestaande bevindingen samengevat.

    .PARAMETER Path
        Pad naar het configuratiebestand (.psd1).

    .PARAMETER Credential
        Een beheerdersaccount op de servers. Hetzelfde account wordt voor alle servers gebruikt.
        Geef het resultaat van Get-Credential mee, of enkel een gebruikersnaam: dan vraagt
        PowerShell het wachtwoord. Laat je dit weg, dan vraagt PowerShell allebei.

    .PARAMETER ThrottleLimit
        Het hoogste aantal servers dat tegelijk gescand wordt, van 1 tot 64. Standaard 8.

    .PARAMETER Finding
        Bevindingen van een eerdere scan, bijvoorbeeld uit Findings van een ander rapport. Mag ook
        via de pijplijn. Path en Credential zijn dan niet nodig.

    .EXAMPLE
        $report = Get-ConfigDriftReport -Path ./Config/lab.psd1 -Credential Administrator
        $report.ByComputer | Format-Table

        Scant het lab en toont de cijfers per server.

    .EXAMPLE
        $report.Findings | Export-Csv -Path ./scan.csv

        Bewaart alle bevindingen van de scan in een CSV-bestand.

    .EXAMPLE
        $report.Findings | Where-Object -Property Type -EQ 'Registry' | Get-ConfigDriftReport

        Maakt een rapport over enkel de registerinstellingen, zonder opnieuw te scannen.

    .EXAMPLE
        $report.Findings | Where-Object -Property State -NE 'Compliant' |
            Format-Table -Property ComputerName, Id, State, Severity, Difference

        Toont enkel wat niet in orde is.

    .OUTPUTS
        Eén object met Total, Compliant, Drifted, Missing, Unexpected, Error,
        CompliancePercentage, ByComputer, ByType en Findings.

    .LINK
        Repair-ConfigDrift
    #>
    [CmdletBinding(DefaultParameterSetName = 'Scan')]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory, ParameterSetName = 'Scan', Position = 0)]
        [ValidateNotNullOrEmpty()]
        [string]$Path,

        [Parameter(Mandatory, ParameterSetName = 'Scan')]
        [System.Management.Automation.Credential()]
        [pscredential]$Credential,

        [Parameter(ParameterSetName = 'Scan')]
        [ValidateRange(1, 64)]
        [int]$ThrottleLimit = 8,

        [Parameter(Mandatory, ParameterSetName = 'Finding', ValueFromPipeline)]
        [AllowNull()]
        [AllowEmptyCollection()]
        [object[]]$Finding
    )

    begin {
        $allFindings = [System.Collections.Generic.List[object]]::new()
    }

    process {
        $incoming = $Finding
        if ($PSCmdlet.ParameterSetName -eq 'Scan') {
            $scanParameters = @{
                Path          = $Path
                Credential    = $Credential
                ThrottleLimit = $ThrottleLimit
            }
            $incoming = @(Invoke-ConfigDriftScan @scanParameters)
        }

        foreach ($singleFinding in $incoming) {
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
        $report.Findings = $allFindings.ToArray()

        [pscustomobject]$report
    }
}
