BeforeAll {
    $modulePath = Join-Path -Path $PSScriptRoot -ChildPath '..\..\ConfigDrift'
    Import-Module -Name $modulePath -Force
}

Describe 'Get-ConfigDriftActualState' {
    BeforeEach {
        # Houdt bij in welke volgorde jobs gestart en uitgelezen worden.
        $script:events = [System.Collections.Generic.List[string]]::new()

        Mock -CommandName 'Invoke-Command' -ModuleName 'ConfigDrift' -RemoveParameterType 'Session' -MockWith {
            $script:events.Add("start $($Session.ComputerName)")
            [pscustomobject]@{ ComputerName = $Session.ComputerName }
        }
        Mock -CommandName 'Receive-Job' -ModuleName 'ConfigDrift' -RemoveParameterType 'Job' -MockWith {
            $script:events.Add("lees $($Job.ComputerName)")
            [pscustomobject]@{ Key = "antwoord van $($Job.ComputerName)" }
        }
        Mock -CommandName 'Remove-Job' -ModuleName 'ConfigDrift' -RemoveParameterType 'Job'

        $requests = foreach ($name in 'web1', 'web2', 'file1') {
            [pscustomobject]@{
                ComputerName = $name
                Session      = [pscustomobject]@{ ComputerName = $name }
                DesiredState = @([pscustomobject]@{ Key = 'Registry:a' })
            }
        }
        $script:stateParameters = @{
            FunctionName  = 'Get-ConfigDriftRegistryState'
            Request       = $requests
            ThrottleLimit = 2
        }
    }

    It 'koppelt elk antwoord aan de juiste server en ruimt de jobs op' {
        $answers = InModuleScope -ModuleName 'ConfigDrift' -Parameters @{ P = $stateParameters } -ScriptBlock {
            param($P)
            Get-ConfigDriftActualState @P
        }

        $answers.ComputerName | Should -Be @('web1', 'web2', 'file1')
        $answers[1].ActualState[0].Key | Should -Be 'antwoord van web2'
        $answers.Error -join '' | Should -BeNullOrEmpty
        Should -Invoke -CommandName 'Remove-Job' -ModuleName 'ConfigDrift' -Times 3 -Exactly
    }

    It 'werkt op meerdere servers tegelijk, maar nooit op meer dan ThrottleLimit' {
        $null = InModuleScope -ModuleName 'ConfigDrift' -Parameters @{ P = $stateParameters } -ScriptBlock {
            param($P)
            Get-ConfigDriftActualState @P
        }

        # Met een limiet van 2: eerst twee starten, die afwerken, dan pas de derde.
        $script:events | Should -Be @(
            'start web1', 'start web2', 'lees web1', 'lees web2', 'start file1', 'lees file1'
        )
    }

    It 'geeft een fout bij één server terug als data, zonder de andere te verliezen' {
        Mock -CommandName 'Invoke-Command' -ModuleName 'ConfigDrift' -RemoveParameterType 'Session' -MockWith {
            throw 'Sessie verbroken'
        } -ParameterFilter { $Session.ComputerName -eq 'web1' }

        $answers = InModuleScope -ModuleName 'ConfigDrift' -Parameters @{ P = $stateParameters } -ScriptBlock {
            param($P)
            Get-ConfigDriftActualState @P
        }

        $answers | Should -HaveCount 3
        $answers[0].Error | Should -Be 'Sessie verbroken'
        $answers[2].ActualState[0].Key | Should -Be 'antwoord van file1'
    }
}
