function ConvertTo-ConfigDriftRecordText {
    <#
    .SYNOPSIS
        Zet een reeks benoemde waarden om naar één regel JSON.

    .DESCRIPTION
        Elke waarde gaat apart door ConvertTo-ConfigDriftValueText, zodat geheimen verborgen zijn.
        Elk stuk is dan al geldige JSON, dus aan elkaar gezet is het geheel dat ook. Het log en de
        momentopname gebruiken allebei deze functie.

    .PARAMETER Field
        De velden, in de volgorde waarin ze in de regel komen.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [System.Collections.Specialized.OrderedDictionary]$Field
    )

    $pairs = foreach ($name in $Field.Keys) {
        '"{0}":{1}' -f $name, (ConvertTo-ConfigDriftValueText -Value $Field[$name])
    }
    '{' + ($pairs -join ',') + '}'
}
