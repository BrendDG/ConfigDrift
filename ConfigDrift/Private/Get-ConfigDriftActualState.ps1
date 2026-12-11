function Get-ConfigDriftActualState {
    <#
    .SYNOPSIS
        Voert de Get-functie van één plugin uit op alle servers tegelijk.

    .DESCRIPTION
        Doet één Invoke-Command over alle sessies samen, met hoogstens ThrottleLimit tegelijk.

        Invoke-Command stuurt naar elke server dezelfde argumenten, maar elke server heeft zijn
        eigen gewenste instellingen. Daarom gaat er een tabel mee met alle lijsten, en zoekt
        elke server daarin de zijne op aan de hand van zijn sessienummer (RemoteId).

        Geeft per server één object terug, met ComputerName en ActualState. Valt een server
        halverwege weg, dan is ActualState leeg of onvolledig. De vergelijkingsmotor maakt van
        elke instelling zonder antwoord vanzelf een Error.

    .PARAMETER FunctionName
        De naam van de Get-functie van de plugin.

    .PARAMETER Request
        Per server een object met ComputerName, Session, RemoteId en DesiredState.

    .PARAMETER IncludeUnexpected
        Vraagt de plugin ook om wat niet in de configuratie staat, voor de modus Strict.

    .PARAMETER ThrottleLimit
        Het hoogste aantal servers tegelijk.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [string]$FunctionName,

        [Parameter(Mandatory)]
        [object[]]$Request,

        [bool]$IncludeUnexpected = $false,

        [int]$ThrottleLimit = 8
    )

    $desiredByRemoteId = @{}
    foreach ($singleRequest in $Request) {
        $desiredByRemoteId[$singleRequest.RemoteId] = @($singleRequest.DesiredState)
    }

    # Draait op de server, dus onder Windows PowerShell 5.1.
    $remoteScript = {
        param($FunctionText, $DesiredByRemoteId, $IncludeUnexpected)
        $remoteId = [runspace]::DefaultRunspace.InstanceId.Guid
        $pluginFunction = [scriptblock]::Create($FunctionText)
        & $pluginFunction -DesiredState $DesiredByRemoteId[$remoteId] -IncludeUnexpected $IncludeUnexpected
    }

    $functionText = (Get-Item -Path "Function:\$FunctionName").ScriptBlock.ToString()
    $invokeParameters = @{
        Session       = @($Request.Session)
        ScriptBlock   = $remoteScript
        ArgumentList  = @($functionText, $desiredByRemoteId, $IncludeUnexpected)
        ThrottleLimit = $ThrottleLimit
        ErrorAction   = 'SilentlyContinue'
        ErrorVariable = 'remoteErrors'
    }
    $answers = @()
    try {
        $answers = @(Invoke-Command @invokeParameters)
    }
    catch {
        $remoteErrors = @($_)
    }

    foreach ($remoteError in $remoteErrors) {
        $message = "Fout bij het uitvoeren van ${FunctionName}: $($remoteError.Exception.Message)"
        Write-ConfigDriftLog -Message $message -Level 'Warning'
    }

    # Remoting zet op elk antwoord het nummer van de sessie waar het vandaan komt.
    foreach ($singleRequest in $Request) {
        [pscustomobject]@{
            ComputerName = $singleRequest.ComputerName
            ActualState  = @($answers | Where-Object -Property RunspaceId -EQ $singleRequest.Session.InstanceId)
        }
    }
}
