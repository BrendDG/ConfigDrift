BeforeAll {
    $modulePath = Join-Path -Path $PSScriptRoot -ChildPath '..\..\ConfigDrift'
    Import-Module -Name $modulePath -Force

    function Get-TestProblem {
        param([hashtable]$Configuration, [hashtable]$Extra = @{})
        $scopeParameters = @{ Configuration = $Configuration; Extra = $Extra }
        InModuleScope -ModuleName 'ConfigDrift' -Parameters $scopeParameters -ScriptBlock {
            param($Configuration, $Extra)
            Get-ConfigDriftConfigurationProblem -Configuration $Configuration @Extra
        }
    }
}

Describe 'Get-ConfigDriftConfigurationProblem' {
    BeforeEach {
        $configuration = @{
            Comparison = @{ Service = 'Lenient' }
            Hosts      = @(@{ Name = 'web1'; Roles = @('WebServer') })
            Baseline   = @{}
            Roles      = @{ WebServer = @{} }
        }
    }

    It 'vindt niets in een geldige configuratie' {
        Get-TestProblem -Configuration $configuration | Should -BeNullOrEmpty
    }

    It 'laat een server zonder rollen toe' {
        $configuration.Hosts = @(@{ Name = 'web1' })

        Get-TestProblem -Configuration $configuration | Should -BeNullOrEmpty
    }

    It 'meldt het verplichte blok <_> als het ontbreekt' -ForEach 'Comparison', 'Hosts', 'Baseline', 'Roles' {
        $configuration.Remove($_)

        (Get-TestProblem -Configuration $configuration).Location | Should -Contain $_
    }

    It 'meldt alle verplichte blokken van een lege configuratie' {
        Get-TestProblem -Configuration @{} | Should -HaveCount 4
    }

    It 'meldt <Location> bij een fout in dat onderdeel' -ForEach @(
        @{ Location = 'Protcted'; Change = { $args[0].Protcted = @() } }
        @{ Location = 'Hosts'; Change = { $args[0].Hosts = @() } }
        @{ Location = 'Hosts[0]'; Change = { $args[0].Hosts = @('web1') } }
        @{ Location = 'Comparison'; Change = { $args[0].Comparison = 'Strict' } }
        @{ Location = 'Comparison.Servics'; Change = { $args[0].Comparison = @{ Servics = 'Strict' } } }
        @{ Location = 'Baseline'; Change = { $args[0].Baseline = 'tekst' } }
        @{ Location = 'Baseline.Service[0]'; Change = { $args[0].Baseline = @{ Service = @('W3SVC') } } }
        @{ Location = 'Baseline.Service[1]'
            Change = { $args[0].Baseline = @{ Service = @(@{ Name = 'W3SVC' }, @{ Status = 'Running' }) } }
        }
        @{ Location = 'Baseline.Service[0].Severity'
            Change = { $args[0].Baseline = @{ Service = @(@{ Name = 'W3SVC'; Severity = 'Hoog' }) } }
        }
        @{ Location = 'Roles.WebServer'; Change = { $args[0].Roles = @{ WebServer = 'tekst' } } }
        @{ Location = 'Snapshot'; Change = { $args[0].Snapshot = 'tekst' } }
        @{ Location = 'Snapshot.Path'; Change = { $args[0].Snapshot = @{ Path = '' } } }
        @{ Location = 'Logging'; Change = { $args[0].Logging = 'tekst' } }
        @{ Location = 'Logging.MinimumLevel'; Change = { $args[0].Logging = @{ MinimumLevel = 'Debug' } } }
    ) {
        & $Change $configuration

        $problems = @(Get-TestProblem -Configuration $configuration)
        $problems | Should -HaveCount 1
        $problems[0].Location | Should -Be $Location
    }

    It 'meldt Roles als dat geen hashtable is' {
        $configuration.Roles = 'tekst'

        (Get-TestProblem -Configuration $configuration).Location | Should -Contain 'Roles'
    }

    It 'aanvaardt een nieuw type zodra het bekend is, zonder wijziging aan de kern' {
        $configuration.Baseline = @{ ScheduledTask = @(@{ Name = 'Backup' }) }

        Get-TestProblem -Configuration $configuration | Should -HaveCount 1
        $extra = @{ KnownType = @('Service', 'ScheduledTask') }
        Get-TestProblem -Configuration $configuration -Extra $extra | Should -BeNullOrEmpty
    }
}
