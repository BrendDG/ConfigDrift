function Get-ConfigDriftResourceProblem {
    <#
    .SYNOPSIS
        Controleert een blok met instellingen: de basis of één rol.

    .DESCRIPTION
        Kijkt enkel naar wat voor elk type geldt: bestaat het type, heeft elke instelling een
        naam, en kloppen Severity en DependsOn. Velden die eigen zijn aan één type (zoals een
        registerpad) worden hier niet gecontroleerd, want de kern kent geen enkele plugin.

    .PARAMETER Block
        De inhoud van het blok.

    .PARAMETER Location
        De naam van het blok, voor de meldingen: Baseline of Roles.<rolnaam>.

    .PARAMETER KnownType
        De types die bestaan.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [AllowNull()]
        [object]$Block,

        [Parameter(Mandatory)]
        [string]$Location,

        [Parameter(Mandatory)]
        [string[]]$KnownType
    )

    $severities = @('Low', 'Medium', 'High', 'Critical')

    if ($Block -isnot [hashtable]) {
        New-ConfigDriftProblem -Location $Location -Message 'Dit blok moet een hashtable zijn: @{ ... }.'
        return
    }

    foreach ($type in ($Block.Keys | Sort-Object)) {
        $typeLocation = "$Location.$type"

        if ($type -notin $KnownType) {
            $message = "Onbekend type '$type'. Bekend: $($KnownType -join ', ')."
            New-ConfigDriftProblem -Location $typeLocation -Message $message
            continue
        }

        $index = 0
        foreach ($resource in @($Block[$type])) {
            $resourceLocation = "$typeLocation[$index]"
            $index++

            if ($resource -isnot [hashtable]) {
                $message = 'Elke instelling moet een hashtable zijn: @{ Name = ... }.'
                New-ConfigDriftProblem -Location $resourceLocation -Message $message
                continue
            }

            $hasName = -not [string]::IsNullOrWhiteSpace($resource['Name'])
            $hasId = -not [string]::IsNullOrWhiteSpace($resource['Id'])
            if (-not ($hasName -or $hasId)) {
                New-ConfigDriftProblem -Location $resourceLocation -Message 'De instelling heeft geen Name.'
            }

            if ($resource.ContainsKey('Severity') -and $resource['Severity'] -notin $severities) {
                $message = "Onbekend ernstniveau '$($resource['Severity'])'. Toegelaten: $($severities -join ', ')."
                New-ConfigDriftProblem -Location "$resourceLocation.Severity" -Message $message
            }

            if ($resource.ContainsKey('DependsOn')) {
                foreach ($key in @($resource['DependsOn'])) {
                    $keyParameters = @{
                        Key       = [string]$key
                        Location  = "$resourceLocation.DependsOn"
                        KnownType = $KnownType
                    }
                    Get-ConfigDriftKeyProblem @keyParameters
                }
            }
        }
    }
}
