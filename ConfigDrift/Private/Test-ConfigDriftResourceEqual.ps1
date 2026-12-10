function Test-ConfigDriftResourceEqual {
    <#
    .SYNOPSIS
        Gaat na of twee instellingen uit de configuratie dezelfde inhoud hebben.

    .DESCRIPTION
        Zet beide instellingen om naar tekst, met de velden in dezelfde volgorde, en vergelijkt
        die tekst. De volgorde waarin iemand de velden getypt heeft, speelt dus geen rol.

    .PARAMETER ReferenceResource
        De eerste instelling.

    .PARAMETER DifferenceResource
        De tweede instelling.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)]
        [hashtable]$ReferenceResource,

        [Parameter(Mandatory)]
        [hashtable]$DifferenceResource
    )

    $texts = foreach ($resource in @($ReferenceResource, $DifferenceResource)) {
        $sortedResource = [ordered]@{}
        foreach ($field in ($resource.Keys | Sort-Object)) {
            $sortedResource[$field.ToLowerInvariant()] = $resource[$field]
        }
        ConvertTo-Json -InputObject $sortedResource -Depth 5 -Compress
    }

    # Hoofdlettergevoelig: bij een registerwaarde is 'Prod' iets anders dan 'prod'.
    $texts[0] -ceq $texts[1]
}
