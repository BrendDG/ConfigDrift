function Get-ConfigDriftDefaultSeverity {
    <#
    .SYNOPSIS
        Geeft het standaard ernstniveau voor een type en een toestand.

    .DESCRIPTION
        Dit is de enige plek in de module waar standaard ernstniveaus staan, en de enige plek in
        de kern die types bij naam noemt. Een type dat niet in de tabel staat, bijvoorbeeld een
        nieuwe plugin, krijgt Medium. Een nieuwe plugin werkt dus ook zonder hier iets te wijzigen.

    .PARAMETER Type
        Het type van de instelling.

    .PARAMETER State
        De toestand: Compliant, Drifted, Missing, Unexpected of Error.

    .EXAMPLE
        Get-ConfigDriftDefaultSeverity -Type 'Firewall' -State 'Unexpected'

        Geeft High.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [string]$Type,

        [Parameter(Mandatory)]
        [ValidateSet('Compliant', 'Drifted', 'Missing', 'Unexpected', 'Error')]
        [string]$State
    )

    $severityTable = @{
        Service  = @{ Missing = 'High';   Drifted = 'Medium'; Unexpected = 'Low' }
        Registry = @{ Missing = 'Medium'; Drifted = 'Medium'; Unexpected = 'Low' }
        Firewall = @{ Missing = 'Medium'; Drifted = 'Medium'; Unexpected = 'High' }
        Software = @{ Missing = 'Medium'; Drifted = 'Low';    Unexpected = 'Low' }
    }

    # Deze twee gelden voor elk type.
    if ($State -eq 'Error') {
        return 'High'
    }
    if ($State -eq 'Compliant') {
        return 'Low'
    }

    if ($severityTable.ContainsKey($Type)) {
        return $severityTable[$Type][$State]
    }

    'Medium'
}
