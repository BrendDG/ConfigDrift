function Import-ConfigDriftSnapshot {
    <#
    .SYNOPSIS
        Leest een momentopname in, en geeft per bewaarde instelling één object terug.

    .DESCRIPTION
        Is er een regel onleesbaar of onvolledig, dan stopt de functie met een fout die het
        regelnummer noemt. Er wordt dan niets teruggezet: half terugzetten is erger dan niet.

    .PARAMETER Path
        Het pad van de momentopname.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [string]$Path
    )

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        throw "De momentopname '$Path' bestaat niet."
    }

    # ConvertFrom-Json maakt van een tekst die op een datum lijkt een datum. Voor een registerwaarde
    # zou dat een andere waarde zijn. Nieuwere versies van PowerShell 7 kunnen dat uitzetten.
    $jsonParameters = @{ ErrorAction = 'Stop' }
    if ((Get-Command -Name 'ConvertFrom-Json').Parameters.ContainsKey('DateKind')) {
        $jsonParameters.DateKind = 'String'
    }

    $lineNumber = 0
    foreach ($line in (Get-Content -LiteralPath $Path -Encoding utf8 -ErrorAction Stop)) {
        $lineNumber++
        if ([string]::IsNullOrWhiteSpace($line)) {
            continue
        }

        try {
            $entry = $line | ConvertFrom-Json @jsonParameters
        }
        catch {
            throw "Regel $lineNumber van '$Path' is niet leesbaar. Er is niets teruggezet."
        }

        $type, $id = "$($entry.Key)" -split ':', 2
        $hasPreviousValue = $null -ne $entry.PSObject.Properties['PreviousValue']
        if (-not $entry.ComputerName -or -not $type -or -not $id -or -not $hasPreviousValue) {
            throw "Regel $lineNumber van '$Path' is onvolledig. Er is niets teruggezet."
        }

        $entry | Add-Member -NotePropertyMembers @{ Type = $type; Id = $id }
        $entry
    }
}
