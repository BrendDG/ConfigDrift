function Get-ConfigDriftResourceKey {
    <#
    .SYNOPSIS
        Bepaalt de sleutel Type:Id van één instelling uit de configuratie.

    .DESCRIPTION
        Geeft de instelling zelf een Id op, dan geldt die. Anders wordt de Id afgeleid uit de
        velden: Path en Name samen als er een Path is (een registerwaarde), en anders Name.
        Dat gebeurt op basis van de velden en niet van het type, want de kern kent geen plugins.

    .PARAMETER Type
        Het type van de instelling, dus de naam van de plugin.

    .PARAMETER Resource
        De instelling zoals ze in de configuratie staat.

    .EXAMPLE
        Get-ConfigDriftResourceKey -Type 'Registry' -Resource @{ Path = 'HKLM:\SOFTWARE\Contoso'; Name = 'Environment' }

        Geeft Registry:HKLM:\SOFTWARE\Contoso\Environment.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [string]$Type,

        [Parameter(Mandatory)]
        [hashtable]$Resource
    )

    if (-not [string]::IsNullOrWhiteSpace($Resource['Id'])) {
        $id = $Resource['Id']
    }
    elseif (-not [string]::IsNullOrWhiteSpace($Resource['Path'])) {
        # Een backslash op het einde van het pad mag geen andere sleutel opleveren.
        $id = '{0}\{1}' -f $Resource['Path'].TrimEnd('\'), $Resource['Name']
    }
    else {
        $id = $Resource['Name']
    }

    "${Type}:$id"
}
