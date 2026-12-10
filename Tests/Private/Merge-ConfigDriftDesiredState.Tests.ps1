BeforeAll {
    $modulePath = Join-Path -Path $PSScriptRoot -ChildPath '..\..\ConfigDrift'
    Import-Module -Name $modulePath -Force

    # Voegt samen voor web1, met de opgegeven basis en rollen.
    function Get-TestDesiredState {
        param(
            [hashtable]$Baseline = @{},
            [hashtable]$Roles = @{},
            [string[]]$HostRoles = @(),
            [string]$ComputerName = 'web1'
        )
        $configuration = [pscustomobject]@{
            Hosts    = @(
                [pscustomobject]@{ Name = 'web1'; Roles = $HostRoles }
                [pscustomobject]@{ Name = 'file1'; Roles = @() }
            )
            Baseline = $Baseline
            Roles    = $Roles
        }
        $scopeParameters = @{ Configuration = $configuration; ComputerName = $ComputerName }
        InModuleScope -ModuleName 'ConfigDrift' -Parameters $scopeParameters -ScriptBlock {
            param($Configuration, $ComputerName)
            Merge-ConfigDriftDesiredState -Configuration $Configuration -ComputerName $ComputerName
        }
    }
}

Describe 'Merge-ConfigDriftDesiredState' {
    BeforeEach {
        Mock -CommandName 'Write-ConfigDriftLog' -ModuleName 'ConfigDrift'

        $baseline = @{
            Service  = @(@{ Name = 'W32Time'; Status = 'Running'; Severity = 'High' })
            Firewall = @()
        }
    }

    Context 'server zonder rollen' {
        It 'geeft enkel de basis' {
            $state = @(Get-TestDesiredState -Baseline $baseline)

            $state | Should -HaveCount 1
            $state[0].Key | Should -Be 'Service:W32Time'
            $state[0].Type | Should -Be 'Service'
            $state[0].Id | Should -Be 'W32Time'
            $state[0].Properties.Status | Should -Be 'Running'
        }

        It 'negeert rollen die de server niet heeft' {
            $roles = @{ WebServer = @{ Service = @(@{ Name = 'W3SVC' }) } }

            (Get-TestDesiredState -Baseline $baseline -Roles $roles).Key | Should -Be 'Service:W32Time'
        }

        It 'geeft niets als ook de basis leeg is' {
            Get-TestDesiredState | Should -BeNullOrEmpty
        }
    }

    Context 'één rol' {
        It 'voegt de instelling van de rol toe aan de basis' {
            $roles = @{ WebServer = @{ Service = @(@{ Name = 'W3SVC'; Status = 'Running' }) } }

            $state = @(Get-TestDesiredState -Baseline $baseline -Roles $roles -HostRoles 'WebServer')

            $state.Key | Should -Be @('Service:W32Time', 'Service:W3SVC')
        }

        It 'laat de rol een instelling uit de basis volledig overschrijven, zonder waarschuwing' {
            $roles = @{ WebServer = @{ Service = @(@{ Name = 'W32Time'; Status = 'Stopped' }) } }

            $state = @(Get-TestDesiredState -Baseline $baseline -Roles $roles -HostRoles 'WebServer')

            $state | Should -HaveCount 1
            $state[0].Properties.Status | Should -Be 'Stopped'
            $state[0].Properties.ContainsKey('Severity') | Should -BeFalse
            Should -Invoke -CommandName 'Write-ConfigDriftLog' -ModuleName 'ConfigDrift' -Times 0 -Exactly
        }

        It 'ziet dezelfde naam in andere hoofdletters als dezelfde instelling' {
            $roles = @{ WebServer = @{ Service = @(@{ Name = 'w32time'; Status = 'Stopped' }) } }

            $state = @(Get-TestDesiredState -Baseline $baseline -Roles $roles -HostRoles 'WebServer')

            $state | Should -HaveCount 1
        }

        It 'houdt dezelfde naam bij een ander type apart' {
            $roles = @{ WebServer = @{ Software = @(@{ Name = 'W32Time' }) } }

            $state = @(Get-TestDesiredState -Baseline $baseline -Roles $roles -HostRoles 'WebServer')

            $state | Should -HaveCount 2
        }
    }

    Context 'twee rollen' {
        BeforeEach {
            $roles = @{
                WebServer  = @{ Service = @(@{ Name = 'Spooler'; Status = 'Stopped' }) }
                FileServer = @{ Service = @(@{ Name = 'Spooler'; Status = 'Running' }) }
            }
        }

        It 'voegt rollen die elkaar niet raken allebei toe, zonder waarschuwing' {
            $roles.FileServer = @{ Service = @(@{ Name = 'LanmanServer' }) }

            $state = Get-TestDesiredState -Baseline $baseline -Roles $roles -HostRoles 'WebServer', 'FileServer'

            $state.Key | Should -Be @('Service:W32Time', 'Service:Spooler', 'Service:LanmanServer')
            Should -Invoke -CommandName 'Write-ConfigDriftLog' -ModuleName 'ConfigDrift' -Times 0 -Exactly
        }

        It 'laat bij een botsing de laatst vermelde rol <Winner> winnen' -ForEach @(
            @{ Order = @('WebServer', 'FileServer'); Winner = 'FileServer'; Status = 'Running' }
            @{ Order = @('FileServer', 'WebServer'); Winner = 'WebServer'; Status = 'Stopped' }
        ) {
            $state = @(Get-TestDesiredState -Roles $roles -HostRoles $Order)

            $state | Should -HaveCount 1
            $state[0].Properties.Status | Should -Be $Status
            $state[0].Source | Should -Be $Winner
        }

        It 'logt bij een botsing één waarschuwing met beide rollen en de sleutel' {
            $null = Get-TestDesiredState -Roles $roles -HostRoles 'WebServer', 'FileServer'

            Should -Invoke -CommandName 'Write-ConfigDriftLog' -ModuleName 'ConfigDrift' -Times 1 -Exactly
            $logParameters = @{
                CommandName     = 'Write-ConfigDriftLog'
                ModuleName      = 'ConfigDrift'
                Times           = 1
                Exactly         = $true
                ParameterFilter = {
                    $Level -eq 'Warning' -and
                    $Message -like '*WebServer*' -and
                    $Message -like '*FileServer*' -and
                    $Message -like '*Service:Spooler*'
                }
            }
            Should -Invoke @logParameters
        }

        It 'logt niets als beide rollen hetzelfde vragen' {
            $roles.FileServer = @{ Service = @(@{ Status = 'Stopped'; Name = 'Spooler' }) }

            $null = Get-TestDesiredState -Roles $roles -HostRoles 'WebServer', 'FileServer'

            Should -Invoke -CommandName 'Write-ConfigDriftLog' -ModuleName 'ConfigDrift' -Times 0 -Exactly
        }

        It 'waarschuwt ook voor rollen die botsen over een instelling uit de basis' {
            $baseline.Service = @(@{ Name = 'Spooler'; Status = 'Paused' })

            $null = Get-TestDesiredState -Baseline $baseline -Roles $roles -HostRoles 'WebServer', 'FileServer'

            Should -Invoke -CommandName 'Write-ConfigDriftLog' -ModuleName 'ConfigDrift' -Times 1 -Exactly
        }
    }

    It 'waarschuwt als één blok dezelfde instelling twee keer met andere waarden bevat' {
        $baseline.Service = @(@{ Name = 'Spooler'; Status = 'Running' }, @{ Name = 'Spooler'; Status = 'Stopped' })

        $state = @(Get-TestDesiredState -Baseline $baseline)

        $state | Should -HaveCount 1
        Should -Invoke -CommandName 'Write-ConfigDriftLog' -ModuleName 'ConfigDrift' -Times 1 -Exactly
    }

    It 'stopt met een duidelijke fout bij een onbekende server' {
        { Get-TestDesiredState -ComputerName 'web9' } |
            Should -Throw -ExpectedMessage "*'web9' staat niet in de configuratie*web1, file1*"
    }

    It 'geeft bij elke instelling de juiste herkomst' {
        $baseline.Service += @{ Name = 'Spooler'; Status = 'Running' }
        $roles = @{
            WebServer  = @{ Service = @(@{ Name = 'W3SVC' }, @{ Name = 'Spooler'; Status = 'Stopped' }) }
            FileServer = @{ Service = @(@{ Name = 'LanmanServer' }) }
        }

        $state = Get-TestDesiredState -Baseline $baseline -Roles $roles -HostRoles 'WebServer', 'FileServer'

        $sourceByKey = @{}
        foreach ($resource in $state) {
            $sourceByKey[$resource.Key] = $resource.Source
        }
        $sourceByKey['Service:W32Time'] | Should -Be 'Baseline'
        $sourceByKey['Service:Spooler'] | Should -Be 'WebServer'
        $sourceByKey['Service:W3SVC'] | Should -Be 'WebServer'
        $sourceByKey['Service:LanmanServer'] | Should -Be 'FileServer'
    }

    It 'geeft een kopie, zodat de configuratie zelf niet kan wijzigen' {
        $state = @(Get-TestDesiredState -Baseline $baseline)

        $state[0].Properties.Status = 'Aangepast'

        $baseline.Service[0].Status | Should -Be 'Running'
    }
}
