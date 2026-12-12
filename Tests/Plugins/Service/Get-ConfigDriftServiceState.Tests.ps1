BeforeAll {
    $modulePath = Join-Path -Path $PSScriptRoot -ChildPath '..\..\..\ConfigDrift'
    Import-Module -Name $modulePath -Force

    function Get-TestServiceState {
        param([string[]]$Name, [bool]$IncludeUnexpected = $false)
        $settings = foreach ($singleName in $Name) {
            [pscustomobject]@{ Key = "Service:$singleName"; Properties = @{ Name = $singleName } }
        }
        $scopeParameters = @{ Settings = @($settings); IncludeUnexpected = $IncludeUnexpected }
        InModuleScope -ModuleName 'ConfigDrift' -Parameters $scopeParameters -ScriptBlock {
            param($Settings, $IncludeUnexpected)
            Get-ConfigDriftServiceState -DesiredState $Settings -IncludeUnexpected $IncludeUnexpected
        }
    }
}

Describe 'Get-ConfigDriftServiceState' {
    BeforeEach {
        # Nagebootste server met drie services. Een onbekende naam geeft dezelfde fout als de echte cmdlet.
        $script:services = @(
            [pscustomobject]@{ Name = 'W32Time'; Status = 'Running'; StartType = 'Automatic' }
            [pscustomobject]@{ Name = 'Spooler'; Status = 'Stopped'; StartType = 'Disabled' }
            [pscustomobject]@{ Name = 'Extra'; Status = 'Running'; StartType = 'Manual' }
        )
        Mock -CommandName 'Get-Service' -ModuleName 'ConfigDrift' -MockWith {
            # Zonder -Name: alle services. $PesterBoundParameters, want $Name zou ook een variabele
            # van de aanroeper kunnen zijn.
            if (-not $PesterBoundParameters.ContainsKey('Name')) {
                return $script:services
            }
            $service = $script:services | Where-Object -Property Name -EQ $Name[0]
            if ($null -eq $service) {
                Write-Error -Message "Cannot find any service with service name '$($Name[0])'." `
                    -ErrorId 'NoServiceFoundForGivenName' -ErrorAction SilentlyContinue
            }
            $service
        }
    }

    It 'leest de status en het opstarttype van een bestaande service' {
        $state = Get-TestServiceState -Name 'Spooler'

        $state.Key | Should -Be 'Service:Spooler'
        $state.Exists | Should -BeTrue
        $state.Status | Should -Be 'Stopped'
        $state.StartType | Should -Be 'Disabled'
        $state.Error | Should -BeNullOrEmpty
    }

    It 'meldt een service die niet bestaat als onbestaand, niet als fout' {
        $state = Get-TestServiceState -Name 'W3SVC'

        $state.Exists | Should -BeFalse
        $state.Error | Should -BeNullOrEmpty
    }

    It 'geeft een echte leesfout terug als data en gaat verder met de volgende service' {
        $mockParameters = @{
            CommandName     = 'Get-Service'
            ModuleName      = 'ConfigDrift'
            ParameterFilter = { $Name -contains 'Dicht' }
            MockWith        = {
                Write-Error -Message 'Toegang geweigerd' -ErrorId 'AccessDenied' -ErrorAction SilentlyContinue
            }
        }
        Mock @mockParameters

        $states = @(Get-TestServiceState -Name 'Dicht', 'W32Time')

        $states[0].Exists | Should -BeFalse
        $states[0].Error | Should -Be 'Toegang geweigerd'
        $states[1].Status | Should -Be 'Running'
    }

    It 'weigert een naam met jokertekens' {
        $state = Get-TestServiceState -Name 'W3*'

        $state.Error | Should -BeLike '*jokertekens*'
        Should -Invoke -CommandName 'Get-Service' -ModuleName 'ConfigDrift' -Times 0 -Exactly
    }

    It 'geeft met IncludeUnexpected ook draaiende services terug die niet gevraagd zijn' {
        $states = @(Get-TestServiceState -Name 'W32Time', 'Spooler' -IncludeUnexpected $true)

        $states.Key | Should -Be @('Service:W32Time', 'Service:Spooler', 'Service:Extra')
    }

    It 'geeft zonder IncludeUnexpected enkel wat gevraagd is' {
        @(Get-TestServiceState -Name 'W32Time') | Should -HaveCount 1
    }
}
