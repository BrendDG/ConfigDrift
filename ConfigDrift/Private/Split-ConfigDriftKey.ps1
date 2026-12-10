function Split-ConfigDriftKey {
    <#
    .SYNOPSIS
        Splitst een sleutel van de vorm Type:Id in zijn twee delen.

    .DESCRIPTION
        Er wordt gesplitst op de EERSTE dubbele punt. De Id mag zelf dubbele punten bevatten,
        zoals in Registry:HKLM:\SOFTWARE\Contoso.

        Geeft niets terug als de sleutel niet de vorm Type:Id heeft.

    .PARAMETER Key
        De sleutel die gesplitst wordt.

    .EXAMPLE
        Split-ConfigDriftKey -Key 'Registry:HKLM:\SOFTWARE\Contoso'

        Geeft Type 'Registry' en Id 'HKLM:\SOFTWARE\Contoso'.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Key
    )

    # De 2 betekent: hoogstens twee delen, dus alles na de eerste dubbele punt blijft samen.
    $type, $id = $Key -split ':', 2

    if ([string]::IsNullOrWhiteSpace($type) -or [string]::IsNullOrWhiteSpace($id)) {
        return
    }

    # Een spatie rond een deel is bijna onzichtbaar, maar de sleutel zou nooit overeenkomen.
    if ($type -ne $type.Trim() -or $id -ne $id.Trim()) {
        return
    }

    [pscustomobject]@{
        Type = $type
        Id   = $id
    }
}
