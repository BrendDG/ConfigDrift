# Draait lokaal, op de beheermachine, onder PowerShell 7.
function Get-ConfigDriftRegistryRestoreLimit {
    <#
    .SYNOPSIS
        Zegt of een registerwaarde teruggezet kan worden uit een momentopname.

    .DESCRIPTION
        Geeft niets terug als het kan, en anders de reden waarom niet. Restore-ConfigDrift vraagt dit
        aan elke plugin, zodat de kern zelf niet moet weten welke types terug te zetten zijn.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param()

    # Kan altijd: de momentopname bevat alles wat nodig is om de vorige toestand te herstellen.
}
