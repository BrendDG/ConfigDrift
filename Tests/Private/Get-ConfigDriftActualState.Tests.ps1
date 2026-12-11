BeforeAll {
    $modulePath = Join-Path -Path $PSScriptRoot -ChildPath '..\..\ConfigDrift'
    Import-Module -Name $modulePath -Force
}

Describe 'Get-ConfigDriftActualState' {
    BeforeEach {
        Mock -CommandName 'Write-ConfigDriftLog' -ModuleName 'ConfigDrift'
        # Elke nagebootste server antwoordt met zijn eigen sessienummer erbij, zoals remoting dat doet.
        Mock -CommandName 'Invoke-Command' -ModuleName 'ConfigDrift' -RemoveParameterType 'Session' -MockWith {
            foreach ($singleSession in $Session) {
                [pscustomobject]@{
                    Key        = "antwoord van $($singleSession.ComputerName)"
                    RunspaceId = $singleSession.InstanceId
                }
            }
        }

        $requests = foreach ($name in 'web1', 'web2', 'file1') {
            [pscustomobject]@{
                ComputerName = $name
                Session      = [pscustomobject]@{ ComputerName = $name; InstanceId = [guid]::NewGuid() }
                RemoteId     = "id-$name"
                DesiredState = @([pscustomobject]@{ Key = "Registry:$name" })
            }
        }

        function Get-TestActualState {
            $stateParameters = @{
                FunctionName      = 'Get-ConfigDriftRegistryState'
                Request           = $requests
                IncludeUnexpected = $true
                ThrottleLimit     = 2
            }
            InModuleScope -ModuleName 'ConfigDrift' -Parameters @{ StateParameters = $stateParameters } -ScriptBlock {
                param($StateParameters)
                Get-ConfigDriftActualState @StateParameters
            }
        }
    }

    It 'doet één Invoke-Command over alle sessies samen, met de opgegeven limiet' {
        $null = Get-TestActualState

        Should -Invoke -CommandName 'Invoke-Command' -ModuleName 'ConfigDrift' -Times 1 -Exactly
        Should -Invoke -CommandName 'Invoke-Command' -ModuleName 'ConfigDrift' -Times 1 -Exactly -ParameterFilter {
            $Session.Count -eq 3 -and $ThrottleLimit -eq 2
        }
    }

    It 'stuurt de functie van de plugin mee, en per server zijn eigen gewenste instellingen' {
        $null = Get-TestActualState

        Should -Invoke -CommandName 'Invoke-Command' -ModuleName 'ConfigDrift' -Times 1 -Exactly -ParameterFilter {
            $functionText, $desiredByRemoteId, $includeUnexpected = $ArgumentList
            $functionText -like '*HKLM*' -and
            $desiredByRemoteId['id-web1'][0].Key -eq 'Registry:web1' -and
            $desiredByRemoteId['id-file1'][0].Key -eq 'Registry:file1' -and
            $includeUnexpected -eq $true
        }
    }

    It 'koppelt elk antwoord aan de juiste server' {
        $answers = Get-TestActualState

        $answers.ComputerName | Should -Be @('web1', 'web2', 'file1')
        $answers[1].ActualState | Should -HaveCount 1
        $answers[1].ActualState[0].Key | Should -Be 'antwoord van web2'
    }

    It 'laat het antwoord leeg van een server die wegvalt, en logt de fout' {
        Mock -CommandName 'Invoke-Command' -ModuleName 'ConfigDrift' -RemoveParameterType 'Session' -MockWith {
            Write-Error -Message 'Verbinding verbroken' -ErrorAction SilentlyContinue
            [pscustomobject]@{ Key = 'antwoord'; RunspaceId = $Session[0].InstanceId }
        }

        $answers = Get-TestActualState

        $answers | Should -HaveCount 3
        $answers[0].ActualState | Should -HaveCount 1
        $answers[2].ActualState | Should -HaveCount 0
        $logFilter = { $Level -eq 'Warning' -and $Message -like '*Verbinding verbroken*' }
        Should -Invoke -CommandName 'Write-ConfigDriftLog' -ModuleName 'ConfigDrift' -ParameterFilter $logFilter
    }

    It 'loopt ook niet vast als de hele aanroep mislukt' {
        Mock -CommandName 'Invoke-Command' -ModuleName 'ConfigDrift' -RemoveParameterType 'Session' -MockWith {
            throw 'Alles stuk'
        }

        $answers = Get-TestActualState

        $answers | Should -HaveCount 3
        $logFilter = { $Level -eq 'Warning' -and $Message -like '*Alles stuk*' }
        Should -Invoke -CommandName 'Write-ConfigDriftLog' -ModuleName 'ConfigDrift' -ParameterFilter $logFilter
    }
}
