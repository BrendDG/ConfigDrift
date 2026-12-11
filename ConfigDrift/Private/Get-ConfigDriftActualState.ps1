function Get-ConfigDriftActualState {
    <#
    .SYNOPSIS
        Voert de Get-functie van één plugin uit op meerdere servers tegelijk.

    .DESCRIPTION
        Stuurt de functie als scriptblock naar elke server. Elke server krijgt enkel zijn eigen
        gewenste instellingen mee. Daarom start er per server een aparte job, met hoogstens
        ThrottleLimit tegelijk. Geeft per server één object terug:
        - ComputerName  de server
        - ActualState   wat de plugin teruggaf
        - Error         de foutmelding als de hele uitvoering mislukte, anders leeg

    .PARAMETER FunctionName
        De naam van de Get-functie van de plugin.

    .PARAMETER Request
        Per server een object met ComputerName, Session en DesiredState.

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

    $scriptBlock = (Get-Item -Path "Function:\$FunctionName").ScriptBlock

    # In groepjes van ThrottleLimit: eerst alle jobs van het groepje starten, dan pas wachten.
    for ($start = 0; $start -lt $Request.Count; $start += $ThrottleLimit) {
        $group = @($Request | Select-Object -Skip $start -First $ThrottleLimit)

        $started = foreach ($singleRequest in $group) {
            $job = $null
            $errorMessage = $null
            try {
                $invokeParameters = @{
                    Session      = $singleRequest.Session
                    ScriptBlock  = $scriptBlock
                    ArgumentList = @(@($singleRequest.DesiredState), $IncludeUnexpected)
                    AsJob        = $true
                    ErrorAction  = 'Stop'
                }
                $job = Invoke-Command @invokeParameters
            }
            catch {
                $errorMessage = $_.Exception.Message
            }
            [pscustomobject]@{
                ComputerName = $singleRequest.ComputerName
                Job          = $job
                Error        = $errorMessage
            }
        }

        foreach ($item in $started) {
            $actualState = @()
            if ($null -ne $item.Job) {
                try {
                    $actualState = @(Receive-Job -Job $item.Job -Wait -ErrorAction Stop)
                }
                catch {
                    $item.Error = $_.Exception.Message
                }
                Remove-Job -Job $item.Job -Force
            }

            [pscustomobject]@{
                ComputerName = $item.ComputerName
                ActualState  = $actualState
                Error        = $item.Error
            }
        }
    }
}
