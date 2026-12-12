BeforeAll {
    $modulePath = Join-Path -Path $PSScriptRoot -ChildPath '..\..\..\ConfigDrift'
    Import-Module -Name $modulePath -Force

    function Get-TestFirewallState {
        param([string[]]$Name, [bool]$IncludeUnexpected = $false)
        $settings = foreach ($singleName in $Name) {
            [pscustomobject]@{ Key = "Firewall:$singleName"; Properties = @{ Name = $singleName } }
        }
        $scopeParameters = @{ Settings = @($settings); IncludeUnexpected = $IncludeUnexpected }
        InModuleScope -ModuleName 'ConfigDrift' -Parameters $scopeParameters -ScriptBlock {
            param($Settings, $IncludeUnexpected)
            Get-ConfigDriftFirewallState -DesiredState $Settings -IncludeUnexpected $IncludeUnexpected
        }
    }
}

Describe 'Get-ConfigDriftFirewallState' {
    BeforeEach {
        # Nagebootste server met twee regels. Een onbekende naam geeft dezelfde fout als de echte cmdlet.
        $script:rules = @(
            [pscustomobject]@{
                Name = 'HTTP-In'; InstanceID = 'HTTP-In'; Enabled = 'True'; Direction = 'Inbound'; Action = 'Allow'
            }
            [pscustomobject]@{
                Name = 'WINRM-HTTP-In-TCP'; InstanceID = 'WINRM-HTTP-In-TCP'
                Enabled = 'True'; Direction = 'Inbound'; Action = 'Allow'
            }
        )
        $script:portFilters = @(
            [pscustomobject]@{ InstanceID = 'HTTP-In'; Protocol = 'TCP'; LocalPort = '80' }
            [pscustomobject]@{ InstanceID = 'WINRM-HTTP-In-TCP'; Protocol = 'TCP'; LocalPort = '5985' }
        )

        Mock -CommandName 'Get-NetFirewallRule' -ModuleName 'ConfigDrift' -MockWith {
            if (-not $PesterBoundParameters.ContainsKey('Name')) {
                return $script:rules
            }
            $rule = $script:rules | Where-Object -Property Name -EQ $Name[0]
            if ($null -eq $rule) {
                Write-Error -Message 'No MSFT_NetFirewallRule objects found' `
                    -ErrorId 'CmdletizationQuery_NotFound_Name' -ErrorAction SilentlyContinue
            }
            $rule
        }
        Mock -CommandName 'Get-NetFirewallPortFilter' -ModuleName 'ConfigDrift' -MockWith { $script:portFilters }
    }

    It 'leest een bestaande regel met poort en protocol' {
        $state = Get-TestFirewallState -Name 'HTTP-In'

        $state.Key | Should -Be 'Firewall:HTTP-In'
        $state.Error | Should -BeNullOrEmpty
        $state.Exists | Should -BeTrue
        $state.Enabled | Should -Be 'True'
        $state.Direction | Should -Be 'Inbound'
        $state.Action | Should -Be 'Allow'
        $state.Protocol | Should -Be 'TCP'
        $state.LocalPort | Should -Be '80'
        $state.Error | Should -BeNullOrEmpty
    }

    It 'meldt een regel die niet bestaat als onbestaand, niet als fout' {
        $state = Get-TestFirewallState -Name 'Bestaat-Niet'

        $state.Exists | Should -BeFalse
        $state.Error | Should -BeNullOrEmpty
    }

    It 'geeft een echte leesfout terug als data en gaat verder met de volgende regel' {
        $mockParameters = @{
            CommandName     = 'Get-NetFirewallRule'
            ModuleName      = 'ConfigDrift'
            ParameterFilter = { $Name -contains 'Dicht' }
            MockWith        = {
                Write-Error -Message 'Toegang geweigerd' -ErrorId 'AccessDenied' -ErrorAction SilentlyContinue
            }
        }
        Mock @mockParameters

        $states = @(Get-TestFirewallState -Name 'Dicht', 'HTTP-In')

        $states[0].Error | Should -Be 'Toegang geweigerd'
        $states[1].LocalPort | Should -Be '80'
    }

    It 'geeft met IncludeUnexpected ook de open regels terug die niet gevraagd zijn' {
        $states = @(Get-TestFirewallState -Name 'HTTP-In' -IncludeUnexpected $true)

        $states.Key | Should -Be @('Firewall:HTTP-In', 'Firewall:WINRM-HTTP-In-TCP')
        $states[1].LocalPort | Should -Be '5985'
        Should -Invoke -CommandName 'Get-NetFirewallRule' -ModuleName 'ConfigDrift' -Times 1 -Exactly -ParameterFilter {
            $Enabled -eq 'True' -and $Direction -eq 'Inbound' -and $Action -eq 'Allow'
        }
    }

    It 'geeft een fout als de poort van een bestaande regel niet gelezen kan worden' {
        Mock -CommandName 'Get-NetFirewallPortFilter' -ModuleName 'ConfigDrift' -MockWith { throw 'Toegang geweigerd' }

        $state = Get-TestFirewallState -Name 'HTTP-In'

        $state.Exists | Should -BeFalse
        $state.Error | Should -BeLike '*konden niet gelezen worden*Toegang geweigerd*'
    }

    It 'geeft zonder IncludeUnexpected enkel wat gevraagd is' {
        @(Get-TestFirewallState -Name 'HTTP-In') | Should -HaveCount 1
    }
}
