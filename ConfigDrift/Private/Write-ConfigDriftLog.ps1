function Write-ConfigDriftLog {
    <#
    .SYNOPSIS
        Schrijft een logregel naar het logbestand en naar het scherm.

    .DESCRIPTION
        De centrale logfunctie van ConfigDrift. Alle lokale code meldt iets via deze functie,
        nooit via Write-Host.

        - Elke regel in het bestand heeft de vorm: 2026-12-08 14:03:12 [Warning] boodschap
          Het tijdstempel staat altijd in het formaat yyyy-MM-dd HH:mm:ss, los van de
          regionale instellingen, zodat logbestanden overal gelijk zijn en sorteerbaar blijven.
        - Op het scherm gaat de boodschap via de PowerShell-streams: Info via Write-Verbose,
          Warning via Write-Warning en Error via Write-Error (niet-afbrekend).
        - Logpad en minimumniveau komen uit Get-ConfigDriftLogSetting. Een boodschap onder het
          minimumniveau wordt nergens weggeschreven.
        - Mislukt het schrijven naar het bestand, dan volgt een waarschuwing en gaat de
          aanroeper gewoon door: logging is ondersteunend en mag een scan nooit laten crashen.

    .PARAMETER Message
        De boodschap, in het Nederlands.

    .PARAMETER Level
        Info, Warning of Error. Standaard Info.

    .PARAMETER Force
        Schrijft de regel ook weg als ze onder het minimumniveau zit. Voor regels die nooit mogen
        ontbreken, zoals de vorige waarde bij een correctie.

    .EXAMPLE
        Write-ConfigDriftLog -Message 'Scan gestart voor web1' -Level 'Info'
    #>
    [CmdletBinding()]
    [OutputType([void])]
    param(
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$Message,

        [ValidateSet('Info', 'Warning', 'Error')]
        [string]$Level = 'Info',

        [switch]$Force
    )

    # Rangorde van de niveaus, om te vergelijken met het minimumniveau.
    $levelRank = @{
        Info    = 1
        Warning = 2
        Error   = 3
    }

    $logSetting = Get-ConfigDriftLogSetting
    if (-not $Force -and $levelRank[$Level] -lt $levelRank[$logSetting.MinimumLevel]) {
        return
    }

    # InvariantCulture zorgt dat het formaat nooit afhangt van de taalinstellingen van de pc.
    $invariantCulture = [System.Globalization.CultureInfo]::InvariantCulture
    $timestamp = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss', $invariantCulture)
    $logLine = '{0} [{1}] {2}' -f $timestamp, $Level, $Message

    try {
        $logFolder = Split-Path -Path $logSetting.Path -Parent
        $folderMissing = -not [string]::IsNullOrEmpty($logFolder) -and
            -not (Test-Path -LiteralPath $logFolder -PathType Container)
        if ($folderMissing) {
            $null = New-Item -Path $logFolder -ItemType Directory -Force -WhatIf:$false -ErrorAction Stop
        }
        # -WhatIf:$false: ook tijdens een droogloop van Repair-ConfigDrift moet er gelogd worden.
        Add-Content -LiteralPath $logSetting.Path -Value $logLine -Encoding utf8 -WhatIf:$false -ErrorAction Stop
    }
    catch {
        $failureTemplate = "Kan niet naar het logbestand '{0}' schrijven: {1}"
        Write-Warning -Message ($failureTemplate -f $logSetting.Path, $_.Exception.Message)
    }

    switch ($Level) {
        'Info' { Write-Verbose -Message $Message }
        'Warning' { Write-Warning -Message $Message }
        'Error' { Write-Error -Message $Message }
    }
}
