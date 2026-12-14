function Test-ConfigDriftHighImpact {
    <#
    .SYNOPSIS
        Bepaalt of een correctie zo ingrijpend is dat -Confirm om bevestiging vraagt.

    .DESCRIPTION
        Ernst High en Critical zijn ingrijpend; Low en Medium niet. Bij die laatste vraagt
        Repair-ConfigDrift ook met -Confirm geen bevestiging, zodat de gebruiker enkel moet
        beslissen over wat er echt toe doet.

    .PARAMETER Severity
        Het ernstniveau van de bevinding.

    .EXAMPLE
        Test-ConfigDriftHighImpact -Severity 'Critical'

        Geeft $true.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Severity
    )

    $Severity -in @('High', 'Critical')
}
