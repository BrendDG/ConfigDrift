# Draait lokaal, op de beheermachine, onder PowerShell 7.
function Get-ConfigDriftSoftwareRestoreLimit {
    <#
    .SYNOPSIS
        Zegt of software teruggezet kan worden uit een momentopname.

    .DESCRIPTION
        Geeft niets terug als het kan, en anders de reden waarom niet. Restore-ConfigDrift vraagt dit
        aan elke plugin, zodat de kern zelf niet moet weten welke types terug te zetten zijn.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param()

    'Software wordt niet automatisch teruggezet: er is geen garantie op dezelfde versie of dezelfde ' +
        'installatiekeuzes. De vorige toestand staat in de momentopname; zet ze met de hand terug.'
}
